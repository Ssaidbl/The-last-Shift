--!strict

-- Complejo Vesper, layout A "Doble anillo" (GDD v1.2 sections 3 and 5; docs/design/DECISIONS.md, "Map A").
-- Data only; MapService builds it. Generated once from the approved design layout: edit by hand from now on.
-- Coordinates are studs on the X/Z plane, floor at Y = 0. "N" is -Z, "S" is +Z, "E" is +X, "W" is -X.
-- West ring: Acceso -> Archivo -> north-west junction -> Laboratorio or Camara.
-- East ring: Acceso -> Mantenimiento -> service gallery -> antechamber -> Laboratorio or Camara.
-- Spine: Acceso -> Vestibulo -> Laboratorio, with a service exit to the east.

export type Side = "N" | "S" | "E" | "W"

-- `offset` moves the door centre along its side, from the side centre: +X on N and S sides, +Z on E and W sides.
-- A glass door is a window: it can be seen through but not crossed.
export type Door = { side: Side, offset: number, width: number, glass: boolean? }

-- `zone` is the GDD zone the room belongs to, or "Conector". One room per zone carries the label.
export type Room = {
	name: string,
	zone: string,
	label: string?,
	center: Vector2,
	size: Vector2,
	doors: { Door },
}

-- Each end sits on a room edge, centred on a door no wider than the corridor.
export type Corridor = { from: Vector2, to: Vector2, width: number }

export type Cover = { center: Vector2, size: Vector2, height: number }

export type Box = { center: Vector3, size: Vector3 }

