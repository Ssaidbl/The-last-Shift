--!strict

-- Owns the expedition session context and the start request (ARCHITECTURE.md sections 5, 7 and 9, GDD v1.2 section 13).
-- Server-only singleton. Phase changes go through GameStateService only.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = require(ReplicatedStorage.Shared)
local RemoteRequests = require(ReplicatedStorage.Shared.Types.RemoteRequests)
local GameStateService = require(script.Parent.GameStateService)

local LOG_PREFIX = "[THE_LAST_SHIFT][SERVER]"
-- Temporary limit (DECISIONS.md, Sprint 2): one start request per player every 2 seconds.
local START_REQUEST_INTERVAL_SECONDS = 2

export type MatchContext = {
	runId: string,
	requestedByUserId: number,
	partyUserIds: { number },
}

local context: MatchContext? = nil
local lastStartRequestAt: { [Player]: number } = {}
local missionStateChanged: RemoteEvent? = nil

local function reject(player: Player, reason: string)
	warn(`{LOG_PREFIX} RequestStartExpedition rejected for user {player.UserId}: {reason}`)
end

-- Returns a rejection reason, or nil when the request may start the expedition. Must not yield.
local function validateStart(player: Player, argCount: number, contractId: unknown): string?
	if argCount > 1 then
		return "too many arguments"
	end
	if contractId ~= nil and type(contractId) ~= "string" then
		return "contractId must be a string"
	end
	-- No approved contract catalog exists yet, so any contract fails closed.
	if contractId ~= nil and contractId ~= "" then
		return "contracts are not defined yet"
	end
	local phase = GameStateService.getState()
	if phase ~= "WAITING" then
		return `session is in {phase}, expected WAITING`
	end
	if player.Parent ~= Players then
		return "player is no longer in the server"
	end
	local playerCount = #Players:GetPlayers()
	if playerCount < Shared.GameConfig.MinPlayers or playerCount > Shared.GameConfig.MaxPlayers then
		return `{playerCount} players, expected {Shared.GameConfig.MinPlayers}-{Shared.GameConfig.MaxPlayers}`
	end
	return nil
end

-- Runs without yielding from the WAITING check to the broadcast, so two requests cannot both start a run.
local function onRequestStart(player: Player, ...: unknown)
	local now = os.clock()
	local last = lastStartRequestAt[player]
	if last and now - last < START_REQUEST_INTERVAL_SECONDS then
		return -- Rate limited; not logged, so spam cannot flood the output.
	end
	lastStartRequestAt[player] = now

	local reason = validateStart(player, select("#", ...), (...))
	if reason then
		reject(player, reason)
		return
	end

	local ok, transitionError = GameStateService.transitionTo("BRIEFING")
	if not ok then
		reject(player, transitionError or "transition rejected")
		return
	end

	local partyUserIds = {}
	for _, member in Players:GetPlayers() do
		table.insert(partyUserIds, member.UserId)
	end
	context = table.freeze({
		runId = HttpService:GenerateGUID(false),
		requestedByUserId = player.UserId,
		partyUserIds = table.freeze(partyUserIds),
	})

	local payload: RemoteRequests.MissionStateChanged = { phase = "BRIEFING" }
	assert(missionStateChanged, "MatchService.init was not called"):FireAllClients(payload)
	print(`{LOG_PREFIX} Expedition {(context :: MatchContext).runId} entered BRIEFING ({#partyUserIds} players)`)
end

local MatchService = {}

-- Connects the start request. Call once from the bootstrap after the remotes are verified.
function MatchService.init(remotesFolder: Folder)
	assert(missionStateChanged == nil, "MatchService.init called twice")
	missionStateChanged = Shared.getRemoteEvent(remotesFolder, "MissionStateChanged")
	Shared.getRemoteEvent(remotesFolder, "RequestStartExpedition").OnServerEvent:Connect(onRequestStart)
	Players.PlayerRemoving:Connect(function(player)
		lastStartRequestAt[player] = nil
	end)
end

-- Context of the current run, or nil before an expedition has started.
function MatchService.getContext(): MatchContext?
	return context
end

return table.freeze(MatchService)
