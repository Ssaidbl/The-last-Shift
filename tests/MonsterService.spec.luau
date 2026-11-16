--!strict

-- Checks that El Eco never walks, or gives up on, a route that was asked for a destination it no longer has,
-- that its sight passes through the parts its caller marks as see-through and through nothing else, that a search
-- starts at the last known position, and that a target with no route to it is waited for, not asked for every tick.
-- Run it in Roblox Studio in Edit mode, with no creature active (command bar or MCP execute_luau): it starts
-- MonsterService with a path computation it controls, so it can answer a request late. It takes about 20 seconds,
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
	type Obstacle = { z: number, glass: boolean, width: number?, x: number? }
	-- `armX`: where the character's arm is, across the line of sight; nil for a character with no arms.
	local function sees(obstacles: { Obstacle }, armX: number?): boolean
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
		if armX then
			local arm = Instance.new("Part")
			arm.Name = "RightUpperArm"
			arm.Anchored = true
			arm.Size = Vector3.new(1, 2, 1)
			arm.CFrame = CFrame.new(ORIGIN + Vector3.new(armX, 3, -30))
			arm.Parent = character
		end
		character.Parent = folder
		local seeThrough: { Instance } = {}
		for _, obstacle in obstacles do
			local pane = Instance.new("Part")
			pane.Anchored = true
			pane.Size = Vector3.new(obstacle.width or 20, 12, 1)
			pane.CFrame = CFrame.new(ORIGIN + Vector3.new(obstacle.x or 0, 6, obstacle.z))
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
	-- A pillar narrower than the target covers the centre of its torso, but not the arm beside it.
	check(
		"sight: a narrow pillar in front of the torso does not hide a target whose arm sticks out",
		sees({ { z = -10, glass = false, width = 0.4 } }, 1.5)
	)
	check("sight: a column wider than the target does", not sees({ { z = -10, glass = false, width = 4 } }, 1.5))
	check(
		"sight: that pillar hides a target with no arm out",
		not sees({ { z = -10, glass = false, width = 0.4 } }, nil)
	)
	-- Rays go to the body, never to the air beside it: a wall that ends just past a target hides it.
	check(
		"sight: a wall ending 0.3 studs past a target with nothing sticking out hides it",
		not sees({ { z = -28, glass = false, width = 10.6, x = -5 } }, 0)
	)

	-- The two cases below need a target the creature sees, and routes that answer at once or never.
	local Config = require(Server.Config.EchoConfig) :: any
	local failAtOnce = false
	local function scriptedPath(from: Vector3, to: Vector3): ({ Vector3 }?, Path?)
		if failAtOnce then
			table.insert(requests, { thread = coroutine.running(), to = to, answered = true })
			return nil, nil
		end
		return computePath(from, to)
	end
	local function startSeeing(distance: number): (Folder, Part, { present: boolean })
		local folder = Instance.new("Folder")
		folder.Name = "MonsterServiceSpec"
		local character = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Size = Vector3.new(2, 2, 1)
		root.CFrame = CFrame.new(ORIGIN + Vector3.new(0, 3, -distance))
		root.Parent = character
		Instance.new("Humanoid").Parent = character
		character.Parent = folder
		folder.Parent = workspace
		local target = { present = true }
		requests = {}
		MonsterService.start({
			spawn = ORIGIN,
			patrol = { ORIGIN + NODE },
			parent = folder,
			targets = function()
				return if target.present then { { id = 1, character = character } } else {}
			end,
			onAttack = function() end,
			computePath = scriptedPath,
		})
		return folder, root, target
	end
	local function near(a: Vector3, b: Vector3): boolean
		return (a - b).Magnitude < 0.01
	end

	-- Search goes first to the last known position, and only then to points around it.
	local folder, _, target = startSeeing(30)
	local lastKnown = ORIGIN + Vector3.new(0, 0, -30)
	check(
		"search: setup, the creature is watching its target",
		waitFor(function()
			return debug().state == "Stalk"
		end)
	)
	local before = #requests
	target.present = false
	local deadline = os.clock() + Config.LoseSightSeconds + 3
	while debug().state ~= "Search" and os.clock() < deadline do
		task.wait()
	end
	check("search: setup, losing the target starts a search", debug().state == "Search")
	check("search: the first route asked for goes to the last known position", waitFor(function()
		return #requests == before + 1
	end) and near(requests[before + 1].to, lastKnown))
	answer(requests[before + 1], nil) -- it cannot be reached: from here on, around it
	local around = waitFor(function()
		return #requests == before + 2
	end)
	local offset = if around then (requests[before + 2].to - lastKnown).Magnitude else -1
	check(
		"search: after that, the next route goes to a point around it",
		around and offset >= Config.ArriveDistance - 0.01 and offset <= Config.SearchRadius + 0.01
	)
	check("search: and the creature is still searching", debug().state == "Search")
	finish()
	folder:Destroy()

	-- A target in view that no route reaches: the chase holds, and the same destination is not asked again until
	-- the retry pause has passed or the target has really moved.
	failAtOnce = true
	local chaseFolder, chaseRoot = startSeeing(12)
	check(
		"no route: setup, a close target is chased",
		waitFor(function()
			return debug().state == "Chase"
		end)
	)
	task.wait(0.3)
	local asked = #requests
	local askedAt = os.clock()
	task.wait(Config.BlockedRetrySeconds - 1)
	check("no route: the same destination is not asked again during the retry pause", #requests == asked)
	check("no route: the chase holds while the target is in view", debug().state == "Chase" and not sawBlockedPath())
	check(
		"no route: after the pause it is asked once more, for the same place",
		waitFor(function()
			return #requests == asked + 1
		end)
			and near(requests[asked + 1].to, ORIGIN + Vector3.new(0, 0, -12))
			and os.clock() - askedAt >= Config.BlockedRetrySeconds - 1
	)
	local movedAt = os.clock()
	chaseRoot.CFrame = CFrame.new(ORIGIN + Vector3.new(8, 3, -12)) -- further than RepathDistance from where it was
	check(
		"no route: a target that moved is asked for without waiting for the pause",
		waitFor(function()
			return #requests == asked + 2
		end)
			and os.clock() - movedAt < Config.BlockedRetrySeconds - 0.5
			and near(requests[asked + 2].to, ORIGIN + Vector3.new(8, 0, -12))
	)
	check("no route: and the creature is still chasing", debug().state == "Chase")
	task.wait(0.3)
	local rig = chaseFolder:FindFirstChild("ElEco") :: Part
	check(
		"no route: standing there, it turns to keep facing the target that stepped aside",
		rig.CFrame.LookVector:Dot(Vector3.new(8, 0, -12).Unit) > 0.99
	)
	finish()
	chaseFolder:Destroy()
	failAtOnce = false

	-- An investigation whose clue moves on: reaching the old clue is not reaching the new one, and a route to the
	-- old one that fails late is not a blocked path for the new one.
	local CLOSE = Vector3.new(0, 0, 2)
	local OTHER = Vector3.new(30, 0, 0)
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
	NoiseService.emit("DevPing", CLOSE)
	local toClose = waitFor(function()
		return debug().state == "Investigate" and #requests >= 1 and requests[#requests].to == CLOSE
	end)
	if toClose then
		answer(requests[#requests], { Vector3.zero, CLOSE })
	end
	check("moved clue: setup, the creature reaches the first noise", toClose and waitFor(function()
		return debug().routeGoal == CLOSE and debug().position.Z > 1.5
	end))
	local count = #requests
	NoiseService.emit("DevPing", NOISE)
	check("moved clue: a route to the new noise is asked for", waitFor(function()
		return #requests == count + 1
	end) and requests[count + 1].to == NOISE)
	task.wait(Config.InvestigateLingerSeconds + 0.5) -- that request is still in flight
	check(
		"moved clue: having reached the old noise does not count as lingering at the new one",
		debug().state == "Investigate"
	)
	NoiseService.emit("DevPing", OTHER)
	task.wait(0.3)
	answer(requests[count + 1], nil) -- the route to the noise before this one fails, late
	task.wait(0.3)
	check(
		"moved clue: a late failure for the previous noise is not a blocked path",
		debug().state == "Investigate" and not sawBlockedPath()
	)
	check(
		"moved clue: and the newest noise is asked for",
		waitFor(function()
			return requests[#requests].to == OTHER
		end)
	)
	finish()
end

local summary = if #failures == 0
	then `PASS ({checks} checks)`
	else `FAIL ({#failures}/{checks}): {table.concat(failures, "; ")}`
print(`[THE_LAST_SHIFT][TEST] MonsterService.spec {summary}`)
return summary
