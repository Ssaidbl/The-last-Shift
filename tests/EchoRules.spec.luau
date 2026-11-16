--!strict

-- Checks for El Eco's decision rules (GDD v1.2 section 6, ARCHITECTURE section 8 fairness invariants).
-- There is no local Luau runtime, so run this in Roblox Studio after a Rojo sync or build: paste it into the
-- command bar (or MCP execute_luau, Edit mode). It prints and returns PASS or FAIL.

local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local EchoRules = require(Server.Logic.EchoRules) :: any
local Config = require(Server.Config.EchoConfig) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end

-- Steps meant to land on a threshold go a hair past it, so float rounding cannot leave them short.
local EDGE = 0.01
local QUIET = { arrived = false, blocked = false }
local HERE = Vector3.new(10, 0, 0)
local THERE = Vector3.new(40, 0, 0)
local function sees(distance: number, targetId: number?, position: Vector3?): any
	return {
		seen = { targetId = targetId or 1, position = position or HERE, distance = distance },
		arrived = false,
		blocked = false,
	}
end
local function hears(position: Vector3): any
	return { heard = { position = position }, arrived = false, blocked = false }
end
local FAR = Config.ExposeDistance + 20 -- in sight, not yet exposed

-- Drives a fresh memory to the requested state through legal transitions only.
local function reach(state: string): (any, number)
	local memory = EchoRules.new(0)
	local now = 0
	if state == "Patrol" then
		return memory, now
	end
	EchoRules.step(memory, hears(HERE), now, Config)
	if state == "Investigate" then
		return memory, now
	end
	if state == "Search" then
		EchoRules.step(memory, { arrived = true, blocked = false }, now, Config)
		now += Config.InvestigateLingerSeconds + EDGE
		EchoRules.step(memory, { arrived = true, blocked = false }, now, Config)
		return memory, now
	end
	EchoRules.step(memory, sees(FAR), now, Config)
	if state == "Stalk" then
		return memory, now
	end
	now += 1
	EchoRules.step(memory, sees(Config.ExposeDistance), now, Config)
	if state == "Chase" then
		return memory, now
	end
	now += 1
	EchoRules.step(memory, sees(Config.AttackRange), now, Config)
	if state == "Attack" then
		return memory, now
	end
	now += Config.AttackWindupSeconds + EDGE
	EchoRules.step(memory, sees(Config.AttackRange), now, Config)
	return memory, now -- Cooldown
end
for _, state in { "Patrol", "Investigate", "Search", "Stalk", "Chase", "Attack", "Cooldown" } do
	check(`reach {state}`, (reach(state)).state == state)
end

-- Invariant 1: no clue, no investigation. A quiet patrol stays a patrol and keeps no target.
local memory, now = reach("Patrol")
for second = 1, 120 do
	EchoRules.step(memory, QUIET, second, Config)
end
check("patrol without stimuli never leaves Patrol", memory.state == "Patrol")
check("patrol without stimuli has no clue, goal or target", not memory.clue and not memory.goal and not memory.targetId)

-- Noise: Patrol -> Investigate at the noise, then Search once the spot proves empty, then back to Patrol.
memory = EchoRules.new(0)
local result = EchoRules.step(memory, hears(HERE), 0, Config)
check("noise sends Patrol to Investigate", memory.state == "Investigate" and result.reason == "noise")
check("investigation heads for the noise position", memory.goal == HERE)
EchoRules.step(memory, hears(THERE), 1, Config)
check("a newer noise retargets the investigation", memory.state == "Investigate" and memory.goal == THERE)
EchoRules.step(memory, { arrived = true, blocked = false }, 2, Config)
check("arriving does not end the investigation at once", memory.state == "Investigate")
result = EchoRules.step(memory, { arrived = true, blocked = false }, 2 + Config.InvestigateLingerSeconds + EDGE, Config)
check("an unconfirmed clue widens into Search", memory.state == "Search" and result.reason == "clue not confirmed")
check("search stays around the last clue", memory.goal == THERE)
local searchStart = memory.since
local searchLength = EchoRules.searchSeconds(memory, Config)
EchoRules.step(memory, QUIET, searchStart + searchLength - 0.1, Config)
check("search holds until its time runs out", memory.state == "Search")
result = EchoRules.step(memory, QUIET, searchStart + searchLength + EDGE, Config)
check("search times out back to Patrol", memory.state == "Patrol" and result.reason == "search exhausted")
check("a finished search forgets the clue and the target", not memory.clue and not memory.targetId and not memory.goal)

