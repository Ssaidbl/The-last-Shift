--!strict

-- Logic and data checks for Sprint 2. There is no local Luau runtime, so run this in Roblox Studio after a Rojo
-- sync or build: paste it into the command bar (or MCP execute_luau, Edit mode). It prints and returns PASS or FAIL.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = require(ReplicatedStorage:WaitForChild("Shared")) :: any
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Server = ServerScriptService:WaitForChild("Server")
local MatchRules = require(Server.Logic.MatchRules) :: any
local Layout = require(Server.Map.VesperLayout) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end

-- pick: right count, no duplicates, and every objective can be chosen.
local ids = Shared.Objectives.Ids
local everSeen: { [string]: boolean } = {}
local allDistinct = true
for seed = 1, 500 do
	local picked = MatchRules.pick(ids, Shared.GameConfig.ObjectivesPerRun, Random.new(seed))
	local seen: { [string]: boolean } = {}
	if #picked ~= Shared.GameConfig.ObjectivesPerRun then
		allDistinct = false
	end
	for _, id in picked do
		if seen[id] then
			allDistinct = false
		end
		seen[id] = true
		everSeen[id] = true
	end
end
check("pick returns ObjectivesPerRun distinct objectives", allDistinct)
for _, id in ids do
	check(`objective {id} can be selected`, everSeen[id] == true)
end
check("pick rejects more than the list holds", not pcall(MatchRules.pick, { 1 }, 2, Random.new(1)))

-- Sensor calibration order.
local order = { 2, 3, 1 }
check("first right sensor advances", MatchRules.sensorStep(order, 0, 2) == 1)
check("second right sensor advances", MatchRules.sensorStep(order, 1, 3) == 2)
check("last right sensor completes", MatchRules.sensorStep(order, 2, 1) == 3)
check("wrong sensor resets", MatchRules.sensorStep(order, 1, 1) == 0)
check("wrong first sensor stays at 0", MatchRules.sensorStep(order, 0, 3) == 0)

-- Sustained prompt holds, including a late end from an interrupted interaction.
local hold = MatchRules.beginHold("panel_1", 1)
hold = MatchRules.beginHold("panel_2", 2)
check("new hold replaces an earlier prompt hold", hold.interactionId == "panel_2" and hold.at == 2)
hold = MatchRules.endHold(hold, "panel_1", 3)
check("late end from interrupted prompt invalidates the newer hold", hold == nil)
hold = MatchRules.beginHold("panel_1", 4)
hold = MatchRules.endHold(hold, "panel_1", 6)
check("matching end records a completed hold", hold ~= nil and hold.endedAt == 6 and hold.at == 4)
hold = MatchRules.endHold(hold, "panel_1", 7)
check("duplicate hold end cannot extend a completed hold", hold == nil)

-- Extraction levers.
local window = Shared.GameConfig.LeverWindowSeconds
check("levers inside the window complete", MatchRules.leversComplete({ 0, window }, 2, window))
check("levers outside the window do not", not MatchRules.leversComplete({ 0, window + 1 }, 2, window))
check("one lever is not enough", not MatchRules.leversComplete({ 5, nil }, 2, window))

-- Outcome (GDD section 4: at least one extracted player wins).
local outcome, reason = MatchRules.extractionOutcome(1)
check("one extraction is a success", outcome == "success" and reason == "extracted")
outcome, reason = MatchRules.extractionOutcome(0)
check("no extraction is a failure", outcome == "failure" and reason == "no_extraction")

-- Downed members (GDD section 4, "Incapacitación y rescate").
check("a solo member with a recovery left gets up alone", MatchRules.downExpiry(1, 1) == "recover")
check("a solo member with no recovery left is out", MatchRules.downExpiry(1, 0) == "incapacitated")
check("in a party nobody gets up alone", MatchRules.downExpiry(2, 1) == "incapacitated")
check("an active member keeps the run going", MatchRules.partyCanContinue({ "downed", "active" }, 0))
check("a solo downed member with a recovery left keeps it going", MatchRules.partyCanContinue({ "downed" }, 1))
check("a solo downed member without one does not", not MatchRules.partyCanContinue({ "downed" }, 0))
check(
	"a party with everybody downed cannot continue, recovery or not",
	not MatchRules.partyCanContinue({ "downed", "downed" }, 1)
)
check(
	"a downed member whose teammates are all out cannot be rescued",
	not MatchRules.partyCanContinue({ "downed", "disconnected", "incapacitated", "extracted" }, 1)
)
check("nobody left cannot continue", not MatchRules.partyCanContinue({ "incapacitated", "extracted" }, 1))
-- One fall, resolved once: this is the function MatchService calls from the rescue request and from the timer.
-- The limit is the server clock (downedAt + 20 s), not the moment the timer happens to run.
local LIMIT = Shared.GameConfig.DownedSeconds
local function fallAt(downedAt: number): any
	return { downedAt = downedAt }
