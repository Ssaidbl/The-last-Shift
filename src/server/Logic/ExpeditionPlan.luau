--!strict

-- An expedition's random layout, built from one seed (GDD v1.2 section 5, "Variación por expedición"): which
-- objectives, where their movable props appear and the sensor order. Pure, so tests/ExpeditionPlan.spec.luau can
-- check it: the same seed and input always give the same plan.

local MatchRules = require(script.Parent.MatchRules)

export type Input = {
	objectiveIds: { string },
	perRun: number,
	candidates: { [string]: { Vector3 } }, -- per group: Fuse, Panel, Tape, Sample
	sensorCount: number,
	areaOf: (point: Vector3) -> string, -- props are spread over different areas when possible
	usable: (point: Vector3) -> boolean, -- true only for a candidate that passed the map check
	previous: string?, -- signature of the last plan, which this one avoids repeating
}

export type Plan = {
	seed: number,
	selected: { string },
	points: { [string]: { Vector3 } },
	sensorOrder: { number },
	signature: string, -- equal for two plans that place the same things in the same spots
}

-- Fuses and panels an expedition places for "Restaurar suministro".
local PANEL_COUNT = 2
-- Movable props each objective places. The other objectives only use fixed anchors.
local SLOTS: { [string]: { { group: string, count: number } } } = {
	RestorePower = { { group = "Fuse", count = PANEL_COUNT }, { group = "Panel", count = PANEL_COUNT } },
	RecoverTape = { { group = "Tape", count = 1 } },
	SecureSample = { { group = "Sample", count = 1 } },
}
-- shortcut: a repeated plan is re-rolled this many times, so "never the same twice" holds with probability
-- 1 - 2^-32 when only two plans exist; enumerate the alternatives if that ever matters.
local REROLLS = 32

local function pointKey(point: Vector3): string
	return `{point.X}:{point.Z}`
end

local function usableCandidates(input: Input, group: string): { Vector3 }
	local pool: { Vector3 } = {}
	for _, point in input.candidates[group] do
		if input.usable(point) then
			table.insert(pool, point)
		end
	end
	return pool
end

-- The objectives whose movable props all fit in usable candidates, and what the others lack.
-- No two objectives share a group, so each one can be judged on its own.
local function placeable(input: Input): ({ string }, { string })
	local objectives: { string } = {}
	local problems: { string } = {}
	for _, id in input.objectiveIds do
		local fits = true
		for _, slot in SLOTS[id] or {} do
			local usable = #usableCandidates(input, slot.group)
			if usable < slot.count then
				fits = false
				table.insert(problems, `{id} needs {slot.count} {slot.group} and {usable} are usable`)
			end
		end
		if fits then
			table.insert(objectives, id)
		end
	end
	return objectives, problems
end

-- `objectives` are placeable, so every pool below holds enough usable candidates: a rejected one is never used.
local function roll(random: Random, input: Input, seed: number, objectives: { string }): Plan
	local selected = MatchRules.pick(objectives, input.perRun, random)
	local points: { [string]: { Vector3 } } = {}
	local usedAreas: { [string]: number } = {}

	for _, id in selected do
		for _, slot in SLOTS[id] or {} do
			local pool = usableCandidates(input, slot.group)
			local chosen: { Vector3 } = {}
			for _ = 1, slot.count do
				-- Only the candidates in the areas this plan has used least so far.
				local least = math.huge
				for _, point in pool do
					least = math.min(least, usedAreas[input.areaOf(point)] or 0)
				end
				local options: { number } = {}
				for index, point in pool do
					if (usedAreas[input.areaOf(point)] or 0) == least then
						table.insert(options, index)
					end
				end
				local point = table.remove(pool, options[random:NextInteger(1, #options)]) :: Vector3
				local area = input.areaOf(point)
				usedAreas[area] = (usedAreas[area] or 0) + 1
				table.insert(chosen, point)
			end
			points[slot.group] = chosen
		end
	end

	local sensors: { number } = {}
	for index = 1, input.sensorCount do
		sensors[index] = index
	end
	local sensorOrder = MatchRules.pick(sensors, input.sensorCount, random)

	-- The signature ignores the order in which things were drawn.
	local parts: { string } = {}
	local sortedIds = table.clone(selected)
	table.sort(sortedIds)
	table.insert(parts, table.concat(sortedIds, ","))
	local groups: { string } = {}
	for group in points do
		table.insert(groups, group)
	end
	table.sort(groups)
	for _, group in groups do
		local keys: { string } = {}
		for _, point in points[group] do
			table.insert(keys, pointKey(point))
		end
		table.sort(keys)
		table.insert(parts, `{group}={table.concat(keys, ",")}`)
	end
	if table.find(selected, "CalibrateSensors") then
		table.insert(parts, `Sensors={table.concat(sensorOrder, ",")}`)
	end

	return {
		seed = seed,
		selected = selected,
		points = points,
		sensorOrder = sensorOrder,
		signature = table.concat(parts, "|"),
	}
end

local ExpeditionPlan = {}

ExpeditionPlan.PanelCount = PANEL_COUNT

-- Returns the plan, or nil and the reason when the usable candidates cannot hold a whole run: an expedition
-- must not start then. Only objectives that can be completed with usable candidates are ever selected.
function ExpeditionPlan.build(seed: number, input: Input): (Plan?, string?)
	local objectives, problems = placeable(input)
	if #objectives < input.perRun then
		return nil,
			`only {#objectives} of the {input.perRun} objectives a run needs can be placed ({table.concat(
				problems,
				"; "
			)})`
	end
	local random = Random.new(seed)
	local plan = roll(random, input, seed, objectives)
	for _ = 1, REROLLS do
		if plan.signature ~= input.previous then
			break
		end
		plan = roll(random, input, seed, objectives)
	end
	return plan, nil
end

return table.freeze(ExpeditionPlan)
