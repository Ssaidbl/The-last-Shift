--!strict

local ExpeditionTypes = require(script.Parent.ExpeditionTypes)

-- Payload arguments only. The server supplies the sender and validates the request.
export type RequestStartExpedition = (contractId: string?) -> ()
export type RequestInteract = (interactionId: string, actionId: string) -> ()
export type RequestUseItem = (itemId: string, targetId: string?) -> ()
export type RequestNoiseAction = (noiseType: string) -> ()
export type RequestContractClaim = (contractId: string) -> ()

-- Server-to-client payloads. Only the server builds and fires them.
export type MissionStateChanged = { phase: ExpeditionTypes.ExpeditionPhase }

return table.freeze({})
