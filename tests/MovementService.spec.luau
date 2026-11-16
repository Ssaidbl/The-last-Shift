--!strict

-- Checks how MovementService treats a character: one that was already there when the service started, a new one,
-- and a late callback for a character the player no longer has. Run it in Roblox Studio in Edit mode (command bar
-- or MCP execute_luau). It uses stand-in players (plain tables). The sprint cases put one stand-in character and a
-- floor in Workspace, far from anything, and remove them at the end. It prints and returns PASS or FAIL.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = require(ReplicatedStorage:WaitForChild("Shared")) :: any
local Server = ServerScriptService:WaitForChild("Server")
local MovementService = require(Server.Services.MovementService) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end

local BASE = Shared.GameConfig.WalkSpeed
local function newCharacter(walkSpeed: number, withHumanoid: boolean): (Model, Humanoid)
	local character = Instance.new("Model")
	local humanoid = Instance.new("Humanoid")
	humanoid.WalkSpeed = walkSpeed
	if withHumanoid then
		humanoid.Parent = character
	end
	return character, humanoid
end
-- A stand-in player: a table with what MovementService reads, and the attributes it publishes kept in `attributes`.
local function newPlayer(character: Model): any
	local attributes: { [string]: any } = {}
	return {
		Parent = Players,
		Character = character,
		attributes = attributes,
		SetAttribute = function(_self: any, name: string, value: any)
			attributes[name] = value
		end,
	}
end

-- A character that already exists, with a speed something else left behind.
local existing, existingHumanoid = newCharacter(13, true)
local player = newPlayer(existing)
MovementService.adoptCharacter(player, existing)
check("an existing character is brought to the base speed", existingHumanoid.WalkSpeed == BASE)
check("and the reported speed matches the body", MovementService.getSpeed(player) == existingHumanoid.WalkSpeed)

-- Modifiers apply to it, and a new character starts clean.
MovementService.setModifier(player, "carry", 0.5)
check("a modifier changes the body's speed", existingHumanoid.WalkSpeed == BASE * 0.5)
local second, secondHumanoid = newCharacter(16, true)
player.Character = second
MovementService.adoptCharacter(player, second)
check("a new character starts at the base speed", secondHumanoid.WalkSpeed == BASE)
check("with no modifier left from the old one", MovementService.getSpeed(player) == BASE)

-- A late callback for the old character must neither wipe the current state nor touch the old body.
MovementService.setModifier(player, "carry", 0.5)
existingHumanoid.WalkSpeed = 7
MovementService.adoptCharacter(player, existing)
check(
	"a stale callback does not clear the current character's modifiers",
	MovementService.getSpeed(player) == BASE * 0.5
)
check("a stale callback does not change the current body", secondHumanoid.WalkSpeed == BASE * 0.5)
check("a stale callback does not write to the old body", existingHumanoid.WalkSpeed == 7)

-- The character changes while its Humanoid is still loading: the callback gives up after the wait.
local slow, slowHumanoid = newCharacter(13, false)
local replacement, replacementHumanoid = newCharacter(16, true)
local racing = newPlayer(slow)
task.spawn(MovementService.adoptCharacter, racing, slow)
racing.Character = replacement
MovementService.adoptCharacter(racing, replacement)
MovementService.setModifier(racing, "carry", 0.5)
slowHumanoid.Parent = slow -- the old character's Humanoid arrives now
task.wait(0.1)
check("a character replaced while loading is not written to", slowHumanoid.WalkSpeed == 13)
check("and the replacement keeps its own state", replacementHumanoid.WalkSpeed == BASE * 0.5)

