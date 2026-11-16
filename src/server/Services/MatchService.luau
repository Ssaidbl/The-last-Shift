--!strict

-- Owns the expedition session: start request, party, phase timers, extraction, outcome, report and cleanup
-- (ARCHITECTURE.md sections 5, 7 and 9, GDD v1.2 sections 4 and 13).
-- Server-only singleton. Phase changes go through GameStateService only. Every scheduled callback checks that its
-- run and phase are still current, so a timer from a finished run can never act on the next one.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = require(ReplicatedStorage.Shared)
local ExpeditionTypes = require(ReplicatedStorage.Shared.Types.ExpeditionTypes)
local RemoteRequests = require(ReplicatedStorage.Shared.Types.RemoteRequests)
local ExpeditionPlan = require(script.Parent.Parent.Logic.ExpeditionPlan)
local MatchRules = require(script.Parent.Parent.Logic.MatchRules)
local EchoPresenceService = require(script.Parent.EchoPresenceService)
local GameStateService = require(script.Parent.GameStateService)
local MapService = require(script.Parent.MapService)
local MonsterService = require(script.Parent.MonsterService)
local MovementService = require(script.Parent.MovementService)
local ObjectiveService = require(script.Parent.ObjectiveService)

type ExpeditionPhase = ExpeditionTypes.ExpeditionPhase

local LOG_PREFIX = "[THE_LAST_SHIFT][SERVER]"
local Config = Shared.GameConfig
local SNAPSHOT_REQUEST_INTERVAL_SECONDS = 0.5
local PROTOTYPE_CONTRACT_ID = Shared.Contracts.Prototype.id

export type MatchContext = {
	runId: string,
	requestedByUserId: number,
	partyUserIds: { number },
}

type Member = {
	player: Player,
	userId: number,
	name: string,
	status: RemoteRequests.MemberStatus,
	placed: boolean,
	fall: MatchRules.Fall?, -- set while downed; identifies that fall, so a late rescue or timer cannot act on another
}

type Run = {
	runId: string,
	requestedByUserId: number,
	plan: ExpeditionPlan.Plan, -- the run's layout, decided before BRIEFING so a run that cannot be laid out never starts
	members: { Member }, -- fixed when INSERTION starts; empty during BRIEFING
	phaseEndsAt: number?,
	activeStartedAt: number?,
	activeEndedAt: number?,
	extractionReady: { [Player]: boolean },
	recoveriesLeft: number, -- automatic recoveries of a solo expedition (GameConfig.SoloAutoRecoveries)
	finalObjectives: { RemoteRequests.ObjectiveStatus }?,
	outcome: RemoteRequests.Outcome?,
	outcomeReason: RemoteRequests.OutcomeReason?,
}

local run: Run? = nil
local lastStartRequestAt: { [Player]: number } = {}
local lastSnapshotRequestAt: { [Player]: number } = {}
local lastPlanSignature: string? = nil -- so the next expedition does not repeat this one's layout
local missionStateChanged: RemoteEvent? = nil
local interactionFeedback: RemoteEvent? = nil

local function findMember(player: Player): Member?
	if run then
		for _, member in run.members do
			if member.player == player then
				return member
			end
		end
	end
	return nil
end

local function buildSnapshot(notice: string?): RemoteRequests.MissionSnapshot
	local phase = GameStateService.getState()
	local party: { RemoteRequests.PartyMember } = {}
	local current = run
	if current and #current.members > 0 then
		for _, member in current.members do
			table.insert(party, {
				userId = member.userId,
				name = member.name,
				status = member.status,
				carrying = ObjectiveService.getCarrying(member.player),
			})
		end
	elseif phase == "WAITING" or phase == "BRIEFING" then
		-- Before INSERTION the party is whoever is here, capped at MaxPlayers.
		for index, player in Players:GetPlayers() do
			if index > Config.MaxPlayers then
				break
			end
			table.insert(party, { userId = player.UserId, name = player.DisplayName, status = "active" })
		end
	end

	local duration = nil
	if current and current.activeStartedAt then
		duration = math.floor((current.activeEndedAt or os.clock()) - current.activeStartedAt)
	end

	return {
		phase = phase,
		phaseEndsAt = current and current.phaseEndsAt,
		playerCount = #Players:GetPlayers(),
		contractId = if current then PROTOTYPE_CONTRACT_ID else nil,
		party = party,
		objectives = if current then current.finalObjectives or ObjectiveService.getStatus() else {},
		outcome = current and current.outcome,
		outcomeReason = current and current.outcomeReason,
		durationSeconds = duration,
		notice = notice,
	}