end
local function resolveIn(fall: any, cause: string, now: number, partySize: number?, recoveries: number?): any
	return MatchRules.resolveFall(fall, cause, now, LIMIT, partySize or 2, recoveries or 0)
end
local fall = fallAt(100)
check("a rescue just before the limit lifts the member", resolveIn(fall, "rescue", 100 + LIMIT - 0.001) == "rescued")
check("a rescue right after the fall lifts the member", resolveIn(fallAt(100), "rescue", 100) == "rescued")
fall = fallAt(100)
check(
	"a rescue exactly at the limit expires the fall instead",
	resolveIn(fall, "rescue", 100 + LIMIT) == "incapacitated"
)
check("and that fall stays expired", fall.outcome == "incapacitated")
fall = fallAt(100)
check(
	"a rescue after the limit expires the fall instead",
	resolveIn(fall, "rescue", 100 + LIMIT + 5) == "incapacitated"
)
-- Request first, timer second.
fall = fallAt(100)
check("request then timer: the request rescues", resolveIn(fall, "rescue", 110) == "rescued")
check("request then timer: the timer changes nothing", resolveIn(fall, "timer", 100 + LIMIT) == nil)
check("request then timer: the member stays rescued", fall.outcome == "rescued")
-- Timer first, request second.
fall = fallAt(100)
check("timer then request: the timer expires the fall", resolveIn(fall, "timer", 100 + LIMIT) == "incapacitated")
check("timer then request: the request changes nothing", resolveIn(fall, "rescue", 100 + LIMIT + 0.01) == nil)
check("timer then request: the member stays out", fall.outcome == "incapacitated")
-- The request is handled at the limit, before the timer callback has run.
fall = fallAt(100)
check("late request before the timer ran: not accepted", resolveIn(fall, "rescue", 100 + LIMIT) == "incapacitated")
check("late request before the timer ran: the timer then changes nothing", resolveIn(fall, "timer", 100 + LIMIT) == nil)
check("late request before the timer ran: a second request changes nothing", resolveIn(fall, "rescue", 105) == nil)
check("late request before the timer ran: the member stays out", fall.outcome == "incapacitated")
-- Two rescue requests: one rescue.
fall = fallAt(100)
check("two requests: the first rescues", resolveIn(fall, "rescue", 103) == "rescued")
check("two requests: the second changes nothing", resolveIn(fall, "rescue", 103) == nil and fall.outcome == "rescued")
-- Solo: the timer gives the automatic recovery once; without it the member is out.
fall = fallAt(100)
check("solo: the timer recovers the member", resolveIn(fall, "timer", 100 + LIMIT, 1, 1) == "recover")
check(
	"solo: a second timer changes nothing",
	resolveIn(fall, "timer", 100 + LIMIT, 1, 1) == nil and fall.outcome == "recover"
)
check(
	"solo with no recovery left: the timer puts the member out",
	resolveIn(fallAt(100), "timer", 100 + LIMIT, 1, 0) == "incapacitated"
)
check(
	"a timer that runs late still expires the fall",
	resolveIn(fallAt(100), "timer", 100 + LIMIT + 3) == "incapacitated"
)

check("a solo member who is out for good cannot continue", not MatchRules.partyCanContinue({ "incapacitated" }, 1))
check("an empty party cannot continue", not MatchRules.partyCanContinue({}, 1))
check(
	"downed and rescue timings are configured",
	Shared.GameConfig.DownedSeconds == 20
		and Shared.GameConfig.RescueHoldSeconds == 3
		and Shared.GameConfig.SoloAutoRecoveries == 1
)

