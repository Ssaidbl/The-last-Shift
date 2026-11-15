--!strict

-- Checks where El Eco may appear and how its patrol is ordered (Logic/EchoPlacement), and the rules its spawn
-- candidates and patrol nodes must keep in the layout data of Complejo Vesper. Run it in Roblox Studio in Edit
-- mode (command bar or MCP execute_luau). It prints and returns PASS or FAIL. Routes and free space on the built
-- map are checked by tests/VesperGeometry.spec.luau.

local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local EchoConfig = require(Server.Config.EchoConfig) :: any
local EchoPlacement = require(Server.Logic.EchoPlacement) :: any
local Layout = require(Server.Map.VesperLayout) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end

-- chooseSpawn, with the world replaced by tables.
local A, B, C, D, E =
	Vector3.new(0, 0, 0), Vector3.new(200, 0, 0), Vector3.new(400, 0, 0), Vector3.new(600, 0, 0), Vector3.new(800, 0, 0)
local MEMBER = Vector3.new(10, 0, 0) -- 10 studs from A
local function standingAt(positions: { Vector3 }): () -> { Vector3 }
	return function(): { Vector3 }
		return positions
	end
end
local function spawnChecks(overrides: { [string]: any }?): any
	local base: { [string]: any } = {
		members = standingAt({ MEMBER }),
		minDistance = 100,
		usable = function(_point: Vector3): boolean
			return true
		end,
		seenFrom = function(_member: Vector3, _point: Vector3): boolean
			return false
		end,
		reachable = function(_point: Vector3): boolean
			return true
		end,
	}
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

local reproducible, alwaysSafe = true, true
local chosen: { [Vector3]: boolean } = {}
for seed = 1, 200 do
	local guarded = spawnChecks({
		usable = function(point: Vector3): boolean
			return point ~= B
		end,
		seenFrom = function(_member: Vector3, point: Vector3): boolean
			return point == C
		end,
		reachable = function(point: Vector3): boolean
			return point ~= D
		end,
	})
	local spawn = EchoPlacement.chooseSpawn({ A, B, C, D, E }, Random.new(seed), guarded)
	if spawn ~= EchoPlacement.chooseSpawn({ A, B, C, D, E }, Random.new(seed), guarded) then
		reproducible = false
	end
	if spawn ~= E then
		alwaysSafe = false -- A is near the member, B unusable, C in sight, D has no route
	end
	local free =
		EchoPlacement.chooseSpawn({ A, B, C, D, E }, Random.new(seed), spawnChecks({ members = standingAt({}) }))
	if free then
		chosen[free] = true
	end
end
check("the same seed chooses the same spawn", reproducible)
check("only a candidate that is usable, far, unseen and reachable is chosen", alwaysSafe)
check("with nobody around every candidate comes up", chosen[A] and chosen[B] and chosen[C] and chosen[D] and chosen[E])

local none, rejections = EchoPlacement.chooseSpawn(
	{ A, B, C, D },
	Random.new(7),
	spawnChecks({
		usable = function(point: Vector3): boolean
			return point ~= B
		end,
		seenFrom = function(_member: Vector3, point: Vector3): boolean
			return point == C
		end,
		reachable = function(point: Vector3): boolean
			return point ~= D
		end,
	})
)
check("no safe candidate gives no spawn", none == nil)
check(
	"and says why each candidate was turned down",
	rejections.near == 1
		and rejections.unusable == 1
		and rejections.seen == 1
		and rejections.noRoute == 1
		and rejections.moved == 0
)
local noCandidates, emptyRejections = EchoPlacement.chooseSpawn({}, Random.new(1), spawnChecks())
check(
	"no candidates at all gives no spawn",
	noCandidates == nil and emptyRejections.near + emptyRejections.unusable == 0
)