end

local function remote(): RemoteEvent
	return assert(missionStateChanged, "MatchService.init was not called")
end

local function broadcast()
	remote():FireAllClients(buildSnapshot(nil))
end

local function notify(player: Player, message: string)
	if player.Parent == Players then
		remote():FireClient(player, buildSnapshot(message))
	end
end

local function setPhase(target: ExpeditionPhase, seconds: number?)
	local ok, transitionError = GameStateService.transitionTo(target)
	assert(ok, transitionError)
	local current = assert(run, "no run")
	current.phaseEndsAt = if seconds then Workspace:GetServerTimeNow() + seconds else nil
	print(`{LOG_PREFIX} Expedition {current.runId} entered {target}`)
	broadcast()
end

-- Runs `callback` after `seconds` only if the same run is still in `phase`.
local function schedule(seconds: number, phase: ExpeditionPhase, callback: () -> ())
	local scheduledRun = run
	task.delay(seconds, function()
		if run == scheduledRun and GameStateService.getState() == phase then
			callback()
		end
	end)
end

local function pivotTo(player: Player, cframe: CFrame)
	local character = player.Character
	if character then
		character:PivotTo(cframe)
	end
end

local function rescueId(member: Member): string
	return `rescue_{member.userId}`
end

-- Ends a fall, whatever comes next: the rescue prompt goes away and the character can move again.
local function releaseDowned(member: Member)
	member.fall = nil
	MovementService.setModifier(member.player, "downed", nil)
	ObjectiveService.removeInteraction(rescueId(member))
	local character = member.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = false
	end
end

-- A downed member nobody can help any more sits out the rest of the run, in the lobby.
local function incapacitateDowned(current: Run, member: Member)
	releaseDowned(member)
	member.status = "incapacitated"
	pivotTo(member.player, MapService.getLobbyCFrame(table.find(current.members, member) :: number))
	print(`{LOG_PREFIX} {member.name} is incapacitated`)
end

local function extractedCount(current: Run): number
	local count = 0
	for _, member in current.members do
		if member.status == "extracted" then
			count += 1
		end
	end
	return count
end

local cleanup: () -> ()

-- Shared by EXTRACTION and FAILED: closes the run and shows the report in the lobby.
local function goResults()
	local current = assert(run, "no run")
	current.activeEndedAt = current.activeEndedAt or os.clock()
	current.finalObjectives = ObjectiveService.getStatus()
	EchoPresenceService.stop()
	for _, member in current.members do
		if member.status == "downed" then
			incapacitateDowned(current, member) -- the run closed before anybody reached them
		end
	end
	ObjectiveService.stop()
	MapService.setExitOpen(false)
	for index, member in current.members do
		if member.status == "active" and member.player.Parent == Players then
			pivotTo(member.player, MapService.getLobbyCFrame(index))
		end
	end
	setPhase("RESULTS", Config.ResultsSeconds)
	print(`{LOG_PREFIX} Expedition {current.runId} result: {current.outcome} ({current.outcomeReason})`)
	schedule(Config.ResultsSeconds, "RESULTS", cleanup)
end

local function fail(reason: RemoteRequests.OutcomeReason)
	local current = assert(run, "no run")
	current.outcome = "failure"
	current.outcomeReason = reason
	current.activeEndedAt = os.clock()
	setPhase("FAILED")
	goResults()
end

local function finishExtraction()
	local current = assert(run, "no run")
	current.outcome, current.outcomeReason = MatchRules.extractionOutcome(extractedCount(current))
	goResults()
end

