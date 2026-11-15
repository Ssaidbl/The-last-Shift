--!strict

-- Checks the random layout of an expedition (Logic/ExpeditionPlan) over many seeds, on the real candidates of
-- Complejo Vesper. Run it in Roblox Studio in Edit mode (command bar or MCP execute_luau). It prints and returns
-- PASS or FAIL.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = require(ReplicatedStorage:WaitForChild("Shared")) :: any
local Server = ServerScriptService:WaitForChild("Server")
local ExpeditionPlan = require(Server.Logic.ExpeditionPlan) :: any
local Layout = require(Server.Map.VesperLayout) :: any
local MapService = require(Server.Services.MapService) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end

local SEEDS = 500
local GROUPS = { "Fuse", "Panel", "Tape", "Sample" }
local COUNTS = { Fuse = 2, Panel = 2, Tape = 1, Sample = 1 }
local OWNER = { Fuse = "RestorePower", Panel = "RestorePower", Tape = "RecoverTape", Sample = "SecureSample" }

local function input(overrides: { [string]: any }?): any
	local base: { [string]: any } = {
		objectiveIds = Shared.Objectives.Ids,
		perRun = Shared.GameConfig.ObjectivesPerRun,
		candidates = {
			Fuse = Layout.Points.Fuse,
			Panel = Layout.Points.Panel,
			Tape = Layout.Points.Tape,
			Sample = Layout.Points.Sample,
		},
		sensorCount = #Layout.Points.Sensor,
		areaOf = MapService.getArea,
		usable = function(_point: Vector3): boolean
			return true
		end,
	}
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

-- Reproducible: one seed, one plan.
local reproducible = true
local signatures: { [string]: boolean } = {}
local distinct = 0
for seed = 1, SEEDS do
	local first = ExpeditionPlan.build(seed, input())
	local second = ExpeditionPlan.build(seed, input())
	if first.signature ~= second.signature or first.seed ~= seed then
		reproducible = false
	end
	for group, points in first.points do
		for index, point in points do
			if second.points[group][index] ~= point then
				reproducible = false
			end
		end
	end
	if not signatures[first.signature] then
		signatures[first.signature] = true
		distinct += 1
	end
end
check("the same seed gives the same plan", reproducible)
check("different seeds give many different plans", distinct > SEEDS / 4)

