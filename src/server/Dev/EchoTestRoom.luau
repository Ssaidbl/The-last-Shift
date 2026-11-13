--!strict

-- Development only: an isolated enclosure where El Eco can be tried before it is integrated in Complejo Vesper
-- (ARCHITECTURE section 8: "test the enemy in an isolated greybox room before the full map").
-- The bootstrap starts it only in Studio, and only when the local place sets the Workspace attribute "EchoTestRoom".
--
-- Two rooms joined by doorways A and B, 600 studs east of Vesper. Test hooks are attributes on the server-only
-- folder ServerStorage.EchoDebug, so nothing here replicates to clients:
--   NoiseAt (Vector3, enclosure-local X/Z)  -> a DevPing noise there, through NoiseService
--   BlockA, BlockB (boolean)               -> closes that doorway
-- The same folder mirrors State, Reason, PathComputes, Position, Seeing, NoiseRequests, AttacksLanded,
-- AttacksMissed, NoiseMemory, HasClue, Restarts and StaleRoutes for reading.
-- El Eco's memory lasts one expedition: whenever MatchService reports a new run, the creature is stopped and
-- started again from its spawn with nothing remembered.
-- Inside the enclosure every living player can be seen and may send RequestNoiseAction. A hit incapacitates at once
-- (the character dies and respawns here): a temporary choice for this enclosure, recorded in DECISIONS.md.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Shared)
local MatchService = require(script.Parent.Parent.Services.MatchService)
local MonsterService = require(script.Parent.Parent.Services.MonsterService)
local NoiseService = require(script.Parent.Parent.Services.NoiseService)

local ORIGIN = Vector3.new(600, 0, 0)
local WALL_HEIGHT = 12
local FLOOR_COLOR = Color3.fromRGB(88, 92, 98)
local WALL_COLOR = Color3.fromRGB(128, 132, 138)
local BLOCKER_COLOR = Color3.fromRGB(190, 70, 60)

-- Enclosure-local floor points: west room x < 0, east room x > 0, doorway A north (z = -20), doorway B south (z = 20).
local PATROL = { Vector3.new(-45, 0, -25), Vector3.new(-45, 0, 25), Vector3.new(45, 0, 25), Vector3.new(45, 0, -25) }
-- Inside the walled corner of the east room, which no patrol leg looks into: without it the creature would catch
-- every tester the moment they spawn, and again on every respawn.
local PLAYER_START = Vector3.new(52, 3, 35)

local function part(name: string, size: Vector3, center: Vector3, color: Color3, parent: Instance?): Part
	local instance = Instance.new("Part")
	instance.Name = name
	instance.Anchored = true
	instance.Size = size
	instance.CFrame = CFrame.new(ORIGIN + center)
	instance.Color = color
	instance.Material = Enum.Material.SmoothPlastic
	instance.TopSurface = Enum.SurfaceType.Smooth
	instance.BottomSurface = Enum.SurfaceType.Smooth
	instance.Parent = parent
	return instance
end

local function wall(name: string, size: Vector3, center: Vector3, parent: Instance): Part
	return part(name, size, Vector3.new(center.X, WALL_HEIGHT / 2, center.Z), WALL_COLOR, parent)
end

local EchoTestRoom = {}