-- Sight: Investigate -> Stalk on confirmation; exposure by distance or by time -> Chase.
memory, now = reach("Investigate")
result = EchoRules.step(memory, sees(FAR, 7), now, Config)
check("sight confirms the clue and starts Stalk", memory.state == "Stalk" and memory.targetId == 7)
check("stalking holds position instead of approaching", memory.goal == nil)
EchoRules.step(memory, sees(FAR, 7), now + Config.StalkExposeSeconds - 0.1, Config)
check("a distant, briefly seen target is only stalked", memory.state == "Stalk")
result = EchoRules.step(memory, sees(FAR, 7), now + Config.StalkExposeSeconds + EDGE, Config)
check("staying in sight too long exposes the target", memory.state == "Chase" and result.reason == "target exposed")
memory, now = reach("Stalk")
EchoRules.step(memory, sees(Config.ExposeDistance, 7), now + 0.5, Config)
check("coming close exposes the target", memory.state == "Chase")
memory, now = reach("Stalk")
result = EchoRules.step(memory, hears(THERE), now + 1, Config)
check("noise while stalked starts Chase", memory.state == "Chase" and result.reason == "target made noise")
check("that chase heads for the noise, not the player", memory.goal == THERE)
memory, now = reach("Stalk")
EchoRules.step(memory, QUIET, now + Config.LoseSightSeconds - 0.1, Config)
check("stalk tolerates a short loss of sight", memory.state == "Stalk")
result = EchoRules.step(memory, QUIET, now + Config.LoseSightSeconds + EDGE, Config)
check("stalk without sight falls back to Search", memory.state == "Search" and result.reason == "lost sight")

-- Invariants 2 and 5: Chase follows the last confirmed position, then gives up.
memory, now = reach("Chase")
local lastKnown = Vector3.new(25, 0, 5)
EchoRules.step(memory, sees(FAR, 1, lastKnown), now + 1, Config)
check("chase follows the target while it is in sight", memory.goal == lastKnown)
EchoRules.step(memory, QUIET, now + 2, Config)
check("out of sight, the goal stays at the last known position", memory.goal == lastKnown)
result = EchoRules.step(memory, QUIET, now + 1 + Config.LoseSightSeconds + EDGE, Config)
check("a lost trail ends the chase in Search", memory.state == "Search" and result.reason == "lost trail")
check("the search starts where the target was last seen", memory.goal == lastKnown)
memory, now = reach("Chase")
local chaseStart = memory.since
for second = 1, Config.ChaseMaxSeconds - 1 do
	EchoRules.step(memory, sees(FAR), chaseStart + second, Config)
end
check("chase continues while the target stays visible", memory.state == "Chase")
result = EchoRules.step(memory, sees(FAR), chaseStart + Config.ChaseMaxSeconds + EDGE, Config)
check("chase cannot lock on forever", memory.state == "Search" and result.reason == "chase timed out")

-- Blocked paths never leave the creature stuck in Investigate or Chase.
memory, now = reach("Investigate")
result = EchoRules.step(memory, { arrived = false, blocked = true, at = THERE }, now + 1, Config)
check("a blocked investigation falls back to Search", memory.state == "Search" and result.reason == "path blocked")
check("that search centres on where the creature stands, not on the unreachable spot", memory.goal == THERE)
memory, now = reach("Chase")
result = EchoRules.step(memory, { arrived = false, blocked = true, at = THERE }, now + 1, Config)
check("a blocked chase falls back to Search", memory.state == "Search" and result.reason == "path blocked")
check("a blocked chase also searches around where the creature stands", memory.goal == THERE)

-- Invariant 4: attacks have a wind-up the target can answer, then a recovery.
memory, now = reach("Attack")
check("attack stands still during the wind-up", memory.goal == nil)
result = EchoRules.step(memory, sees(Config.AttackRange), now + Config.AttackWindupSeconds - 0.1, Config)
check("nothing lands before the wind-up ends", memory.state == "Attack" and result.attack == nil)
result = EchoRules.step(memory, sees(Config.AttackRange), now + Config.AttackWindupSeconds + EDGE, Config)
check("a target still in range is hit", memory.state == "Cooldown" and result.attack ~= nil and result.attack.hit)
memory, now = reach("Attack")
result = EchoRules.step(memory, sees(Config.AttackRange + 4), now + Config.AttackWindupSeconds + EDGE, Config)
check("stepping out of range during the wind-up dodges", result.attack ~= nil and not result.attack.hit)
memory, now = reach("Attack")
result = EchoRules.step(memory, QUIET, now + Config.AttackWindupSeconds + EDGE, Config)
check("breaking line of sight during the wind-up dodges", result.attack ~= nil and not result.attack.hit)
memory, now = reach("Attack")
result = EchoRules.step(memory, sees(Config.AttackRange, 99), now + Config.AttackWindupSeconds + EDGE, Config)
check("the hit cannot switch to another player", result.attack ~= nil and not result.attack.hit)

