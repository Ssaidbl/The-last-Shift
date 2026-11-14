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
memory, now = reach("Stalk")
EchoRules.step(memory, sees(MID, 1), now + 2, Config)
EchoRules.step(memory, QUIET, now + 2.1, Config)
EchoRules.step(memory, sees(MID, 1), now + 2.2, Config)
EchoRules.step(memory, sees(MID, 1), now + Config.StalkExposeSeconds + EDGE, Config)
check("a broken sighting restarts the exposure time for the same player", memory.state == "Stalk")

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
check(
	"losing the target and seeing it again restarts the chase",
	memory.state == "Chase" and result.reason == "found by sight"
)

memory, now = exhaustedChase()
EchoRules.step(memory, sees(MID, 1), now + 1, Config)
result = EchoRules.step(memory, sees(MID, 9), now + 1.1, Config)
check("another player coming into view restarts the chase", memory.state == "Chase" and memory.targetId == 9)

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
result = EchoRules.step(memory, sees(MID, 1), now + 3.2, Config)
check("until the target is lost and seen again", memory.state == "Chase" and result.reason == "found by sight")

memory = reach("Chase")
local limitChaseStart = memory.since
for second = 1, Config.ChaseMaxSeconds - 2 do
	EchoRules.step(memory, sees(MID, 1), limitChaseStart + second, Config)
end
result = EchoRules.step(memory, blockedSeeing(MID), limitChaseStart + Config.ChaseMaxSeconds - 1, Config)
check(
	"a path blocked one second before the limit is an ordinary blocked chase",
	memory.state == "Search" and result.reason == "path blocked" and memory.goal == THERE
)
result = EchoRules.step(memory, sees(MID, 1), limitChaseStart + Config.ChaseMaxSeconds - 0.9, Config)
check(
	"and the target still in view is chased again at once",
	memory.state == "Chase" and result.reason == "found by sight"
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
