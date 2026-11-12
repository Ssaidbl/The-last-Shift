--!strict

-- Builds the temporary Complejo Vesper graybox from Map/VesperLayout at server start and answers map queries.
-- Server-only singleton. The geometry is code so it is versioned, regenerable and needs no manual Studio step.

local Workspace = game:GetService("Workspace")

local Layout = require(script.Parent.Parent.Map.VesperLayout)

local FLOOR_COLOR = Color3.fromRGB(88, 92, 98)
local WALL_COLOR = Color3.fromRGB(128, 132, 138)
local EXIT_COLOR = Color3.fromRGB(255, 170, 60)
local MODEL_NAME = "VesperComplex"

local model: Model? = nil
local propsFolder: Folder? = nil
local exitPart: Part? = nil
local exitGate: Part? = nil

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

local function buildRoom(room: Layout.Room, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = room.name
	folder.Parent = parent

	local height, thickness, doorWidth = Layout.WallHeight, Layout.WallThickness, Layout.DoorWidth
	local cx, cz = room.center.X, room.center.Y
	local halfX, halfZ = room.size.X / 2, room.size.Y / 2
	makePart("Floor", Vector3.new(room.size.X, 1, room.size.Y), CFrame.new(cx, -0.5, cz), FLOOR_COLOR, folder)

	local sides = {
		N = { alongX = true, length = room.size.X, origin = Vector3.new(cx, height / 2, cz - halfZ) },
		S = { alongX = true, length = room.size.X, origin = Vector3.new(cx, height / 2, cz + halfZ) },
		E = { alongX = false, length = room.size.Y, origin = Vector3.new(cx + halfX, height / 2, cz) },
		W = { alongX = false, length = room.size.Y, origin = Vector3.new(cx - halfX, height / 2, cz) },
	}
	for side, info in sides do
		local half = info.length / 2
		-- A door is a centered gap; a door as wide as the side leaves no wall there.
		local segments = if table.find(room.doors, side :: Layout.Side)
			then { { -half, -doorWidth / 2 }, { doorWidth / 2, half } }
			else { { -half, half } }
		for _, segment in segments do
			local length = segment[2] - segment[1]
			if length > 0.01 then
				local mid = (segment[1] + segment[2]) / 2
				local offset = if info.alongX then Vector3.new(mid, 0, 0) else Vector3.new(0, 0, mid)
				local size = if info.alongX
					then Vector3.new(length, height, thickness)
					else Vector3.new(thickness, height, length)
				makePart(`Wall{side}`, size, CFrame.new(info.origin + offset), WALL_COLOR, folder)
			end
		end
	end

	if room.label then
		makeLabel(room.label, Vector3.new(cx, height - 2, cz), folder)
	end
end

local function buildCorridor(corridor: Layout.Corridor, index: number, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = `Corridor{index}`
	folder.Parent = parent

	local width, height, thickness = Layout.CorridorWidth, Layout.WallHeight, Layout.WallThickness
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

local MapService = {}

-- Builds the graybox once. Call from the bootstrap before any service needs map points.
function MapService.build()
	assert(model == nil, "MapService.build called twice")
	local root = Instance.new("Model")
	root.Name = MODEL_NAME

	for _, room in Layout.Rooms do
		buildRoom(room, root)
	end
	for index, corridor in Layout.Corridors do
		buildCorridor(corridor, index, root)
	end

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
	local gate = makePart(
		"ExitGate",
		Vector3.new(Layout.ServiceAccessWidth, Layout.WallHeight, Layout.WallThickness),
		CFrame.new(0, Layout.WallHeight / 2, Layout.ExitGateZ),
		WALL_COLOR,
		root
	)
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