memory, now = reach("Cooldown")
EchoRules.step(memory, sees(1), now + Config.CooldownSeconds - 0.1, Config)
check("no new attack during recovery, even at point blank", memory.state == "Cooldown")
result = EchoRules.step(memory, sees(1), now + Config.CooldownSeconds + EDGE, Config)
check("recovery with a fresh clue resumes in Search", memory.state == "Search")
memory, now = reach("Cooldown")
result = EchoRules.step(memory, QUIET, now + Config.ClueMaxAgeSeconds + Config.CooldownSeconds + EDGE, Config)
check("recovery with a stale clue returns to Patrol", memory.state == "Patrol" and not memory.clue)

-- Search reacts to fresh evidence.
memory, now = reach("Search")
result = EchoRules.step(memory, sees(FAR, 3), now + 1, Config)
check("a sighting during Search starts Chase", memory.state == "Chase" and memory.targetId == 3)
memory, now = reach("Search")
EchoRules.step(memory, hears(THERE), now + 1, Config)
check("a noise during Search starts a new investigation", memory.state == "Investigate" and memory.goal == THERE)

-- The time a target has been watched belongs to that target. Watching player 1 does not expose player 2.
local MID = 35 -- in sight, beyond ExposeDistance
check("the mid distance used below is outside the exposure distance", MID > Config.ExposeDistance)
memory, now = reach("Stalk")
local watchStart = now
for _, offset in { 1, 2, 3, Config.StalkExposeSeconds - 0.1 } do
	EchoRules.step(memory, sees(MID, 1), watchStart + offset, Config)
end
check("player 1 is still only stalked just before the exposure time", memory.state == "Stalk")
local switchAt = watchStart + Config.StalkExposeSeconds + EDGE
EchoRules.step(memory, sees(MID, 2), switchAt, Config)
check("a second player coming into view is not exposed by the time spent on the first", memory.state == "Stalk")
check("the creature now watches the second player", memory.targetId == 2)
EchoRules.step(memory, sees(MID, 2), switchAt + Config.StalkExposeSeconds - 0.1, Config)
check("the second player gets a full exposure time of their own", memory.state == "Stalk")
result = EchoRules.step(memory, sees(MID, 2), switchAt + Config.StalkExposeSeconds + EDGE, Config)
check(
	"the second player is exposed after their own time",
	memory.state == "Chase" and result.reason == "target exposed"
)
memory, now = reach("Stalk")
for _, offset in { 1, 2, 3 } do
	EchoRules.step(memory, sees(MID, 1), now + offset, Config)
end
EchoRules.step(memory, sees(Config.ExposeDistance, 2), now + 3.5, Config)
check("a second player who appears close is still chased at once", memory.state == "Chase" and memory.targetId == 2)
-- 3.5 s watched, a gap longer than the grace, 0.8 s more: kept, that would be over the exposure time.
memory, now = reach("Stalk")
EchoRules.step(memory, sees(MID, 1), now + 3.5, Config)
check("setup: 3.5 s of watching is not yet the exposure time", memory.state == "Stalk")
EchoRules.step(memory, QUIET, now + 3.6, Config)
EchoRules.step(memory, sees(MID, 1), now + 3.6 + Config.SightGraceSeconds + 0.2, Config)
EchoRules.step(memory, sees(MID, 1), now + 3.6 + Config.SightGraceSeconds + 1, Config)
check("a sighting broken for longer than the grace restarts the exposure time", memory.state == "Stalk")

-- A blink shorter than the grace keeps the watch time, and the time out of view is not counted.
memory, now = reach("Stalk")
EchoRules.step(memory, sees(MID, 1), now + 2, Config)
EchoRules.step(memory, QUIET, now + 2.1, Config)
EchoRules.step(memory, sees(MID, 1), now + 2.2, Config)
EchoRules.step(memory, sees(MID, 1), now + Config.StalkExposeSeconds + 0.1, Config)
check("a blink within the grace does not restart it, and the blink itself is not counted", memory.state == "Stalk")
result = EchoRules.step(memory, sees(MID, 1), now + Config.StalkExposeSeconds + 0.2 + EDGE, Config)
check(
	"so the target is exposed once it has really been watched long enough",
	memory.state == "Chase" and result.reason == "target exposed"
)

