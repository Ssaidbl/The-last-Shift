--!strict

-- Pure movement rules with no Roblox instances, so tests/MovementRules.spec.luau can check them directly.
-- A character's walk speed is one base speed times every modifier that applies to it right now (carrying the
-- sample, being downed, and later sprinting or crawling). Nothing stores a previous speed to restore: removing a
-- modifier always leaves exactly what the remaining ones give.

-- Modifiers of one character, by name. A multiplier of 0 stops it.
export type Modifiers = { [string]: number }

-- A character's stamina. `exhausted` is set when it runs dry and cleared once enough is back.
export type Stamina = { value: number, exhausted: boolean, restedFor: number }

export type StaminaConfig = {
	StaminaMax: number,
	StaminaDrainPerSecond: number,
	StaminaRegenPerSecond: number,
	StaminaRegenDelaySeconds: number,
	StaminaResumeThreshold: number,
}

local MovementRules = {}

function MovementRules.newStamina(config: StaminaConfig): Stamina
	return { value = config.StaminaMax, exhausted = false, restedFor = 0 }
end

-- Advances the stamina by `dt` seconds and returns whether the character sprints during this step.
-- `wants`: the player asks to sprint and the server lets them (phase, state). `moving`: the server saw them move.
-- Sprinting drains; anything else, after a short rest, regenerates. Running dry stops the sprint until the
-- resume threshold is back, however long the player keeps asking.
function MovementRules.stepStamina(
	stamina: Stamina,
	wants: boolean,
	moving: boolean,
	dt: number,
	config: StaminaConfig
): boolean
	local sprinting = wants and moving and not stamina.exhausted and stamina.value > 0
	if sprinting then
		stamina.value = math.max(0, stamina.value - config.StaminaDrainPerSecond * dt)
		stamina.restedFor = 0
		if stamina.value == 0 then
			stamina.exhausted = true
		end
	else
		stamina.restedFor += dt
		if stamina.restedFor >= config.StaminaRegenDelaySeconds then
			stamina.value = math.min(config.StaminaMax, stamina.value + config.StaminaRegenPerSecond * dt)
		end
		if stamina.exhausted and stamina.value >= config.StaminaResumeThreshold then
			stamina.exhausted = false
		end
	end
	return sprinting
end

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
