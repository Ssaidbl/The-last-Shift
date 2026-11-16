--!strict

-- GDD v1.2, section 13. Request validation belongs to server handlers.
return table.freeze({
	FolderName = "Remotes",
	ClientToServer = table.freeze({
		"RequestStartExpedition",
		"RequestMissionSnapshot",
		"RequestInteract",
		"RequestUseItem",
		"RequestNoiseAction",
		"RequestContractClaim",
		"RequestSprint",
	}),
	ServerToClient = table.freeze({
		"MissionStateChanged",
		"InteractionFeedback",
		"MonsterCue",
	}),
})
