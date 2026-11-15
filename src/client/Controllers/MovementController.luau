--!strict

-- Sprint on the client (GDD v1.2 section 5, "Movimiento, sprint y conductos"): input, immediate response and
-- presentation. It never decides anything: it tells the server whether the player wants to sprint and reads back
-- the attributes MovementService publishes (BaseSpeed, SprintWanted, SprintAllowed, Sprinting, Exhausted, Stamina).
-- Intent: the request is repeated until the server's own copy of it (SprintWanted) agrees, so a request the
-- server drops, or two that arrive together, never leave the two sides apart. Death, a new character, losing the
-- window focus, exhaustion and the end of the expedition clear the intent here, as they do on the server.
-- Prediction: while the server would let this player sprint, the local walk speed follows the input at once, so
-- the control does not wait for a round trip. It is always BaseSpeed (the server's speed for this player without
-- the sprint) or BaseSpeed times the sprint multiplier: one authorized value, read once, never a division of a
-- speed that already includes the sprint. The server's stamina still rules: when it says no, the local speed
-- follows on the next frame.
-- Presentation uses only what every Roblox character already has (see docs/design/DECISIONS.md, "Survival
-- sprint", for the sources): the default run animation, which speeds up with the walk speed, a forward lean, the
-- character's own footstep sound at a faster cadence, a breathing pulse made from its own wind sound, and a small
-- field-of-view change. Lean, breathing and field of view are skipped when the player asked Roblox to reduce motion.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LOCAL_PLAYER = Players.LocalPlayer
local SPRINT_ACTION = "TheLastShiftSprint"
local SEND_INTERVAL_SECONDS = 0.1

local BAR_COLOR = Color3.fromRGB(255, 170, 60)
local EXHAUSTED_COLOR = Color3.fromRGB(220, 70, 70)
local PANEL_COLOR = Color3.fromRGB(16, 18, 22)
local TEXT_COLOR = Color3.fromRGB(235, 235, 235)

local LEAN_RADIANS = math.rad(9)
local LEAN_SECONDS = 0.18
local FOV_EXTRA = 6
local WALK_STEP_PITCH = 1.85 -- the default footstep sound's own playback speed
local SPRINT_STEP_PITCH = 2.45
local FALLBACK_WIND_SOUND = "rbxasset://sounds/action_falling.ogg"

-- Roblox's own accessibility setting ("Reduce Motion"). When it cannot be read, effects stay on.
local function reducedMotion(): boolean
	local ok, reduced = pcall(function(): boolean
		return GuiService.ReducedMotionEnabled
	end)
	return ok and reduced == true
end

-- The joint that carries the whole body: leaning it leans the character without touching its animations.
local function rootJoint(character: Model): Motor6D?
	local lowerTorso = character:FindFirstChild("LowerTorso")
	local joint = lowerTorso and lowerTorso:FindFirstChild("Root")
	if not joint then
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		joint = rootPart and rootPart:FindFirstChild("RootJoint")
	end
	return if joint and joint:IsA("Motor6D") then joint else nil
end

local MovementController = {}

function MovementController.init(Shared: any, remotesFolder: Folder)
	local requestSprint = Shared.getRemoteEvent(remotesFolder, "RequestSprint")
	local config = Shared.GameConfig

	-- Stamina bar: hidden while full and idle. Exhaustion is also written out, not only coloured.
	local gui = Instance.new("ScreenGui")
	gui.Name = "Movement"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	local frame = Instance.new("Frame")
	frame.Name = "Stamina"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -150)
	frame.Size = UDim2.fromOffset(220, 12)
	frame.BackgroundColor3 = PANEL_COLOR
	frame.BackgroundTransparency = 0.3
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = BAR_COLOR
	fill.BorderSizePixel = 0
	fill.Parent = frame
	local caption = Instance.new("TextLabel")
	caption.Name = "Caption"
	caption.AnchorPoint = Vector2.new(0.5, 1)
	caption.Position = UDim2.new(0.5, 0, 0, -4)
	caption.Size = UDim2.fromOffset(220, 18)
	caption.BackgroundTransparency = 1
	caption.Font = Enum.Font.GothamBold
	caption.TextSize = 14
	caption.TextColor3 = TEXT_COLOR
	caption.Text = ""
	caption.Parent = frame
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")

	-- Intent. Keyboard holds; a touch button and a gamepad stick click toggle, and exhaustion clears the toggle.
	local wants = false
	local lastSentAt = 0
	local function setWants(value: boolean)
		wants = value
	end
	-- Whatever was held or toggled does not survive these: the player has to ask again.
	local function clearWants()
		setWants(false)
	end
	UserInputService.WindowFocusReleased:Connect(clearWants)
	local function onCharacter(character: Model)
		clearWants()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(clearWants)
		end
	end
	LOCAL_PLAYER.CharacterAdded:Connect(onCharacter)
	if LOCAL_PLAYER.Character then
		task.spawn(onCharacter, LOCAL_PLAYER.Character)
	end
	ContextActionService:BindAction(SPRINT_ACTION, function(_, inputState: Enum.UserInputState, input: InputObject)
		if input.KeyCode == Enum.KeyCode.LeftShift then
			if inputState == Enum.UserInputState.Begin then
				setWants(true)
			elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
				setWants(false)
			end
		elseif inputState == Enum.UserInputState.Begin then
			setWants(not wants)
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
	ContextActionService:SetTitle(SPRINT_ACTION, "Correr")
	ContextActionService:SetPosition(SPRINT_ACTION, UDim2.new(1, -150, 1, -90))

	local baseFov: number? = nil
	local leans: { [Motor6D]: { base: CFrame, amount: number } } = {}
	local breath: Sound? = nil

	RunService.RenderStepped:Connect(function(dt: number)
		local allowed = LOCAL_PLAYER:GetAttribute("SprintAllowed") == true
		local sprinting = LOCAL_PLAYER:GetAttribute("Sprinting") == true
		local exhausted = LOCAL_PLAYER:GetAttribute("Exhausted") == true
		local stamina = LOCAL_PLAYER:GetAttribute("Stamina")
		local staminaValue: number = if type(stamina) == "number" then stamina else config.StaminaMax
		local calm = not reducedMotion()
		if wants and (exhausted or not allowed) then
			-- A hold or a toggle must not start again by itself when the stamina, or the expedition, comes back.
			clearWants()
		end

		-- Tell the server until its copy of the intent agrees with ours, at most every SEND_INTERVAL_SECONDS.
		local now = os.clock()
		local serverWants = LOCAL_PLAYER:GetAttribute("SprintWanted") == true
		if wants ~= serverWants and now - lastSentAt >= SEND_INTERVAL_SECONDS then
			lastSentAt = now
			requestSprint:FireServer(wants)
		end

		-- Predicted speed: the server's speed for this player without the sprint, times the sprint or not.
		local character = LOCAL_PLAYER.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local baseSpeed = LOCAL_PLAYER:GetAttribute("BaseSpeed")
		if humanoid and type(baseSpeed) == "number" then
			local mayPredict = wants and allowed and not exhausted and staminaValue > 0
			local target = if mayPredict then baseSpeed * config.SprintSpeedMultiplier else baseSpeed
			if math.abs(humanoid.WalkSpeed - target) > 0.01 then
				humanoid.WalkSpeed = target
			end
		end

		-- Bar.
		frame.Visible = allowed and (sprinting or exhausted or staminaValue < config.StaminaMax)
		fill.Size = UDim2.fromScale(math.clamp(staminaValue / config.StaminaMax, 0, 1), 1)
		fill.BackgroundColor3 = if exhausted then EXHAUSTED_COLOR else BAR_COLOR
		caption.Text = if exhausted then "Sin aliento" else ""

		-- Field of view, for the local player only.
		local camera = Workspace.CurrentCamera
		if camera then
			local base = baseFov or camera.FieldOfView
			baseFov = base
			local wanted = if sprinting and calm then base + FOV_EXTRA else base
			camera.FieldOfView += (wanted - camera.FieldOfView) * math.min(1, dt / LEAN_SECONDS)
		end

		-- Lean and footstep cadence, for every character whose player the server says is sprinting.
		for _, player in Players:GetPlayers() do
			local other = player.Character
			local joint = other and rootJoint(other)
			if other and joint then
				local lean = leans[joint]
				if not lean then
					lean = { base = joint.C0, amount = 0 }
					leans[joint] = lean
				end
				local running = player:GetAttribute("Sprinting") == true
				local goal = if running and calm then 1 else 0
				lean.amount += (goal - lean.amount) * math.min(1, dt / LEAN_SECONDS)
				joint.C0 = lean.base * CFrame.Angles(-LEAN_RADIANS * lean.amount, 0, 0)
				local rootPart = other:FindFirstChild("HumanoidRootPart")
				local steps = rootPart and rootPart:FindFirstChild("Running")
				if steps and steps:IsA("Sound") then
					steps.PlaybackSpeed = if running then SPRINT_STEP_PITCH else WALK_STEP_PITCH
				end
			end
		end
		for joint in leans do
			if not joint:IsDescendantOf(Workspace) then
				leans[joint] = nil
			end
		end

		-- Breathing: a slow pulse of the character's own wind sound, louder the less stamina is left.
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if rootPart and (not breath or breath.Parent ~= rootPart) then
			local wind = rootPart:FindFirstChild("FreeFalling")
			local sound = Instance.new("Sound")
			sound.Name = "Breath"
			sound.SoundId = if wind and wind:IsA("Sound") then wind.SoundId else FALLBACK_WIND_SOUND
			sound.Looped = true
			sound.Volume = 0
			sound.PlaybackSpeed = 0.55
			local muffle = Instance.new("EqualizerSoundEffect")
			muffle.HighGain = -30
			muffle.MidGain = -6
			muffle.LowGain = 4
			muffle.Parent = sound
			sound.Parent = rootPart
			sound:Play()
			breath = sound
		end
		if breath then
			local effort = if allowed and calm
				then 1 - math.clamp(staminaValue / (config.StaminaMax * 0.6), 0, 1)
				else 0
			local pulse = 0.5 + 0.5 * math.sin(now * (if exhausted then 7.5 else 5))
			breath.Volume = effort * (0.25 + 0.55 * pulse)
		end
	end)
end

return table.freeze(MovementController)
