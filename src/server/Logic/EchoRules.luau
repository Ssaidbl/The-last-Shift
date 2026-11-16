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

-- What is remembered about one target while it stays in view, or is out of it for no longer than
-- SightGraceSeconds. `seconds` is how long it has been watched; time out of view is never counted.
-- `chasedSince` is when the chase of this sighting began, so a chase that is interrupted and comes back on the
-- same sighting keeps its clock. `spentUntil` is set when a chase runs out of time: until then this sighting is
-- ignored, whatever else happens in between.
export type Exposure = {
	seconds: number,
	lastSeenAt: number,
	missed: boolean,
	chasedSince: number?,
	spentUntil: number?,
}

-- Everything El Eco remembers. It lives for one expedition: `EchoRules.new` starts it empty.
export type Memory = {
	state: State,
	since: number,
	goal: Vector3?, -- nil: Patrol follows its route; Stalk, Attack and Cooldown hold position
	clue: Clue?,
	targetId: number?,
	lastSeenAt: number?,
	exposure: { [number]: Exposure }, -- per target in view or just out of it; bounded by the party size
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
end

-- Updates what is remembered about each target in view. A target counts time only while it is in view on
-- consecutive steps; a gap of up to SightGraceSeconds keeps what it had (a blink at a corner does not start over),
-- a longer one forgets it. A sighting set aside by the chase limit starts from scratch once its rest is over.
-- Nothing here knows where a target is while it is out of view.
local function watch(memory: Memory, visible: { Sighting }, now: number, config: Config)
	local inView: { [number]: boolean } = {}
	for _, sighting in visible do
		inView[sighting.targetId] = true
		local entry: Exposure? = memory.exposure[sighting.targetId]
		if entry then
			local broken = entry.missed and now - entry.lastSeenAt > config.SightGraceSeconds
			local rested = entry.spentUntil ~= nil and now >= entry.spentUntil
			if broken or rested then
				entry = nil
			end
		end
		if entry then
			if not entry.missed then
				entry.seconds += now - entry.lastSeenAt
			end
			entry.lastSeenAt = now
			entry.missed = false
		else
			memory.exposure[sighting.targetId] = { seconds = 0, lastSeenAt = now, missed = false }
		end
	end
	for targetId, entry in memory.exposure do
		if not inView[targetId] then
			if now - entry.lastSeenAt > config.SightGraceSeconds then
				memory.exposure[targetId] = nil
			else
				entry.missed = true
			end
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

local function anyone(_sighting: Sighting): boolean
	return true
end

-- Advances the state machine by one tick. Mutates and returns nothing but the outcome of this step.
function EchoRules.step(memory: Memory, percept: Percept, now: number, config: Config): StepResult
	local sightings: { Sighting } = percept.visible or (if percept.seen then { percept.seen } else {})
	watch(memory, sightings, now, config)
	-- A noise matters only with nobody at all in view.
	local heard = if #sightings == 0 then percept.heard else nil

	-- A sighting set aside by the chase limit is not acted on while its rest lasts: not chased, not attacked, not
	-- a clue. It is still watched, so staying in view does not turn it into a new sighting.
	local visible: { Sighting } = {}
	for _, sighting in sightings do
		local entry = memory.exposure[sighting.targetId]
		if not (entry and entry.spentUntil) then
			table.insert(visible, sighting)
		end
	end
	local function sightingOf(targetId: number?): Sighting?
		return closest(visible, function(sighting: Sighting): boolean
			return sighting.targetId == targetId
		end)
	end
	local function withinReach(sighting: Sighting): boolean
		return sighting.distance <= config.AttackRange and (sighting.vertical or 0) <= config.AttackVerticalReach
	end

	-- Who the creature is paying attention to. A wind-up looks at its target and at nobody else; a chase stays on
	-- its target while it is in view and turns to whoever is nearest only when it is not. Otherwise, the nearest.
	local state = memory.state
	local seen: Sighting? = nil
	if state == "Attack" then
		seen = sightingOf(memory.targetId)
	elseif state == "Chase" then
		seen = sightingOf(memory.targetId) or closest(visible, anyone)
	else
		seen = closest(visible, anyone)
	end

	if seen then
		memory.clue = { kind = "sight", position = seen.position, at = now }
		memory.lastSeenAt = now
	elseif heard then
		memory.clue = { kind = "noise", position = heard.position, at = now }
		memory.noiseCount = math.min(memory.noiseCount + 1, config.NoiseMemoryCap)
	end
	local clue = memory.clue
	local sightAge = if memory.lastSeenAt then now - memory.lastSeenAt else math.huge

	-- Starts a chase. One that was interrupted and comes back on the same sighting (a route that failed, a noise
	-- that was looked into) carries on with the clock it had, so no detour renews the chase limit.
	local function chase(targetId: number?, goal: Vector3?, reason: string): StepResult
		local entry = if targetId then memory.exposure[targetId] else nil
		local began = if entry and entry.chasedSince then entry.chasedSince else now
		memory.targetId = targetId
		enter(memory, "Chase", now, goal)
		memory.since = began
		if entry then
			entry.chasedSince = began
		end
		return { reason = reason }
	end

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
		if now - memory.since >= EchoRules.searchSeconds(memory, config) then
			memory.clue = nil
			memory.targetId = nil
			-- Detection starts from scratch: a target still in view is watched for a full exposure time again.
			memory.exposure = {}
			enter(memory, "Patrol", now, nil)
			return { reason = "search exhausted" }
		elseif seen then
			return chase(seen.targetId, seen.position, "found by sight")
		elseif heard and clue then
			enter(memory, "Investigate", now, clue.position)
			return { reason = "noise" }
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
				return chase(exposed.targetId, exposed.position, "target exposed")
			end
			memory.targetId = seen.targetId
		elseif heard and clue then
			return chase(memory.targetId, clue.position, "target made noise")
		elseif now - math.max(memory.since, memory.lastSeenAt or memory.since) >= config.LoseSightSeconds then
			enter(memory, "Search", now, if clue then clue.position else nil)
			return { reason = "lost sight" }
		end
	elseif state == "Chase" then
		local reachable = closest(visible, withinReach)
		if now - memory.since >= config.ChaseMaxSeconds then
			-- The limit is checked first, so it wins any tie on its own tick: a chase that is out of time starts no
			-- attack. Everybody in view now is set aside for the length of a search: the chase does not start again
			-- on a sighting it already had, by any path. With no route, the search is centred where the creature
			-- stands.
			local rest = now + EchoRules.searchSeconds(memory, config)
			for _, entry in memory.exposure do
				entry.spentUntil = rest
				entry.chasedSince = nil
			end
			local center = if percept.blocked then percept.at or memory.goal elseif clue then clue.position else nil
			enter(memory, "Search", now, center)
			return { reason = "chase timed out" }
		elseif reachable then
			-- The chase reached somebody: whatever is chased after this starts its own clock.
			for _, entry in memory.exposure do
				entry.chasedSince = nil
			end
			memory.targetId = reachable.targetId
			enter(memory, "Attack", now, nil)
			return { reason = "in range" }
		elseif percept.blocked and not seen then
			-- No route and nobody in view: search from where it stands.
			enter(memory, "Search", now, percept.at or memory.goal)
			return { reason = "path blocked" }
		elseif sightAge >= config.LoseSightSeconds and now - memory.since >= config.LoseSightSeconds then
			enter(memory, "Search", now, if clue then clue.position else nil)
			return { reason = "lost trail" }
		elseif clue then
			-- This also covers a target in view with no route to it: the chase holds, keeps watching and keeps
			-- its clock, and the runtime asks for a route again only on new evidence or after a pause.
			if seen then
				memory.targetId = seen.targetId
				local entry = memory.exposure[seen.targetId]
				if entry and not entry.chasedSince then
					entry.chasedSince = memory.since
				end
			end
			memory.goal = clue.position -- the freshest clue, which is live only while the target is in sight
		end
	elseif state == "Attack" then
		if now - memory.since >= config.AttackWindupSeconds then
			local targetId = memory.targetId
			local hit = seen ~= nil and withinReach(seen) -- `seen` is the target of the wind-up, or nobody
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
