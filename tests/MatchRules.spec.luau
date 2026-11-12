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
check("nine remotes are declared", #Shared.RemoteContracts.ClientToServer + #Shared.RemoteContracts.ServerToClient == 9)
local points = Layout.Points
check("two fuse spots available", #points.Fuse >= 2)
check("two panel spots available", #points.Panel >= 2)
check("three sensors with labels", #points.Sensor == 3 and #points.SensorLabels == 3)
check("two levers", #points.Lever == 2)
check("insertion spots for a full party", #Layout.InsertionPoints >= Shared.GameConfig.MaxPlayers)

local result = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] MatchRules.spec {result}`)
return result