-- Sprint: the server decides from its policy, its own stamina and the movement it measures.
local Config = Shared.GameConfig
local SPRINT_SPEED = BASE * Config.SprintSpeedMultiplier
local TICK = Config.MovementTickSeconds
local runnerCharacter, runnerHumanoid = newCharacter(16, true)
local runnerRoot = Instance.new("Part")
runnerRoot.Name = "HumanoidRootPart"
runnerRoot.Anchored = true
runnerRoot.Size = Vector3.new(2, 2, 1)
runnerRoot.Position = Vector3.new(0, 4000, 0)
runnerRoot.Parent = runnerCharacter
-- Ground under the whole stretch the stand-in covers, its top 2 studs below the centre of the root part.
local ground = Instance.new("Part")
ground.Name = "MovementServiceSpecGround"
ground.Anchored = true
ground.Size = Vector3.new(2048, 1, 40)
ground.Position = Vector3.new(900, 4000 - 2.5, 0)
ground.Parent = workspace
runnerCharacter.Name = "MovementServiceSpecRunner"
runnerCharacter.Parent = workspace
local runner = newPlayer(runnerCharacter)
MovementService.adoptCharacter(runner, runnerCharacter)
local mayRun = true
local steps: { Vector3 } = {}
MovementService.setPolicy({
	canSprint = function(who: any): boolean
		return mayRun and who == runner
	end,
	onSprintStep = function(_who: any, position: Vector3)
		table.insert(steps, position)
	end,
})
-- Moves the stand-in `studsPerSecond` along X for `seconds`, one movement tick at a time.
local function travel(studsPerSecond: number, seconds: number)
	for _ = 1, math.round(seconds / TICK) do
		runnerRoot.Position += Vector3.new(studsPerSecond * TICK, 0, 0)
		MovementService.stepPlayer(runner, TICK)
	end
end

