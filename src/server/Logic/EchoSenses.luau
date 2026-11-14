--!strict

-- El Eco's senses as plain geometry and request checks (GDD v1.2 section 6, ARCHITECTURE sections 8 and 9), with no
-- Roblox instances so tests/EchoSenses.spec.luau can check them. The line-of-sight raycast lives in MonsterService.

export type NoiseType = { radius: number, client: boolean }

local MAX_NOISE_TYPE_LENGTH = 32

local EchoSenses = {}

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- True when `target` is inside the view cone on the X/Z plane. Walls are not considered here.
function EchoSenses.inViewCone(
	eye: Vector3,
	facing: Vector3,
	target: Vector3,
	range: number,
	halfAngleDegrees: number
): boolean
	local offset = flat(target - eye)
	local distance = offset.Magnitude
	if distance > range then
		return false
	end
	local forward = flat(facing)
	if distance < 0.001 or forward.Magnitude < 0.001 then
		return distance < 0.001
	end
	return offset.Unit:Dot(forward.Unit) >= math.cos(math.rad(halfAngleDegrees))
end

-- True when a noise of the given radius reaches the listener, measured on the X/Z plane.
function EchoSenses.audible(listener: Vector3, source: Vector3, radius: number): boolean
	return flat(source - listener).Magnitude <= radius
end

-- Validates the payload of RequestNoiseAction: exactly one short string naming a noise the client may ask for.
-- Returns the noise type, or nil for anything else. A position never comes from the client.
function EchoSenses.noiseRequest(argCount: number, noiseType: unknown, types: { [string]: NoiseType }): string?
	if argCount ~= 1 or type(noiseType) ~= "string" or #noiseType > MAX_NOISE_TYPE_LENGTH then
		return nil
	end
	local definition = types[noiseType]
	return if definition and definition.client then noiseType else nil
end

return table.freeze(EchoSenses)
