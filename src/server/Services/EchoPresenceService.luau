--!strict

-- Decides when and where El Eco exists during an expedition in Complejo Vesper (GDD v1.2 section 6, "El Eco en
-- Complejo Vesper"): it appears some time after the run turns ACTIVE, at a random safe candidate, and leaves when
-- the run closes. Server-only singleton, off unless the bootstrap calls init.
-- Member positions are read during an evaluation only, to keep the spawn away from them and out of their sight.
-- A creature that is already active is never moved from here: MonsterService only walks it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = require(ReplicatedStorage.Shared)
local Config = require(script.Parent.Parent.Config.EchoConfig)
local EchoPlacement = require(script.Parent.Parent.Logic.EchoPlacement)
local Layout = require(script.Parent.Parent.Map.VesperLayout)
local MapService = require(script.Parent.MapService)
local MonsterService = require(script.Parent.MonsterService)
local NoiseService = require(script.Parent.NoiseService)

local LOG_PREFIX = "[THE_LAST_SHIFT][ECHO]"
local Vesper = Config.Vesper
local OBJECTIVE_NOISE = Config.ObjectiveNoise :: { [string]: string }
-- Heights above the floor at which a member's line of sight to a spawn is tested: the rig's middle and its eyes.
local SIGHT_HEIGHTS = { Config.AgentHeight / 2, Config.EyeHeight }

export type Hooks = {
	targets: () -> { MonsterService.Target }, -- the members El Eco may see: the caller applies party and state rules
	onHit: (userId: number) -> (), -- an attack landed on that member
}

-- "waiting": not spawned yet. "active": the creature exists. "absent": no safe spawn was found; this run has none.
type Presence = {
	runId: string,
	status: "waiting" | "active" | "absent",
	attempts: number,
	detail: string?,
}

local cue: RemoteEvent? = nil
local current: Presence? = nil
local spawnCount = 0

-- Yields (route checks). One evaluation of every candidate. The spawn it returns was checked against the
-- members as they were at the moment of returning, so the caller must use it without yielding.
local function evaluate(random: Random, hooks: Hooks): (Vector3?, { Vector3 }, EchoPlacement.Rejections)
	local sight = RaycastParams.new()
	sight.FilterType = Enum.RaycastFilterType.Exclude
	-- Read again on every check: the team moves, and members change, while routes are being computed.
	local function members(): { Vector3 }
		local positions: { Vector3 } = {}
		local ignored: { Instance } = MapService.getGlassPanes() -- players see through glass too
		for _, target in hooks.targets() do
			local root = target.character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				table.insert(positions, root.Position)
			end
			table.insert(ignored, target.character)
		end
		sight.FilterDescendantsInstances = ignored
		return positions
	end

	local ordered = EchoPlacement.orderCircuits(Layout.Echo.Circuits, random)
	local spawn, rejections = EchoPlacement.chooseSpawn(Layout.Echo.Spawns, random, {
		members = members,
		minDistance = Vesper.SpawnMinDistance,
		usable = function(point: Vector3): boolean
			return MapService.isUsable(point) and MapService.isClear(point)
		end,
		seenFrom = function(member: Vector3, point: Vector3): boolean
			local eye = member + Vector3.new(0, 1.5, 0)
			for _, height in SIGHT_HEIGHTS do
				local target = point + Vector3.new(0, height, 0)
				if Workspace:Raycast(eye, target - eye, sight) == nil then
					return true
				end
			end
			return false
		end,
		reachable = function(point: Vector3): boolean
			return MapService.hasRoute(point, EchoPlacement.patrolFrom(ordered, point)[1])
		end,
	})
	return spawn, if spawn then EchoPlacement.patrolFrom(ordered, spawn) else {}, rejections
end

local EchoPresenceService = {}

-- Turns El Eco on for this server's expeditions. Without this call, begin does nothing.
function EchoPresenceService.init(remotesFolder: Folder)
	assert(cue == nil, "EchoPresenceService.init called twice")
	cue = Shared.getRemoteEvent(remotesFolder, "MonsterCue")

	if RunService:IsStudio() then
		-- Development only: mirror the server-side state for whoever is testing. ServerStorage does not replicate.
		local debugFolder = Instance.new("Folder")
		debugFolder.Name = "EchoDebug"
		debugFolder.Parent = ServerStorage
		task.spawn(function()
			while debugFolder.Parent do
				local presence = current
				debugFolder:SetAttribute("Presence", if presence then presence.status else "none")
				debugFolder:SetAttribute("Attempts", if presence then presence.attempts else 0)
				debugFolder:SetAttribute("Detail", presence and presence.detail)
				debugFolder:SetAttribute("Spawns", spawnCount)
				local debug = MonsterService.getDebug()
				debugFolder:SetAttribute("State", debug and debug.state)
				debugFolder:SetAttribute("Reason", debug and debug.reason)
				debugFolder:SetAttribute("Position", debug and debug.position)
				debugFolder:SetAttribute("Seeing", debug and debug.seeing)
				debugFolder:SetAttribute("PathComputes", debug and debug.pathComputes)
				debugFolder:SetAttribute("NoiseMemory", debug and debug.noiseCount)
				debugFolder:SetAttribute("HasClue", debug and debug.hasClue)
				task.wait(0.1)
			end
		end)
	end
end

function EchoPresenceService.isEnabled(): boolean
	return cue ~= nil
end

-- Call when the expedition turns ACTIVE. The creature appears later, by itself, if a safe spawn exists.
function EchoPresenceService.begin(runId: string, random: Random, hooks: Hooks)
	if not cue then
		return
	end
	assert(current == nil, "EchoPresenceService.begin called while a run is active")
	local presence: Presence = { runId = runId, status = "waiting", attempts = 0 }
	current = presence
	task.delay(Vesper.SpawnDelaySeconds, function()
		while current == presence do
			presence.attempts += 1
			local spawn, patrol, rejections = evaluate(random, hooks)
			if current ~= presence then
				return -- the run closed while the routes were being checked
			end
			if spawn then
				-- Nothing has yielded since `spawn` was last checked against the members: it is still safe.
				MonsterService.start({
					spawn = spawn,
					patrol = patrol,
					parent = MapService.getModel(),
					cue = cue,
					random = random,
					seeThrough = MapService.getGlassPanes(),
					targets = hooks.targets,
					onAttack = function(targetId: number, hit: boolean)
						if hit and current == presence then
							hooks.onHit(targetId)
						end
					end,
				})
				presence.status = "active"
				spawnCount += 1
				print(
					`{LOG_PREFIX} expedition {runId}: appeared at ({spawn.X}, {spawn.Z}) on attempt {presence.attempts},`
						.. ` patrol of {#patrol} nodes`
				)
				return
			end
			presence.detail = `unusable {rejections.unusable}, near a member {rejections.near},`
				.. ` in sight {rejections.seen}, no route {rejections.noRoute},`
				.. ` unsafe after the route check {rejections.moved}`
			if presence.attempts >= Vesper.SpawnMaxAttempts then
				presence.status = "absent"
				warn(
					`{LOG_PREFIX} expedition {runId}: no safe spawn after {presence.attempts} attempts`
						.. ` ({presence.detail}); this run has no creature`
				)
				return
			end
			task.wait(Vesper.SpawnRetrySeconds)
		end
	end)
end

-- An objective action the server accepted makes its configured noise at the action's validated position.
function EchoPresenceService.objectiveNoise(actionId: string, position: Vector3)
	local noiseType = OBJECTIVE_NOISE[actionId]
	if current and noiseType then
		NoiseService.emit(noiseType, position)
	end
end

-- A sprint footstep the server derived from a member's observed movement, at the character's own position.
function EchoPresenceService.sprintStep(position: Vector3)
	if current then
		NoiseService.emit("SprintStep", position)
	end
end

-- Call when the run closes. Safe to call twice, and when the creature never appeared.
function EchoPresenceService.stop()
	local presence = current
	if not presence then
		return
	end
	current = nil
	if presence.status == "active" then
		MonsterService.stop()
	end
end

return table.freeze(EchoPresenceService)
