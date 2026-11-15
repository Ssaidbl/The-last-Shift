--!strict

-- Checks how MovementService treats a character: one that was already there when the service started, a new one,
-- and a late callback for a character the player no longer has. Run it in Roblox Studio in Edit mode (command bar
-- or MCP execute_luau). It uses stand-in players (plain tables) and Models it never parents to the place, and
-- prints and returns PASS or FAIL.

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
local function newPlayer(character: Model): any
	return { Parent = Players, Character = character }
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