-- Data consistency.
check("five objectives defined", #ids == 5)
check("objectives per run fits the list", Shared.GameConfig.ObjectivesPerRun <= #ids)
local feedbackRemote = Remotes:FindFirstChild("InteractionFeedback")
check("InteractionFeedback remote is declared", feedbackRemote ~= nil and feedbackRemote:IsA("RemoteEvent"))
local snapshotRequestRemote = Remotes:FindFirstChild("RequestMissionSnapshot")
check(
	"RequestMissionSnapshot remote is declared",
	snapshotRequestRemote ~= nil and snapshotRequestRemote:IsA("RemoteEvent")
)
check(
	"RequestMissionSnapshot is client-to-server",
	table.find(Shared.RemoteContracts.ClientToServer, "RequestMissionSnapshot") ~= nil
)
check(
	"RequestMissionSnapshot is not server-to-client",
	table.find(Shared.RemoteContracts.ServerToClient, "RequestMissionSnapshot") == nil
)
check(
	"InteractionFeedback is server-to-client",
	table.find(Shared.RemoteContracts.ServerToClient, "InteractionFeedback") ~= nil
)
check(
	"InteractionFeedback is not client-to-server",
	table.find(Shared.RemoteContracts.ClientToServer, "InteractionFeedback") == nil
)
local remoteNames: { [string]: boolean } = {}
local remotesAreUnique = true
for _, direction in { Shared.RemoteContracts.ClientToServer, Shared.RemoteContracts.ServerToClient } do
	for _, name in direction do
		if remoteNames[name] then
			remotesAreUnique = false
		end
		remoteNames[name] = true
	end
end
check("remote names are unique across directions", remotesAreUnique)
check("ten remotes are declared", #Shared.RemoteContracts.ClientToServer + #Shared.RemoteContracts.ServerToClient == 10)
local sprintRemote = Remotes:FindFirstChild("RequestSprint")
check("RequestSprint remote is declared", sprintRemote ~= nil and sprintRemote:IsA("RemoteEvent"))
check(
	"RequestSprint is client-to-server only",
	table.find(Shared.RemoteContracts.ClientToServer, "RequestSprint") ~= nil
		and table.find(Shared.RemoteContracts.ServerToClient, "RequestSprint") == nil
)
local points = Layout.Points
check("two fuse spots available", #points.Fuse >= 2)
check("two panel spots available", #points.Panel >= 2)
check("three sensors with labels", #points.Sensor == 3 and #points.SensorLabels == 3)
check("two levers", #points.Lever == 2)
check("insertion spots for a full party", #Layout.InsertionPoints >= Shared.GameConfig.MaxPlayers)

-- Map A geometry and fixed anchors (docs/design/DECISIONS.md, "Map A"). Coordinates are X/Z studs.
local function inRect(x: number, z: number, center: Vector2, size: Vector2): boolean
	return math.abs(x - center.X) <= size.X / 2 and math.abs(z - center.Y) <= size.Y / 2
end
local function roomAt(x: number, z: number): any
	for _, room in Layout.Rooms do
		if inRect(x, z, room.center, room.size) then
			return room
		end
	end
	return nil
end
local function zoneAt(point: Vector3): string?
	local room = roomAt(point.X, point.Z)
	return if room then room.zone else nil
end
local function onFloor(point: Vector3): boolean
	for _, cover in Layout.Cover do
		if inRect(point.X, point.Z, cover.center, cover.size) then
			return false
		end
	end
	if roomAt(point.X, point.Z) then
		return true
	end
	for _, corridor in Layout.Corridors do
		local span = corridor.to - corridor.from
		local size = Vector2.new(
			math.abs(span.X) + (if span.X == 0 then corridor.width else 0),
			math.abs(span.Y) + (if span.Y == 0 then corridor.width else 0)
		)
		if inRect(point.X, point.Z, (corridor.from + corridor.to) / 2, size) then
			return true
		end
	end
	return false
end
local function doorCenter(room: any, door: any): Vector2
	local half = room.size / 2
	if door.side == "N" or door.side == "S" then
		local z = room.center.Y + (if door.side == "N" then -half.Y else half.Y)
		return Vector2.new(room.center.X + door.offset, z)
	end
	local x = room.center.X + (if door.side == "E" then half.X else -half.X)
	return Vector2.new(x, room.center.Y + door.offset)
end
-- A corridor end must sit on a walkable door no wider than the corridor, or it would leave a gap to the void.
local function meetsDoor(point: Vector2, width: number): boolean
	for _, room in Layout.Rooms do
		for _, door in room.doors do
			if not door.glass and door.width <= width and (doorCenter(room, door) - point).Magnitude < 0.01 then
				return true
			end
		end
	end
	return false
end
local corridorsMeetDoors = true
for _, corridor in Layout.Corridors do
	if not (meetsDoor(corridor.from, corridor.width) and meetsDoor(corridor.to, corridor.width)) then
		corridorsMeetDoors = false
	end
end
check("every corridor end is centred on a door", corridorsMeetDoors)

-- Every door, glass or not, opens onto a corridor end or onto the same door of a room that shares the edge.
local doorsLeadSomewhere = true
for _, room in Layout.Rooms do
	for _, door in room.doors do
		local center = doorCenter(room, door)
		local connected = false
		for _, corridor in Layout.Corridors do
			if (corridor.from - center).Magnitude < 0.01 or (corridor.to - center).Magnitude < 0.01 then
				connected = true
			end
		end
		for _, other in Layout.Rooms do
			for _, otherDoor in other.doors do
				local same = otherDoor.width == door.width and (otherDoor.glass == true) == (door.glass == true)
				if other ~= room and same and (doorCenter(other, otherDoor) - center).Magnitude < 0.01 then
					connected = true
				end
			end
		end
		if not connected then
			doorsLeadSomewhere = false
		end
	end
end
check("every door leads to a corridor or a neighbouring room", doorsLeadSomewhere)

local pointsOnFloor = true
for group, list in points do
	if group ~= "SensorLabels" then
		for _, point in list do
			if not onFloor(point) then
				pointsOnFloor = false
			end
		end
	end
end
check("every objective point stands on floor outside cover", pointsOnFloor)
check(
	"terminal and sample lock are in the control lobby",
	zoneAt(points.SensorTerminal[1]) == "Vestíbulo de control"
		and zoneAt(points.SampleLock[1]) == "Vestíbulo de control"
)
check(
	"levers are in the containment chamber",
	zoneAt(points.Lever[1]) == "Cámara de contención" and zoneAt(points.Lever[2]) == "Cámara de contención"
)
local sensorsInZones = true
for index, label in points.SensorLabels do
	local zone = zoneAt(points.Sensor[index])
	if zone == nil or string.find(zone, label, 1, true) ~= 1 then
		sensorsInZones = false
	end
end
check("each sensor is in the zone its label names", sensorsInZones)

local entryInAccess = zoneAt(Layout.ExitZone.center) == "Acceso de servicio"
for _, point in Layout.InsertionPoints do
	if zoneAt(point) ~= "Acceso de servicio" or not onFloor(point) then
		entryInAccess = false
	end
end
check("insertion points and exit zone are in the service access", entryInAccess)
check("lobby spawn is in the briefing room", zoneAt(Layout.LobbySpawn) == "Sala de briefing")

-- The closed gate must wall the exit zone off from the insertion side across the whole service access.
local access = roomAt(Layout.ExitZone.center.X, Layout.ExitZone.center.Z)
local gate = Layout.ExitGate
check(
	"exit gate spans the service access between insertion and exit",
	access ~= nil
		and gate.size.X >= access.size.X
		and gate.center.Z > Layout.InsertionPoints[1].Z
		and gate.center.Z < Layout.ExitZone.center.Z - Layout.ExitZone.size.Z / 2
)

local labelCount: { [string]: number } = {}
for _, room in Layout.Rooms do
	if room.label then
		labelCount[room.label] = (labelCount[room.label] or 0) + 1
	end
end
local oneLabelPerZone = true
for _, zone in
	{
		"Sala de briefing",
		"Acceso de servicio",
		"Vestíbulo de control",
		"Archivo",
		"Mantenimiento",
		"Laboratorio de observación",
		"Cámara de contención",
	}
do
	if labelCount[zone] ~= 1 then
		oneLabelPerZone = false
	end
end
check("each zone has exactly one labelled room", oneLabelPerZone)

local result = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] MatchRules.spec {result}`)
return result