return table.freeze({
	WallHeight = 12,
	WallThickness = 1,
	-- Invisible collision slab: there is no roof and the default jump would let stacked players climb the walls.
	CeilingY = 12,

	-- Rooms that share an edge are built once: the room listed later skips the shared stretch.
	Rooms = {
		{
			name = "Lobby",
			zone = "Sala de briefing",
			label = "Sala de briefing",
			center = Vector2.new(0, 110),
			size = Vector2.new(40, 30),
			doors = {},
		},
		{
			name = "ServiceAccess",
			zone = "Acceso de servicio",
			label = "Acceso de servicio",
			center = Vector2.new(0, -6),
			size = Vector2.new(64, 40),
			doors = {
				{ side = "N", offset = -20, width = 12 },
				{ side = "N", offset = 22, width = 8 },
				{ side = "W", offset = -12, width = 10 },
			},
		},
		{
			name = "CruceOeste",
			zone = "Conector",
			center = Vector2.new(-26, -87),
			size = Vector2.new(28, 26),
			doors = {
				{ side = "S", offset = 6, width = 12 },
				{ side = "E", offset = 7, width = 8 },
				{ side = "N", offset = -7, width = 12 },
				{ side = "W", offset = -7, width = 10 },
			},
		},
		{
			name = "CruceEste",
			zone = "Conector",
			center = Vector2.new(15, -89),
			size = Vector2.new(30, 30),
			doors = {
				{ side = "S", offset = 7, width = 8 },
				{ side = "W", offset = 9, width = 8 },
				{ side = "N", offset = -9, width = 8 },
				{ side = "E", offset = -10, width = 10 },
			},
		},
		{
			name = "ControlLobby",
			zone = "Vestíbulo de control",
			label = "Vestíbulo de control",
			center = Vector2.new(-23, -143),
			size = Vector2.new(82, 38),
			doors = {
				{ side = "S", offset = -10, width = 12 },
				{ side = "S", offset = 29, width = 8 },
				{ side = "N", offset = -27, width = 10 },
				{ side = "E", offset = 7, width = 10 },
			},
		},
		{
			name = "RecodoSur",
			zone = "Conector",
			center = Vector2.new(-14, -183),
			size = Vector2.new(88, 18),
			doors = {
				{ side = "S", offset = -36, width = 10 },
				{ side = "N", offset = 36, width = 10 },
				{ side = "E", offset = -3, width = 8 },
			},
		},
		{
			name = "ObservationLab",
			zone = "Laboratorio de observación",
			label = "Laboratorio de observación",
			center = Vector2.new(8, -239),
			size = Vector2.new(88, 26),
			doors = {
				{ side = "W", offset = 0, width = 10 },
				{ side = "S", offset = 14, width = 10 },
				{ side = "N", offset = -38, width = 8 },
				{ side = "N", offset = -16, width = 24, glass = true },
				{ side = "N", offset = 16, width = 24, glass = true },
				{ side = "E", offset = 0, width = 10 },
			},
		},
		{
			name = "ObservationGallery",
			zone = "Laboratorio de observación",
			center = Vector2.new(8, -260),
			size = Vector2.new(88, 16),
			doors = {
				{ side = "S", offset = -38, width = 8 },
				{ side = "S", offset = -16, width = 24, glass = true },
				{ side = "S", offset = 16, width = 24, glass = true },
				{ side = "N", offset = -16, width = 16, glass = true },
				{ side = "E", offset = 3, width = 8 },
			},
		},
		{
			name = "Containment",
			zone = "Cámara de contención",
			label = "Cámara de contención",
			center = Vector2.new(-10, -297),
			size = Vector2.new(60, 58),
			doors = {
				{ side = "W", offset = 12, width = 10 },
				{ side = "S", offset = 2, width = 16, glass = true },
				{ side = "E", offset = -12, width = 10 },
			},
		},
		{
			name = "RecodoOeste",
			zone = "Archivo",
			center = Vector2.new(-70, -56),
			size = Vector2.new(24, 88),
			doors = {
				{ side = "E", offset = -38, width = 10 },
				{ side = "W", offset = 6, width = 10 },
				{ side = "E", offset = 38, width = 10 },
			},
		},
		{
			name = "ArchiveA",
			zone = "Archivo",
			center = Vector2.new(-146, -58),
			size = Vector2.new(28, 64),
			doors = { { side = "E", offset = 8, width = 10 }, { side = "N", offset = -6, width = 10 } },
		},
		{
			name = "ArchiveB",
			zone = "Archivo",
			label = "Archivo",
			center = Vector2.new(-122, -128),
			size = Vector2.new(76, 76),
			doors = { { side = "S", offset = -30, width = 10 }, { side = "N", offset = 30, width = 10 } },
		},
		{
			name = "NudoOeste",
			zone = "Conector",
			center = Vector2.new(-92, -239),
			size = Vector2.new(36, 14),
			doors = {
				{ side = "S", offset = 0, width = 10 },
				{ side = "E", offset = 0, width = 10 },
				{ side = "N", offset = 12, width = 10 },
			},
		},
		{
			name = "EsquinaNO",
			zone = "Conector",
			center = Vector2.new(-80, -285),
			size = Vector2.new(10, 10),
			doors = { { side = "S", offset = 0, width = 10 }, { side = "E", offset = 0, width = 10 } },
		},
		{
			name = "Maintenance",
			zone = "Mantenimiento",
			label = "Mantenimiento",
			center = Vector2.new(120, -113),
			size = Vector2.new(80, 70),
			doors = {
				{ side = "W", offset = 14, width = 10 },
				{ side = "W", offset = -23, width = 10 },
				{ side = "N", offset = 26, width = 8 },
			},
		},
		{
			name = "NudoEste",
			zone = "Mantenimiento",
			center = Vector2.new(113, -189),
			size = Vector2.new(94, 18),
			doors = {
				{ side = "S", offset = 33, width = 8 },
				{ side = "N", offset = -43, width = 8 },
				{ side = "W", offset = 3, width = 8 },
			},
		},
		{
			name = "AntesalaEste",
			zone = "Conector",
			center = Vector2.new(74, -275),
			size = Vector2.new(20, 86),
			doors = {
				{ side = "S", offset = -4, width = 8 },
				{ side = "W", offset = 36, width = 10 },
				{ side = "W", offset = 18, width = 8 },
				{ side = "W", offset = -34, width = 10 },
			},
		},
	} :: { Room },

	Corridors = {
		{ from = Vector2.new(-20, -26), to = Vector2.new(-20, -74), width = 12 },
		{ from = Vector2.new(22, -26), to = Vector2.new(22, -74), width = 8 },
		{ from = Vector2.new(-32, -18), to = Vector2.new(-58, -18), width = 10 },
		{ from = Vector2.new(-12, -80), to = Vector2.new(0, -80), width = 8 },
		{ from = Vector2.new(-33, -100), to = Vector2.new(-33, -124), width = 12 },
		{ from = Vector2.new(6, -104), to = Vector2.new(6, -124), width = 8 },
		{ from = Vector2.new(-40, -94), to = Vector2.new(-58, -94), width = 10 },
		{ from = Vector2.new(-82, -50), to = Vector2.new(-132, -50), width = 10 },
		{ from = Vector2.new(-92, -166), to = Vector2.new(-92, -232), width = 10 },
		{ from = Vector2.new(-74, -239), to = Vector2.new(-36, -239), width = 10 },
		{ from = Vector2.new(-80, -246), to = Vector2.new(-80, -280), width = 10 },
		{ from = Vector2.new(-75, -285), to = Vector2.new(-40, -285), width = 10 },
		{ from = Vector2.new(-50, -162), to = Vector2.new(-50, -174), width = 10 },
		{ from = Vector2.new(22, -192), to = Vector2.new(22, -226), width = 10 },
		{ from = Vector2.new(30, -186), to = Vector2.new(66, -186), width = 8 },
		{ from = Vector2.new(30, -99), to = Vector2.new(80, -99), width = 10 },
		{ from = Vector2.new(18, -136), to = Vector2.new(80, -136), width = 10 },
		{ from = Vector2.new(146, -148), to = Vector2.new(146, -180), width = 8 },
		{ from = Vector2.new(70, -198), to = Vector2.new(70, -232), width = 8 },
		{ from = Vector2.new(52, -239), to = Vector2.new(64, -239), width = 10 },
		{ from = Vector2.new(52, -257), to = Vector2.new(64, -257), width = 8 },
		{ from = Vector2.new(20, -309), to = Vector2.new(64, -309), width = 10 },
	} :: { Corridor },

	-- Interior obstacles. They are as tall as the walls so that nobody can jump onto them.
	Cover = {
		{ center = Vector2.new(-20, -17), size = Vector2.new(12, 2), height = 12 },
		{ center = Vector2.new(22, -17), size = Vector2.new(8, 2), height = 12 },
		{ center = Vector2.new(0, -19), size = Vector2.new(4, 12), height = 12 },
		{ center = Vector2.new(-33, -141), size = Vector2.new(14, 4), height = 12 },
		{ center = Vector2.new(6, -137), size = Vector2.new(6, 10), height = 12 },
		{ center = Vector2.new(15, -99), size = Vector2.new(6, 8), height = 12 },
		{ center = Vector2.new(-72, -50), size = Vector2.new(2, 10), height = 12 },
		{ center = Vector2.new(-72, -18.5), size = Vector2.new(2, 11), height = 12 },
		{ center = Vector2.new(-64.5, -64), size = Vector2.new(11, 2), height = 12 },
		{ center = Vector2.new(-77.5, -34), size = Vector2.new(7, 2), height = 12 },
		{ center = Vector2.new(-146, -58), size = Vector2.new(2, 48), height = 12 },
		{ center = Vector2.new(-152.5, -99), size = Vector2.new(13, 2), height = 12 },
		{ center = Vector2.new(-91.5, -157), size = Vector2.new(13, 2), height = 12 },
		{ center = Vector2.new(-151, -131), size = Vector2.new(2, 42), height = 12 },
		{ center = Vector2.new(-135, -131), size = Vector2.new(2, 42), height = 12 },
		{ center = Vector2.new(-119, -131), size = Vector2.new(2, 42), height = 12 },
		{ center = Vector2.new(-103, -131), size = Vector2.new(2, 42), height = 12 },
		{ center = Vector2.new(8, -187), size = Vector2.new(2, 8), height = 12 },
		{ center = Vector2.new(-22, -179), size = Vector2.new(2, 8), height = 12 },
		{ center = Vector2.new(-27, -239), size = Vector2.new(2, 10), height = 12 },
		{ center = Vector2.new(22, -236), size = Vector2.new(12, 2), height = 12 },
		{ center = Vector2.new(40, -239), size = Vector2.new(2, 10), height = 12 },
		{ center = Vector2.new(-9, -309), size = Vector2.new(26, 18), height = 12 },
		{ center = Vector2.new(-24, -285), size = Vector2.new(2, 10), height = 12 },
		{ center = Vector2.new(42, -256.5), size = Vector2.new(2, 7), height = 12 },
		{ center = Vector2.new(97, -129), size = Vector2.new(18, 22), height = 12 },
		{ center = Vector2.new(123, -129), size = Vector2.new(18, 22), height = 12 },
		{ center = Vector2.new(146, -129), size = Vector2.new(12, 22), height = 12 },
		{ center = Vector2.new(97, -97), size = Vector2.new(18, 22), height = 12 },
		{ center = Vector2.new(146, -97), size = Vector2.new(12, 22), height = 12 },
		{ center = Vector2.new(84, -185), size = Vector2.new(2, 8), height = 12 },
		{ center = Vector2.new(120, -193), size = Vector2.new(2, 8), height = 12 },
		{ center = Vector2.new(69, -248), size = Vector2.new(9, 2), height = 12 },
		{ center = Vector2.new(78.5, -290), size = Vector2.new(10, 2), height = 12 },
	} :: { Cover },

	-- Where players stand outside a run, and where the party enters.
	LobbySpawn = Vector3.new(0, 0, 110),
	InsertionPoints = {
		Vector3.new(-8, 0, -2),
		Vector3.new(-4, 0, -2),
		Vector3.new(0, 0, -2),
		Vector3.new(4, 0, -2),
		Vector3.new(8, 0, -2),
	},

	-- Extraction zone inside Acceso de servicio, active only during EXTRACTION, behind a gate that opens with it.
	ExitZone = { center = Vector3.new(0, 4, 10), size = Vector3.new(60, 8, 6) } :: Box,
	ExitGate = { center = Vector3.new(0, 6, 6), size = Vector3.new(64, 12, 1) } :: Box,

	-- Objective spawn candidates (GDD section 5: variation through spawn points, not random geometry).
	Points = {
		Fuse = {
			Vector3.new(-155, 0, -30),
			Vector3.new(-156, 0, -150),
			Vector3.new(27, 0, -88),
			Vector3.new(-104, 0, -239),
			Vector3.new(156, 0, -192),
		},
		Panel = {
			Vector3.new(-8, 0, -240),
			Vector3.new(74, 0, -272),
			Vector3.new(123, 0, -97),
			Vector3.new(8, 0, -282),
			Vector3.new(-55, 0, -133),
		},
		Tape = {
			Vector3.new(-8, 0, -260),
			Vector3.new(-127, 0, -130),
			Vector3.new(158, 0, -113),
			Vector3.new(38, 0, -249),
		},
		-- Fixed sensors, one per labelled zone; the order changes every run.
		Sensor = {
			Vector3.new(-88, 0, -94),
			Vector3.new(48, 0, -265),
			Vector3.new(158, 0, -80),
		},
		SensorLabels = { "Archivo", "Laboratorio", "Mantenimiento" },
		SensorTerminal = {
			Vector3.new(-15, 0, -157),
		},
		Sample = {
			Vector3.new(140, 0, -82),
			Vector3.new(-140, 0, -160),
			Vector3.new(0, 0, -229),
			Vector3.new(14, 0, -320),
		},
		SampleLock = {
			Vector3.new(12, 0, -156),
		},
		Lever = {
			Vector3.new(16, 0, -272),
			Vector3.new(-36, 0, -322),
		},
	},

	-- El Eco (GDD section 6, "El Eco en Complejo Vesper"). Floor-level points, none in the briefing room or the
	-- service access. tests/EchoPlacement.spec.luau checks the rules these must keep.
	Echo = {
		-- Where it may appear: inside a room, clear of its doors, never in a room that is the only way through.
		Spawns = {
			Vector3.new(-154, 0, -60), -- Archivo, west aisle
			Vector3.new(-118, 0, -99), -- Archivo, south of the shelves
			Vector3.new(-31, 0, -312), -- Cámara de contención
			Vector3.new(12, 0, -263), -- observation gallery
			Vector3.new(6, 0, -246), -- Laboratorio de observación
			Vector3.new(-44, 0, -151), -- Vestíbulo de control
			Vector3.new(112, 0, -113), -- Mantenimiento, central aisle
			Vector3.new(156, 0, -143), -- Mantenimiento, south-east corner
			Vector3.new(110, 0, -189), -- east service gallery
			Vector3.new(76, 0, -282), -- east antechamber
		},
		-- Patrol circuits, one per ring; both close through the control lobby and the north rooms.
		Circuits = {
			{
				name = "AnilloOeste",
				nodes = {
					Vector3.new(-66, 0, -85),
					Vector3.new(-139, 0, -50),
					Vector3.new(-127, 0, -100),
					Vector3.new(-110, 0, -160),
					Vector3.new(-92, 0, -239),
					Vector3.new(0, 0, -246),
					Vector3.new(-50, 0, -183),
					Vector3.new(-45, 0, -135),
					Vector3.new(-26, 0, -87),
				},
			},
			{
				name = "AnilloEste",
				nodes = {
					Vector3.new(10, 0, -85),
					Vector3.new(110, 0, -113),
					Vector3.new(146, 0, -144),
					Vector3.new(140, 0, -189),
					Vector3.new(75, 0, -190),
					Vector3.new(76, 0, -262),
					Vector3.new(12, 0, -294),
					Vector3.new(46, 0, -242),
					Vector3.new(22, 0, -183),
					Vector3.new(13, 0, -130),
				},
			},
		},
	},
})
