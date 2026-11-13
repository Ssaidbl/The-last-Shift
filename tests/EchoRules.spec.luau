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