-- Intermittent sight (the pattern of the playtest audit): 1.2 s in view, 0.25 s hidden, at the runtime's tick.
-- The gaps are shorter than the grace, so the watch time adds up and the chase does start.
local function blink(visibleSeconds: number, hiddenSeconds: number, total: number): (any, number?)
	local blinking, start = reach("Stalk")
	local chasedAt: number? = nil
	local period = visibleSeconds + hiddenSeconds
	for tick = 1, math.round(total / 0.05) do
		local at = tick * 0.05
		local inView = (at % period) < visibleSeconds
		local outcome = EchoRules.step(blinking, if inView then sees(MID, 1) else QUIET, start + at, Config)
		if outcome.reason == "target exposed" and not chasedAt then
			chasedAt = at
		end
	end
	return blinking, chasedAt
end
local _, chasedAt = blink(1.2, 0.25, 8)
check(
	"intermittent sight with short gaps still exposes the target",
	chasedAt ~= nil and chasedAt >= Config.StalkExposeSeconds and chasedAt <= Config.StalkExposeSeconds + 1.5
)
-- A long occlusion each time: the watch time never adds up, however long this goes on.
local occluded, occludedChasedAt = blink(Config.StalkExposeSeconds - 1, Config.SightGraceSeconds + 0.4, 30)
check("sight broken for longer than the grace every time never exposes by time", occludedChasedAt == nil)
check("and the creature is still only stalking", occluded.state == "Stalk")

-- Two players crossing: the nearest one changes, and each keeps a watch time of their own.
local function both(first: any, second: any): any
	local visible = { first, second }
	table.sort(visible, function(a: any, b: any): boolean
		return a.distance < b.distance
	end)
	return { seen = visible[1], visible = visible, arrived = false, blocked = false }
end
local function sighting(targetId: number, distance: number, vertical: number?): any
	return {
		targetId = targetId,
		position = Vector3.new(distance, 0, targetId),
		distance = distance,
		vertical = vertical,
	}
end
memory, now = reach("Stalk")
EchoRules.step(memory, sees(MID, 1), now + 3, Config)
-- Player 2 walks across, closer than player 1, for half a second; player 1 stays in view behind.
EchoRules.step(memory, both(sighting(1, MID), sighting(2, MID - 8)), now + 3.2, Config)
EchoRules.step(memory, both(sighting(1, MID), sighting(2, MID - 8)), now + 3.7, Config)
check("a nearer player crossing does not expose anybody early", memory.state == "Stalk")
result = EchoRules.step(memory, sees(MID, 1), now + Config.StalkExposeSeconds + EDGE, Config)
check(
	"the first player keeps their watch time through the crossing and is the one exposed",
	memory.state == "Chase" and result.reason == "target exposed" and memory.targetId == 1
)
memory, now = reach("Stalk")
EchoRules.step(memory, sees(MID, 1), now + 3, Config)
EchoRules.step(memory, both(sighting(1, MID), sighting(2, MID - 8)), now + 3.2, Config)
result =
	EchoRules.step(memory, both(sighting(1, MID), sighting(2, MID - 8)), now + Config.StalkExposeSeconds + EDGE, Config)
check(
	"with both in view the one watched long enough is chased, not the nearer newcomer",
	memory.state == "Chase" and memory.targetId == 1 and memory.goal == sighting(1, MID).position
)
local crossingAt = now + Config.StalkExposeSeconds + EDGE
EchoRules.step(memory, both(sighting(1, MID), sighting(2, MID - 8)), crossingAt + 0.1, Config)
EchoRules.step(memory, both(sighting(1, MID - 1), sighting(2, MID - 9)), crossingAt + 0.2, Config)
check(
	"and the chase stays on that player on the ticks after, with the newcomer still nearer",
	memory.state == "Chase" and memory.targetId == 1 and memory.goal == sighting(1, MID - 1).position
)
EchoRules.step(memory, both(sighting(1, MID - 1), sighting(2, Config.AttackRange)), crossingAt + 0.3, Config)
check("anybody who gets within reach of a chase is attacked", memory.state == "Attack" and memory.targetId == 2)
memory, now = reach("Chase")
EchoRules.step(memory, sees(MID, 1), now + 0.1, Config)
EchoRules.step(
	memory,
	{ seen = sighting(2, MID), visible = { sighting(2, MID) }, arrived = false, blocked = false },
	now + 0.2,
	Config
)
check(
	"a chase whose target is out of view turns to whoever it sees",
	memory.state == "Chase" and memory.targetId == 2 and memory.goal == sighting(2, MID).position
)

