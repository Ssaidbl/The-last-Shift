--!strict

-- Builds the Complejo Vesper graybox from Map/VesperLayout at server start and answers map queries.
-- Server-only singleton. The geometry is code so it is versioned, regenerable and needs no manual Studio step.

local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")

local Layout = require(script.Parent.Parent.Map.VesperLayout)

local FLOOR_COLOR = Color3.fromRGB(88, 92, 98)
local WALL_COLOR = Color3.fromRGB(128, 132, 138)
local GLASS_COLOR = Color3.fromRGB(140, 210, 230)
local EXIT_COLOR = Color3.fromRGB(255, 170, 60)
local MODEL_NAME = "VesperComplex"
local EPSILON = 0.01
-- Space a candidate point needs, as a box standing on the floor: El Eco's for its spawns, a prop's for the rest.
-- shortcut: one box for every kind of prop (a panel is 3 studs wide); give each group its own size if a candidate
-- ever sits closer than 1.5 studs to a wall.
local CREATURE_CLEARANCE = Vector3.new(3, 6.5, 3)
local PROP_CLEARANCE = Vector3.new(2, 2, 2)
local CLEARANCE_AGENT = { AgentRadius = 2, AgentHeight = 7, AgentCanJump = false }

-- A stretch of a room side, in studs along that side.
type Span = { from: number, to: number }

local model: Model? = nil
local propsFolder: Folder? = nil
local exitPart: Part? = nil
local exitGate: Part? = nil
local glassPanes: { BasePart } = {}
-- Candidate points that passed the check against the built map. Vector3 keys compare by value.
-- A point is usable only once it is in here: unchecked and rejected candidates read the same, as not usable.
local approved: { [Vector3]: boolean } = {}
local checkFinished = false

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeLabel(text: string, position: Vector3, parent: Instance)
	local anchor = makePart("Label", Vector3.new(1, 1, 1), CFrame.new(position), WALL_COLOR, parent)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(260, 44)
	billboard.MaxDistance = 80
	billboard.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.4
	label.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
	label.TextColor3 = Color3.fromRGB(235, 235, 235)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.Parent = billboard
end

-- West, east, north and south edges of a room on the X/Z plane.
local function edges(room: Layout.Room): (number, number, number, number)
	local half = room.size / 2
	return room.center.X - half.X, room.center.X + half.X, room.center.Y - half.Y, room.center.Y + half.Y
end

-- Stretches of a room side that an earlier room already built because both rooms share that edge.
local function sharedSpans(
	alongX: boolean,
	fixed: number,
	low: number,
	high: number,
	earlier: { Layout.Room }
): { Span }
	local spans: { Span } = {}
	for _, other in earlier do
		local west, east, north, south = edges(other)
		local onLine = if alongX
			then math.min(math.abs(north - fixed), math.abs(south - fixed)) < EPSILON
			else math.min(math.abs(west - fixed), math.abs(east - fixed)) < EPSILON
		local from = math.max(low, if alongX then west else north)
		local to = math.min(high, if alongX then east else south)
		if onLine and to - from > EPSILON then
			table.insert(spans, { from = from, to = to })
		end
	end
	table.sort(spans, function(a: Span, b: Span)
		return a.from < b.from
	end)
	return spans
end

-- Calls `emit` for every part of [from, to] that none of the sorted spans covers.
local function forUncovered(from: number, to: number, spans: { Span }, emit: (number, number) -> ())
	local cursor = from
	for _, span in spans do
		if span.to > cursor and span.from < to then
			if span.from - cursor > EPSILON then
				emit(cursor, span.from)
			end
			cursor = math.max(cursor, span.to)
		end
	end
	if to - cursor > EPSILON then
		emit(cursor, to)
	end
end

