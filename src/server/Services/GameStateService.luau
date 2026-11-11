--!strict

-- Single authority for the global expedition state (ARCHITECTURE.md section 7, GDD v1.2 section 11).
-- Server-only. Callers ask for a target phase; the service checks the allowlist and commits it or rejects it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpeditionTypes = require(ReplicatedStorage.Shared.Types.ExpeditionTypes)

type ExpeditionPhase = ExpeditionTypes.ExpeditionPhase

-- Allowed transitions, keyed by current phase. "Server close" after RESULTS is a shutdown, not a phase.
local ALLOWED: { [ExpeditionPhase]: { [ExpeditionPhase]: true } } = table.freeze({
	WAITING = table.freeze({ BRIEFING = true }),
	BRIEFING = table.freeze({ INSERTION = true }),
	INSERTION = table.freeze({ ACTIVE = true }),
	ACTIVE = table.freeze({ EXTRACTION = true, FAILED = true }),
	EXTRACTION = table.freeze({ RESULTS = true }),
	FAILED = table.freeze({ RESULTS = true }),
	RESULTS = table.freeze({ WAITING = true }),
}) :: any

export type GameStateService = {
	getState: (self: GameStateService) -> ExpeditionPhase,
	transitionTo: (self: GameStateService, target: ExpeditionPhase) -> (boolean, string?),
}

local GameStateService = {}
GameStateService.__index = GameStateService

-- Every session starts in WAITING (ARCHITECTURE.md section 6, step 5).
function GameStateService.new(): GameStateService
	return setmetatable({ _state = "WAITING" :: ExpeditionPhase }, GameStateService) :: any
end

function GameStateService.getState(self: any): ExpeditionPhase
	return self._state
end

-- Returns true when the session is in `target` after the call: either the transition was committed,
-- or the session was already there (repeating an applied transition is a no-op).
-- Returns false and a reason, without changing state, for unknown phases or transitions not in the allowlist.
function GameStateService.transitionTo(self: any, target: ExpeditionPhase): (boolean, string?)
	local current: ExpeditionPhase = self._state
	if ALLOWED[target] == nil then
		return false, `unknown phase {tostring(target)}`
	end
	if target == current then
		return true, nil
	end
	if not ALLOWED[current][target] then
		return false, `transition {current} -> {target} is not allowed`
	end
	self._state = target
	return true, nil
end

return GameStateService
