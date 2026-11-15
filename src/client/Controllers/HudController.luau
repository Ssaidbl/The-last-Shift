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
	downed = "Caído",
	incapacitated = "Incapacitado",
	disconnected = "Desconectado",
	extracted = "Extraído",
}

local REASON_TEXT = {
	extracted = "Al menos un investigador se extrajo.",
	no_extraction = "Nadie llegó a la salida a tiempo.",
	time = "Se agotó el tiempo de la expedición.",
	incapacitated = "Todo el equipo quedó incapacitado.",
	empty = "El equipo abandonó la expedición.",
}

local TEXT_COLOR = Color3.fromRGB(235, 235, 235)
local MUTED_COLOR = Color3.fromRGB(170, 175, 182)
local ACCENT_COLOR = Color3.fromRGB(255, 170, 60)
local ERROR_COLOR = Color3.fromRGB(255, 120, 110)
local PANEL_COLOR = Color3.fromRGB(16, 18, 22)

local function newLabel(parent: Instance, text: string, height: number, bold: boolean?, color: Color3?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, height)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	label.TextSize = height - 4
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = color or TEXT_COLOR
	label.Text = text
	label.Parent = parent
	return label
end

local function newPanel(parent: Instance, name: string): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = PANEL_COLOR
	frame.BackgroundTransparency = 0.2
	frame.BorderSizePixel = 0
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	local padding = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(padding :: any)[side] = UDim.new(0, 10)
	end
	padding.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = frame
	return frame
end

