--!strict

-- El Eco decision rules (GDD v1.2 section 6, ARCHITECTURE section 8) with no Roblox instances, so
-- tests/EchoRules.spec.luau can check them without a creature. The runtime feeds server-confirmed percepts in and
-- moves the creature toward `memory.goal`; nothing here reads a live player position.

export type State = "Patrol" | "Investigate" | "Search" | "Stalk" | "Chase" | "Attack" | "Cooldown"

export type Config = {
	ExposeDistance: number,
	StalkExposeSeconds: number,
	SightGraceSeconds: number,
	LoseSightSeconds: number,
	InvestigateLingerSeconds: number,
	SearchSeconds: number,
	SearchSecondsPerNoise: number,
	NoiseMemoryCap: number,
	ChaseMaxSeconds: number,
	AttackRange: number,
	AttackVerticalReach: number,
	AttackWindupSeconds: number,
	CooldownSeconds: number,
	ClueMaxAgeSeconds: number,
}

-- One target the sensors confirmed: it already passed the server's view cone and line of sight.
-- `distance` is on the floor plane; `vertical` is how far above or below the creature's floor the target stands.
export type Sighting = { targetId: number, position: Vector3, distance: number, vertical: number? }

-- What the sensors confirmed since the last step.
export type Percept = {
	seen: Sighting?, -- the closest target in view
	visible: { Sighting }?, -- every target in view; nil means only `seen`
	heard: { position: Vector3 }?,
	arrived: boolean, -- the creature reached `memory.goal`
	blocked: boolean, -- no path leads to `memory.goal`
	at: Vector3?, -- where the creature stands: the fallback search centre when the goal cannot be reached
}

-- Last known position: where a clue pointed and when, never a live position.
export type Clue = { kind: "sight" | "noise", position: Vector3, at: number }

-- How long one target has been watched. `since` is when this sighting began; a gap in view no longer than
-- SightGraceSeconds does not end it, and the time out of view is never counted.
export type Exposure = { since: number, seconds: number, lastSeenAt: number, missed: boolean }

-- Everything El Eco remembers. It lives for one expedition: `EchoRules.new` starts it empty.
export type Memory = {
	state: State,
	since: number,
	goal: Vector3?, -- nil: Patrol follows its route; Stalk, Attack and Cooldown hold position
	clue: Clue?,
	targetId: number?,
	lastSeenAt: number?,
	exposure: { [number]: Exposure }, -- per target seen this expedition; bounded by the party size
	chaseExhaustedAt: number?, -- set while searching after a chase hit its time limit
	blockedChase: { since: number, at: number }?, -- set while searching after a chase lost its route
	arrivedAt: number?,
	noiseCount: number, -- bounded; only lengthens searches
}

export type StepResult = {
	reason: string?, -- set when the state changed, for the transition log
	attack: { targetId: number, hit: boolean }?, -- set when a wind-up ends
}

local EchoRules = {}

function EchoRules.new(now: number): Memory
	return { state = "Patrol", since = now, noiseCount = 0, exposure = {} }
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
	memory.blockedChase = nil
end

-- Updates how long each target has been watched. A target counts time only while it is in view on consecutive
-- steps; a gap of up to SightGraceSeconds keeps what it had (a blink at a corner does not start over), a longer
-- one forgets it. Nothing here knows where a target is while it is out of view.
local function watch(memory: Memory, visible: { Sighting }, now: number, config: Config)
	local inView: { [number]: boolean } = {}
	for _, sighting in visible do
		inView[sighting.targetId] = true
		local entry = memory.exposure[sighting.targetId]
		if entry and entry.missed and now - entry.lastSeenAt > config.SightGraceSeconds then
			entry = nil
		end
		if not entry then
			entry = { since = now, seconds = 0, lastSeenAt = now, missed = false }
			memory.exposure[sighting.targetId] = entry
		elseif not entry.missed then
			entry.seconds += now - entry.lastSeenAt
		end
		entry.lastSeenAt = now
		entry.missed = false
	end
	for targetId, entry in memory.exposure do
		if not inView[targetId] then
			entry.missed = true -- whether the gap was within the grace is decided when the target is seen again
		end
	end
end

-- The closest sighting that `accepts` lets through.
local function closest(visible: { Sighting }, accepts: (Sighting) -> boolean): Sighting?
	local best: Sighting? = nil
	for _, sighting in visible do
		if accepts(sighting) and (not best or sighting.distance < best.distance) then
			best = sighting
		end
	end
	return best
end