-- Invariant 5: a chase that ran out of time does not start again on the sighting it already had.
-- It resumes only on new evidence: the target is lost and seen again, another player comes into view,
-- or the search runs out and the creature detects from scratch.
-- `atLimit` is what the creature perceives on the tick that reaches the limit; the outcome of that tick is the
-- third result.
local function exhaustedChase(atLimit: any?): (any, number, any)
	local chased = reach("Chase")
	local start = chased.since
	for second = 1, Config.ChaseMaxSeconds - 1 do
		EchoRules.step(chased, sees(MID, 1), start + second, Config)
	end
	local limit = start + Config.ChaseMaxSeconds + EDGE
	return chased, limit, EchoRules.step(chased, atLimit or sees(MID, 1), limit, Config)
end
memory, now = exhaustedChase()
check("the chase limit ends in Search", memory.state == "Search")
local resumed = false
for tick = 1, 30 do
	result = EchoRules.step(memory, sees(MID, 1), now + tick * 0.1, Config)
	if memory.state ~= "Search" or result.attack then
		resumed = true
	end
end
check("the same sighting does not restart the chase for 30 ticks after the limit", not resumed)
for tick = 31, 40 do
	result = EchoRules.step(memory, sees(Config.AttackRange, 1), now + tick * 0.1, Config)
	if memory.state ~= "Search" or result.attack then
		resumed = true
	end
end
check("not even when that target comes within attack range", not resumed)
EchoRules.step(
	memory,
	{ seen = sees(MID, 1).seen, heard = { position = THERE }, arrived = false, blocked = false },
	now + 4.1,
	Config
)
check("a noise does not restart it while the old sighting continues", memory.state == "Search")

memory, now = exhaustedChase()
EchoRules.step(memory, sees(MID, 1), now + 1, Config)
EchoRules.step(memory, QUIET, now + 1.1, Config)
result = EchoRules.step(memory, sees(MID, 1), now + 1.2, Config)
check("a blink within the grace is the same sighting and does not restart the chase", memory.state == "Search")
EchoRules.step(memory, QUIET, now + 1.3, Config)
result = EchoRules.step(memory, sees(MID, 1), now + 1.3 + Config.SightGraceSeconds + 0.2, Config)
check(
	"losing the target for longer than the grace and seeing it again restarts the chase",
	memory.state == "Chase" and result.reason == "found by sight"
)

memory, now = exhaustedChase()
EchoRules.step(memory, sees(MID, 1), now + 1, Config)
result = EchoRules.step(memory, sees(MID, 9), now + 1.1, Config)
check("another player coming into view restarts the chase", memory.state == "Chase" and memory.targetId == 9)

-- The player the limit set aside stays set aside while somebody else is chased: nearer, or even within reach.
memory, now = exhaustedChase()
EchoRules.step(memory, both(sighting(1, 10), sighting(9, MID)), now + 0.1, Config)
check(
	"with the old target still in view, a newcomer is the one chased",
	memory.state == "Chase" and memory.targetId == 9
)
result = EchoRules.step(memory, both(sighting(1, 10), sighting(9, MID)), now + 0.2, Config)
check(
	"and that chase does not drift to the nearer old target",
	memory.state == "Chase" and memory.targetId == 9 and memory.goal == sighting(9, MID).position
)
result = EchoRules.step(memory, both(sighting(1, Config.AttackRange - 1), sighting(9, MID)), now + 0.3, Config)
check("nor attack it when it comes within reach", memory.state == "Chase" and memory.targetId == 9)

-- A noise looked into in between is not a way round the limit either. The target is hidden for one tick, in
-- which a noise is heard, and is back within the grace: still the sighting the chase already had.
memory, now = exhaustedChase()
local rest = EchoRules.searchSeconds(memory, Config)
EchoRules.step(memory, hears(THERE), now + 0.1, Config)
check("a noise heard with the old target hidden for a tick is looked into", memory.state == "Investigate")
local restarted = false
for tick = 2, 40 do
	EchoRules.step(memory, sees(if tick > 30 then Config.AttackRange else MID, 1), now + tick * 0.1, Config)
	if memory.state ~= "Investigate" then
		restarted = true
	end
end
check("the old sighting, back within the grace, does not restart the chase through that investigation", not restarted)
EchoRules.step(memory, sees(MID, 1), now + rest - 0.1, Config)
check("for as long as a search would have lasted", memory.state == "Investigate")
EchoRules.step(memory, sees(MID, 1), now + rest + EDGE, Config)
check("after that rest the target is detected again from scratch", memory.state == "Stalk")
EchoRules.step(memory, sees(MID, 1), now + rest + Config.StalkExposeSeconds - 0.1, Config)
check("with a full exposure time of its own", memory.state == "Stalk")
result = EchoRules.step(memory, sees(MID, 1), now + rest + EDGE + Config.StalkExposeSeconds + EDGE, Config)
check(
	"and the chase that follows has a clock of its own",
	memory.state == "Chase" and result.reason == "target exposed" and memory.since > now + rest
)
-- Noises cannot stretch that rest: it ends when it was due, wherever the creature is by then.
memory, now = exhaustedChase()
rest = EchoRules.searchSeconds(memory, Config)
for second = 1, math.floor(rest) - 1 do
	EchoRules.step(memory, sees(MID, 1), now + second - 0.1, Config)
	EchoRules.step(memory, hears(THERE), now + second, Config) -- hidden and noisy for a tick
	EchoRules.step(memory, sees(MID, 1), now + second + 0.3, Config) -- back within the grace
