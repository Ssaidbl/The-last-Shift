--!strict

-- Where El Eco appears and in what order it patrols (GDD v1.2 section 6, "El Eco en Complejo Vesper"). Pure, so
-- tests/EchoPlacement.spec.luau can check it; the caller supplies the checks that need the world.
-- Member positions are read here for one purpose only: keeping the spawn away from them and out of their sight.

export type Circuit = { name: string, nodes: { Vector3 } }

export type SpawnChecks = {
	members: () -> { Vector3 }, -- where the eligible members stand at the moment of the call
	minDistance: number, -- on the X/Z plane, from every member
	usable: (point: Vector3) -> boolean, -- approved by the map check, and free right now
	seenFrom: (member: Vector3, point: Vector3) -> boolean, -- a member there would have the point in sight
	reachable: (point: Vector3) -> boolean, -- a route leads from the point to the patrol; may yield
}

-- Why candidates were turned down in one evaluation, for the diagnostic when none is safe. `moved` counts the
-- ones that were safe until the world changed while their route was being computed.
export type Rejections = { unusable: number, near: number, seen: number, noRoute: number, moved: number }

local EchoPlacement = {}

local function shuffled<T>(list: { T }, random: Random): { T }
	local result = table.clone(list)
	for index = #result, 2, -1 do
		local other = random:NextInteger(1, index)
		result[index], result[other] = result[other], result[index]
	end
	return result
end

-- Why `point` is not a safe spawn right now, or nil when it is. Never yields: it reads the members as they are.
local function unsafe(point: Vector3, checks: SpawnChecks): ("unusable" | "near" | "seen")?
	if not checks.usable(point) then
		return "unusable"
	end
	local seen = false
	for _, member in checks.members() do
		local offset = member - point
		if Vector3.new(offset.X, 0, offset.Z).Magnitude < checks.minDistance then
			return "near"
		end
		seen = seen or checks.seenFrom(member, point)
	end
	return if seen then "seen" else nil
end

-- The first candidate, in random order, that passes every check; nil when none does.
-- The route check may yield, and the team keeps moving meanwhile. So a candidate is checked again, against the
-- members as they are then, after its route is known: nothing yields between that last check and the return, and
-- the caller must create the creature without yielding either.
function EchoPlacement.chooseSpawn(candidates: { Vector3 }, random: Random, checks: SpawnChecks): (Vector3?, Rejections)
	local rejections: Rejections = { unusable = 0, near = 0, seen = 0, noRoute = 0, moved = 0 }
	for _, point in shuffled(candidates, random) do
		local reason: string? = unsafe(point, checks)
		if not reason and not checks.reachable(point) then
			reason = "noRoute"
		elseif not reason and unsafe(point, checks) then
			reason = "moved"
		end
		if not reason then
			return point, rejections
		end
		(rejections :: any)[reason] += 1
	end
	return nil, rejections
end

-- The circuits in random order, each walked in a random direction.
function EchoPlacement.orderCircuits(circuits: { Circuit }, random: Random): { { Vector3 } }
	local ordered: { { Vector3 } } = {}
	for _, circuit in shuffled(circuits, random) do
		local nodes = table.clone(circuit.nodes)
		if random:NextInteger(1, 2) == 2 then
			for index = 1, #nodes // 2 do
				local mirror = #nodes + 1 - index
				nodes[index], nodes[mirror] = nodes[mirror], nodes[index]
			end
		end
		table.insert(ordered, nodes)
	end
	return ordered
end

-- One patrol out of ordered circuits: the first circuit starts at its node nearest to `spawn`, the rest follow.
function EchoPlacement.patrolFrom(ordered: { { Vector3 } }, spawn: Vector3): { Vector3 }
	local patrol: { Vector3 } = {}
	for circuitIndex, nodes in ordered do
		local first = 1
		if circuitIndex == 1 then
			for index, node in nodes do
				if (node - spawn).Magnitude < (nodes[first] - spawn).Magnitude then
					first = index
				end
			end
		end
		for offset = 0, #nodes - 1 do
			table.insert(patrol, nodes[(first - 1 + offset) % #nodes + 1])
		end
	end
	return patrol
end

return table.freeze(EchoPlacement)