-- Ends the run early when nobody is left to play: FAILED during ACTIVE, outcome resolution during EXTRACTION.
-- A downed member keeps it alive only while somebody active could rescue them, or they will get up by themselves.
local function checkParty()
	local current = run
	if not current then
		return
	end
	local statuses: { string } = {}
	for _, member in current.members do
		table.insert(statuses, member.status)
	end
	if MatchRules.partyCanContinue(statuses, current.recoveriesLeft) then
		return
	end
	local phase = GameStateService.getState()
	if phase ~= "ACTIVE" and phase ~= "EXTRACTION" then
		return
	end
	for _, member in current.members do
		if member.status == "downed" then
			incapacitateDowned(current, member) -- no rescue is possible: out now, not when their time ends
		end
	end
	if phase == "ACTIVE" then
		local anyConnected = false
		for _, member in current.members do
			if member.status ~= "disconnected" then
				anyConnected = true
			end
		end
		fail(if anyConnected then "incapacitated" else "empty")
	elseif phase == "EXTRACTION" then
		finishExtraction()
	end
end

local function extract(member: Member, index: number)
	member.status = "extracted"
	ObjectiveService.releasePlayer(member.player)
	pivotTo(member.player, MapService.getLobbyCFrame(index))
	print(`{LOG_PREFIX} {member.name} extracted`)
	broadcast()
end

-- An attack of El Eco landed on this member: downed for DownedSeconds, unless a teammate rescues them first.
local function onEchoHit(userId: number)
	local current = run
	local phase = GameStateService.getState()
	if not current or (phase ~= "ACTIVE" and phase ~= "EXTRACTION") then
		return
	end
	local hitPlayer = Players:GetPlayerByUserId(userId)
	local member = hitPlayer and findMember(hitPlayer)
	if not member or member.status ~= "active" then
		return
	end
	local character = member.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end

	local fall: MatchRules.Fall = { downedAt = os.clock() }
	member.status = "downed"
	member.fall = fall
	ObjectiveService.releasePlayer(member.player) -- what they carried goes back to its spot
	MovementService.setModifier(member.player, "downed", 0)
	root.Anchored = true -- the server's guarantee: it owns an anchored part, so no client can move it either
	print(`{LOG_PREFIX} {member.name} is downed`)

	-- Every outcome checks that this is still the same fall of the same run, so each one resolves exactly once.
	local function stillDown(): boolean
		return run == current and member.status == "downed" and member.fall == fall
	end
	-- The rescue request and the timer both end the fall here (GDD section 4, "Incapacitación y rescate").
	-- MatchRules.resolveFall decides with the server clock, so a request that arrives at the 20 s limit or later
	-- expires the fall even when the timer has not run yet, and whichever comes second finds it resolved.
	-- Never yields. Returns what this call decided, or nil when the fall was over already.
	local function resolve(cause: "rescue" | "timer"): MatchRules.FallOutcome?
		if not stillDown() then
			return nil
		end
		local outcome = MatchRules.resolveFall(
			fall,
			cause,
			os.clock(),
			Config.DownedSeconds,
			#current.members,
			current.recoveriesLeft
		)
		if outcome == "rescued" then
			releaseDowned(member)
			member.status = "active"
		elseif outcome == "recover" then
			current.recoveriesLeft -= 1
			releaseDowned(member)
			member.status = "active"
			print(`{LOG_PREFIX} {member.name} recovered alone ({current.recoveriesLeft} recoveries left)`)
		elseif outcome == "incapacitated" then
			incapacitateDowned(current, member)
		end
		return outcome
	end
	if #current.members > 1 then
		ObjectiveService.addInteraction({
			id = rescueId(member),
			actionId = "rescue",
			actionText = "Levantar",
			objectText = member.name,
			position = root.Position + Vector3.new(0, 3, 0),
			holdSeconds = Config.RescueHoldSeconds,
			doneMessage = `Has levantado a {member.name}.`,
			-- By now the request checks confirmed the rescuer: an active member, alive, close, with line of sight,
			-- after an uninterrupted hold.
			handler = function(rescuer: Player): string?
				if not stillDown() then
					return "Ya no hace falta."
				end
				if rescuer == member.player then
					return "No puedes levantarte por tu cuenta."
				end
				local outcome = resolve("rescue")
				if outcome == "rescued" then
					print(`{LOG_PREFIX} {member.name} was rescued by {rescuer.DisplayName}`)
					broadcast()
					return nil
				end
				-- The 20 s were over when the request was resolved: the fall expired instead.
				broadcast()
				checkParty()
				return "Demasiado tarde: ya no se le puede levantar."
			end,
		})
	end
	broadcast()
	task.delay(Config.DownedSeconds, function()
		if resolve("timer") then
			broadcast()
			checkParty()
		end
	end)
	checkParty()