function EchoTestRoom.start()
	assert(RunService:IsStudio(), "EchoTestRoom is a development enclosure and only runs in Studio")

	local model = Instance.new("Model")
	model.Name = "EchoTestRoom"
	part("Floor", Vector3.new(120, 1, 80), Vector3.new(0, -0.5, 0), FLOOR_COLOR, model)
	wall("WallNorth", Vector3.new(120, WALL_HEIGHT, 1), Vector3.new(0, 0, -40), model)
	wall("WallSouth", Vector3.new(120, WALL_HEIGHT, 1), Vector3.new(0, 0, 40), model)
	wall("WallWest", Vector3.new(1, WALL_HEIGHT, 80), Vector3.new(-60, 0, 0), model)
	wall("WallEast", Vector3.new(1, WALL_HEIGHT, 80), Vector3.new(60, 0, 0), model)
	-- Divider at x = 0 with doorway A (z -26..-14) and doorway B (z 14..26).
	wall("DividerNorth", Vector3.new(1, WALL_HEIGHT, 14), Vector3.new(0, 0, -33), model)
	wall("DividerMiddle", Vector3.new(1, WALL_HEIGHT, 28), Vector3.new(0, 0, 0), model)
	wall("DividerSouth", Vector3.new(1, WALL_HEIGHT, 14), Vector3.new(0, 0, 33), model)
	-- A free-standing wall in the west room, for the line-of-sight checks of the sensors.
	wall("SightWall", Vector3.new(1, WALL_HEIGHT, 20), Vector3.new(-30, 0, 0), model)
	-- The start corner (x 44..60, z 30..40), open only through a gap along the south wall.
	wall("StartWallNorth", Vector3.new(16, WALL_HEIGHT, 1), Vector3.new(52, 0, 30), model)
	wall("StartWallWest", Vector3.new(1, WALL_HEIGHT, 5), Vector3.new(44, 0, 32.5), model)

	-- Doorway blockers stay out of the world until a test asks for them.
	local blockers = {
		BlockA = wall("BlockerA", Vector3.new(1, WALL_HEIGHT, 12), Vector3.new(0, 0, -20), model),
		BlockB = wall("BlockerB", Vector3.new(1, WALL_HEIGHT, 12), Vector3.new(0, 0, 20), model),
	}
	for _, blocker in blockers do
		blocker.Color = BLOCKER_COLOR
		blocker.Parent = nil
	end
	model.Parent = Workspace

	local debugFolder = Instance.new("Folder")
	debugFolder.Name = "EchoDebug"
	debugFolder:SetAttribute("BlockA", false)
	debugFolder:SetAttribute("BlockB", false)
	debugFolder:SetAttribute("AttacksLanded", 0)
	debugFolder:SetAttribute("AttacksMissed", 0)
	debugFolder:SetAttribute("Restarts", 0)
	debugFolder.Parent = ServerStorage
	for name, blocker in blockers do
		debugFolder:GetAttributeChangedSignal(name):Connect(function()
			blocker.Parent = if debugFolder:GetAttribute(name) == true then model else nil
		end)
	end
	debugFolder:GetAttributeChangedSignal("NoiseAt"):Connect(function()
		local at = debugFolder:GetAttribute("NoiseAt")
		if typeof(at) == "Vector3" then
			NoiseService.emit("DevPing", ORIGIN + Vector3.new(at.X, 0, at.Z))
		end
	end)

	local patrol = {}
	for _, node in PATROL do
		table.insert(patrol, ORIGIN + node)
	end
	local remotes = ReplicatedStorage:FindFirstChild(Shared.RemoteContracts.FolderName) :: Folder
	NoiseService.init(remotes, function(_player: Player): boolean
		return true
	end)
	local options: MonsterService.StartOptions = {
		spawn = patrol[1],
		patrol = patrol,
		parent = model,
		cue = Shared.getRemoteEvent(remotes, "MonsterCue"),
		onAttack = function(targetId: number, hit: boolean)
			local counter = if hit then "AttacksLanded" else "AttacksMissed"
			debugFolder:SetAttribute(counter, (debugFolder:GetAttribute(counter) :: number) + 1)
			local player = Players:GetPlayerByUserId(targetId)
			local humanoid = player and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hit and humanoid then
				humanoid.Health = 0
			end
		end,
		targets = function(): { MonsterService.Target }
			local targets = {}
			for _, player in Players:GetPlayers() do
				if player.Character then
					table.insert(targets, { id = player.UserId, character = player.Character })
				end
			end
			return targets
		end,
	}
	MonsterService.start(options)

	-- Mirror the creature's state for whoever is testing; ServerStorage does not replicate.
	local lastRunId: string? = nil
	task.spawn(function()
		while debugFolder.Parent do
			-- A new expedition is a new memory: nothing learned in the previous run carries over.
			local context = MatchService.getContext()
			local runId = if context then context.runId else nil
			if runId and runId ~= lastRunId then
				MonsterService.stop()
				MonsterService.start(options)
				debugFolder:SetAttribute("Restarts", (debugFolder:GetAttribute("Restarts") :: number) + 1)
			end
			lastRunId = runId or lastRunId
			local debug = MonsterService.getDebug()
			if debug then
				debugFolder:SetAttribute("State", debug.state)
				debugFolder:SetAttribute("Reason", debug.reason)
				debugFolder:SetAttribute("PathComputes", debug.pathComputes)
				debugFolder:SetAttribute("StaleRoutes", debug.staleRoutes)
				debugFolder:SetAttribute("Position", debug.position - ORIGIN)
				debugFolder:SetAttribute("Seeing", debug.seeing)
				debugFolder:SetAttribute("NoiseRequests", NoiseService.getAcceptedRequests())
				debugFolder:SetAttribute("NoiseMemory", debug.noiseCount)
				debugFolder:SetAttribute("HasClue", debug.hasClue)
			end
			task.wait(0.1)
		end
	end)

	-- Testers start inside the enclosure instead of the briefing room.
	local function place(character: Model)
		task.defer(function()
			character:PivotTo(CFrame.new(ORIGIN + PLAYER_START))
		end)
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(place)
		if player.Character then
			place(player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return table.freeze(EchoTestRoom)
