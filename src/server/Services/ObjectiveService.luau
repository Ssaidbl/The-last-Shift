--!strict

-- Places the run's objectives from its plan and owns their server-side truth (ARCHITECTURE.md section 5, GDD v1.2
-- section 4). It also hosts the run's other allowlisted interactions, such as rescuing a downed teammate.
-- Server-only singleton. Interactions follow the GDD section 13 contract: the client sends
-- RequestInteract(interactionId, actionId) and this module validates it (allowlisted IDs of the current run, phase,
-- party and living state via hooks, cooldown, distance, line of sight, hold time, item state).
-- ProximityPrompts are presentation only; their settings are not trusted.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = require(ReplicatedStorage.Shared)
local RemoteRequests = require(ReplicatedStorage.Shared.Types.RemoteRequests)
local ExpeditionPlan = require(script.Parent.Parent.Logic.ExpeditionPlan)
local MatchRules = require(script.Parent.Parent.Logic.MatchRules)
local MapService = require(script.Parent.MapService)

local Config = Shared.GameConfig

local PROP_COLOR = Color3.fromRGB(255, 170, 60) -- warm accent for interactables (GDD section 10)
local DONE_COLOR = Color3.fromRGB(90, 200, 120)
local ERROR_COLOR = Color3.fromRGB(220, 70, 70)
local LOCKED_COLOR = Color3.fromRGB(90, 90, 96)
local LEVER_COUNT = 2
local PANEL_COUNT = ExpeditionPlan.PanelCount
-- Network slack for server-measured holds: the hold may look this much shorter, and the request must arrive
-- within the window after the hold completes.
local HOLD_TOLERANCE_SECONDS = 0.25
local HOLD_REQUEST_WINDOW_SECONDS = 2

export type Hooks = {
	canInteract: (player: Player) -> boolean,
	feedback: (player: Player, response: RemoteRequests.InteractionFeedback) -> (),
	onChanged: () -> (),
	onAllComplete: () -> (),
	-- An objective action was accepted at this validated position (the prop's). Not called for other interactions.
	onObjectiveAction: ((actionId: string, position: Vector3) -> ())?,
}

-- An interaction of the run that belongs to no objective. `handler` returns a rejection message, or nil.
export type ExtraInteraction = {
	id: string,
	actionId: string,
	actionText: string,
	objectText: string,
	position: Vector3, -- centre of its marker
	holdSeconds: number,
	doneMessage: string,
	handler: (player: Player) -> string?,
}

type Carry = {
	kind: "fuse" | "sample",
	name: string,
	prop: BasePart,
	humanoid: Humanoid?,
	walkSpeed: number?,
}

type Status = { progress: string, complete: boolean, locked: boolean }

type Interaction = {
	prop: BasePart,
	prompt: ProximityPrompt,
	objectiveId: string?, -- nil for an extra interaction
	doneMessage: string?,
	actionId: string,
	holdSeconds: number,
	handler: (player: Player) -> string?,
}

type Run = {
	hooks: Hooks,
	selected: { string },
	status: { [string]: Status },
	connections: { RBXScriptConnection },
	interactions: { [string]: Interaction },
	holdStartedAt: { [Player]: MatchRules.HoldState },
	carrying: { [Player]: Carry },
	lastAttemptAt: { [Player]: number },
	allCompleteFired: boolean,
	activePanels: number,
	sensorOrder: { number },
	sensorProgress: number,
	sensorProps: { BasePart },
	leverTimes: { number? },
	leverProps: { BasePart },
}

local current: Run? = nil

local function setProgress(run: Run, id: string, progress: string)
	run.status[id].progress = progress
end

local function setPropVisible(prop: BasePart, visible: boolean)
	prop.Transparency = if visible then 0 else 1
	prop.CanCollide = visible
	local prompt = prop:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = visible
	end
end

local function makeProp(name: string, position: Vector3, size: Vector3): BasePart
	local prop = Instance.new("Part")
	prop.Name = name
	prop.Anchored = true
	prop.Size = size
	prop.CFrame = CFrame.new(position + Vector3.new(0, size.Y / 2, 0))
	prop.Color = PROP_COLOR
	prop.Material = Enum.Material.SmoothPlastic
	prop.Parent = MapService.getPropsFolder()
	return prop
end

-- Server checks every interaction must pass. Returns a player-facing reason when it cannot proceed.
local function validate(run: Run, player: Player, prop: BasePart): string?
	if current ~= run or not run.hooks.canInteract(player) then
		return "No puedes interactuar en este momento."
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and humanoid and humanoid.Health > 0) then
		return "Tu personaje no está disponible para interactuar."
	end
	-- Margin for the prop's own half-size, since prompts measure to the prop surface.
	if (root.Position - prop.Position).Magnitude > Config.InteractionMaxDistance + prop.Size.Magnitude / 2 then
		return "Acércate más para interactuar."
	end

	local ignore: { Instance } = { prop }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	if Workspace:Raycast(origin, prop.Position - origin, params) ~= nil then
		return "Necesitas ver el objeto para interactuar."
	end
	return nil
