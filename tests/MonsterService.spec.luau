--!strict

-- Checks that El Eco never walks, or gives up on, a route that was asked for a destination it no longer has.
-- Run it in Roblox Studio in Edit mode, with no creature active (command bar or MCP execute_luau): it starts
-- MonsterService with a path computation it controls, so it can answer a request late. It takes a few seconds,
-- parents nothing to the place, and prints and returns PASS or FAIL.

local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local MonsterService = require(Server.Services.MonsterService) :: any
local NoiseService = require(Server.Services.NoiseService) :: any

local failures: { string } = {}
local checks = 0
local function check(name: string, condition: boolean)
	checks += 1
	if not condition then
		table.insert(failures, name)
	end
end

local NODE = Vector3.new(40, 0, 0) -- the only patrol node
local NOISE = Vector3.new(0, 0, 30) -- within DevPing's radius of the spawn
local ROUTE_TO_NODE = { Vector3.zero, NODE }
local ROUTE_TO_NOISE = { Vector3.zero, NOISE }

type Request = { thread: thread, to: Vector3, answered: boolean }
local requests: { Request } = {}
local function computePath(_from: Vector3, to: Vector3): ({ Vector3 }?, Path?)
	table.insert(requests, { thread = coroutine.running(), to = to, answered = false })
	return coroutine.yield()
end
local function answer(request: Request, waypoints: { Vector3 }?)
	request.answered = true
	task.spawn(request.thread, waypoints, nil)
end
local function waitFor(condition: () -> boolean): boolean
	local deadline = os.clock() + 5
	while not condition() and os.clock() < deadline do
		task.wait()
	end
	return condition()
end
local function debug(): any
	return MonsterService.getDebug()
end
local function sawBlockedPath(): boolean
	for _, line in debug().transitions do
		if string.find(line, "path blocked", 1, true) then
			return true
		end
	end
	return false
end

-- Starts a creature walking to its patrol node, then a noise changes its state while that request is in flight.
-- Returns the request that is now stale.
local function startWithStaleRequest(): Request
	requests = {}
	MonsterService.start({
		spawn = Vector3.zero,
		patrol = { NODE },
		parent = Instance.new("Folder"),
		targets = function()
			return {}
		end,
		onAttack = function() end,
		computePath = computePath,
	})
	local asked = waitFor(function()
		return #requests == 1
	end)
	NoiseService.emit("DevPing", NOISE)
	local changed = waitFor(function()
		return debug().state == "Investigate"
	end)
	check("setup: a patrol route was in flight when the noise changed the state", asked and changed)
	check("setup: that request was for the patrol node", asked and requests[1].to == NODE)
	return requests[1]
end
local function askedAgainForNoise(): boolean
	return waitFor(function()
		return #requests == 2
	end) and requests[2].to == NOISE
end
local function finish()
	MonsterService.stop()
	for _, request in requests do
		if not request.answered then
			answer(request, nil) -- lets the pending computation end; a stopped creature ignores it
		end
	end
end

if debug() then
	check("no creature is active before the spec starts", false)
else
	-- A route that arrives late for the previous state is not walked.
	local stale = startWithStaleRequest()
	answer(stale, ROUTE_TO_NODE)
	task.wait(0.3)
	check("late success: the old route is not installed", debug().routeGoal == nil)
	check("late success: the creature did not start walking it", debug().position.Magnitude < 0.01)
	check("late success: the answer was counted as stale", debug().staleRoutes == 1)
	check("late success: the new state is untouched", debug().state == "Investigate")
	check("late success: the route is asked again, for the new destination", askedAgainForNoise())
	answer(requests[2], ROUTE_TO_NOISE)
	check(
		"late success: the new route is the one installed",
		waitFor(function()
			return debug().routeGoal == NOISE
		end)
	)
	check("late success: and the creature walks it", waitFor(function()
		return debug().position.Z > 1
	end) and math.abs(debug().position.X) < 0.01)
	finish()

	-- A failure that arrives late for the previous state does not block the new one.
	stale = startWithStaleRequest()
	answer(stale, nil)
	task.wait(0.3)
	check(
		"late failure: the new state is not marked as blocked",
		debug().state == "Investigate" and not sawBlockedPath()
	)
	check("late failure: the answer was counted as stale", debug().staleRoutes == 1)
	check("late failure: the route is asked again, for the new destination", askedAgainForNoise())
	answer(requests[2], ROUTE_TO_NOISE)
	check(
		"late failure: the new route is installed",
		waitFor(function()
			return debug().routeGoal == NOISE
		end)
	)
	finish()

	-- A stale answer that lands while the new request is in flight leaves that request alone, and a failure
	-- that is not stale still falls back to Search.
	stale = startWithStaleRequest()
	check("in flight: the new request is out before the stale answer", askedAgainForNoise())
	answer(stale, ROUTE_TO_NODE)
	task.wait(0.8) -- longer than RepathSeconds
	check("in flight: the stale answer installs nothing", debug().routeGoal == nil and debug().staleRoutes == 1)
	check("in flight: and does not trigger another request", #requests == 2)
	answer(requests[2], nil)
	check("a failure for the current destination still falls back to Search", waitFor(function()
		return debug().state == "Search"
	end) and sawBlockedPath())
	finish()
end

local summary = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] MonsterService.spec {summary}`)
return summary
