--!strict

-- Single authority for the global expedition state (ARCHITECTURE.md section 7, GDD v1.2 section 11).
-- Server-only singleton: every server script that requires this module gets the same table and the same state.
-- Callers ask for a target phase; the service checks the allowlist and commits it or rejects it.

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

-- Private session state. Every session starts in WAITING (ARCHITECTURE.md section 6, step 5).
local state: ExpeditionPhase = "WAITING"

local GameStateService = {}

function GameStateService.getState(): ExpeditionPhase
	return state
end

-- Returns true when the session is in `target` after the call: either the transition was committed,
-- or the session was already there (repeating an applied transition is a no-op).
-- Returns false and a reason, without changing state, for unknown phases or transitions not in the allowlist.
function GameStateService.transitionTo(target: ExpeditionPhase): (boolean, string?)
	if type(target) ~= "string" or ALLOWED[target] == nil then
		return false, `unknown phase {tostring(target)}`
	end
	if target == state then
		return true, nil
	end
	if not ALLOWED[state][target] then
		return false, `transition {state} -> {target} is not allowed`
	end
	state = target
	return true, nil
end

return table.freeze(GameStateService)