end

-- Registers an allowlisted interaction for this run and shows its prompt. The client only reports the IDs.
local function connectPrompt(
	run: Run,
	prop: BasePart,
	objectiveId: string?,
	interactionId: string,
	actionId: string,
	actionText: string,
	holdSeconds: number,
	handler: (player: Player) -> string?
): Interaction
	assert(run.interactions[interactionId] == nil, `duplicate interaction {interactionId}`)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = prop.Name
	prompt.HoldDuration = holdSeconds
	prompt.MaxActivationDistance = Config.InteractionMaxDistance
	prompt.RequiresLineOfSight = true
	prompt:SetAttribute("InteractionId", interactionId)
	prompt:SetAttribute("ActionId", actionId)
	prompt.Parent = prop
	local interaction: Interaction = {
		prop = prop,
		prompt = prompt,
		objectiveId = objectiveId,
		actionId = actionId,
		holdSeconds = holdSeconds,
		handler = handler,
	}
	run.interactions[interactionId] = interaction
	if holdSeconds > 0 then
		-- Hold timing is measured on the server from the prompt's own replicated hold events.
		table.insert(
			run.connections,
			prompt.PromptButtonHoldBegan:Connect(function(player: Player)
				run.holdStartedAt[player] = MatchRules.beginHold(interactionId, os.clock())
			end)
		)
		table.insert(
			run.connections,
			prompt.PromptButtonHoldEnded:Connect(function(player: Player)
				-- Recorded rather than cleared: the release may replicate before or after the RequestInteract.
				run.holdStartedAt[player] = MatchRules.endHold(run.holdStartedAt[player], interactionId, os.clock())
			end)
		)
	end
	return interaction
end

local function refreshLocks(run: Run)
	local release = run.status.ReleaseExtraction
	if not release then
		return
	end
	-- Liberar extraccion opens last: it unlocks once every other selected objective is complete.
	local othersDone = true
	for _, id in run.selected do
		if id ~= "ReleaseExtraction" and not run.status[id].complete then
			othersDone = false
		end
	end
	release.locked = not othersDone
	for leverIndex, lever in run.leverProps do
		-- Only idle levers change here; an activated lever stays green until its window runs out.
		if not release.complete and run.leverTimes[leverIndex] == nil then
			local prompt = lever:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Enabled = othersDone
			end
			lever.Color = if othersDone then PROP_COLOR else LOCKED_COLOR
		end
	end
end

local function changed(run: Run)
	if current ~= run then
		return
	end
	refreshLocks(run)
	run.hooks.onChanged()
	if run.allCompleteFired or current ~= run then
		return
	end
	for _, id in run.selected do
		if not run.status[id].complete then
			return
		end
	end
	run.allCompleteFired = true
	run.hooks.onAllComplete()
end

local function complete(run: Run, id: string, progress: string)
	run.status[id].complete = true
	setProgress(run, id, progress)
	changed(run)
end

