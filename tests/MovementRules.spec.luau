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

local result = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] MovementRules.spec {result}`)
return result
