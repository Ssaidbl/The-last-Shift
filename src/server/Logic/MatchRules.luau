--!strict

-- Pure expedition rules with no Roblox instances, so tests/MatchRules.spec.luau can check them directly.

local MatchRules = {}

export type HoldState = { interactionId: string, at: number, endedAt: number? }

-- One fall of a downed member. `outcome` is set by the first resolution and never changes afterwards.
export type FallOutcome = "rescued" | "recover" | "incapacitated"
export type Fall = { downedAt: number, outcome: FallOutcome? }

-- Returns `count` distinct entries of `list` in random order. Errors if `list` is too short.
function MatchRules.pick<T>(list: { T }, count: number, random: Random): { T }
	assert(count <= #list, `cannot pick {count} of {#list}`)
	local pool = table.clone(list)
	local picked = {}
	for _ = 1, count do
		table.insert(picked, table.remove(pool, random:NextInteger(1, #pool)) :: T)
	end
	return picked
end

-- Sensor calibration (GDD section 4): returns the new progress after aligning sensor `sensorIndex`.
-- The right next sensor advances progress; any other sensor resets it to 0.
function MatchRules.sensorStep(order: { number }, progress: number, sensorIndex: number): number
	if order[progress + 1] == sensorIndex then
		return progress + 1
	end
	return 0
end

-- Tracks a prompt hold. A delayed end from another prompt invalidates the newer hold instead of accepting it.
function MatchRules.beginHold(interactionId: string, at: number): HoldState
	return { interactionId = interactionId, at = at }
end

function MatchRules.endHold(current: HoldState?, interactionId: string, at: number): HoldState?
	if current and current.interactionId == interactionId and current.endedAt == nil then
		return { interactionId = current.interactionId, at = current.at, endedAt = at }
	end
	return nil
end

-- Both extraction levers count only if every lever was activated within `window` seconds of the oldest one.
function MatchRules.leversComplete(activatedAt: { number? }, leverCount: number, window: number): boolean
	local oldest, newest = math.huge, -math.huge
	for index = 1, leverCount do
		local time = activatedAt[index]
		if time == nil then
			return false
		end
		oldest = math.min(oldest, time)
		newest = math.max(newest, time)
	end
	return newest - oldest <= window
end

-- GDD section 4, "Incapacitación y rescate": what the end of the downed time does to a member nobody rescued.
-- Only an expedition with a single member recovers by itself, while it has a recovery left.
function MatchRules.downExpiry(partySize: number, recoveriesLeft: number): "recover" | "incapacitated"
	return if partySize == 1 and recoveriesLeft > 0 then "recover" else "incapacitated"
end

-- Resolves a fall, once. `cause` is what asks: a rescue request that passed every other check, or the fall's own
-- timer. Returns the outcome this call decided, or nil when the fall was already resolved; then nothing changes.
-- The deadline is the server clock, not the timer: a rescue counts only strictly before downedAt + downedSeconds.
-- At the deadline or later the fall has expired, whether its timer has already run or not, and a rescue request
-- that arrives then resolves it as the expiry would.
function MatchRules.resolveFall(
	fall: Fall,
	cause: "rescue" | "timer",
	now: number,
	downedSeconds: number,
	partySize: number,
	recoveriesLeft: number
): FallOutcome?
	if fall.outcome then
		return nil
	end
	local outcome: FallOutcome = if cause == "rescue" and now - fall.downedAt < downedSeconds
		then "rescued"
		else MatchRules.downExpiry(partySize, recoveriesLeft)
	fall.outcome = outcome
	return outcome
end

-- True while the expedition can go on: somebody is active, or the downed members will get up by themselves.
-- With nobody active there is nobody to rescue, so a downed member who cannot recover alone is already out.
function MatchRules.partyCanContinue(statuses: { string }, recoveriesLeft: number): boolean
	local downed = 0
	for _, status in statuses do
		if status == "active" then
			return true
		elseif status == "downed" then
			downed += 1
		end
	end
	return downed > 0 and MatchRules.downExpiry(#statuses, recoveriesLeft) == "recover"
end

-- GDD section 4: victory when at least one player extracts.
function MatchRules.extractionOutcome(extractedCount: number): ("success" | "failure", "extracted" | "no_extraction")
	if extractedCount > 0 then
		return "success", "extracted"
	end
	return "failure", "no_extraction"
end

return table.freeze(MatchRules)