local function pickUp(run: Run, player: Player, prop: BasePart, kind: "fuse" | "sample"): string?
	if run.carrying[player] then
		return "Ya llevas un objeto: entrégalo antes de recoger otro."
	end
	local carry: Carry = { kind = kind, name = prop.Name, prop = prop }
	if kind == "sample" then
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			carry.humanoid = humanoid
			carry.walkSpeed = humanoid.WalkSpeed
			humanoid.WalkSpeed *= Config.SampleCarrierSpeedMultiplier
		end
	end
	run.carrying[player] = carry
	setPropVisible(prop, false)
	changed(run)
	return nil
end

-- Removes the carried item from `player` without returning it to the world.
local function consume(run: Run, player: Player): Carry?
	local carry = run.carrying[player]
	if carry then
		run.carrying[player] = nil
		if carry.humanoid and carry.walkSpeed then
			carry.humanoid.WalkSpeed = carry.walkSpeed
		end
	end
	return carry
end

local function setupRestorePower(run: Run, plan: ExpeditionPlan.Plan)
	local id = "RestorePower"
	setProgress(run, id, `0/{PANEL_COUNT} paneles`)
	for index, position in plan.points.Fuse do
		local fuse = makeProp("Fusible", position, Vector3.new(1, 2, 1))
		connectPrompt(run, fuse, id, `fuse_{index}`, "pickup", "Recoger", 0, function(player)
			return pickUp(run, player, fuse, "fuse")
		end)
	end
	for index, position in plan.points.Panel do
		local panel = makeProp("Panel eléctrico", position, Vector3.new(3, 5, 1))
		connectPrompt(
			run,
			panel,
			id,
			`panel_{index}`,
			"install",
			"Instalar fusible",
			Config.PanelHoldSeconds,
			function(player)
				local carry = run.carrying[player]
				if not (carry and carry.kind == "fuse") then
					return "Necesitas un fusible para activar este panel."
				end
				consume(run, player)
				carry.prop:Destroy()
				panel.Color = DONE_COLOR
				local prompt = panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
				prompt.Enabled = false
				run.activePanels += 1
				if run.activePanels >= PANEL_COUNT then
					complete(run, id, `{PANEL_COUNT}/{PANEL_COUNT} paneles`)
				else
					setProgress(run, id, `{run.activePanels}/{PANEL_COUNT} paneles`)
					changed(run)
				end
				return nil
			end
		)
	end
end

local function setupRecoverTape(run: Run, plan: ExpeditionPlan.Plan)
	local id = "RecoverTape"
	setProgress(run, id, "Cinta sin recuperar")
	local position = plan.points.Tape[1]
	local tape = makeProp("Cinta de registro", position, Vector3.new(1.5, 1, 1))
	connectPrompt(run, tape, id, "tape", "extract", "Extraer grabación", Config.TapeHoldSeconds, function()
		tape:Destroy()
		complete(run, id, "Grabación recuperada")
		return nil
	end)
end