end
check("a target that keeps making noise is still left alone during the rest", memory.state == "Investigate")
EchoRules.step(memory, sees(MID, 1), now + rest + EDGE, Config)
check("and is not left alone any longer than that", memory.state == "Stalk")

memory, now = exhaustedChase()
local searchEnds = memory.since + EchoRules.searchSeconds(memory, Config) + EDGE
for second = 1, math.ceil(EchoRules.searchSeconds(memory, Config)) - 1 do
	EchoRules.step(memory, sees(MID, 1), now + second, Config)
end
result = EchoRules.step(memory, sees(MID, 1), searchEnds, Config)
check(
	"the search still runs out with the target in view",
	memory.state == "Patrol" and result.reason == "search exhausted"
)
EchoRules.step(memory, sees(MID, 1), searchEnds + 0.1, Config)
check("detection then starts from scratch", memory.state == "Investigate")
EchoRules.step(memory, sees(MID, 1), searchEnds + 0.2, Config)
check("and goes through Stalk again", memory.state == "Stalk")
EchoRules.step(memory, sees(MID, 1), searchEnds + Config.StalkExposeSeconds - 0.2, Config)
check("with a full exposure time before any new chase", memory.state == "Stalk")
result = EchoRules.step(memory, sees(MID, 1), searchEnds + 0.1 + Config.StalkExposeSeconds + EDGE, Config)
check("after which the chase may start again", memory.state == "Chase" and result.reason == "target exposed")

memory, now = reach("Chase")
EchoRules.step(memory, QUIET, now + Config.LoseSightSeconds + EDGE, Config)
check("a lost trail still ends in Search", memory.state == "Search")
EchoRules.step(memory, sees(MID, 1), now + Config.LoseSightSeconds + 1, Config)
check("and a sighting after a lost trail restarts the chase at once", memory.state == "Chase")

-- The limit wins any tie on the tick that reaches it: a path that is blocked, or a target that is in range, on
-- that very tick does not hide that the chase ran out of time. One tick earlier both behave as they always did.
local function blockedSeeing(distance: number): any
	local percept = sees(distance, 1)
	percept.blocked = true
	percept.at = THERE
	return percept
end
local function staysInSearch(from: number, distance: number): boolean
	for tick = 1, 30 do
		local outcome = EchoRules.step(memory, sees(distance, 1), from + tick * 0.1, Config)
		if memory.state ~= "Search" or outcome.attack then
			return false
		end
	end
	return true
end
memory, now, result = exhaustedChase(blockedSeeing(MID))
check(
	"a path blocked on the tick of the limit still ends as a timed-out chase",
	memory.state == "Search" and result.reason == "chase timed out"
)
check("with no route, that search is centred where the creature stands", memory.goal == THERE)
check("and the sighting it already had does not restart the chase", staysInSearch(now, MID))
EchoRules.step(memory, QUIET, now + 3.1, Config)
result = EchoRules.step(memory, sees(MID, 1), now + 3.1 + Config.SightGraceSeconds + 0.2, Config)
check("until the target is lost and seen again", memory.state == "Chase" and result.reason == "found by sight")

memory = reach("Chase")
local limitChaseStart = memory.since
for second = 1, Config.ChaseMaxSeconds - 2 do
	EchoRules.step(memory, sees(MID, 1), limitChaseStart + second, Config)
end
local movedTo = Vector3.new(33, 0, 3)
local heldPercept = blockedSeeing(MID)
heldPercept.seen.position = movedTo
result = EchoRules.step(memory, heldPercept, limitChaseStart + Config.ChaseMaxSeconds - 1, Config)
check(
	"a path blocked before the limit with the target in view holds the chase",
	memory.state == "Chase" and result.reason == nil and memory.since == limitChaseStart
)
check("and keeps aiming at where the target is seen now", memory.goal == movedTo)
result = EchoRules.step(memory, blockedSeeing(MID), limitChaseStart + Config.ChaseMaxSeconds + EDGE, Config)
check(
	"that held chase still ends at its original limit",
	memory.state == "Search" and result.reason == "chase timed out"
)
check(
	"and the sighting it had does not restart it",
	staysInSearch(limitChaseStart + Config.ChaseMaxSeconds + EDGE, MID)
)

