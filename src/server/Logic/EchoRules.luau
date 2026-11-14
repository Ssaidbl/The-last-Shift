--!strict

-- El Eco decision rules (GDD v1.2 section 6, ARCHITECTURE section 8) with no Roblox instances, so
-- tests/EchoRules.spec.luau can check them without a creature. The runtime feeds server-confirmed percepts in and
-- moves the creature toward `memory.goal`; nothing here reads a live player position.

export type State = "Patrol" | "Investigate" | "Search" | "Stalk" | "Chase" | "Attack" | "Cooldown"

export type Config = {
	ExposeDistance: number,
	StalkExposeSeconds: number,
	LoseSightSeconds: number,
	InvestigateLingerSeconds: number,
	SearchSeconds: number,
	SearchSecondsPerNoise: number,
	NoiseMemoryCap: number,
	ChaseMaxSeconds: number,
	AttackRange: number,
	AttackWindupSeconds: number,
	CooldownSeconds: number,
	ClueMaxAgeSeconds: number,
}

-- What the sensors confirmed since the last step. `seen` already passed the server's view cone and line of sight.
export type Percept = {
	seen: { targetId: number, position: Vector3, distance: number }?,
	heard: { position: Vector3 }?,
	arrived: boolean, -- the creature reached `memory.goal`
	blocked: boolean, -- no path leads to `memory.goal`
	at: Vector3?, -- where the creature stands: the fallback search centre when the goal cannot be reached
}

-- Last known position: where a clue pointed and when, never a live position.
export type Clue = { kind: "sight" | "noise", position: Vector3, at: number }

-- Everything El Eco remembers. It lives for one expedition: `EchoRules.new` starts it empty.
export type Memory = {
	state: State,
	since: number,
	goal: Vector3?, -- nil: Patrol follows its route; Stalk, Attack and Cooldown hold position
	clue: Clue?,
	targetId: number?,
	lastSeenAt: number?,
	seenSince: number?, -- start of the current unbroken sighting of seenTargetId
	seenTargetId: number?, -- who that sighting is of: time spent watching one player never counts against another
	chaseExhaustedAt: number?, -- set while searching after a chase hit its time limit
	arrivedAt: number?,
	noiseCount: number, -- bounded; only lengthens searches
}

export type StepResult = {
	reason: string?, -- set when the state changed, for the transition log
	attack: { targetId: number, hit: boolean }?, -- set when a wind-up ends
}

local EchoRules = {}

function EchoRules.new(now: number): Memory
	return { state = "Patrol", since = now, noiseCount = 0 }
end

-- Search length grows with remembered noise, up to the cap: adaptation changes effort, never knowledge.
function EchoRules.searchSeconds(memory: Memory, config: Config): number
	return config.SearchSeconds + config.SearchSecondsPerNoise * math.min(memory.noiseCount, config.NoiseMemoryCap)
end

local function enter(memory: Memory, state: State, now: number, goal: Vector3?)
	memory.state = state
	memory.since = now
	memory.goal = goal
	memory.arrivedAt = nil
	memory.chaseExhaustedAt = nil
end

