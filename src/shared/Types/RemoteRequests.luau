--!strict

local ExpeditionTypes = require(script.Parent.ExpeditionTypes)

-- Payload arguments only. The server supplies the sender and validates the request.
export type RequestStartExpedition = (contractId: string?) -> ()
export type RequestInteract = (interactionId: string, actionId: string) -> ()
export type RequestUseItem = (itemId: string, targetId: string?) -> ()
export type RequestNoiseAction = (noiseType: string) -> ()
export type RequestContractClaim = (contractId: string) -> ()
-- Intent only: the player wants to sprint, or stops wanting to. The server decides whether they do.
export type RequestSprint = (wants: boolean) -> ()

-- Server-to-client payloads. Only the server builds and fires them.
-- "downed" is temporary: a teammate may still rescue the member, or their time runs out.
export type MemberStatus = "active" | "downed" | "incapacitated" | "disconnected" | "extracted"

export type PartyMember = {
	userId: number,
	name: string,
	status: MemberStatus,
	carrying: string?, -- display name of the carried item, if any
}

export type ObjectiveStatus = {
	id: string, -- an Objectives.Ids entry; names and descriptions live in Shared.Config.Objectives
	progress: string,
	complete: boolean,
	locked: boolean,
}

export type Outcome = "success" | "failure"
export type OutcomeReason = "extracted" | "no_extraction" | "time" | "incapacitated" | "empty"

export type MissionSnapshot = {
	phase: ExpeditionTypes.ExpeditionPhase,
	phaseEndsAt: number?, -- workspace:GetServerTimeNow() time at which the current phase times out
	playerCount: number,
	contractId: string?,
	party: { PartyMember },
	objectives: { ObjectiveStatus },
	outcome: Outcome?,
	outcomeReason: OutcomeReason?,
	durationSeconds: number?,
	notice: string?, -- only in snapshots sent to a single player, e.g. a rejected request
}

export type MissionStateChanged = MissionSnapshot

export type InteractionFeedback = {
	result: "accepted" | "rejected",
	message: string,
	objectiveId: string?,
	progress: string?,
	complete: boolean?,
}

-- El Eco's cues are presentation only: what to show, where the creature stands and, for the attack wind-up, how
-- long the warning lasts. Never a target, a clue position or any other piece of the AI's internal state.
export type MonsterCueId = "investigate" | "stalk" | "chase" | "attack_windup" | "recover" | "search" | "retreat"

export type MonsterCue = {
	cueId: MonsterCueId,
	position: Vector3,
	seconds: number?,
}

return table.freeze({})