end

local function beginExtraction()
	local extractionRun = assert(run, "no run")
	for _, member in extractionRun.members do
		if member.status == "active" then
			local character = member.player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			-- A player already camping inside the exit volume must leave and re-enter after it opens.
			extractionRun.extractionReady[member.player] = not (root and MapService.isInsideExitVolume(root.Position))
		end
	end
	setPhase("EXTRACTION", Config.ExtractionSeconds)
	MapService.setExitOpen(true)
	schedule(Config.ExtractionSeconds, "EXTRACTION", finishExtraction)

	task.spawn(function()
		while run == extractionRun and GameStateService.getState() == "EXTRACTION" do
			for index, member in (extractionRun :: Run).members do
				local character = member.player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if member.status == "active" and root then
					if not MapService.isInsideExitVolume(root.Position) then
						extractionRun.extractionReady[member.player] = true
					elseif extractionRun.extractionReady[member.player] and MapService.isInExitZone(root.Position) then
						extract(member, index)
					end
				end
			end
			checkParty()
			task.wait(Config.ExtractionCheckSeconds)
		end
	end)
end

local function beginActive()
	local current = assert(run, "no run")
	for _, member in current.members do
		if member.status == "active" and not member.placed then
			member.status = "incapacitated" -- never spawned in time
		end
	end
	local plan = current.plan
	ObjectiveService.start(plan, {
		canInteract = function(player: Player): boolean
			local member = findMember(player)
			local phase = GameStateService.getState()
			-- EXTRACTION stays open for rescues; every objective is complete by then.
			return run == current
				and (phase == "ACTIVE" or phase == "EXTRACTION")
				and member ~= nil
				and member.status == "active"
		end,
		feedback = function(player: Player, response: RemoteRequests.InteractionFeedback)
			if player.Parent == Players then
				assert(interactionFeedback, "MatchService.init was not called"):FireClient(player, response)
			end
		end,
		onChanged = function()
			if run == current then
				broadcast()
			end
		end,
		onAllComplete = function()
			if run == current and GameStateService.getState() == "ACTIVE" then
				beginExtraction()
			end
		end,
		onObjectiveAction = EchoPresenceService.objectiveNoise,
	})
	current.activeStartedAt = os.clock()
	setPhase("ACTIVE", Config.ActiveSeconds)
	print(`{LOG_PREFIX} Objectives: {table.concat(ObjectiveService.getSelected(), ", ")} (seed {plan.seed})`)
	-- Does nothing unless the bootstrap enabled El Eco. Only active members can be seen or hit.
	EchoPresenceService.begin(current.runId, Random.new(plan.seed), {
		targets = function(): { MonsterService.Target }
			local targets: { MonsterService.Target } = {}
			if run == current then
				for _, member in current.members do
					local character = member.player.Character
					if member.status == "active" and character then
						table.insert(targets, { id = member.userId, character = character })
					end
				end
			end
			return targets
		end,
		onHit = onEchoHit,
	})
	schedule(Config.ActiveSeconds, "ACTIVE", function()
		fail("time")
	end)
	checkParty()
end

local function placeMember(member: Member, index: number): boolean
	local character = member.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") then
		character:PivotTo(MapService.getInsertionCFrame(index))
		member.placed = true
	end
	return member.placed
end

local function allPlaced(current: Run): boolean
	for _, member in current.members do
		if member.status == "active" and not member.placed then
			return false
		end
	end
	return true
end