-- The audit's case: a target always in view and never a route. The chase must end once, at its limit, and not
-- bounce between Search and Chase.
local function unreachable(seenOnBlockedTicks: boolean): ({ [string]: number }, number?)
	local trapped = EchoRules.new(0)
	local reasons: { [string]: number } = {}
	local timedOutAt: number? = nil
	local chaseBegan: number? = nil
	for tick = 1, 600 do
		local at = tick * 0.1
		local blockedTick = trapped.state == "Chase" and tick % 5 == 0
		local percept = if blockedTick and not seenOnBlockedTicks
			then { arrived = false, blocked = true }
			else sees(MID, 1)
		percept.blocked = blockedTick
		percept.at = THERE
		local outcome = EchoRules.step(trapped, percept, at, Config)
		if outcome.reason then
			reasons[outcome.reason] = (reasons[outcome.reason] or 0) + 1
			if outcome.reason == "target exposed" then
				chaseBegan = at
			elseif outcome.reason == "chase timed out" and chaseBegan and not timedOutAt then
				timedOutAt = at - chaseBegan
			end
		end
	end
	return reasons, timedOutAt
end
local reasons, timedOutAfter = unreachable(true)
check("a target in view with no route is not bounced between Search and Chase", reasons["path blocked"] == nil)
check(
	"and that chase ends once, at the chase limit",
	reasons["chase timed out"] == 1 and timedOutAfter ~= nil and math.abs(timedOutAfter - Config.ChaseMaxSeconds) < 0.2
)
-- Same, but the target drops out of view exactly on the ticks the route fails: the chase does fall back to
-- Search, the same sighting brings it back, and the clock is the original one.
reasons, timedOutAfter = unreachable(false)
check("when sight flickers on the blocked ticks the chase does fall back to Search", (reasons["path blocked"] or 0) > 0)
check(
	"but the chase limit still ends it at the original time",
	timedOutAfter ~= nil and math.abs(timedOutAfter - Config.ChaseMaxSeconds) < 0.7
)

-- A chase that lost its route and its target starts fresh when somebody new comes into view.
memory = reach("Chase")
local firstChase = memory.since
EchoRules.step(memory, { arrived = false, blocked = true, at = THERE }, firstChase + 6, Config)
check("a blocked chase with nothing in view searches", memory.state == "Search")
EchoRules.step(memory, sees(MID, 5), firstChase + 6.2, Config)
check(
	"a different player seen after that starts a chase with its own clock",
	memory.state == "Chase" and memory.since > firstChase
)

-- The clock of a chase belongs to the sighting it follows: a route that fails and a noise looked into, with the
-- target hidden for two ticks in all, do not buy a new chase limit.
memory = reach("Chase")
firstChase = memory.since
EchoRules.step(memory, sees(MID, 1), firstChase + 5.9, Config)
EchoRules.step(memory, { arrived = false, blocked = true, at = THERE }, firstChase + 6, Config)
check("setup: the route fails with the target hidden for a tick", memory.state == "Search")
EchoRules.step(memory, hears(THERE), firstChase + 6.1, Config)
check("setup: a noise on the next hidden tick is looked into", memory.state == "Investigate")
EchoRules.step(memory, sees(MID, 1), firstChase + 6.2, Config)
EchoRules.step(memory, sees(MID, 1), firstChase + 6.3, Config)
check(
	"the same sighting, chased again after that detour, keeps the clock of the first chase",
	memory.state == "Chase" and memory.since == firstChase
)
result = EchoRules.step(memory, sees(MID, 1), firstChase + Config.ChaseMaxSeconds + EDGE, Config)
check("and runs out when the first chase would have", memory.state == "Search" and result.reason == "chase timed out")

-- A chase that reached an attack is over: the next one starts its own clock.
memory, now = reach("Cooldown")
for half = 1, math.floor(Config.CooldownSeconds / 0.5) - 1 do
	EchoRules.step(memory, sees(MID, 1), now + half * 0.5, Config) -- in view all through the recovery
end
EchoRules.step(memory, sees(MID, 1), now + Config.CooldownSeconds + EDGE, Config)
EchoRules.step(memory, sees(MID, 1), now + Config.CooldownSeconds + 0.2, Config)
check(
	"a chase after an attack and its recovery has a clock of its own, on the same sighting too",
	memory.state == "Chase" and memory.since > now + Config.CooldownSeconds
)

memory, now, result = exhaustedChase(sees(Config.AttackRange, 1))
check(
	"a target in range on the tick of the limit is not attacked: the chase is over",
	memory.state == "Search" and result.reason == "chase timed out" and result.attack == nil
)
check("and staying in range does not start an attack or a chase", staysInSearch(now, Config.AttackRange))

