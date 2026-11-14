--!strict

-- Presents El Eco's cues (GDD v1.2 section 6: readable telegraph and signalled pressure; section 13 MonsterCue).
-- Presentation only: the server decides everything and sends a cue id, the creature's position and, for the
-- attack wind-up, how long the warning lasts. The texts are placeholders until the presentation phase.

local Players = game:GetService("Players")

local LOCAL_PLAYER = Players.LocalPlayer
local DEFAULT_SECONDS = 2.5
local TEXT_COLOR = Color3.fromRGB(235, 235, 235)
local WARNING_COLOR = Color3.fromRGB(255, 110, 90)

local CUE_TEXT: { [string]: string } = {
	investigate = "Algo investiga cerca",
	stalk = "Algo te observa",
	chase = "Te persigue",
	attack_windup = "¡Va a atacar!",
	recover = "Se recupera",
	search = "Está buscando",
	retreat = "Se aleja",
}

local EchoCueController = {}

function EchoCueController.init(Shared: any, remotesFolder: Folder)
	local gui = Instance.new("ScreenGui")
	gui.Name = "EchoCues"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5

	local label = Instance.new("TextLabel")
	label.Name = "Cue"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 96)
	label.Size = UDim2.fromOffset(360, 40)
	label.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
	label.BackgroundTransparency = 0.35
	label.Font = Enum.Font.GothamBold
	label.TextSize = 22
	label.Visible = false
	label.Parent = gui
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")

	local shown = 0
	Shared.getRemoteEvent(remotesFolder, "MonsterCue").OnClientEvent:Connect(function(cue: unknown)
		if type(cue) ~= "table" then
			return
		end
		local payload = cue :: { [string]: unknown }
		local cueId = payload.cueId
		local text = if type(cueId) == "string" then CUE_TEXT[cueId] else nil
		if not text then
			return -- an unknown cue is ignored rather than guessed at
		end
		local seconds = payload.seconds
		shown += 1
		local mine = shown
		label.Text = text
		label.TextColor3 = if cueId == "attack_windup" then WARNING_COLOR else TEXT_COLOR
		label.Visible = true
		task.delay(if type(seconds) == "number" then seconds else DEFAULT_SECONDS, function()
			if shown == mine then
				label.Visible = false
			end
		end)
	end)
end

return table.freeze(EchoCueController)
