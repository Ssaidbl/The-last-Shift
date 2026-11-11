--!strict

-- Temporary graybox of Complejo Vesper (GDD v1.2 sections 3 and 5). Data only; MapService builds it.
-- Coordinates are studs on the X/Z plane, floor at Y = 0. "N" is -Z, "S" is +Z, "E" is +X, "W" is -X.
-- Main route: Acceso de servicio -> Vestibulo -> Laboratorio -> Camara de contencion.
-- Service routes: Archivo -> west corridor -> Camara, and Mantenimiento -> east corridor -> Camara.

export type Side = "N" | "S" | "E" | "W"

export type Room = {
	name: string,
	label: string?,
	center: Vector2,
	size: Vector2,
	doors: { Side },
}

export type Corridor = { from: Vector2, to: Vector2 }

export type Box = { center: Vector3, size: Vector3 }

return table.freeze({
	WallHeight = 12,
	WallThickness = 1,
	DoorWidth = 10,
	CorridorWidth = 10,
	ServiceAccessWidth = 30,
	ExitGateZ = 6,

	Rooms = {
		{
			name = "Lobby",
			label = "Sala de briefing",
			center = Vector2.new(0, 90),
			size = Vector2.new(40, 30),
			doors = {},
		},
		{
			name = "ServiceAccess",
			label = "Acceso de servicio",
			center = Vector2.new(0, 0),
			size = Vector2.new(30, 30),
			doors = { "N" },
		},
		{
			name = "ControlLobby",
			label = "Vestíbulo de control",
			center = Vector2.new(0, -60),
			size = Vector2.new(40, 40),
			doors = { "N", "S", "E", "W" },
		},
		{
			name = "Archive",
			label = "Archivo",
			center = Vector2.new(-60, -60),
			size = Vector2.new(30, 30),
			doors = { "E", "N" },
		},
		{
			name = "Maintenance",
			label = "Mantenimiento",
			center = Vector2.new(60, -60),
			size = Vector2.new(30, 40),
			doors = { "W", "N" },
		},
		{
			name = "ObservationLab",
			label = "Laboratorio de observación",
			center = Vector2.new(0, -130),
			size = Vector2.new(40, 50),
			doors = { "S", "N" },
		},
		{
			name = "Containment",
			label = "Cámara de contención",
			center = Vector2.new(0, -205),
			size = Vector2.new(40, 40),
			doors = { "S", "E", "W" },
		},
		{ name = "WestJunction", center = Vector2.new(-60, -205), size = Vector2.new(10, 10), doors = { "S", "E" } },
		{ name = "EastJunction", center = Vector2.new(60, -205), size = Vector2.new(10, 10), doors = { "S", "W" } },
	} :: { Room },

	Corridors = {
		{ from = Vector2.new(0, -15), to = Vector2.new(0, -40) }, -- Acceso -> Vestibulo
		{ from = Vector2.new(-20, -60), to = Vector2.new(-45, -60) }, -- Vestibulo -> Archivo
		{ from = Vector2.new(20, -60), to = Vector2.new(45, -60) }, -- Vestibulo -> Mantenimiento
		{ from = Vector2.new(0, -80), to = Vector2.new(0, -105) }, -- Vestibulo -> Laboratorio
		{ from = Vector2.new(0, -155), to = Vector2.new(0, -185) }, -- Laboratorio -> Camara
		{ from = Vector2.new(-60, -75), to = Vector2.new(-60, -200) }, -- west service route
		{ from = Vector2.new(-55, -205), to = Vector2.new(-20, -205) },
		{ from = Vector2.new(60, -80), to = Vector2.new(60, -200) }, -- east service route
		{ from = Vector2.new(55, -205), to = Vector2.new(20, -205) },
	} :: { Corridor },

	-- Where players stand outside a run, and where the party enters.
	LobbySpawn = Vector3.new(0, 0, 90),
	InsertionPoints = {
		Vector3.new(-8, 0, -3),
		Vector3.new(-4, 0, -3),
		Vector3.new(0, 0, -3),
		Vector3.new(4, 0, -3),
		Vector3.new(8, 0, -3),
	},

	-- Extraction zone inside Acceso de servicio, active only during EXTRACTION.
	ExitZone = { center = Vector3.new(0, 4, 10), size = Vector3.new(20, 8, 6) } :: Box,

	-- Objective spawn candidates (GDD section 5: variation through spawn points, not random geometry).
	Points = {
		Fuse = {
			Vector3.new(68, 0, -48),
			Vector3.new(52, 0, -75),
			Vector3.new(-70, 0, -50),
			Vector3.new(-15, 0, -75),
		},
		Panel = {
			Vector3.new(70, 0, -70),
			Vector3.new(-15, 0, -110),
			Vector3.new(-50, 0, -70),
			Vector3.new(12, 0, -10),
		},
		Tape = {
			Vector3.new(0, 0, -150),
			Vector3.new(15, 0, -120),
			Vector3.new(-70, 0, -70),
		},
		-- Fixed sensors; the order changes every run.
		Sensor = {
			Vector3.new(-50, 0, -50),
			Vector3.new(-15, 0, -145),
			Vector3.new(55, 0, -45),
		},
		SensorLabels = { "Archivo", "Laboratorio", "Mantenimiento" },
		SensorTerminal = { Vector3.new(15, 0, -50) },
		Sample = {
			Vector3.new(15, 0, -150),
			Vector3.new(-62, 0, -62),
			Vector3.new(52, 0, -55),
		},
		SampleLock = { Vector3.new(-15, 0, -50) },
		Lever = {
			Vector3.new(-15, 0, -215),
			Vector3.new(15, 0, -215),
		},
	},
})
