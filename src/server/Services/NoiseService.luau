--!strict

-- Collects trusted game-world noise and hands El Eco a short feed of it (ARCHITECTURE sections 5, 8 and 9).
-- A noise is a type from EchoConfig.NoiseTypes plus a position the server derived itself.
-- Server-only singleton. Nothing connects the remote by default: a caller decides when players may make noise.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Shared)
local Config = require(script.Parent.Parent.Config.EchoConfig)
local EchoSenses = require(script.Parent.Parent.Logic.EchoSenses)

export type Noise = { position: Vector3, radius: number }

local NOISE_TYPES = Config.NoiseTypes :: { [string]: EchoSenses.NoiseType }

local queue: { Noise } = {}
local lastRequestAt: { [Player]: number } = {}
local acceptedRequests = 0
local connected = false

local NoiseService = {}

-- Records a noise at a server-known position. Unknown types are a programming error, not a player input.
function NoiseService.emit(noiseType: string, position: Vector3)
	local definition = NOISE_TYPES[noiseType]
	assert(definition, `unknown noise type {noiseType}`)
	if #queue >= Config.NoiseQueueLimit then
		table.remove(queue, 1) -- bounded: the oldest noise is forgotten first
	end
	table.insert(queue, { position = position, radius = definition.radius })
end

-- Hands over the noises recorded since the last call and forgets them.
function NoiseService.drain(): { Noise }
	local noises = queue
	queue = {}
	return noises
end

-- Forgets pending noises, for the start of an expedition.
function NoiseService.reset()
	queue = {}
end

local function onRequestNoise(canMakeNoise: (Player) -> boolean, player: Player, ...: unknown)
	local now = os.clock()
	local last = lastRequestAt[player]
	if last and now - last < Config.NoiseRequestIntervalSeconds then
		return -- Rate limited; not logged, so spam cannot flood the output.
	end
	lastRequestAt[player] = now

	local noiseType = EchoSenses.noiseRequest(select("#", ...), (...), NOISE_TYPES)
	if not noiseType or not canMakeNoise(player) then
		return
	end
	-- The source is wherever the server knows the character to be; the client never sends a position.
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end
	acceptedRequests += 1
	NoiseService.emit(noiseType, root.Position)
end

-- Connects RequestNoiseAction. `canMakeNoise` decides who may ask right now (phase, party membership, state).
function NoiseService.init(remotesFolder: Folder, canMakeNoise: (Player) -> boolean)
	assert(not connected, "NoiseService.init called twice")
	connected = true
	Shared.getRemoteEvent(remotesFolder, "RequestNoiseAction").OnServerEvent
		:Connect(function(player: Player, ...: unknown)
			onRequestNoise(canMakeNoise, player, ...)
		end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequestAt[player] = nil
	end)
end

-- Server-side counter for tests and telemetry.
function NoiseService.getAcceptedRequests(): number
	return acceptedRequests
end

return table.freeze(NoiseService)