local function setupCalibrateSensors(run: Run, plan: ExpeditionPlan.Plan)
	local id = "CalibrateSensors"
	local labels = MapService.getSensorLabels()
	local positions = MapService.getPoints("Sensor")
	run.sensorOrder = plan.sensorOrder
	setProgress(run, id, `0/{#positions} sensores`)

	-- The clue (GDD section 4: communicated by clues, not blind trial): a terminal shows the run's order.
	local terminal =
		makeProp("Terminal de calibración", MapService.getPoints("SensorTerminal")[1], Vector3.new(3, 4, 2))
	terminal.Color = LOCKED_COLOR
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(240, 110)
	billboard.StudsOffset = Vector3.new(0, 4, 0)
	billboard.MaxDistance = 30
	billboard.Parent = terminal
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundColor3 = Color3.fromRGB(10, 30, 20)
	text.TextColor3 = Color3.fromRGB(120, 255, 160)
	text.Font = Enum.Font.Code
	text.TextScaled = true
	local lines = { "SECUENCIA DE CALIBRACIÓN" }
	for step, sensorIndex in run.sensorOrder do
		table.insert(lines, `{step}. {labels[sensorIndex]}`)
	end
	text.Text = table.concat(lines, "\n")
	text.Parent = billboard

	for sensorIndex, position in positions do
		local sensor = makeProp(`Sensor {labels[sensorIndex]}`, position, Vector3.new(2, 3, 2))
		table.insert(run.sensorProps, sensor)
		connectPrompt(run, sensor, id, `sensor_{sensorIndex}`, "align", "Alinear sensor", 0, function()
			local progress = MatchRules.sensorStep(run.sensorOrder, run.sensorProgress, sensorIndex)
			if progress == 0 then
				run.sensorProgress = 0
				for _, other in run.sensorProps do
					other.Color = ERROR_COLOR
					setPropVisible(other, true)
					local otherPrompt = other:FindFirstChildOfClass("ProximityPrompt")
					if otherPrompt then
						otherPrompt.Enabled = true
					end
				end
				task.delay(1, function()
					if current == run and run.sensorProgress == 0 then
						for _, other in run.sensorProps do
							other.Color = PROP_COLOR
						end
					end
				end)
				setProgress(run, id, `0/{#positions} sensores`)
				changed(run)
				return "Secuencia incorrecta: la calibración se reinicia."
			end
			run.sensorProgress = progress
			sensor.Color = DONE_COLOR
			local prompt = sensor:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
			prompt.Enabled = false
			if progress >= #positions then
				for _, other in run.sensorProps do
					local otherPrompt = other:FindFirstChildOfClass("ProximityPrompt")
					if otherPrompt then
						otherPrompt.Enabled = false
					end
				end
				complete(run, id, `{#positions}/{#positions} sensores`)
			else
				setProgress(run, id, `{progress}/{#positions} sensores`)
				changed(run)
			end
			return nil
		end)
	end
end

local function setupSecureSample(run: Run, plan: ExpeditionPlan.Plan)
	local id = "SecureSample"
	setProgress(run, id, "Contenedor sin asegurar")
	local position = plan.points.Sample[1]
	local container = makeProp("Contenedor de muestra", position, Vector3.new(2, 2, 2))
	connectPrompt(run, container, id, "sample", "pickup", "Recoger", 0, function(player)
		local errorMessage = pickUp(run, player, container, "sample")
		if errorMessage then
			return errorMessage
		end
		if run.carrying[player] then
			setProgress(run, id, `En manos de {player.DisplayName}`)
			changed(run)
		end
		return nil
	end)
	local lock = makeProp("Esclusa de muestras", MapService.getPoints("SampleLock")[1], Vector3.new(4, 3, 4))
	lock.Color = LOCKED_COLOR
	connectPrompt(run, lock, id, "sample_lock", "deposit", "Depositar muestra", 0, function(player)
		local carry = run.carrying[player]
		if not (carry and carry.kind == "sample") then
			return "Trae el contenedor de muestra para depositarlo aquí."
		end
		consume(run, player)
		carry.prop:Destroy()
		lock.Color = DONE_COLOR
		local prompt = lock:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
		prompt.Enabled = false
		complete(run, id, "Muestra asegurada")
		return nil
	end)
end

local function setupReleaseExtraction(run: Run)
	local id = "ReleaseExtraction"
	setProgress(run, id, `0/{LEVER_COUNT} palancas`)
	for leverIndex, position in MapService.getPoints("Lever") do
		local lever = makeProp(`Palanca {leverIndex}`, position, Vector3.new(1, 4, 1))
		table.insert(run.leverProps, lever)
		connectPrompt(run, lever, id, `lever_{leverIndex}`, "pull", "Activar palanca", 0, function()
			if run.status[id].locked then
				return "La salida sigue bloqueada: completa primero los otros objetivos."
			end
			local activatedAt = os.clock()
			run.leverTimes[leverIndex] = activatedAt
			lever.Color = DONE_COLOR
			local prompt = lever:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
			prompt.Enabled = false
			if MatchRules.leversComplete(run.leverTimes, LEVER_COUNT, Config.LeverWindowSeconds) then
				complete(run, id, `{LEVER_COUNT}/{LEVER_COUNT} palancas`)
				return nil
			end
			local active = 0
			for index = 1, LEVER_COUNT do
				if run.leverTimes[index] then
					active += 1
				end
			end
			setProgress(run, id, `{active}/{LEVER_COUNT} palancas`)
			changed(run)
			-- A lever left alone springs back after the window.
			task.delay(Config.LeverWindowSeconds, function()
				if current == run and not run.status[id].complete and run.leverTimes[leverIndex] == activatedAt then
					run.leverTimes[leverIndex] = nil
					lever.Color = PROP_COLOR
					prompt.Enabled = true
					local remaining = 0
					for index = 1, LEVER_COUNT do
						if run.leverTimes[index] then
							remaining += 1
						end
					end
					setProgress(run, id, `{remaining}/{LEVER_COUNT} palancas`)
					changed(run)
				end
			end)
			return nil
		end)
	end