-- Shape: right objectives, right props, all from the candidates, none twice.
local shapeOk, spreadOk, sensorsOk = true, true, true
local seen: { [string]: { [Vector3]: boolean } } = { Fuse = {}, Panel = {}, Tape = {}, Sample = {} }
local seenOrders: { [string]: boolean } = {}
for seed = 1, SEEDS do
	local plan = ExpeditionPlan.build(seed, input())
	if #plan.selected ~= Shared.GameConfig.ObjectivesPerRun then
		shapeOk = false
	end
	for _, group in GROUPS do
		local points = plan.points[group]
		local expected = if table.find(plan.selected, OWNER[group]) then COUNTS[group] else nil
		if (points and #points) ~= expected then
			shapeOk = false
		end
		for index, point in points or {} do
			if not table.find(Layout.Points[group], point) or table.find(points, point) ~= index then
				shapeOk = false
			end
			seen[group][point] = true
		end
	end
	-- Spread: replaying the draw (objectives in order, their groups in order), every prop went to one of the
	-- least-used areas its group still offered. So two props share an area only when the group had no other choice.
	local areas: { [string]: number } = {}
	for _, id in plan.selected do
		for _, group in GROUPS do
			if OWNER[group] == id then
				local pool = table.clone(Layout.Points[group])
				for _, point in plan.points[group] do
					local least = math.huge
					for _, candidate in pool do
						least = math.min(least, areas[MapService.getArea(candidate)] or 0)
					end
					local area = MapService.getArea(point)
					if (areas[area] or 0) ~= least then
						spreadOk = false
					end
					areas[area] = (areas[area] or 0) + 1
					table.remove(pool, table.find(pool, point))
				end
			end
		end
	end
	local fuses, panels = plan.points.Fuse, plan.points.Panel
	if fuses and MapService.getArea(fuses[1]) == MapService.getArea(fuses[2]) then
		spreadOk = false
	end
	if panels and MapService.getArea(panels[1]) == MapService.getArea(panels[2]) then
		spreadOk = false
	end
	local order = plan.sensorOrder
	if #order ~= 3 or not (table.find(order, 1) and table.find(order, 2) and table.find(order, 3)) then
		sensorsOk = false
	end
	seenOrders[table.concat(order, ",")] = true
end
check("every plan has the right objectives and props, from the candidates, none twice", shapeOk)
check("props go to the least-used areas, and the two fuses and the two panels never share one", spreadOk)
check("the sensor order is a permutation of the three sensors", sensorsOk)
local orderCount = 0
for _ in seenOrders do
	orderCount += 1
end
check("every sensor order comes up", orderCount == 6)
for _, group in GROUPS do
	local used = 0
	for _ in seen[group] do
		used += 1
	end
	check(`every {group} candidate is used by some seed`, used == #Layout.Points[group])
end

-- Unusable candidates are never chosen while enough usable ones remain.
local blocked = { [Layout.Points.Fuse[1]] = true, [Layout.Points.Tape[2]] = true, [Layout.Points.Sample[3]] = true }
local avoided = true
for seed = 1, SEEDS do
	local plan = ExpeditionPlan.build(
		seed,
		input({
			usable = function(point: Vector3): boolean
				return not blocked[point]
			end,
		})
	)
	for _, points in plan.points do
		for _, point in points do
			if blocked[point] then
				avoided = false
			end
		end
	end
end
check("an unusable candidate is never chosen", avoided)

-- A rejected candidate is never used, even when its group runs short: the objective that needs it is left out.
-- One usable fuse is not enough for "Restaurar suministro", so runs are built from the other four objectives.
local function onlyUsable(usablePoints: { Vector3 }): (Vector3) -> boolean
	return function(point: Vector3): boolean
		return table.find(usablePoints, point) ~= nil
	end
end
local function except(rejected: { Vector3 }): (Vector3) -> boolean
	return function(point: Vector3): boolean
		return table.find(rejected, point) == nil
	end
end
local oneFuse = except({ Layout.Points.Fuse[2], Layout.Points.Fuse[3], Layout.Points.Fuse[4], Layout.Points.Fuse[5] })
local shortGroupOk = true
local othersSeen: { [string]: boolean } = {}
for seed = 1, SEEDS do
	local plan = ExpeditionPlan.build(seed, input({ usable = oneFuse }))
	if not plan or table.find(plan.selected, "RestorePower") or plan.points.Fuse or plan.points.Panel then
		shortGroupOk = false
	else
		for _, id in plan.selected do
			othersSeen[id] = true
		end
	end
end
check("an objective whose group is short of usable candidates is never selected", shortGroupOk)
check(
	"and the runs are built from the other objectives",
	othersSeen.RecoverTape and othersSeen.CalibrateSensors and othersSeen.SecureSample and othersSeen.ReleaseExtraction
)

-- Exactly one set of objectives can be placed (no fuse and no tape is usable): every run is that set, and its
-- sample is the only usable one.
local oneSample = Layout.Points.Sample[2]
local oneSet = onlyUsable({ oneSample })
local otherSetOk = true
for seed = 1, SEEDS do
	local plan = ExpeditionPlan.build(seed, input({ usable = oneSet }))
	local sorted = plan and table.clone(plan.selected)
	if sorted then
		table.sort(sorted)
	end
	if
		not (plan and sorted)
		or table.concat(sorted, ",") ~= "CalibrateSensors,ReleaseExtraction,SecureSample"
		or plan.points.Sample[1] ~= oneSample
		or plan.points.Tape
		or plan.points.Fuse
	then
		otherSetOk = false
	end
end
check("with one viable set of objectives every run is that set, on usable candidates only", otherSetOk)

-- Nothing is usable (the map check has not approved anything): only the two objectives with fixed anchors could
-- be placed, a run needs three, so there is no plan, and the reason says what is missing.
local noPlan, reason = ExpeditionPlan.build(1, input({ usable = onlyUsable({}) }))
check("with every candidate rejected there is no plan", noPlan == nil)
check(
	"and the reason names what cannot be placed",
	type(reason) == "string"
		and string.find(reason, "only 2 of the 3", 1, true) ~= nil
		and string.find(reason, "RestorePower needs 2 Fuse and 0 are usable", 1, true) ~= nil
		and string.find(reason, "RecoverTape needs 1 Tape", 1, true) ~= nil
		and string.find(reason, "SecureSample needs 1 Sample", 1, true) ~= nil
)
local healthy, noReason = ExpeditionPlan.build(1, input())
check("a plan that exists carries no reason", healthy ~= nil and noReason == nil)

-- Before the map check has run (it never runs in Edit mode) no candidate reads as usable, so nothing can be
-- laid out: "not checked yet" is not "valid".
local unchecked = true
for _, group in GROUPS do
	for _, point in Layout.Points[group] do
		if MapService.isUsable(point) then
			unchecked = false
		end
	end
end
check("a candidate the map check has not approved is not usable", unchecked and not MapService.isCheckFinished())
check(
	"and no plan is built while the map check is pending",
	ExpeditionPlan.build(1, input({ usable = MapService.isUsable })) == nil
)

-- An expedition does not repeat the layout of the one before it.
local neverRepeats = true
local previous: string? = nil
for seed = 1, SEEDS do
	local plan = ExpeditionPlan.build(seed, input({ previous = previous }))
	if plan.signature == previous then
		neverRepeats = false
	end
	previous = plan.signature
end
check("consecutive expeditions never share a layout", neverRepeats)

local avoidsOwnResult = true
for seed = 1, SEEDS do
	local plain = ExpeditionPlan.build(seed, input())
	local again = ExpeditionPlan.build(seed, input({ previous = plain.signature }))
	if again.signature == plain.signature then
		avoidsOwnResult = false
	end
end
check("a seed that would repeat the previous layout gives another one", avoidsOwnResult)

-- Two layouts exist (the tape in one of two spots): the other one is always chosen. One layout: it is accepted.
local twoSpots = { Vector3.new(1, 0, 0), Vector3.new(2, 0, 0) }
local function tapeOnly(spots: { Vector3 }, previousSignature: string?): any
	return input({
		objectiveIds = { "RecoverTape" },
		perRun = 1,
		candidates = { Fuse = {}, Panel = {}, Sample = {}, Tape = spots },
		previous = previousSignature,
	})
end
local alternates = true
for seed = 1, 100 do
	local first = ExpeditionPlan.build(seed, tapeOnly(twoSpots, nil))
	local second = ExpeditionPlan.build(seed, tapeOnly(twoSpots, first.signature))
	if second.signature == first.signature then
		alternates = false
	end
end
check("with two possible layouts the other one is chosen", alternates)
local only = ExpeditionPlan.build(1, tapeOnly({ twoSpots[1] }, nil))
local onlyAgain = ExpeditionPlan.build(2, tapeOnly({ twoSpots[1] }, only.signature))
check("with a single possible layout it is used again", onlyAgain.signature == only.signature)

local result = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] ExpeditionPlan.spec {result}`)
return result
