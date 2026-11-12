--!strict

-- Turns a completed ProximityPrompt into the GDD section 13 intent RequestInteract(interactionId, actionId).
-- The prompt is presentation only; the server re-validates every request.

local ProximityPromptService = game:GetService("ProximityPromptService")

local InteractionController = {}

function InteractionController.init(Shared: any, remotesFolder: Folder)
	local requestInteract = Shared.getRemoteEvent(remotesFolder, "RequestInteract")
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		local interactionId = prompt:GetAttribute("InteractionId")
		local actionId = prompt:GetAttribute("ActionId")
		if type(interactionId) == "string" and type(actionId) == "string" then
			requestInteract:FireServer(interactionId, actionId)
		end
	end)
end

return table.freeze(InteractionController)
