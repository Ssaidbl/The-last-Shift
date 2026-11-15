--!strict

-- Pure movement rules with no Roblox instances, so tests/MovementRules.spec.luau can check them directly.
-- A character's walk speed is one base speed times every modifier that applies to it right now (carrying the
-- sample, being downed, and later sprinting or crawling). Nothing stores a previous speed to restore: removing a
-- modifier always leaves exactly what the remaining ones give.

-- Modifiers of one character, by name. A multiplier of 0 stops it.
export type Modifiers = { [string]: number }

local MovementRules = {}

-- Sets, replaces or (with nil) removes one modifier. Errors on a multiplier that is negative or not finite (NaN
-- or infinity, which times a modifier of 0 would give NaN): that is a programming error, never a player input.
function MovementRules.set(modifiers: Modifiers, key: string, multiplier: number?)
	assert(
		multiplier == nil or (multiplier == multiplier and multiplier >= 0 and multiplier < math.huge),
		`invalid multiplier for {key}`
	)
	modifiers[key] = multiplier
end

function MovementRules.speed(base: number, modifiers: Modifiers): number
	local speed = base
	for _, multiplier in modifiers do
		speed *= multiplier
	end
	return speed
end

return table.freeze(MovementRules)
