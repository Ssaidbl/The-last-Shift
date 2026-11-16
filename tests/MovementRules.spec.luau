--!strict

-- Checks the movement rules (Logic/MovementRules): one base speed times the modifiers that apply, with nothing
-- saved to restore. Run it in Roblox Studio in Edit mode (command bar or MCP execute_luau). It prints and returns
-- PASS or FAIL.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = require(ReplicatedStorage:WaitForChild("Shared")) :: any
local Server = ServerScriptService:WaitForChild("Server")
local MovementRules = require(Server.Logic.MovementRules) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local BASE = Shared.GameConfig.WalkSpeed
local CARRY = Shared.GameConfig.SampleCarrierSpeedMultiplier
check("the base speed is configured", BASE == 16)
check("the carrier multiplier slows without stopping", CARRY > 0 and CARRY < 1)

local modifiers: { [string]: number } = {}
check("no modifier: the base speed", MovementRules.speed(BASE, modifiers) == BASE)

MovementRules.set(modifiers, "carry", CARRY)
check("carrying the sample slows the carrier", near(MovementRules.speed(BASE, modifiers), BASE * CARRY))
MovementRules.set(modifiers, "carry", nil)
check("delivering it gives the base speed back, exactly", MovementRules.speed(BASE, modifiers) == BASE)

-- The case two owners of WalkSpeed got wrong: downed while carrying, then released in either order.
for _, order in { { "carry", "downed" }, { "downed", "carry" } } do
	local both: { [string]: number } = {}
	MovementRules.set(both, "carry", CARRY)
	MovementRules.set(both, "downed", 0)
	check(`downed while carrying does not move (released {order[1]} first)`, MovementRules.speed(BASE, both) == 0)
	MovementRules.set(both, order[1], nil)
	local middle = MovementRules.speed(BASE, both)
	check(
		`after releasing {order[1]} only the other modifier is left`,
		if order[1] == "carry" then middle == 0 else near(middle, BASE * CARRY)
	)
	MovementRules.set(both, order[2], nil)
	check(
		`after releasing both the speed is the base one (released {order[1]} first)`,
		MovementRules.speed(BASE, both) == BASE
	)
end

-- Setting the same modifier twice does not stack, and removing one that is not there changes nothing.
local repeated: { [string]: number } = {}
MovementRules.set(repeated, "carry", CARRY)
MovementRules.set(repeated, "carry", CARRY)
check("the same modifier set twice counts once", near(MovementRules.speed(BASE, repeated), BASE * CARRY))
MovementRules.set(repeated, "downed", nil)
check("removing an absent modifier changes nothing", near(MovementRules.speed(BASE, repeated), BASE * CARRY))
MovementRules.set(repeated, "carry", 0.5)
check("setting a modifier again replaces its value", near(MovementRules.speed(BASE, repeated), BASE * 0.5))

check("a negative multiplier is refused", not pcall(MovementRules.set, {}, "x", -1))
check("a multiplier that is not a number is refused", not pcall(MovementRules.set, {}, "x", 0 / 0))
check("an infinite multiplier is refused", not pcall(MovementRules.set, {}, "x", math.huge))
check("a negative infinite multiplier is refused", not pcall(MovementRules.set, {}, "x", -math.huge))
local refused: { [string]: number } = { downed = 0 }
pcall(MovementRules.set, refused, "x", math.huge)
check(
	"a refused multiplier leaves the modifiers as they were, and the speed a number",
	refused.x == nil and MovementRules.speed(BASE, refused) == 0
)
check("a multiplier of 0 is accepted", pcall(MovementRules.set, {}, "x", 0))

-- Sprint and stamina (GDD section 5, "Movimiento, sprint y conductos").
local Config = Shared.GameConfig
local SPRINT = Config.SprintSpeedMultiplier
local sprintModifiers: { [string]: number } = {}
MovementRules.set(sprintModifiers, "sprint", SPRINT)
check("sprinting is faster than walking", MovementRules.speed(BASE, sprintModifiers) > BASE)
MovementRules.set(sprintModifiers, "carry", CARRY)
check(
	"the carrier sprints with the same 30 % penalty",
	near(MovementRules.speed(BASE, sprintModifiers), BASE * SPRINT * CARRY)
)
check("a carrier who sprints is faster than a carrier who walks", BASE * SPRINT * CARRY > BASE * CARRY)
MovementRules.set(sprintModifiers, "downed", 0)
check("a downed sprinter does not move", MovementRules.speed(BASE, sprintModifiers) == 0)

local TICK = 0.1
local function run(stamina: any, seconds: number, wants: boolean, moving: boolean): number
	local sprintedFor = 0
	for _ = 1, math.round(seconds / TICK) do
		if MovementRules.stepStamina(stamina, wants, moving, TICK, Config) then
			sprintedFor += TICK
		end
	end
	return sprintedFor
end
local stamina = MovementRules.newStamina(Config)
check("stamina starts full", stamina.value == Config.StaminaMax and not stamina.exhausted)
check("standing still while asking to sprint does not sprint", run(stamina, 2, true, false) == 0)
check("and does not drain", stamina.value == Config.StaminaMax)
check("moving without asking does not sprint", run(stamina, 2, false, true) == 0)

local fullSprint = Config.StaminaMax / Config.StaminaDrainPerSecond
local sprinted = run(stamina, fullSprint, true, true)
check("a full bar gives the configured seconds of sprint", near(sprinted, fullSprint))
check("running dry exhausts", stamina.exhausted and stamina.value == 0)
check("an exhausted player who keeps asking does not sprint", run(stamina, 0.9, true, true) == 0)
stamina = MovementRules.newStamina(Config)
check(
	"asking for longer than the bar lasts gives no extra sprint before the threshold is back",
	near(run(stamina, fullSprint + 3, true, true), fullSprint)
)

-- Regeneration: nothing during the rest delay, then up to the resume threshold before sprinting again.
stamina = MovementRules.newStamina(Config)
run(stamina, fullSprint, true, true)
run(stamina, Config.StaminaRegenDelaySeconds - TICK, false, false)
check("nothing comes back during the rest delay", stamina.value == 0)
local toThreshold = Config.StaminaResumeThreshold / Config.StaminaRegenPerSecond
run(stamina, toThreshold - 2 * TICK, false, false)
check("still exhausted just below the resume threshold", stamina.exhausted)
run(stamina, 4 * TICK, false, false)
check("no longer exhausted once the threshold is back", not stamina.exhausted)
check("and can sprint again", run(stamina, 0.5, true, true) > 0)
stamina = MovementRules.newStamina(Config)
run(stamina, 1, true, true)
run(stamina, 60, false, false)
check("stamina never exceeds its maximum", stamina.value == Config.StaminaMax)

-- Asking for sprint while exhausted, still moving, lets the stamina come back: walking is rest.
stamina = MovementRules.newStamina(Config)
run(stamina, fullSprint, true, true)
run(stamina, Config.StaminaRegenDelaySeconds + toThreshold + 1, true, true)
check("holding sprint while exhausted does not block the recovery forever", stamina.value > 0)

local result = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] MovementRules.spec {result}`)
return result