memory = reach("Chase")
limitChaseStart = memory.since
for second = 1, Config.ChaseMaxSeconds - 1 do
	EchoRules.step(memory, sees(MID, 1), limitChaseStart + second, Config)
end
result = EchoRules.step(memory, sees(Config.AttackRange, 1), limitChaseStart + Config.ChaseMaxSeconds - 0.1, Config)
check("a target in range just before the limit is attacked", memory.state == "Attack" and result.reason == "in range")

-- The wind-up keeps its target: a nearer player does not take the hit's place, and does not save the target.
local function visibleNow(list: { any }): any
	table.sort(list, function(a: any, b: any): boolean
		return a.distance < b.distance
	end)
	return { seen = list[1], visible = list, arrived = false, blocked = false }
end
memory, now = reach("Attack")
result = EchoRules.step(
	memory,
	visibleNow({ sighting(1, Config.AttackRange), sighting(2, 2) }),
	now + Config.AttackWindupSeconds + EDGE,
	Config
)
check(
	"a nearer player in view does not cancel the hit on the target still in range",
	result.attack ~= nil and result.attack.hit and result.attack.targetId == 1
)
memory, now = reach("Attack")
result = EchoRules.step(
	memory,
	visibleNow({ sighting(1, Config.AttackRange + 4), sighting(2, 2) }),
	now + Config.AttackWindupSeconds + EDGE,
	Config
)
check(
	"and the hit does not move to that nearer player when the target steps out of range",
	result.attack ~= nil and not result.attack.hit and result.attack.targetId == 1
)
memory, now = reach("Attack")
EchoRules.step(memory, visibleNow({ sighting(1, Config.AttackRange), sighting(2, 2) }), now + 0.5, Config)
check(
	"during the wind-up the creature keeps facing its target, not the nearer player",
	memory.clue.position == sighting(1, Config.AttackRange).position
)
memory, now = reach("Attack")
local facedBefore = memory.clue.position
EchoRules.step(memory, visibleNow({ sighting(2, 2) }), now + 0.5, Config)
check(
	"with its target hidden, the wind-up does not turn to another player in view",
	memory.clue.position == facedBefore
)
result = EchoRules.step(memory, visibleNow({ sighting(2, 2) }), now + Config.AttackWindupSeconds + EDGE, Config)
check(
	"and that wind-up ends as a miss on its own target",
	result.attack ~= nil and not result.attack.hit and result.attack.targetId == 1
)

-- Height: a target above or below the creature's floor is not in reach, however close on the plane.
local HIGH = Config.AttackVerticalReach + 3
memory, now = reach("Chase")
result = EchoRules.step(memory, visibleNow({ sighting(1, 2, HIGH) }), now + 1, Config)
check("a target overhead does not start an attack", memory.state == "Chase" and result.reason == nil)
result = EchoRules.step(memory, visibleNow({ sighting(1, 2, Config.AttackVerticalReach) }), now + 1.1, Config)
check("a target within the vertical reach does", memory.state == "Attack" and result.reason == "in range")
memory, now = reach("Attack")
result = EchoRules.step(memory, visibleNow({ sighting(1, 2, HIGH) }), now + Config.AttackWindupSeconds + EDGE, Config)
check("a target that climbed out of reach during the wind-up is missed", result.attack ~= nil and not result.attack.hit)
memory, now = reach("Chase")
result = EchoRules.step(memory, visibleNow({ sighting(1, 2, HIGH), sighting(2, 4) }), now + 1, Config)
check(
	"with one target overhead and another on the floor, the one on the floor is attacked",
	memory.state == "Attack" and memory.targetId == 2
)

-- Invariant 3: expedition memory is bounded, only lengthens searches, and resets with the expedition.
memory = EchoRules.new(0)
for second = 1, 50 do
	EchoRules.step(memory, hears(HERE), second, Config)
end
check("noise memory is capped", memory.noiseCount == Config.NoiseMemoryCap)
check(
	"remembered noise lengthens the search by a bounded amount",
	EchoRules.searchSeconds(memory, Config)
		== Config.SearchSeconds + Config.SearchSecondsPerNoise * Config.NoiseMemoryCap
)
local fresh = EchoRules.new(100)
check(
	"a new expedition starts with an empty memory",
	fresh.state == "Patrol" and fresh.noiseCount == 0 and not fresh.clue
)
check("a fresh memory searches for the base time", EchoRules.searchSeconds(fresh, Config) == Config.SearchSeconds)

local summary = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] EchoRules.spec {summary}`)
return summary