-- Advances the state machine by one tick. Mutates and returns nothing but the outcome of this step.
function EchoRules.step(memory: Memory, percept: Percept, now: number, config: Config): StepResult
	local seen, heard = percept.seen, percept.heard
	local visible: { Sighting } = percept.visible or (if seen then { seen } else {})
	watch(memory, visible, now, config)

	local function withinReach(sighting: Sighting): boolean
		return sighting.distance <= config.AttackRange and (sighting.vertical or 0) <= config.AttackVerticalReach
	end
	-- The target of a wind-up stays the target: somebody else coming closer does not take its place.
	local locked: Sighting? = nil
	if memory.state == "Attack" then
		locked = closest(visible, function(sighting: Sighting): boolean
			return sighting.targetId == memory.targetId
		end)
	end

	if seen then
		local focus = locked or seen
		memory.clue = { kind = "sight", position = focus.position, at = now }
		memory.lastSeenAt = now
	elseif heard then
		memory.clue = { kind = "noise", position = heard.position, at = now }
		memory.noiseCount = math.min(memory.noiseCount + 1, config.NoiseMemoryCap)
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
		-- lost (for longer than the grace) and found again, or another player came into view. The sighting it
		-- already had does not count, or the limit would last a single tick.
		local exhaustedAt = memory.chaseExhaustedAt
		local found = closest(visible, function(sighting: Sighting): boolean
			local entry = memory.exposure[sighting.targetId]
			return not (exhaustedAt and entry and entry.since <= exhaustedAt)
		end)
		if found then
			-- A chase that only lost its route keeps its clock when the same sighting brings it back, so
			-- bouncing between a blocked route and a target still in view cannot outlast the chase limit.
			local interrupted = memory.blockedChase
			local entry = memory.exposure[found.targetId]
			memory.targetId = found.targetId
			enter(memory, "Chase", now, found.position)
			if interrupted and entry and entry.since <= interrupted.at then
				memory.since = interrupted.since
			end
			return { reason = "found by sight" }
		elseif heard and clue and not seen then
			enter(memory, "Investigate", now, clue.position)
			return { reason = "noise" }
		elseif now - memory.since >= EchoRules.searchSeconds(memory, config) then
			memory.clue = nil
			memory.targetId = nil
			-- Detection starts from scratch: a target still in view is watched for a full exposure time again.
			memory.exposure = {}
			enter(memory, "Patrol", now, nil)
			return { reason = "search exhausted" }
		end
	elseif state == "Stalk" then
		if seen then
			-- Exposed: close enough, or watched long enough. Each target has its own watch time.
			local exposed = closest(visible, function(sighting: Sighting): boolean
				local entry = memory.exposure[sighting.targetId]
				return sighting.distance <= config.ExposeDistance
					or (entry ~= nil and entry.seconds >= config.StalkExposeSeconds)
			end)
			if exposed then
				memory.targetId = exposed.targetId
				enter(memory, "Chase", now, exposed.position)
				return { reason = "target exposed" }
			end
			memory.targetId = seen.targetId
		elseif heard and clue then
			enter(memory, "Chase", now, clue.position)
			return { reason = "target made noise" }
		elseif now - math.max(memory.since, memory.lastSeenAt or memory.since) >= config.LoseSightSeconds then
			enter(memory, "Search", now, if clue then clue.position else nil)
			return { reason = "lost sight" }
		end
	elseif state == "Chase" then
		local reachable = closest(visible, withinReach)
		if now - memory.since >= config.ChaseMaxSeconds then
			-- The limit is checked first, so it wins any tie on its own tick: a chase that is out of time starts no
			-- attack, and a path blocked on that tick does not turn it into an ordinary blocked chase, which the
			-- sighting it already has would restart. With no route, the search is centred where the creature stands.
			local center = if percept.blocked then percept.at or memory.goal elseif clue then clue.position else nil
			enter(memory, "Search", now, center)
			memory.chaseExhaustedAt = now
			return { reason = "chase timed out" }
		elseif reachable then
			memory.targetId = reachable.targetId
			enter(memory, "Attack", now, nil)
			return { reason = "in range" }
		elseif percept.blocked and not seen then
			-- No route and nothing in view: search from where it stands. The chase clock is kept in case the
			-- same sighting comes back.
			local since = memory.since
			enter(memory, "Search", now, percept.at or memory.goal)
			memory.blockedChase = { since = since, at = now }
			return { reason = "path blocked" }
		elseif sightAge >= config.LoseSightSeconds and now - memory.since >= config.LoseSightSeconds then
			enter(memory, "Search", now, if clue then clue.position else nil)
			return { reason = "lost trail" }
		elseif clue then
			-- This also covers a target in view with no route to it: the chase holds, keeps watching and keeps
			-- its clock, and the runtime asks for a route again only on new evidence or after a pause.
			if seen then
				memory.targetId = seen.targetId
			end
			memory.goal = clue.position -- the freshest clue, which is live only while the target is in sight
		end
	elseif state == "Attack" then
		if now - memory.since >= config.AttackWindupSeconds then
			local targetId = memory.targetId
			local hit = locked ~= nil and withinReach(locked)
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