local function buildRoom(room: Layout.Room, earlier: { Layout.Room }, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = room.name
	folder.Parent = parent

	local height, thickness = Layout.WallHeight, Layout.WallThickness
	local west, east, north, south = edges(room)
	local floorSize = Vector3.new(room.size.X, 1, room.size.Y)
	makePart("Floor", floorSize, CFrame.new(room.center.X, -0.5, room.center.Y), FLOOR_COLOR, folder)

	local sides = {
		N = { alongX = true, fixed = north, low = west, high = east },
		S = { alongX = true, fixed = south, low = west, high = east },
		E = { alongX = false, fixed = east, low = north, high = south },
		W = { alongX = false, fixed = west, low = north, high = south },
	}
	for side, info in sides do
		local shared = sharedSpans(info.alongX, info.fixed, info.low, info.high, earlier)
		local function piece(glass: boolean, from: number, to: number)
			forUncovered(from, to, shared, function(a: number, b: number)
				local along = (a + b) / 2
				local position = if info.alongX
					then Vector3.new(along, height / 2, info.fixed)
					else Vector3.new(info.fixed, height / 2, along)
				local size = if info.alongX
					then Vector3.new(b - a, height, thickness)
					else Vector3.new(thickness, height, b - a)
				if glass then
					local pane = makePart(`Glass{side}`, size, CFrame.new(position), GLASS_COLOR, folder)
					pane.Material = Enum.Material.Glass
					pane.Transparency = 0.6
					-- Marked so sight can pass through these panes and nothing else; they still block movement.
					pane:SetAttribute("SeeThrough", true)
					table.insert(glassPanes, pane)
				else
					makePart(`Wall{side}`, size, CFrame.new(position), WALL_COLOR, folder)
				end
			end)
		end

		-- Walls run between the doors of this side; a glass door is filled with a pane, any other door stays open.
		local doors: { Layout.Door } = {}
		for _, door in room.doors do
			if door.side == side then
				table.insert(doors, door)
			end
		end
		table.sort(doors, function(a: Layout.Door, b: Layout.Door)
			return a.offset < b.offset
		end)
		local middle = (info.low + info.high) / 2
		local cursor = info.low
		for _, door in doors do
			local from = middle + door.offset - door.width / 2
			local to = middle + door.offset + door.width / 2
			piece(false, cursor, from)
			if door.glass then
				piece(true, from, to)
			end
			cursor = to
		end
		piece(false, cursor, info.high)
	end

	if room.label then
		makeLabel(room.label, Vector3.new(room.center.X, height - 2, room.center.Y), folder)
	end
end

local function buildCorridor(corridor: Layout.Corridor, index: number, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = `Corridor{index}`
	folder.Parent = parent

	local width, height, thickness = corridor.width, Layout.WallHeight, Layout.WallThickness
	local from, to = corridor.from, corridor.to
	local mid = (from + to) / 2
	local alongZ = from.X == to.X
	local length = if alongZ then math.abs(to.Y - from.Y) else math.abs(to.X - from.X)
	local floorSize = if alongZ then Vector3.new(width, 1, length) else Vector3.new(length, 1, width)
	makePart("Floor", floorSize, CFrame.new(mid.X, -0.5, mid.Y), FLOOR_COLOR, folder)

	for _, sign in { -1, 1 } do
		local offset = sign * width / 2
		local position = if alongZ
			then Vector3.new(mid.X + offset, height / 2, mid.Y)
			else Vector3.new(mid.X, height / 2, mid.Y + offset)
		local size = if alongZ then Vector3.new(thickness, height, length) else Vector3.new(length, height, thickness)
		makePart("Wall", size, CFrame.new(position), WALL_COLOR, folder)
	end
end

-- One invisible slab over the whole footprint. Without it, stacked players could climb the walls and leave the map.
local function buildCeiling(parent: Instance)
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, room in Layout.Rooms do
		local west, east, north, south = edges(room)
		minX, maxX = math.min(minX, west), math.max(maxX, east)
		minZ, maxZ = math.min(minZ, north), math.max(maxZ, south)
	end
	for _, corridor in Layout.Corridors do
		local half = corridor.width / 2
		minX = math.min(minX, corridor.from.X - half, corridor.to.X - half)
		maxX = math.max(maxX, corridor.from.X + half, corridor.to.X + half)
		minZ = math.min(minZ, corridor.from.Y - half, corridor.to.Y - half)
		maxZ = math.max(maxZ, corridor.from.Y + half, corridor.to.Y + half)
	end
	local margin = Layout.WallThickness
	local size = Vector3.new(maxX - minX + margin, 1, maxZ - minZ + margin)
	local center = CFrame.new((minX + maxX) / 2, Layout.CeilingY + 0.5, (minZ + maxZ) / 2)
	local ceiling = makePart("Ceiling", size, center, WALL_COLOR, parent)
	ceiling.Transparency = 1
	ceiling.CastShadow = false
	ceiling.CanTouch = false
end

local MapService = {}

-- Builds the graybox once. Call from the bootstrap before any service needs map points.
function MapService.build()
	assert(model == nil, "MapService.build called twice")
	local root = Instance.new("Model")
	root.Name = MODEL_NAME

	for index, room in Layout.Rooms do
		buildRoom(room, table.move(Layout.Rooms, 1, index - 1, 1, {} :: { Layout.Room }), root)
	end
	for index, corridor in Layout.Corridors do
		buildCorridor(corridor, index, root)
	end

	local coverFolder = Instance.new("Folder")
	coverFolder.Name = "Cover"
	coverFolder.Parent = root
	for _, cover in Layout.Cover do
		local size = Vector3.new(cover.size.X, cover.height, cover.size.Y)
		local center = CFrame.new(cover.center.X, cover.height / 2, cover.center.Y)
		makePart("Cover", size, center, WALL_COLOR, coverFolder)
	end
	buildCeiling(root)

	-- The only spawn: players outside a run, late joiners and incapacitated players appear in the lobby.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(Layout.LobbySpawn + Vector3.new(0, 0.5, 0))
	spawn.Parent = root

	local exit = makePart("ExitZone", Layout.ExitZone.size, CFrame.new(Layout.ExitZone.center), EXIT_COLOR, root)
	exit.Material = Enum.Material.Neon
	exit.CanCollide = false
	exit.CanQuery = false
	exit.Transparency = 1
	makeLabel("Salida", Layout.ExitZone.center + Vector3.new(0, 5, 0), root)
	exitPart = exit

	-- Physical barrier keeps the extraction volume inaccessible until the server opens the exit.
	local gate = makePart("ExitGate", Layout.ExitGate.size, CFrame.new(Layout.ExitGate.center), WALL_COLOR, root)
	gate.Material = Enum.Material.Metal
	exitGate = gate

	local props = Instance.new("Folder")
	props.Name = "RunProps"
	props.Parent = root
	propsFolder = props

	root.Parent = Workspace
	model = root
end

function MapService.getPropsFolder(): Folder
	return assert(propsFolder, "MapService.build was not called")
end

function MapService.getModel(): Model
	local built = assert(model, "MapService.build was not called")
	return built -- one value: assert also returns its message
end

-- The glass panes of the map: solid, but sight passes through them (GDD section 6).
function MapService.getGlassPanes(): { BasePart }
	return table.clone(glassPanes)
end

-- The part of the map a floor point belongs to: its GDD zone, the room name for a connector, or "Pasillo"
-- outside every room. Used to spread what a run places.
function MapService.getArea(point: Vector3): string
	for _, room in Layout.Rooms do
		local offset = Vector2.new(point.X, point.Z) - room.center
		if math.abs(offset.X) <= room.size.X / 2 and math.abs(offset.Y) <= room.size.Y / 2 then
			return if room.zone == "Conector" then room.name else room.zone
		end
	end
	return "Pasillo"
end

-- True when nothing solid of the map or of a run stands in the space El Eco needs at a floor point, or in
-- `size` when given.
function MapService.isClear(point: Vector3, size: Vector3?): boolean
	local clearance = size or CREATURE_CLEARANCE
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { MapService.getModel() }
	local box = CFrame.new(point + Vector3.new(0, 0.5 + clearance.Y / 2, 0))
	return #Workspace:GetPartBoundsInBox(box, clearance, params) == 0
end

-- Yields. True when an agent can walk from one floor point to another.
function MapService.hasRoute(from: Vector3, to: Vector3): boolean
	local path = PathfindingService:CreatePath(CLEARANCE_AGENT)
	local ok = pcall(function()
		path:ComputeAsync(from, to)
	end)
	return ok and path.Status == Enum.PathStatus.Success
end

-- Yields. Checks every candidate point of the layout against the built map, once: free space and a walking route
-- from the entrance. Returns how many were checked and the ones that failed. Call it after build, in the background;
-- until it ends no candidate is usable, so no expedition can be laid out.
function MapService.checkCandidates(): (number, { string })
	local entrance = Layout.InsertionPoints[1]
	local groups: { [string]: { Vector3 } } = {
		Fuse = Layout.Points.Fuse,
		Panel = Layout.Points.Panel,
		Tape = Layout.Points.Tape,
		Sample = Layout.Points.Sample,
		EchoSpawn = Layout.Echo.Spawns,
	}
	local checked, problems = 0, {}
	for group, points in groups do
		for index, point in points do
			checked += 1
			local size = if group == "EchoSpawn" then CREATURE_CLEARANCE else PROP_CLEARANCE
			local reason = if not MapService.isClear(point, size)
				then "occupied"
				elseif not MapService.hasRoute(entrance, point) then "no route"
				else nil
			if reason then
				table.insert(problems, `{group} {index} ({reason})`)
			else
				approved[point] = true
			end
		end
	end
	checkFinished = true
	return checked, problems
end

-- True only for a candidate that checkCandidates found free and reachable. A candidate it rejected, has not
-- reached yet or never looked at is not usable.
function MapService.isUsable(point: Vector3): boolean
	return approved[point] == true
end

-- False while checkCandidates is still running (or failed): "not usable" then means "not checked yet".
function MapService.isCheckFinished(): boolean
	return checkFinished
end

function MapService.getPoints(group: string): { Vector3 }
	return assert((Layout.Points :: any)[group], `unknown point group {group}`)
end

function MapService.getSensorLabels(): { string }
	return Layout.Points.SensorLabels
end

-- Standing positions; characters are pivoted 3 studs above the floor.
function MapService.getLobbyCFrame(index: number): CFrame
	local position = Layout.LobbySpawn + Vector3.new(((index - 1) % 5 - 2) * 4, 3, 6)
	return CFrame.new(position)
end

function MapService.getInsertionCFrame(index: number): CFrame
	local points = Layout.InsertionPoints
	local position = points[(index - 1) % #points + 1] + Vector3.new(0, 3, 0)
	return CFrame.lookAt(position, position + Vector3.new(0, 0, -1))
end

function MapService.setExitOpen(open: boolean)
	local exit = assert(exitPart, "MapService.build was not called")
	local gate = assert(exitGate, "MapService.build was not called")
	exit.Transparency = if open then 0.6 else 1
	gate.CanCollide = not open
	gate.Transparency = if open then 0.6 else 0
end

function MapService.isInsideExitVolume(position: Vector3): boolean
	local exit = assert(exitPart, "MapService.build was not called")
	local relative = exit.CFrame:PointToObjectSpace(position)
	local half = exit.Size / 2
	return math.abs(relative.X) <= half.X and math.abs(relative.Y) <= half.Y and math.abs(relative.Z) <= half.Z
end

function MapService.isInExitZone(position: Vector3): boolean
	local gate = assert(exitGate, "MapService.build was not called")
	return not gate.CanCollide and MapService.isInsideExitVolume(position)
end

return table.freeze(MapService)