-- Distance is measured on the floor plane, from every member; the costly route check runs last.
local routeChecks = 0
local farOnly = EchoPlacement.chooseSpawn(
	{ A, B },
	Random.new(3),
	spawnChecks({
		members = standingAt({ MEMBER + Vector3.new(0, 500, 0), Vector3.new(250, 0, 0) }),
		reachable = function(_point: Vector3): boolean
			routeChecks += 1
			return true
		end,
	})
)
check("a member near any candidate rules it out, whatever their height", farOnly == nil)
check("the route is not checked for a candidate that already failed", routeChecks == 0)
check(
	"a candidate exactly at the minimum distance is accepted",
	EchoPlacement.chooseSpawn({ A }, Random.new(1), spawnChecks({ members = standingAt({ Vector3.new(100, 0, 0) }) }))
		== A
)

-- The team moves while a route is being computed (the route check is the only step that yields). Whatever the
-- world looks like when the route is known decides, not what it looked like before.
local function duringRoute(change: (point: Vector3) -> ()): (Vector3) -> boolean
	return function(point: Vector3): boolean
		change(point)
		return true
	end
end
local movedOk, movedCounts, movedAway = true, true, true
for seed = 1, 100 do
	-- A member walks next to whichever candidate is being routed first; the other candidate stays safe.
	local team = { Vector3.new(1000, 0, 0) }
	local first: Vector3? = nil
	local spawn, counts = EchoPlacement.chooseSpawn(
		{ B, C },
		Random.new(seed),
		spawnChecks({
			members = function(): { Vector3 }
				return team
			end,
			reachable = duringRoute(function(point: Vector3)
				if not first then
					first = point
					team = { point + Vector3.new(5, 0, 0) }
				end
			end),
		})
	)
	if spawn == first or spawn == nil or counts.moved ~= 1 then
		movedOk = false
	end

	-- A new member comes into play in sight of the candidate while its route is computed: no spawn at all.
	local watchers = {}
	local unseen, seenCounts = EchoPlacement.chooseSpawn(
		{ B },
		Random.new(seed),
		spawnChecks({
			members = function(): { Vector3 }
				return watchers
			end,
			seenFrom = function(_member: Vector3, _point: Vector3): boolean
				return true
			end,
			reachable = duringRoute(function(_point: Vector3)
				watchers = { Vector3.new(2000, 0, 0) }
			end),
		})
	)
	-- The space is taken while the route is computed (a prop, another creature): no spawn either.
	local free = true
	local taken, takenCounts = EchoPlacement.chooseSpawn(
		{ B },
		Random.new(seed),
		spawnChecks({
			usable = function(_point: Vector3): boolean
				return free
			end,
			reachable = duringRoute(function(_point: Vector3)
				free = false
			end),
		})
	)
	if unseen ~= nil or seenCounts.moved ~= 1 or taken ~= nil or takenCounts.moved ~= 1 then
		movedCounts = false
	end

	-- A member who was near walks away during another candidate's route: the candidate already turned down is
	-- not brought back in this evaluation; the next attempt will see it.
	local walker = { B + Vector3.new(5, 0, 0) }
	local late, lateCounts = EchoPlacement.chooseSpawn(
		{ B },
		Random.new(seed),
		spawnChecks({
			members = function(): { Vector3 }
				return walker
			end,
		})
	)
	walker = { Vector3.new(3000, 0, 0) }
	local nextAttempt =
		EchoPlacement.chooseSpawn({ B }, Random.new(seed), spawnChecks({ members = standingAt(walker) }))
	if late ~= nil or lateCounts.near ~= 1 or nextAttempt ~= B then
		movedAway = false
	end
end
check("a member who moves next to a candidate during its route check rules it out; another one is used", movedOk)
check("a member who appears in sight, or a space that fills, during the route check leaves no spawn", movedCounts)
check("the next evaluation sees the team where it is then", movedAway)

