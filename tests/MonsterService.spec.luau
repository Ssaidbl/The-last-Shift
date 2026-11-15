--!strict

-- Checks that El Eco never walks, or gives up on, a route that was asked for a destination it no longer has, and
-- that its sight passes through the parts its caller marks as see-through and through nothing else.
-- Run it in Roblox Studio in Edit mode, with no creature active (command bar or MCP execute_luau): it starts
-- MonsterService with a path computation it controls, so it can answer a request late. It takes a few seconds,
-- removes the few parts it puts in Workspace for the sight cases, and prints and returns PASS or FAIL.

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

	-- Sight: an opaque part hides a target, a part the caller marks as see-through does not, and a see-through
	-- part with an opaque one behind it still hides. The parts live in Workspace only while the case runs.
	local ORIGIN = Vector3.new(0, 5000, 0) -- far from anything the place holds
	local function sees(obstacles: { { z: number, glass: boolean } }): boolean
		local folder = Instance.new("Folder")
		folder.Name = "MonsterServiceSpec"
		local character = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Size = Vector3.new(2, 2, 1)
		root.CFrame = CFrame.new(ORIGIN + Vector3.new(0, 3, -30)) -- straight ahead: a new creature faces -Z
		root.Parent = character
		Instance.new("Humanoid").Parent = character
		character.Parent = folder
		local seeThrough: { Instance } = {}
		for _, obstacle in obstacles do
			local pane = Instance.new("Part")
			pane.Anchored = true
			pane.Size = Vector3.new(20, 12, 1)
			pane.CFrame = CFrame.new(ORIGIN + Vector3.new(0, 6, obstacle.z))
			pane.Parent = folder
			if obstacle.glass then
				table.insert(seeThrough, pane)
			end
		end
		folder.Parent = workspace
		requests = {}
		MonsterService.start({
			spawn = ORIGIN,
			patrol = { ORIGIN + NODE },
			parent = folder,
			seeThrough = seeThrough,
			targets = function()
				return { { id = 1, character = character } }
			end,
			onAttack = function() end,
			computePath = computePath, -- never answered: the creature stands still and keeps facing -Z
		})
		task.wait(0.6) -- several ticks
		local saw = debug().seeing
		finish()
		folder:Destroy()
		return saw
	end
	check("sight: nothing in the way, the target is seen", sees({}))
	check("sight: an opaque wall hides the target", not sees({ { z = -10, glass = false } }))
	check("sight: a glass pane does not hide the target", sees({ { z = -10, glass = true } }))
	check(
		"sight: a glass pane with a wall behind it hides the target",
		not sees({ { z = -10, glass = true }, { z = -20, glass = false } })
	)
	check(
		"sight: a wall with a glass pane behind it hides the target",
		not sees({ { z = -10, glass = false }, { z = -20, glass = true } })
	)
	check(
		"sight: two glass panes do not hide the target",
		sees({ { z = -10, glass = true }, { z = -20, glass = true } })
	)
end

local summary = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] MonsterService.spec {summary}`)
return summary
