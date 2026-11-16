--!strict

-- The only owner of Humanoid.WalkSpeed, and of sprint and stamina (docs/design/PLAN_SUPERVIVENCIA.md, milestones 1
-- and 2; GDD section 5, "Movimiento, sprint y conductos"). Other services say what applies to a player ("carry",
-- "downed") and this one computes and writes the speed, so two systems can never save and restore each other's
-- value. Server-only singleton.
-- Sprint: the client only says whether the player wants to sprint (RequestSprint, one boolean). The server decides:
-- its policy says who may sprint, it owns the stamina, and it measures the movement itself; no position and no
-- speed ever comes from a client. What the client needs to predict and to draw is published as player attributes:
-- BaseSpeed (the authorized speed without the sprint: the one value the client predicts from), SprintWanted (the
-- server's copy of the intent, so the client can tell when a request was not taken), SprintAllowed, Sprinting,
-- Exhausted and Stamina.
-- A new character always starts clean at the base speed: whatever its player had before does not carry over.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = require(ReplicatedStorage.Shared)
local EchoConfig = require(script.Parent.Parent.Config.EchoConfig)
local MovementRules = require(script.Parent.Parent.Logic.MovementRules)

local Config = Shared.GameConfig
-- Faster than this between two ticks is a teleport (insertion, extraction), not a footstep.
local TELEPORT_SPEED = Config.WalkSpeed * Config.SprintSpeedMultiplier * 4

-- Who may sprint right now, and what a sprint footstep does. Set by whoever owns the expedition.
export type Policy = {
	canSprint: (player: Player) -> boolean,
	onSprintStep: ((player: Player, position: Vector3) -> ())?,
}

type Sprint = {
	wants: boolean, -- the client's last request
	stamina: MovementRules.Stamina,
	sprinting: boolean,
	lastPosition: Vector3?,
	sinceStep: number,
	lastRequestAt: number,
}

local modifiers: { [Player]: MovementRules.Modifiers } = {}
local sprints: { [Player]: Sprint } = {}
local policy: Policy? = nil
local connected = false

local function apply(player: Player)
	local own = modifiers[player] or {}
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = MovementRules.speed(Config.WalkSpeed, own)
	end
	local withoutSprint = table.clone(own)
	withoutSprint.sprint = nil
	player:SetAttribute("BaseSpeed", MovementRules.speed(Config.WalkSpeed, withoutSprint))
end

-- Feet on something solid: a short ray straight down from the root part. A jump, a fall or a character being
-- moved through the air covers ground without making footsteps.
local function grounded(character: Model, root: BasePart): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local reach = root.Size.Y / 2 + (if humanoid then humanoid.HipHeight else 2) + 1.5
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	return Workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params) ~= nil
end

local function sprintOf(player: Player): Sprint
	local sprint = sprints[player]
	if not sprint then
		sprint = {
			wants = false,
			stamina = MovementRules.newStamina(Config),
			sprinting = false,
			sinceStep = 0,
			lastRequestAt = -math.huge,
		}
		sprints[player] = sprint
	end
	return sprint
end

local MovementService = {}

-- Sets, replaces or (with nil) removes one named modifier of `player` and applies the resulting speed.
function MovementService.setModifier(player: Player, key: string, multiplier: number?)
	if player.Parent ~= Players then
		return
	end
	local own = modifiers[player] or {}
	modifiers[player] = own
	MovementRules.set(own, key, multiplier)
	apply(player)
end

-- A character of `player` appeared, or was already there when the service started: it starts clean, at the base
-- speed. Yields while the Humanoid loads. A callback for a character the player no longer has does nothing, before
-- and after that wait, so it can neither wipe the state of the current character nor write to an old one.
function MovementService.adoptCharacter(player: Player, character: Model)
	if player.Character ~= character then
		return
	end
	modifiers[player] = nil
	local sprint = sprints[player]
	if sprint then
		-- A new body does not inherit the intent either: the player asks again.
		sprint.wants = false
		sprint.sprinting = false
		sprint.lastPosition = nil
		player:SetAttribute("SprintWanted", false)
	end
	if character:WaitForChild("Humanoid", 10) and player.Character == character then
		apply(player)
	end
end

function MovementService.setPolicy(newPolicy: Policy?)
	policy = newPolicy
end