local function beginInsertion()
	local current = assert(run, "no run")
	for index, player in Players:GetPlayers() do
		if index > Config.MaxPlayers then
			break -- later arrivals watch from the lobby and join the next run
		end
		table.insert(current.members, {
			player = player,
			userId = player.UserId,
			name = player.DisplayName,
			status = "active",
			placed = false,
		})
	end
	setPhase("INSERTION", Config.InsertionTimeoutSeconds)
	for index, member in current.members do
		placeMember(member, index)
	end
	if allPlaced(current) then
		beginActive()
	else
		schedule(Config.InsertionTimeoutSeconds, "INSERTION", beginActive)
	end
end

function cleanup()
	local current = assert(run, "no run")
	EchoPresenceService.stop()
	ObjectiveService.stop()
	MovementService.reset()
	MapService.setExitOpen(false)
	run = nil
	local ok, transitionError = GameStateService.transitionTo("WAITING")
	assert(ok, transitionError)
	print(`{LOG_PREFIX} Expedition {current.runId} cleaned up; session is WAITING`)
	broadcast()
end

local function onMemberDown(player: Player, status: RemoteRequests.MemberStatus)
	local member = findMember(player)
	local phase = GameStateService.getState()
	if not member or (member.status ~= "active" and member.status ~= "downed") then
		return
	end
	if phase ~= "INSERTION" and phase ~= "ACTIVE" and phase ~= "EXTRACTION" then
		return
	end
	if member.status == "downed" then
		releaseDowned(member) -- died or left while downed: that fall is over
	end
	member.status = status
	ObjectiveService.releasePlayer(player)
	print(`{LOG_PREFIX} {member.name} is {status}`)
	broadcast()
	-- During INSERTION the remaining members may now all be placed; beginActive then fails the run if none is left.
	local current = run
	if phase == "INSERTION" and current and allPlaced(current) then
		beginActive()
		return
	end
	checkParty()
end

local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not (humanoid and root) or player.Character ~= character then
		return
	end
	-- The connection dies with the character; the check ignores a stale character after a respawn.
	humanoid.Died:Connect(function()
		if player.Character == character then
			-- Why a member left the run must be readable afterwards: a death is not a hit from El Eco.
			if findMember(player) then
				local at = (root :: BasePart).Position
				print(
					`{LOG_PREFIX} {player.DisplayName} died at ({math.round(at.X)}, {math.round(at.Y)}, {math.round(
						at.Z
					)})` .. ` during {GameStateService.getState()}`
				)
			end
			onMemberDown(player, "incapacitated")
		end
	end)

	-- A party member whose character arrives during INSERTION is placed at the entrance now.
	local current = run
	local member = findMember(player)
	if current and member and member.status == "active" and not member.placed then
		if GameStateService.getState() == "INSERTION" then
			placeMember(member, table.find(current.members, member) :: number)
			if allPlaced(current) then
				beginActive()
			end
		end
	end
end

-- Returns a player-facing rejection message, or nil when the request may start the expedition. Must not yield.
local function validateStart(player: Player, argCount: number, contractId: unknown): string?
	if argCount > 1 then
		return "Solicitud no válida."
	end
	if contractId ~= nil and type(contractId) ~= "string" then
		return "Solicitud no válida."
	end
	-- Only the single approved prototype contract exists; anything else fails closed.
	if contractId ~= nil and contractId ~= "" and contractId ~= PROTOTYPE_CONTRACT_ID then
		return "Ese contrato no existe."
	end
	local phase = GameStateService.getState()
	if phase ~= "WAITING" then
		return "Ya hay una expedición en curso."
	end
	if player.Parent ~= Players then
		return "Ya no estás en el servidor."
	end
	local playerCount = #Players:GetPlayers()
	if playerCount < Config.MinPlayers or playerCount > Config.MaxPlayers then
		return `Hacen falta entre {Config.MinPlayers} y {Config.MaxPlayers} jugadores (hay {playerCount}).`
	end
	return nil
end