local function clear(frame: Frame)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function formatSeconds(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local HudController = {}

function HudController.init(Shared: any, remotesFolder: Folder)
	local stateChanged = Shared.getRemoteEvent(remotesFolder, "MissionStateChanged")
	local requestMissionSnapshot = Shared.getRemoteEvent(remotesFolder, "RequestMissionSnapshot")
	local interactionFeedback = Shared.getRemoteEvent(remotesFolder, "InteractionFeedback")
	local requestStart = Shared.getRemoteEvent(remotesFolder, "RequestStartExpedition")
	local contract = Shared.Contracts.Prototype
	local objectives = Shared.Objectives.ById
	local config = Shared.GameConfig

	local gui = Instance.new("ScreenGui")
	gui.Name = "MissionHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local top = newPanel(gui, "Top")
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.Position = UDim2.new(0.5, 0, 0, 8)
	top.Size = UDim2.fromScale(0.4, 0)
	local topConstraint = Instance.new("UISizeConstraint")
	topConstraint.MinSize = Vector2.new(260, 0)
	topConstraint.Parent = top
	local phaseLabel = newLabel(top, "", 24, true)
	phaseLabel.TextXAlignment = Enum.TextXAlignment.Center
	local timerLabel = newLabel(top, "", 20, false, ACCENT_COLOR)
	timerLabel.TextXAlignment = Enum.TextXAlignment.Center

	local side = newPanel(gui, "Side")
	side.Position = UDim2.fromOffset(8, 110)
	side.Size = UDim2.fromScale(0.26, 0)
	local sideConstraint = Instance.new("UISizeConstraint")
	sideConstraint.MinSize = Vector2.new(220, 0)
	sideConstraint.Parent = side

	local center = newPanel(gui, "Center")
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.45)
	center.Size = UDim2.fromScale(0.4, 0)
	local centerConstraint = Instance.new("UISizeConstraint")
	centerConstraint.MinSize = Vector2.new(300, 0)
	centerConstraint.Parent = center

	local startButton = Instance.new("TextButton")
	startButton.Name = "StartButton"
	startButton.AnchorPoint = Vector2.new(0.5, 1)
	startButton.Position = UDim2.new(0.5, 0, 1, -24)
	startButton.Size = UDim2.fromOffset(280, 56)
	startButton.BackgroundColor3 = ACCENT_COLOR
	startButton.TextColor3 = PANEL_COLOR
	startButton.Font = Enum.Font.GothamBold
	startButton.TextSize = 22
	startButton.Text = "Iniciar expedición"
	startButton.Parent = gui
	local buttonCorner = Instance.new("UICorner")
	buttonCorner.CornerRadius = UDim.new(0, 8)
	buttonCorner.Parent = startButton

	local notice = newPanel(gui, "Notice")
	notice.AnchorPoint = Vector2.new(0.5, 1)
	notice.Position = UDim2.new(0.5, 0, 1, -92)
	notice.Size = UDim2.fromOffset(420, 0)
	local noticeLabel = newLabel(notice, "", 20, true, ACCENT_COLOR)
	noticeLabel.TextXAlignment = Enum.TextXAlignment.Center
	notice.Visible = false

	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")

	local snapshot: any = nil
	local noticeToken = 0
	local cooldownUntil = 0

	local function sendStart()
		if os.clock() < cooldownUntil or not (snapshot and snapshot.phase == "WAITING") then
			return
		end
		-- Matches the server rate limit so the button does not invite rejected requests.
		cooldownUntil = os.clock() + config.StartRequestIntervalSeconds
		requestStart:FireServer()
	end
	startButton.Activated:Connect(sendStart)

	local function showNotice(text: string, color: Color3?)
		noticeToken += 1
		local token = noticeToken
		noticeLabel.Text = text
		noticeLabel.TextColor3 = color or ACCENT_COLOR
		notice.Visible = true
		task.delay(NOTICE_SECONDS, function()
			if noticeToken == token then
				notice.Visible = false
			end
		end)
	end

	local function myMember(): any
		for _, member in snapshot.party do
			if member.userId == LOCAL_PLAYER.UserId then
				return member
			end
		end
		return nil
	end

	local function renderObjectives(parent: Frame, showLock: boolean)
		for _, status in snapshot.objectives do
			local definition = objectives[status.id]
			local mark = if status.complete then "✓" elseif showLock and status.locked then "🔒" else "•"
			newLabel(
				parent,
				`{mark} {definition and definition.name or status.id}`,
				20,
				true,
				if status.complete then MUTED_COLOR else TEXT_COLOR
			)
			if not status.complete then
				newLabel(parent, `   {status.progress}`, 17, false, MUTED_COLOR)
				if definition and showLock then
					newLabel(parent, `   {definition.description}`, 15, false, MUTED_COLOR)
				end
			end
		end
	end

	local function renderParty(parent: Frame)
		for _, member in snapshot.party do
			local carrying = if member.carrying then ` · lleva {member.carrying}` else ""
			-- "active" means different things before, during and after the run.
			local statusText = if member.status ~= "active"
				then STATUS_TEXT[member.status] or member.status
				elseif snapshot.phase == "WAITING" or snapshot.phase == "BRIEFING" then "Preparado"
				elseif snapshot.phase == "RESULTS" or snapshot.phase == "FAILED" then "Sin extraer"
				else STATUS_TEXT.active
			newLabel(parent, `{member.name}: {statusText}{carrying}`, 17, false)
		end
	end

	local function render()
		local phase = snapshot.phase
		phaseLabel.Text = PHASE_TITLES[phase] or phase
		startButton.Visible = phase == "WAITING"
		clear(side)
		clear(center)
		side.Visible = false
		center.Visible = false

		local member = myMember()
		local inRun = phase == "INSERTION" or phase == "ACTIVE" or phase == "EXTRACTION"

		if phase == "WAITING" then
			center.Visible = true
			newLabel(center, contract.name, 24, true, ACCENT_COLOR)
			newLabel(center, "Cualquier jugador puede iniciar la expedición.", 18, false)
			newLabel(
				center,
				`Jugadores: {snapshot.playerCount} (de {config.MinPlayers} a {config.MaxPlayers})`,
				18,
				false,
				MUTED_COLOR
			)
		elseif phase == "BRIEFING" then
			center.Visible = true
			newLabel(center, "Contrato activo", 16, false, MUTED_COLOR)
			newLabel(center, contract.name, 24, true, ACCENT_COLOR)
			newLabel(center, contract.description, 18, false)
			newLabel(center, `Dificultad: {contract.difficulty}`, 18, false, MUTED_COLOR)
			newLabel(
				center,
				`Al entrar se asignarán {config.ObjectivesPerRun} de los 5 objetivos. Gana el equipo si al menos un investigador se extrae.`,
				17,
				false
			)
			newLabel(center, "Equipo", 18, true)
			renderParty(center)
		elseif inRun then
			side.Visible = true
			newLabel(side, "Objetivos", 20, true, ACCENT_COLOR)
			renderObjectives(side, true)
			newLabel(side, "Equipo", 20, true, ACCENT_COLOR)
			renderParty(side)
			if member and member.carrying then
				newLabel(side, `Llevas: {member.carrying}`, 18, true)
			end
			if phase == "EXTRACTION" then
				center.Visible = true
				newLabel(center, "¡Salida abierta! Vuelve al Acceso de servicio.", 22, true, ACCENT_COLOR)
			end
			local spectatorText = if not member
				then "Observas desde el lobby: te unirás a la próxima expedición."
				elseif member.status == "downed" then "Has caído. Espera a que te levanten o a recuperarte."
				elseif member.status == "incapacitated" then "Estás incapacitado: observa desde el lobby."
				elseif member.status == "extracted" then "Te has extraído. Espera al resto del equipo."
				else nil
			if spectatorText then
				center.Visible = true
				newLabel(center, spectatorText, 20, true)
			end
		elseif phase == "RESULTS" or phase == "FAILED" then
			center.Visible = true
			local success = snapshot.outcome == "success"
			newLabel(
				center,
				if success then "Expedición completada" else "Expedición fallida",
				26,
				true,
				ACCENT_COLOR
			)
			if snapshot.outcomeReason then
				newLabel(center, REASON_TEXT[snapshot.outcomeReason] or snapshot.outcomeReason, 18, false)
			end
			if snapshot.durationSeconds then
				newLabel(center, `Duración: {formatSeconds(snapshot.durationSeconds)}`, 18, false, MUTED_COLOR)
			end
			newLabel(center, "Objetivos", 20, true)
			renderObjectives(center, false)
			newLabel(center, "Equipo", 20, true)
			renderParty(center)
			newLabel(center, "Prototipo: sin recompensas ni progreso persistente.", 15, false, MUTED_COLOR)
		end
	end

	RunService.Heartbeat:Connect(function()
		local endsAt = snapshot and snapshot.phaseEndsAt
		if endsAt then
			local remaining = endsAt - Workspace:GetServerTimeNow()
			local prefix = if snapshot.phase == "BRIEFING"
				then "Inserción en "
				elseif snapshot.phase == "RESULTS" then "Nueva sesión en "
				else "Tiempo restante "
			timerLabel.Text = prefix .. formatSeconds(remaining)
		else
			timerLabel.Text = ""
		end
	end)

	stateChanged.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" or type(payload.phase) ~= "string" then
			return
		end
		snapshot = payload
		render()
		if type(payload.notice) == "string" then
			showNotice(payload.notice)
		end
	end)

	-- RemoteEvents do not queue a snapshot sent before this listener was connected. Retry briefly until the server
	-- responds; each response contains the authoritative current state, even if the initial PlayerAdded event was lost.
	task.spawn(function()
		for _ = 1, 10 do
			if snapshot then
				return
			end
			requestMissionSnapshot:FireServer()
			task.wait(0.5)
		end
	end)

	interactionFeedback.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" or type(payload.message) ~= "string" then
			return
		end
		local message = payload.message
		if payload.result == "rejected" and type(payload.progress) == "string" then
			message ..= ` Progreso actual: {payload.progress}.`
		end
		showNotice(message, if payload.result == "rejected" then ERROR_COLOR else ACCENT_COLOR)
	end)

	-- Gamepad: the start action also works with ButtonY, so no input method depends on one device.
	ContextActionService:BindAction(START_ACTION, function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			sendStart()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.ButtonY)
end

return table.freeze(HudController)