-- RequestSprint handler. Anything but exactly one boolean is dropped. Stopping is idempotent and always taken:
-- a release that arrives in the same instant as the press must never leave the sprint on. Only starting is rate
-- limited, and the intent the server holds is published so the client can ask again when it was not taken.
function MovementService.requestSprint(player: Player, ...: unknown)
	local wants = ...
	if select("#", ...) ~= 1 or type(wants) ~= "boolean" then
		return
	end
	local sprint = sprintOf(player)
	if wants then
		local now = os.clock()
		if now - sprint.lastRequestAt < Config.SprintRequestIntervalSeconds then
			return
		end
		sprint.lastRequestAt = now
	end
	sprint.wants = wants
	player:SetAttribute("SprintWanted", wants)
end

-- One movement tick for one player: whether they may sprint, stamina, the sprint modifier and sprint footsteps.
-- `dt` is the time since the previous tick. Public so that tests/MovementService.spec.luau can drive it.
function MovementService.stepPlayer(player: Player, dt: number)
	local sprint = sprintOf(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local position = if root and root:IsA("BasePart") then root.Position else nil

	-- Movement as the server sees it, on the floor plane.
	local observed = 0
	local previous = sprint.lastPosition
	if position and previous and dt > 0 then
		observed = Vector3.new(position.X - previous.X, 0, position.Z - previous.Z).Magnitude / dt
	end
	sprint.lastPosition = position

	local own = modifiers[player]
	local stopped = own ~= nil and MovementRules.speed(1, own) == 0
	local inExpedition = policy ~= nil and policy.canSprint(player)
	local allowed = inExpedition and position ~= nil and not stopped
	local stamina = sprint.stamina
	if not inExpedition then
		-- Outside an expedition there is no stamina to manage: the next run starts with a full bar, and with
		-- nobody sprinting because they asked before it began.
		stamina.value, stamina.exhausted, stamina.restedFor = Config.StaminaMax, false, 0
		sprint.wants = false
	end
	local moving = observed > 1 and observed < TELEPORT_SPEED
	local sprinting = MovementRules.stepStamina(stamina, sprint.wants and allowed, moving, dt, Config)

	if sprinting ~= sprint.sprinting then
		sprint.sprinting = sprinting
		sprint.sinceStep = 0
		MovementService.setModifier(player, "sprint", if sprinting then Config.SprintSpeedMultiplier else nil)
	end
	player:SetAttribute("SprintWanted", sprint.wants)
	player:SetAttribute("SprintAllowed", allowed)
	player:SetAttribute("Sprinting", sprinting)
	player:SetAttribute("Exhausted", stamina.exhausted)
	player:SetAttribute("Stamina", math.floor(stamina.value + 0.5))

	-- Footsteps: only while the character really covers ground at sprint pace with its feet on something, at a
	-- bounded cadence.
	local onSprintStep = policy and policy.onSprintStep
	if sprinting and position and onSprintStep and character and root and root:IsA("BasePart") then
		local authorized = MovementRules.speed(Config.WalkSpeed, modifiers[player] or {})
		if observed >= authorized * EchoConfig.SprintStepMinSpeedFraction and grounded(character, root) then
			sprint.sinceStep += dt
			if sprint.sinceStep >= EchoConfig.SprintStepSeconds then
				sprint.sinceStep = 0
				onSprintStep(player, position)
			end
		end
	end
end

-- Connects the remote and the player lifecycle. Call once from the bootstrap, before any service sets a modifier.
function MovementService.init(remotesFolder: Folder)
	assert(not connected, "MovementService.init called twice")
	connected = true
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			MovementService.adoptCharacter(player, character)
		end)
		if player.Character then
			task.spawn(MovementService.adoptCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		modifiers[player] = nil
		sprints[player] = nil
	end)
	Shared.getRemoteEvent(remotesFolder, "RequestSprint").OnServerEvent:Connect(MovementService.requestSprint)

	local sinceTick = 0
	RunService.Heartbeat:Connect(function(dt: number)
		sinceTick += dt
		if sinceTick >= Config.MovementTickSeconds then
			for _, player in Players:GetPlayers() do
				MovementService.stepPlayer(player, sinceTick)
			end
			sinceTick = 0
		end
	end)
end

-- Back to the base speed and a full bar for everybody: the end of an expedition leaves nothing behind.
function MovementService.reset()
	for player in modifiers do
		modifiers[player] = nil
		apply(player)
	end
	for player, sprint in sprints do
		sprint.wants = false
		sprint.sprinting = false
		sprint.sinceStep = 0
		sprint.stamina = MovementRules.newStamina(Config)
		player:SetAttribute("SprintWanted", false)
	end
end

-- The speed the server gives `player` right now.
function MovementService.getSpeed(player: Player): number
	return MovementRules.speed(Config.WalkSpeed, modifiers[player] or {})
end

return table.freeze(MovementService)