end

local ObjectiveService = {}

-- Spawns the props of the plan's objectives where the plan says (Logic/ExpeditionPlan).
function ObjectiveService.start(plan: ExpeditionPlan.Plan, hooks: Hooks)
	assert(current == nil, "ObjectiveService.start called while a run is active")
	local run: Run = {
		hooks = hooks,
		selected = table.clone(plan.selected),
		status = {},
		connections = {},
		interactions = {},
		holdStartedAt = {},
		carrying = {},
		lastAttemptAt = {},
		allCompleteFired = false,
		activePanels = 0,
		sensorOrder = {},
		sensorProgress = 0,
		sensorProps = {},
		leverTimes = {},
		leverProps = {},
	}
	current = run
	for _, id in run.selected do
		run.status[id] = { progress = "", complete = false, locked = false }
	end
	for _, id in run.selected do
		if id == "RestorePower" then
			setupRestorePower(run, plan)
		elseif id == "RecoverTape" then
			setupRecoverTape(run, plan)
		elseif id == "CalibrateSensors" then
			setupCalibrateSensors(run, plan)
		elseif id == "SecureSample" then
			setupSecureSample(run, plan)
		elseif id == "ReleaseExtraction" then
			setupReleaseExtraction(run)
		end
	end
	refreshLocks(run)
end

-- Adds an interaction that belongs to no objective, with a small marker for its prompt. It goes through the same
-- request checks as an objective interaction. Returns false when no run is active or the id is taken.
function ObjectiveService.addInteraction(extra: ExtraInteraction): boolean
	local run = current
	if not run or run.interactions[extra.id] then
		return false
	end
	local marker = Instance.new("Part")
	marker.Name = extra.objectText
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.Size = Vector3.new(1, 1, 1)
	marker.CFrame = CFrame.new(extra.position)
	marker.Color = PROP_COLOR
	marker.Material = Enum.Material.Neon
	marker.Parent = MapService.getPropsFolder()
	local interaction =
		connectPrompt(run, marker, nil, extra.id, extra.actionId, extra.actionText, extra.holdSeconds, extra.handler)
	interaction.doneMessage = extra.doneMessage
	-- The marker floats inside a character, which would hide the prompt; the server checks line of sight anyway.
	interaction.prompt.RequiresLineOfSight = false
	return true
end

function ObjectiveService.removeInteraction(interactionId: string)
	local run = current
	local interaction = run and run.interactions[interactionId]
	if run and interaction and interaction.objectiveId == nil then
		run.interactions[interactionId] = nil
		interaction.prop:Destroy() -- takes the prompt and its hold connections with it
	end
end

local function respond(
	run: Run,
	player: Player,
	interaction: Interaction?,
	result: "accepted" | "rejected",
	message: string
)
	if player.Parent ~= Players then
		return
	end
	local objectiveId = interaction and interaction.objectiveId
	local status = objectiveId and run.status[objectiveId]
	run.hooks.feedback(player, {
		result = result,
		message = message,
		objectiveId = objectiveId,
		progress = status and status.progress,
		complete = status and status.complete,
	})
end