-- Patrol order.
local circuits = {
	{
		name = "One",
		nodes = { Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), Vector3.new(10, 0, 10), Vector3.new(0, 0, 10) },
	},
	{ name = "Two", nodes = { Vector3.new(100, 0, 0), Vector3.new(110, 0, 0), Vector3.new(110, 0, 10) } },
}
local orderOk, patrolOk = true, true
local firstCircuits: { [number]: boolean } = {}
local directions: { [string]: boolean } = {}
for seed = 1, 200 do
	local ordered = EchoPlacement.orderCircuits(circuits, Random.new(seed))
	if #ordered ~= 2 or #ordered[1] + #ordered[2] ~= 7 then
		orderOk = false
	end
	firstCircuits[#ordered[1]] = true
	for _, nodes in ordered do
		local source = if #nodes == 4 then circuits[1].nodes else circuits[2].nodes
		local at = table.find(source, nodes[1]) :: number
		local forward = source[at % #source + 1] == nodes[2]
		local backward = source[(at - 2) % #source + 1] == nodes[2]
		if not (forward or backward) then
			orderOk = false
		end
		directions[`{#nodes}{if forward then "f" else "b"}`] = true
	end

	local spawn = Vector3.new(seed % 120, 0, seed % 11)
	local patrol = EchoPlacement.patrolFrom(ordered, spawn)
	if #patrol ~= 7 then
		patrolOk = false
	end
	for index = 1, #ordered[1] do
		-- The first circuit keeps its cyclic order, starting at the node nearest to the spawn.
		if (ordered[1][index] - spawn).Magnitude < (patrol[1] - spawn).Magnitude - 1e-6 then
			patrolOk = false
		end
		local at = table.find(ordered[1], patrol[index]) :: number
		if index > 1 and ordered[1][(at - 2) % #ordered[1] + 1] ~= patrol[index - 1] then
			patrolOk = false
		end
	end
	for index = 1, #ordered[2] do
		if patrol[#ordered[1] + index] ~= ordered[2][index] then
			patrolOk = false
		end
	end
end
check("circuits keep their nodes and their cyclic order", orderOk)
check("either circuit can come first", firstCircuits[4] == true and firstCircuits[3] == true)
check(
	"each circuit can be walked in both directions",
	directions["4f"] and directions["4b"] and directions["3f"] and directions["3b"]
)
check("the patrol starts at the nearest node of the first circuit and visits every node once", patrolOk)

-- Layout data of Complejo Vesper. Coordinates are X/Z studs.
local OFF_LIMITS = { ["Sala de briefing"] = true, ["Acceso de servicio"] = true }
local DOOR_CLEARANCE = 8 -- a spawn never stands in or next to a doorway
local WALL_CLEARANCE = 3
local PROP_CLEARANCE = 4 -- objective props are solid: neither a spawn nor a patrol node sits on one

local function inRect(x: number, z: number, center: Vector2, size: Vector2, margin: number): boolean
	return math.abs(x - center.X) <= size.X / 2 + margin and math.abs(z - center.Y) <= size.Y / 2 + margin
end
local function roomAt(point: Vector3, margin: number): any
	for _, room in Layout.Rooms do
		if inRect(point.X, point.Z, room.center, room.size, margin) then
			return room
		end
	end
	return nil
end
local function inCorridor(point: Vector3): boolean
	for _, corridor in Layout.Corridors do
		local span = corridor.to - corridor.from
		local size = Vector2.new(
			math.abs(span.X) + (if span.X == 0 then corridor.width else 0),
			math.abs(span.Y) + (if span.Y == 0 then corridor.width else 0)
		)
		if inRect(point.X, point.Z, (corridor.from + corridor.to) / 2, size, 0) then
			return true
		end
	end
	return false
end
local function nearCover(point: Vector3, margin: number): boolean
	for _, cover in Layout.Cover do
		if inRect(point.X, point.Z, cover.center, cover.size, margin) then
			return true
		end
	end
	return false
end
local function nearProp(point: Vector3): boolean
	for group, list in Layout.Points do
		if group ~= "SensorLabels" then
			for _, prop in list do
				if (prop - point).Magnitude < PROP_CLEARANCE then
					return true
				end
			end
		end
	end
	return false
end
local function doorCenter(room: any, door: any): Vector2
	local half = room.size / 2
	if door.side == "N" or door.side == "S" then
		return Vector2.new(room.center.X + door.offset, room.center.Y + (if door.side == "N" then -half.Y else half.Y))
	end
	return Vector2.new(room.center.X + (if door.side == "E" then half.X else -half.X), room.center.Y + door.offset)
end

-- Rooms as a graph: two rooms are neighbours when a corridor joins their doors or they share a walkable door.
local function roomOfDoor(at: Vector2): any
	for _, room in Layout.Rooms do
		for _, door in room.doors do
			if not door.glass and (doorCenter(room, door) - at).Magnitude < 0.01 then
				return room
			end
		end
	end
	return nil
end
local neighbours: { [any]: { any } } = {}
for _, room in Layout.Rooms do
	neighbours[room] = {}
end
local function link(a: any, b: any)
	if a and b and a ~= b then
		table.insert(neighbours[a], b)
		table.insert(neighbours[b], a)
	end
end
for _, corridor in Layout.Corridors do
	link(roomOfDoor(corridor.from), roomOfDoor(corridor.to))
end
for _, room in Layout.Rooms do
	for _, door in room.doors do
		for _, other in Layout.Rooms do
			for _, otherDoor in other.doors do
				local same = (doorCenter(room, door) - doorCenter(other, otherDoor)).Magnitude < 0.01
				if other ~= room and same and not door.glass and not otherDoor.glass then
					link(room, other)
				end
			end
		end
	end
end
-- True when every other connected room can still be reached with `removed` closed.
local function staysConnected(removed: any): boolean
	local start = nil
	local total = 0
	for _, room in Layout.Rooms do
		if room ~= removed and #neighbours[room] > 0 then
			start = start or room
			total += 1
		end
	end
	local visited: { [any]: boolean } = { [start] = true }
	local queue = { start }
	local reached = 1
	while #queue > 0 do
		local room = table.remove(queue, 1)
		for _, other in neighbours[room] do
			if other ~= removed and not visited[other] then
				visited[other] = true
				reached += 1
				table.insert(queue, other)
			end
		end
	end
	return reached == total
end

local spawns = Layout.Echo.Spawns
local spawnsInRooms, spawnsClear, spawnsOffDoors, spawnsOffPassages = true, true, true, true
local spawnZones: { [string]: boolean } = {}
for _, spawn in spawns do
	local room = roomAt(spawn, -WALL_CLEARANCE)
	if not room or OFF_LIMITS[room.zone] then
		spawnsInRooms = false
		continue
	end
	spawnZones[room.zone] = true
	if nearCover(spawn, WALL_CLEARANCE) or nearProp(spawn) then
		spawnsClear = false
	end
	for _, door in room.doors do
		local at = doorCenter(room, door)
		if not door.glass and (Vector2.new(spawn.X, spawn.Z) - at).Magnitude < DOOR_CLEARANCE then
			spawnsOffDoors = false
		end
	end
	if not staysConnected(room) then
		spawnsOffPassages = false
	end
end
check("there are spawn candidates", #spawns >= 6)
check(
	"every spawn is inside a room, clear of its walls, outside the briefing room and the service access",
	spawnsInRooms
)
check("every spawn is clear of cover and of objective props", spawnsClear)
check("no spawn stands in or next to a doorway", spawnsOffDoors)
check("no spawn is in a room that is the only way between two parts of the map", spawnsOffPassages)
check("spawns exist in both rings", spawnZones["Archivo"] == true and spawnZones["Mantenimiento"] == true)
check(
	"the spawn distance keeps a new creature out of cue range",
	EchoConfig.Vesper.SpawnMinDistance >= EchoConfig.CueRadius
)

local circuitsOk, nodesOk = #Layout.Echo.Circuits >= 2, true
local circuitZones: { { [string]: boolean } } = {}
for index, circuit in Layout.Echo.Circuits do
	circuitZones[index] = {}
	if #circuit.nodes < 3 then
		circuitsOk = false
	end
	for _, node in circuit.nodes do
		local room = roomAt(node, 0)
		if room then
			circuitZones[index][room.zone] = true
		end
		local onFloor = (room ~= nil or inCorridor(node)) and not nearCover(node, EchoConfig.AgentRadius)
		if not onFloor or (room and OFF_LIMITS[room.zone]) or nearProp(node) then
			nodesOk = false
		end
	end
end
check("there are at least two circuits of three nodes or more", circuitsOk)
check("every patrol node is on free floor, outside the briefing room and the service access", nodesOk)
local west, east = false, false
for _, zones in circuitZones do
	west = west or zones["Archivo"] == true
	east = east or zones["Mantenimiento"] == true
end
check("the circuits cover both rings", west and east)

local result = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] EchoPlacement.spec {result}`)
return result
