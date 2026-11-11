--!strict

-- Presentation only (GDD v1.2 section 8, ARCHITECTURE.md section 3): renders the server's MissionStateChanged snapshots
-- and sends the start request. It never decides state; every value shown comes from the server.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LOCAL_PLAYER = Players.LocalPlayer
local START_ACTION = "TheLastShiftStartExpedition"
local NOTICE_SECONDS = 4

local PHASE_TITLES = {
	WAITING = "En espera",
	BRIEFING = "Briefing",
	INSERTION = "Inserción",
	ACTIVE = "Expedición en curso",
	EXTRACTION = "Extracción",
	FAILED = "Expedición fallida",
	RESULTS = "Informe",
}

local STATUS_TEXT = {
	active = "En la instalación",
	incapacitated = "Incapacitado",
	disconnected = "Desconectado",
	e…7071 tokens truncated… the map is built.
function MatchService.init(remotesFolder: Folder)
	assert(missionStateChanged == nil, "MatchService.init called twice")
	missionStateChanged = Shared.getRemoteEvent(remotesFolder, "MissionStateChanged")
	interactionFeedback = Shared.getRemoteEvent(remotesFolder, "InteractionFeedback")
	Shared.getRemoteEvent(remotesFolder, "RequestStartExpedition").OnServerEvent:Connect(onRequestStart)
	Shared.getRemoteEvent(remotesFolder, "RequestInteract").OnServerEvent:Connect(ObjectiveService.handleInteract)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastStartRequestAt[player] = nil
		onMemberDown(player, "disconnected")
		-- Deferred so the player count no longer includes the leaving player.
		task.defer(function()
			if missionStateChanged then
				broadcast()
			end
		end)
	end)
end

-- Context of the current run, or nil when no expedition is running.
function MatchService.getContext(): MatchContext?
	local current = run
	if not current then
		return nil
	end
	local partyUserIds = {}
	for _, member in current.members do
		table.insert(partyUserIds, member.userId)
	end
	return table.freeze({
		runId = current.runId,
		requestedByUserId = current.requestedByUserId,
		partyUserIds = table.freeze(partyUserIds),
	})
end

return table.freeze(MatchService)