-- Runs without yielding from the WAITING check to the broadcast, so two requests cannot both start a run.
local function onRequestStart(player: Player, ...: unknown)
	local now = os.clock()
	local last = lastStartRequestAt[player]
	if last and now - last < Config.StartRequestIntervalSeconds then
		return -- Rate limited; not logged, so spam cannot flood the output.
	end
	lastStartRequestAt[player] = now

	local rejection = validateStart(player, select("#", ...), (...))
	if rejection then
		warn(`{LOG_PREFIX} RequestStartExpedition rejected for user {player.UserId}: {rejection}`)
		notify(player, rejection)
		return
	end

	-- One seed decides the whole layout of the run. A local Studio copy may fix it to reproduce a run.
	-- The layout only uses candidates the map check approved. Without enough of them for a whole run (the check
	-- is still running, it failed, or the map is broken) no expedition starts: the request is refused here.
	local devSeed = if RunService:IsStudio() then Workspace:GetAttribute("ExpeditionSeed") else nil
	local seed = if type(devSeed) == "number" then devSeed else Random.new():NextInteger(1, 2 ^ 31 - 1)
	local plan, problem = ExpeditionPlan.build(seed, {
		objectiveIds = Shared.Objectives.Ids,
		perRun = Config.ObjectivesPerRun,
		candidates = {
			Fuse = MapService.getPoints("Fuse"),
			Panel = MapService.getPoints("Panel"),
			Tape = MapService.getPoints("Tape"),
			Sample = MapService.getPoints("Sample"),
		},
		sensorCount = #MapService.getPoints("Sensor"),
		areaOf = MapService.getArea,
		usable = MapService.isUsable,
		previous = lastPlanSignature,
	})
	if not plan then
		local cause = if MapService.isCheckFinished()
			then "the map has too few valid candidates"
			else "map check pending"
		warn(`{LOG_PREFIX} RequestStartExpedition refused for user {player.UserId}: {cause}: {problem}`)
		notify(
			player,
			if MapService.isCheckFinished()
				then "La instalación no está disponible para una expedición."
				else "La instalación se está preparando. Inténtalo en unos segundos."
		)
		return
	end
	lastPlanSignature = plan.signature

	run = {
		runId = HttpService:GenerateGUID(false),
		requestedByUserId = player.UserId,
		plan = plan,
		members = {},
		extractionReady = {},
		recoveriesLeft = Config.SoloAutoRecoveries,
	}
	setPhase("BRIEFING", Config.BriefingSeconds)
	schedule(Config.BriefingSeconds, "BRIEFING", beginInsertion)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
	-- Best-effort initial state; the client also requests a snapshot after connecting its listener.
	remote():FireClient(player, buildSnapshot(nil))
	broadcast()
end

local function onRequestMissionSnapshot(player: Player)
	local now = os.clock()
	local last = lastSnapshotRequestAt[player]
	if last and now - last < SNAPSHOT_REQUEST_INTERVAL_SECONDS then
		return
	end
	lastSnapshotRequestAt[player] = now
	remote():FireClient(player, buildSnapshot(nil))
end

local MatchService = {}

-- Connects the start request and player lifecycle. Call once from the bootstrap after the map is built.
function MatchService.init(remotesFolder: Folder)
	assert(missionStateChanged == nil, "MatchService.init called twice")
	-- Only an active member of a running expedition may sprint; a sprint footstep is a noise El Eco can hear.
	MovementService.setPolicy({
		canSprint = function(player: Player): boolean
			local member = findMember(player)
			local phase = GameStateService.getState()
			return member ~= nil and member.status == "active" and (phase == "ACTIVE" or phase == "EXTRACTION")
		end,
		onSprintStep = function(_player: Player, position: Vector3)
			EchoPresenceService.sprintStep(position)
		end,
	})
	missionStateChanged = Shared.getRemoteEvent(remotesFolder, "MissionStateChanged")
	interactionFeedback = Shared.getRemoteEvent(remotesFolder, "InteractionFeedback")
	Shared.getRemoteEvent(remotesFolder, "RequestStartExpedition").OnServerEvent:Connect(onRequestStart)
	Shared.getRemoteEvent(remotesFolder, "RequestMissionSnapshot").OnServerEvent:Connect(onRequestMissionSnapshot)
	Shared.getRemoteEvent(remotesFolder, "RequestInteract").OnServerEvent:Connect(ObjectiveService.handleInteract)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastStartRequestAt[player] = nil
		lastSnapshotRequestAt[player] = nil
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
