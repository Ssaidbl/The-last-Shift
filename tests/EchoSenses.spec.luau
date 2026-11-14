--!strict

-- Checks for El Eco's sense geometry and the RequestNoiseAction payload rules (ARCHITECTURE sections 8 and 9).
-- There is no local Luau runtime, so run this in Roblox Studio after a Rojo sync or build: paste it into the
-- command bar (or MCP execute_luau, Edit mode). It prints and returns PASS or FAIL.

local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local EchoSenses = require(Server.Logic.EchoSenses) :: any
local Config = require(Server.Config.EchoConfig) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end

-- View cone: eye at the origin looking along -Z, 60 studs of range and 60 degrees to each side.
local EYE = Vector3.new(0, 5, 0)
local NORTH = Vector3.new(0, 0, -1)
local function inCone(target: Vector3): boolean
	return EchoSenses.inViewCone(EYE, NORTH, target, 60, 60)
end
check("straight ahead is in view", inCone(Vector3.new(0, 3, -30)))
check("the edge of the range is in view", inCone(Vector3.new(0, 3, -60)))
check("beyond the range is not", not inCone(Vector3.new(0, 3, -61)))
check("59 degrees to the side is in view", inCone(Vector3.new(math.tan(math.rad(59)) * 10, 3, -10)))
check("61 degrees to the side is not", not inCone(Vector3.new(math.tan(math.rad(61)) * 10, 3, -10)))
check("directly beside is not in view", not inCone(Vector3.new(10, 3, 0)))
check("directly behind is not in view", not inCone(Vector3.new(0, 3, 5)))
check("close behind is still not in view", not inCone(Vector3.new(0, 3, 1)))
check("height does not change the cone", inCone(Vector3.new(0, 40, -30)))
check("the view follows the facing", EchoSenses.inViewCone(EYE, Vector3.new(1, 0, 0), Vector3.new(30, 3, 0), 60, 60))
check("no facing means no view", not EchoSenses.inViewCone(EYE, Vector3.zero, Vector3.new(0, 3, -30), 60, 60))

-- Hearing.
check("a noise inside its radius is heard", EchoSenses.audible(Vector3.zero, Vector3.new(30, 0, 0), 45))
check("a noise at its radius is heard", EchoSenses.audible(Vector3.zero, Vector3.new(45, 0, 0), 45))
check("a noise beyond its radius is not", not EchoSenses.audible(Vector3.zero, Vector3.new(46, 0, 0), 45))

-- RequestNoiseAction payload: one allowlisted string the client may ask for, and nothing else.
local types = { Ping = { radius = 45, client = true }, Impact = { radius = 60, client = false } }
check("an allowlisted client noise is accepted", EchoSenses.noiseRequest(1, "Ping", types) == "Ping")
check("a server-only noise cannot be requested", EchoSenses.noiseRequest(1, "Impact", types) == nil)
check("an unknown noise is rejected", EchoSenses.noiseRequest(1, "Explosion", types) == nil)
check("a missing argument is rejected", EchoSenses.noiseRequest(0, nil, types) == nil)
check("an extra argument, such as a position, is rejected", EchoSenses.noiseRequest(2, "Ping", types) == nil)
check("a number is rejected", EchoSenses.noiseRequest(1, 7, types) == nil)
check("a table is rejected", EchoSenses.noiseRequest(1, { "Ping" }, types) == nil)
check("a position is rejected", EchoSenses.noiseRequest(1, Vector3.new(1, 2, 3), types) == nil)
check("an oversized string is rejected", EchoSenses.noiseRequest(1, string.rep("P", 4096), types) == nil)

-- The configured noises are well formed, and at least one can be requested for the enclosure tests.
local clientNoises = 0
local wellFormed = true
for name, definition in Config.NoiseTypes do
	if type(name) ~= "string" or type(definition.radius) ~= "number" or definition.radius <= 0 then
		wellFormed = false
	end
	if definition.client == true then
		clientNoises += 1
	end
end
check("configured noise types are well formed", wellFormed)
check("at least one noise can be requested by a client", clientNoises >= 1)

local summary = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] EchoSenses.spec {summary}`)
return summary