-- RequestInteract handler (GDD section 13). Malformed payloads are dropped; recognized actions receive a
-- player-only response, while per-player cooldown prevents a client from flooding even its own feedback stream.
function ObjectiveService.handleInteract(player: Player, ...: unknown)
	local run = current
	if not run or select("#", ...) ~= 2 then
		return
	end
	local interactionId, actionId = ...
	if type(interactionId) ~= "string" or type(actionId) ~= "string" then
		return
	end
	if #interactionId > 32 or #actionId > 16 then
		return
	end

	local now = os.clock()
	local last = run.lastAttemptAt[player]
	if last and now - last < Config.InteractionCooldownSeconds then
		return
	end
	run.lastAttemptAt[player] = now

	local interaction = run.interactions[interactionId]
	if not interaction then
		respond(run, player, nil, "rejected", "Esta interacción ya no está disponible.")
		return
	end
	if interaction.actionId ~= actionId then
		respond(run, player, nil, "rejected", "La acción solicitada no es válida.")
		return
	end
	if not interaction.prompt.Enabled then
		respond(run, player, interaction, "rejected", "Esta interacción ya está completada o no está disponible.")
		return
	end
	local objectiveId = interaction.objectiveId
	local status = if objectiveId then run.status[objectiveId] else nil
	if status and status.complete then
		respond(run, player, interaction, "rejected", "Este objetivo ya está completado.")
		return
	end

	if interaction.holdSeconds > 0 then
		-- One uninterrupted hold, consumed by one request that arrives shortly after it completes.
		local hold = run.holdStartedAt[player]
		run.holdStartedAt[player] = nil
		if not (hold and hold.interactionId == interactionId) then
			respond(run, player, interaction, "rejected", "Mantén pulsado hasta completar la interacción.")
			return
		end
		local completedAt = hold.at + interaction.holdSeconds - HOLD_TOLERANCE_SECONDS
		local heldUntil = hold.endedAt or now
		if heldUntil < completedAt or now - completedAt > HOLD_REQUEST_WINDOW_SECONDS then
			respond(run, player, interaction, "rejected", "La pulsación no se completó. Inténtalo de nuevo.")
			return
		end
	end

	local rejection = validate(run, player, interaction.prop)
	if rejection then
		respond(run, player, interaction, "rejected", rejection)
		return
	end

	local position = interaction.prop.Position -- the handler may destroy the prop
	local handlerMessage = interaction.handler(player)
	local message = handlerMessage
		or interaction.doneMessage
		or if status and status.complete
			then "Objetivo completado."
			elseif status then `Progreso: {status.progress}.`
			else "Hecho."
	respond(run, player, interaction, if handlerMessage then "rejected" else "accepted", message)
	if not handlerMessage and objectiveId and run.hooks.onObjectiveAction then
		run.hooks.onObjectiveAction(interaction.actionId, position)
	end
end

function ObjectiveService.getSelected(): { string }
	return if current then table.clone(current.selected) else {}
end

function ObjectiveService.getStatus(): { RemoteRequests.ObjectiveStatus }
	local run = current
	if not run then
		return {}
	end
	local list = {}
	for _, id in run.selected do
		local status = run.status[id]
		table.insert(list, { id = id, progress = status.progress, complete = status.complete, locked = status.locked })
	end
	return list
end

function ObjectiveService.getCarrying(player: Player): string?
	local carry = current and current.carrying[player]
	return carry and carry.name
end

-- Returns whatever `player` carries to its spawn point, e.g. when they go down, leave or extract.
function ObjectiveService.releasePlayer(player: Player)
	local run = current
	if not run then
		return
	end
	run.lastAttemptAt[player] = nil
	run.holdStartedAt[player] = nil
	local carry = consume(run, player)
	if not carry then
		return
	end
	setPropVisible(carry.prop, true)
	if carry.kind == "sample" then
		setProgress(run, "SecureSample", "Contenedor sin asegurar")
	end
	changed(run)
end

-- Ends the run: restores carriers' speed, disconnects prompts and removes every prop.
function ObjectiveService.stop()
	local run = current
	if not run then
		return
	end
	current = nil
	for player in run.carrying do
		consume(run, player)
	end
	for _, connection in run.connections do
		connection:Disconnect()
	end
	MapService.getPropsFolder():ClearAllChildren()
end

return table.freeze(ObjectiveService)