-- Advances the state machine by one tick. Mutates and returns nothing but the outcome of this step.
function EchoRules.step(memory: Memory, percept: Percept, now: number, config: Config): StepResult
	local seen, heard = percept.seen, percept.heard
	if seen then
		memory.clue = { kind = "sight", position = seen.position, at = now }
		memory.lastSeenAt = now
		if memory.seenTargetId ~= seen.targetId then
			memory.seenTargetId = seen.targetId
			memory.seenSince = now
		end
	else
		memory.seenSince = nil
		memory.seenTargetId = nil
		if heard then
			memory.clue = { kind = "noise", position = heard.position, at = now }
			memory.noiseCount = math.min(memory.noiseCount + 1, config.NoiseMemoryCap)
		end
	end
	local clue = memory.clue
	local sightAge = if memory.lastSeenAt then now - memory.lastSeenAt else math.huge
	local state = memory.state

	if state == "Patrol" then
		if clue and (seen or heard) then
			enter(memory, "Investigate", now, clue.position)
			return { reason = if seen then "sight" else "noise" }
		end
	elseif state == "Investigate" then
		if seen then
			memory.targetId = seen.targetId
			enter(memory, "Stalk", now, nil)
			return { reason = "clue confirmed by sight" }
		elseif heard and clue then
			memory.goal = clue.position
			memory.arrivedAt = nil
		elseif percept.blocked then
			enter(memory, "Search", now, percept.at or memory.goal)
			return { reason = "path blocked" }
		elseif percept.arrived then
			memory.arrivedAt = memory.arrivedAt or now
			if now - memory.arrivedAt >= config.InvestigateLingerSeconds then
				enter(memory, "Search", now, memory.goal)
				return { reason = "clue not confirmed" }
			end
		end
	elseif state == "Search" then
		-- A chase that hit its time limit resumes only on a sighting that began after it ended: the target was
		-- lost and found again, or another player came into view. The sighting it already had does not count,
		-- or the limit would last a single tick.
		local exhaustedAt = memory.chaseExhaustedAt
		local stale = exhaustedAt ~= nil and (memory.seenSince or now) <= exhaustedAt
		if seen and not stale then
			memory.targetId = seen.targetId
			enter(memory, "Chase", now, seen.position)
			return { reason = "found by sight" }
		elseif heard and clue and not seen then
			enter(memory, "Investigate", now, clue.position)
			return { reason = "noise" }
		elseif now - memory.since >= EchoRules.searchSeconds(memory, config) then
			memory.clue = nil
			memory.targetId = nil
			-- Detection starts from scratch: a target still in view is watched for a full exposure time again.
			memory.seenSince = nil
			memory.seenTargetId = nil
			enter(memory, "Patrol", now, nil)
			return { reason = "search exhausted" }
		end
	elseif state == "Stalk" then
		if seen then
			memory.targetId = seen.targetId
			local watched = now - (memory.seenSince or now)
			if seen.distance <= config.ExposeDistance or watched >= config.StalkExposeSeconds then
				enter(memory, "Chase", now, seen.position)
				return { reason = "target exposed" }
			end
		elseif heard and clue then
			enter(memory, "Chase", now, clue.position)
			return { reason = "target made noise" }
		elseif now - math.max(memory.since, memory.lastSeenAt or memory.since) >= config.LoseSightSeconds then
			enter(memory, "Search", now, if clue then clue.position else nil)
			return { reason = "lost sight" }
		end
	elseif state == "Chase" then
		if now - memory.since >= config.ChaseMaxSeconds then
			-- The limit is checked first, so it wins any tie on its own tick: a chase that is out of time starts no
			-- attack, and a path blocked on that tick does not turn it into an ordinary blocked chase, which the
			-- sighting it already has would restart. With no route, the search is centred where the creature stands.
			local center = if percept.blocked then percept.at or memory.goal elseif clue then clue.position else nil
			enter(memory, "Search", now, center)
			memory.chaseExhaustedAt = now
			return { reason = "chase timed out" }
		elseif seen and seen.distance <= config.AttackRange then
			memory.targetId = seen.targetId
			enter(memory, "Attack", now, nil)
			return { reason = "in range" }
		elseif percept.blocked then
			enter(memory, "Search", now, percept.at or memory.goal)
			return { reason = "path blocked" }
		elseif sightAge >= config.LoseSightSeconds and now - memory.since >= config.LoseSightSeconds then
			enter(memory, "Search", now, if clue then clue.position else nil)
			return { reason = "lost trail" }
		elseif clue then
			if seen then
				memory.targetId = seen.targetId
			end
			memory.goal = clue.position -- the freshest clue, which is live only while the target is in sight
		end
	elseif state == "Attack" then
		if now - memory.since >= config.AttackWindupSeconds then
			local targetId = memory.targetId
			local hit = seen ~= nil and seen.targetId == targetId and seen.distance <= config.AttackRange
			enter(memory, "Cooldown", now, nil)
			return {
				reason = if hit then "attack landed" else "attack missed",
				attack = if targetId then { targetId = targetId, hit = hit } else nil,
			}
		end
	elseif state == "Cooldown" then
		if now - memory.since >= config.CooldownSeconds then
			if clue and now - clue.at <= config.ClueMaxAgeSeconds then
				enter(memory, "Search", now, clue.position)
				return { reason = "recovered, clue still fresh" }
			end
			memory.clue = nil
			memory.targetId = nil
			enter(memory, "Patrol", now, nil)
			return { reason = "recovered, no fresh clue" }
		end
	end
	return {}
end

return table.freeze(EchoRules)
