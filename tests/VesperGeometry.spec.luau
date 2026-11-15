--!strict

-- Checks the candidates of Complejo Vesper against the map as built: free space, walking routes, patrol legs and
-- glass. Unlike the other specs it needs the map, which only exists while the game runs: press Play and run it on
-- the server (command bar in the Server view, or MCP execute_luau on the server), outside an expedition.
-- It takes a few seconds, prints and returns PASS or FAIL.

local PathfindingService = game:GetService("PathfindingService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Server = ServerScriptService:WaitForChild("Server")
local EchoConfig = require(Server.Config.EchoConfig) :: any
local Layout = require(Server.Map.VesperLayout) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end

local map = Workspace:FindFirstChild("VesperComplex")
if not map then
	check("Workspace.VesperComplex exists (run this on the server during Play)", false)
else
	local agent = { AgentRadius = EchoConfig.AgentRadius, AgentHeight = EchoConfig.AgentHeight, AgentCanJump = false }
	-- Walking distance between two floor points, or nil when no route exists.
	local function routeLength(from: Vector3, to: Vector3): number?
		local path = PathfindingService:CreatePath(agent)
		local ok = pcall(function()
			path:ComputeAsync(from, to)
		end)
		if not (ok and path.Status == Enum.PathStatus.Success) then
			return nil
		end
		local length, previous = 0, from
		for _, waypoint in path:GetWaypoints() do
			length += (waypoint.Position - previous).Magnitude
			previous = waypoint.Position
		end
		return length
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { map }
	local CREATURE, PROP = Vector3.new(3, 6.5, 3), Vector3.new(2, 2, 2)
	local function isClear(point: Vector3, size: Vector3): boolean
		return #Workspace:GetPartBoundsInBox(CFrame.new(point + Vector3.new(0, 0.5 + size.Y / 2, 0)), size, overlap)
			== 0
	end

	local entrance = Layout.InsertionPoints[1]
	local problems: { string } = {}
	local total = 0
	local function checkGroup(name: string, points: { Vector3 }, size: Vector3)
		for index, point in points do
			total += 1
			if not isClear(point, size) then
				table.insert(problems, `{name} {index} occupied`)
			elseif not routeLength(entrance, point) then
				table.insert(problems, `{name} {index} unreachable`)
			end
		end
	end
	for _, group in { "Fuse", "Panel", "Tape", "Sample" } do
		checkGroup(group, Layout.Points[group], PROP)
	end
	checkGroup("EchoSpawn", Layout.Echo.Spawns, CREATURE)
	check(`all {total} movable candidates are clear and reachable ({table.concat(problems, ", ")})`, #problems == 0)

	-- Patrol: every node is free, every leg can be walked, and so can the step from one circuit to the next.
	local legProblems: { string } = {}
	local legs = 0
	local circuits = Layout.Echo.Circuits
	for circuitIndex, circuit in circuits do
		for index, node in circuit.nodes do
			local nextNode = circuit.nodes[index % #circuit.nodes + 1]
			legs += 1
			if not isClear(node, CREATURE) then
				table.insert(legProblems, `{circuit.name} {index} occupied`)
			elseif not routeLength(node, nextNode) then
				table.insert(legProblems, `{circuit.name} {index} has no route to its next node`)
			end
		end
		for otherIndex, other in circuits do
			-- Either circuit may follow the other, in either direction.
			if otherIndex ~= circuitIndex then
				for _, from in { circuit.nodes[1], circuit.nodes[#circuit.nodes] } do
					for _, to in { other.nodes[1], other.nodes[#other.nodes] } do
						legs += 1
						if not routeLength(from, to) then
							table.insert(legProblems, `{circuit.name} has no route to {other.name}`)
						end
					end
				end
			end
		end
	end
	check(`all {legs} patrol legs can be walked ({table.concat(legProblems, ", ")})`, #legProblems == 0)

	-- Every spawn has a route to its nearest patrol node of each circuit.
	local spawnRoutes = true
	for _, spawn in Layout.Echo.Spawns do
		for _, circuit in circuits do
			local nearest = circuit.nodes[1]
			for _, node in circuit.nodes do
				if (node - spawn).Magnitude < (nearest - spawn).Magnitude then
					nearest = node
				end
			end
			if not routeLength(spawn, nearest) then
				spawnRoutes = false
			end
		end
	end
	check("every spawn has a route to each circuit", spawnRoutes)

	-- Glass: exactly the panes of the layout are marked, sight passes through them and through nothing else, and
	-- nobody walks through them.
	local glassDoors: { [string]: boolean } = {}
	for _, room in Layout.Rooms do
		for _, door in room.doors do
			if door.glass then
				local half = room.size / 2
				local x = if door.side == "E"
					then room.center.X + half.X
					elseif door.side == "W" then room.center.X - half.X
					else room.center.X + door.offset
				local z = if door.side == "S"
					then room.center.Y + half.Y
					elseif door.side == "N" then room.center.Y - half.Y
					else room.center.Y + door.offset
				glassDoors[`{x}:{z}`] = true -- a pane shared by two rooms counts once
			end
		end
	end
	local expectedPanes = 0
	for _ in glassDoors do
		expectedPanes += 1
	end
	local marked: { Instance } = {}
	local onlyGlassMarked = true
	for _, instance in map:GetDescendants() do
		if instance:GetAttribute("SeeThrough") == true then
			table.insert(marked, instance)
			if not (instance:IsA("BasePart") and instance.Material == Enum.Material.Glass and instance.CanCollide) then
				onlyGlassMarked = false
			end
		elseif instance:IsA("BasePart") and instance.Material == Enum.Material.Glass then
			onlyGlassMarked = false -- a pane that was left unmarked
		end
	end
	check(`the {expectedPanes} glass panes of the layout are marked`, #marked == expectedPanes and expectedPanes > 0)
	check("only solid glass panes are marked see-through", onlyGlassMarked)

	local through = RaycastParams.new()
	through.FilterType = Enum.RaycastFilterType.Exclude
	through.FilterDescendantsInstances = marked
	local function blocked(from: Vector3, to: Vector3, params: RaycastParams?): boolean
		return Workspace:Raycast(from, to - from, params) ~= nil
	end
	-- Across the pane between the observation lab (south, z > -252) and its gallery (north), at eye height.
	local labSide, gallerySide = Vector3.new(-8, 5.5, -246), Vector3.new(-8, 5.5, -258)
	check("glass is solid for a plain ray", blocked(labSide, gallerySide, nil))
	check("sight passes through glass", not blocked(labSide, gallerySide, through))
	-- Same wall, but through its opaque stretch between the two panes (x from 4 to 12).
	local wallLab, wallGallery = Vector3.new(8, 5.5, -246), Vector3.new(8, 5.5, -258)
	check("an opaque wall still blocks sight", blocked(wallLab, wallGallery, through))
	-- From the lab through the pane and on through the gallery's far wall into the void.
	check("glass with a wall behind it blocks sight", blocked(labSide, Vector3.new(-30, 5.5, -275), through))
	-- From the gallery through its north pane into the containment chamber: two rooms seen through one pane.
	check(
		"sight passes from the gallery into the containment chamber",
		not blocked(Vector3.new(-8, 5.5, -262), Vector3.new(-8, 5.5, -276), through)
	)
	local straight = (Vector3.new(-8, 0, -258) - Vector3.new(-8, 0, -246)).Magnitude
	local walked = routeLength(Vector3.new(-8, 0, -246), Vector3.new(-8, 0, -258))
	check("nobody walks through glass: the route goes around", walked ~= nil and walked > straight * 2)
end

local result = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] VesperGeometry.spec {result}`)
return result