travel(BASE, 1)
check("moving without asking: walking speed and no footstep", runnerHumanoid.WalkSpeed == BASE and #steps == 0)
check("the server publishes that sprint is available", runner.attributes.SprintAllowed == true)

MovementService.requestSprint(runner, "yes")
MovementService.requestSprint(runner, true, Vector3.new(1, 2, 3))
MovementService.requestSprint(runner)
travel(BASE, 0.5)
check("a malformed request never starts a sprint", runnerHumanoid.WalkSpeed == BASE and not runner.attributes.Sprinting)

task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
travel(SPRINT_SPEED, 1)
check("a valid request sprints", runnerHumanoid.WalkSpeed == SPRINT_SPEED and runner.attributes.Sprinting == true)
check("the server publishes the intent it holds", runner.attributes.SprintWanted == true)
check("sprint footsteps come at the configured cadence", #steps >= 2 and #steps <= 3)
local lastStep = steps[#steps] or Vector3.zero
check(
	"a footstep is on the path the server saw the character cover",
	lastStep.Y == runnerRoot.Position.Y and lastStep.Z == 0 and lastStep.X > 0 and lastStep.X <= runnerRoot.Position.X
)
check("stamina drains while sprinting", runner.attributes.Stamina < Config.StaminaMax)

-- The client keeps asking and keeps moving: the server stops authorizing when the stamina runs out.
travel(SPRINT_SPEED, Config.StaminaMax / Config.StaminaDrainPerSecond)
check("running dry ends the sprint though the client still asks", runnerHumanoid.WalkSpeed == BASE)
check("and it is published as exhaustion", runner.attributes.Exhausted == true and runner.attributes.Sprinting == false)
local stepsWhenDry = #steps
travel(SPRINT_SPEED, 0.8)
check("an exhausted player who still moves fast makes no footstep", #steps == stepsWhenDry)

-- Start and stop that arrive together: the stop always wins, whatever the rate limit says.
MovementService.reset()
MovementService.adoptCharacter(runner, runnerCharacter)
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
MovementService.requestSprint(runner, false)
check("a release in the same instant as the press is taken", runner.attributes.SprintWanted == false)
travel(SPRINT_SPEED, 0.5)
check("and nobody sprints after it", runnerHumanoid.WalkSpeed == BASE and not runner.attributes.Sprinting)
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
MovementService.requestSprint(runner, false)
MovementService.requestSprint(runner, true)
check(
	"a second press inside the rate window is not taken, and the server says so",
	runner.attributes.SprintWanted == false
)
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
check("asking again after the window is taken", runner.attributes.SprintWanted == true)
MovementService.requestSprint(runner, false)
MovementService.requestSprint(runner, false)
check("stopping twice is harmless", runner.attributes.SprintWanted == false)

-- The intent does not survive a new character, the end of the expedition or leaving it.
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
MovementService.adoptCharacter(runner, runnerCharacter)
check("a new character clears the intent", runner.attributes.SprintWanted == false)
travel(SPRINT_SPEED, 0.5)
check("and does not sprint until asked again", not runner.attributes.Sprinting)
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
MovementService.reset()
check("the end of the expedition clears the intent", runner.attributes.SprintWanted == false)
travel(SPRINT_SPEED, 0.5)
check("and nobody sprints into the next one", not runner.attributes.Sprinting)

-- The speed the client predicts from never includes the sprint.
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
travel(SPRINT_SPEED, 0.3)
check(
	"while sprinting, BaseSpeed is still the speed without the sprint",
	runner.attributes.BaseSpeed == BASE and runnerHumanoid.WalkSpeed == SPRINT_SPEED
)
MovementService.setModifier(runner, "carry", Config.SampleCarrierSpeedMultiplier)
check(
	"with the sample, BaseSpeed carries the penalty and nothing else",
	math.abs(runner.attributes.BaseSpeed - BASE * Config.SampleCarrierSpeedMultiplier) < 1e-6
)
MovementService.setModifier(runner, "carry", nil)

-- In the air there are no footsteps, however fast the character covers ground.
steps = {}
ground.Position -= Vector3.new(0, 40, 0)
travel(SPRINT_SPEED, 1)
check("sprinting through the air makes no footstep", runner.attributes.Sprinting == true and #steps == 0)
ground.Position += Vector3.new(0, 40, 0)
travel(SPRINT_SPEED, 1)
check("back on the ground the footsteps return", #steps >= 1)

-- A client that claims sprint but walks, or stands still, makes no noise; a teleport is not a footstep either.
MovementService.reset()
MovementService.adoptCharacter(runner, runnerCharacter)
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
steps = {}
travel(0, 1)
check("standing still while asking: no sprint, no footstep", not runner.attributes.Sprinting and #steps == 0)
travel(BASE * 0.5, 1)
check("sprinting but covering little ground makes no footstep", #steps == 0)
for _ = 1, 8 do
	runnerRoot.Position += Vector3.new(500, 0, 0)
	MovementService.stepPlayer(runner, TICK)
end
check("teleports are neither sprint nor footsteps", #steps == 0 and not runner.attributes.Sprinting)

-- Carrying keeps its 30 % penalty while sprinting, and a fall stops everything.
MovementService.reset()
MovementService.adoptCharacter(runner, runnerCharacter)
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
MovementService.setModifier(runner, "carry", Config.SampleCarrierSpeedMultiplier)
travel(SPRINT_SPEED * Config.SampleCarrierSpeedMultiplier, 0.5)
check(
	"a carrier sprints with the 30 % penalty",
	math.abs(runnerHumanoid.WalkSpeed - SPRINT_SPEED * Config.SampleCarrierSpeedMultiplier) < 1e-6
)
MovementService.setModifier(runner, "downed", 0)
travel(0, 0.3)
check(
	"a downed carrier does not move and does not sprint",
	runnerHumanoid.WalkSpeed == 0 and not runner.attributes.Sprinting
)
check("and sprint is not offered while downed", runner.attributes.SprintAllowed == false)
MovementService.setModifier(runner, "downed", nil)
MovementService.setModifier(runner, "carry", nil)
MovementService.requestSprint(runner, false)
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, false)
travel(BASE, 0.3)
check("released, rescued and no longer asking: exactly the base speed", runnerHumanoid.WalkSpeed == BASE)

-- Outside the expedition nobody sprints, and the bar is full for the next run.
MovementService.requestSprint(runner, true)
task.wait(Config.SprintRequestIntervalSeconds * 2)
MovementService.requestSprint(runner, true)
mayRun = false
travel(SPRINT_SPEED, 0.5)
check(
	"outside an expedition there is no sprint",
	runnerHumanoid.WalkSpeed == BASE and runner.attributes.SprintAllowed == false
)
check("and the stamina is full again", runner.attributes.Stamina == Config.StaminaMax)
check("and the intent is gone with the expedition", runner.attributes.SprintWanted == false)
MovementService.setPolicy(nil)
runnerCharacter:Destroy()
ground:Destroy()

-- Leaves nothing behind for the next run of the spec.
MovementService.reset()
check(
	"reset brings everybody back to the base speed",
	secondHumanoid.WalkSpeed == BASE and replacementHumanoid.WalkSpeed == BASE
)

local result = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] MovementService.spec {result}`)
return result
