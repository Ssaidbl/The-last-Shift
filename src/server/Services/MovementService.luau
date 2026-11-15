--!strict

-- The only owner of Humanoid.WalkSpeed (docs/design/PLAN_SUPERVIVENCIA.md, milestone 1). Other services say what
-- applies to a player ("carry", "downed") and this one computes and writes the speed, so two systems can never
-- save and restore each other's value. Server-only singleton.
-- A new character always starts clean at the base speed: whatever its player had before does not carry over.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Shared)
local MovementRules = require(script.Parent.Parent.Logic.MovementRules)

local Config = Shared.GameConfig

local modifiers: { [Player]: MovementRules.Modifiers } = {}
local connected = false

local function apply(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = MovementRules.speed(Config.WalkSpeed, modifiers[player] or {})
	end
end

local MovementService = {}

-- A character of `player` appeared, or was already there when the service started: it starts clean, at the base
-- speed. Yields while the Humanoid loads. A callback for a character the player no longer has does nothing, before
-- and after that wait, so it can neither wipe the state of the current character nor write to an old one.
function MovementService.adoptCharacter(player: Player, character: Model)
	if player.Character ~= character then
		return
	end
	modifiers[player] = nil
	if character:WaitForChild("Humanoid", 10) and player.Character == character then
		apply(player)
	end
end

-- Connects the player lifecycle. Call once from the bootstrap, before any service sets a modifier.
function MovementService.init()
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
	end)
end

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

-- Back to the base speed for everybody: the end of an expedition leaves nothing behind.
function MovementService.reset()
	for player in modifiers do
		modifiers[player] = nil
		apply(player)
	end
end

-- The speed the server gives `player` right now.
function MovementService.getSpeed(player: Player): number
	return MovementRules.speed(Config.WalkSpeed, modifiers[player] or {})
end

return table.freeze(MovementService)
