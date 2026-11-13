--!strict

-- Runs El Eco on the server (GDD v1.2 section 6, ARCHITECTURE sections 5 and 8): it feeds server-confirmed percepts
-- to Logic/EchoRules, moves a temporary rig along PathfindingService routes and logs every transition.
-- Server-only singleton. Nothing starts it by default: a caller decides where and when the creature exists.

local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")

local Config = require(script.Parent.Parent.Config.EchoConfig)
local EchoRules = require(script.Parent.Parent.Logic.EchoRules)

local LOG_PREFIX = "[THE_LAST_SHIFT][ECHO]"
local RIG_SIZE = Vector3.new(3, Config.AgentHeight, 3)
local LOG_LIMIT = 50
local WAYPOINT_REACHED = 0.25

export type StartOptions = {
	spawn: Vector3, -- floor-level position
	patrol: { Vector3 }, -- floor-level nodes, walked in order
	parent: Instance,
	random: Random?,
}

-- Server-side view for tests and telemetry. It never leaves the server.
export type Debug = {
	state: EchoRules.State,
	reason: string?,
	position: Vector3,
	pathComputes: number,
	transitions: { string },
}

type Run = {
	rig: Part,
	memory: EchoRules.Memory,
	patrol: { Vector3 },
	patrolIndex: number,
	random: Random,
	waypoints: { Vector3 },
	waypointIndex: number,
	pathGoal: Vector3?, -- destination of the current route
	path: Path?,
	blockedConnection: RBXScriptConnection?,
	computing: boolean,
	lastComputeAt: number,
	pathComputes: number,
	arrived: boolean,
	blocked: boolean,
	heard: Vector3?,
	searchPoint: Vector3?,
	facing: Vector3,
	sinceTick: number,
	reason: string?,
	transitions: { string },
	heartbeat: RBXScriptConnection?,
}

local current: Run? = nil

local function floorPosition(run: Run): Vector3
	return run.rig.Position - Vector3.new(0, RIG_SIZE.Y / 2, 0)
end

local function clearRoute(run: Run)
	run.waypoints = {}
	run.waypointIndex = 1
	run.pathGoal = nil
	run.path = nil
	if run.blockedConnection then
		run.blockedConnection:Disconnect()
		run.blockedConnection = nil
	end
end

local function speedFor(state: EchoRules.State): number
	if state == "Patrol" then
		return Config.PatrolSpeed
	elseif state == "Investigate" then
		return Config.InvestigateSpeed
	elseif state == "Search" then
		return Config.SearchSpeed
	elseif state == "Chase" then
		return Config.ChaseSpeed
	end
	return 0 -- Stalk, Attack and Cooldown hold position
end

-- Where the creature wants to walk right now, or nil to stand still.
local function destinationFor(run: Run): Vector3?
	local memory = run.memory
	if memory.state == "Patrol" then
		return run.patrol[run.patrolIndex]
	elseif memory.state == "Investigate" or memory.state == "Chase" then
		return memory.goal
	elseif memory.state == "Search" then
		local center = memory.goal
		if center and not run.searchPoint then
			local angle = run.random:NextNumber(0, 2 * math.pi)
			local radius = run.random:NextNumber(Config.ArriveDistance, Config.SearchRadius)
			run.searchPoint = center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		end
		return run.searchPoint
	end
	return nil
end

-- Asks for a route only when the destination really changed and the repath interval has passed.
local function requestPath(run: Run, destination: Vector3?, now: number)
	if not destination then
		clearRoute(run)
		return
	end
	local goal = run.pathGoal
	if goal and (destination - goal).Magnitude <= Config.RepathDistance then
		return
	end
	if run.computing or now - run.lastComputeAt < Config.RepathSeconds then
		return
	end
	run.computing = true
	run.lastComputeAt = now
	run.pathComputes += 1
	local from = floorPosition(run)
	local target: Vector3 = destination
	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = Config.AgentRadius,
			AgentHeight = Config.AgentHeight,
			AgentCanJump = false,
		})
		local ok = pcall(function()
			path:ComputeAsync(from, target)
		end)
		if current ~= run then
			return -- stopped while the request was in flight
		end
		run.computing = false
		clearRoute(run)
		if not (ok and path.Status == Enum.PathStatus.Success) then
			run.blocked = true -- no route: the rules fall back instead of waiting here
			return
		end
		for _, waypoint in path:GetWaypoints() do
			table.insert(run.waypoints, waypoint.Position)
		end
		run.waypointIndex = math.min(2, #run.waypoints) -- the first waypoint is where it already stands
		run.pathGoal = target
		run.path = path
		run.arrived = false
		run.blockedConnection = path.Blocked:Connect(function(blockedIndex: number)
			if current == run and blockedIndex >= run.waypointIndex then
				clearRoute(run) -- something closed the way ahead: stop and ask again on the next tick
			end
		end)
	end)
end

-- Walks the rig along its route. It only ever advances by speed * dt, so it cannot jump or teleport.
local function move(run: Run, dt: number)
	local budget = speedFor(run.memory.state) * dt
	while budget > 0 and run.waypointIndex <= #run.waypoints do
		local position = floorPosition(run)
		local offset = run.waypoints[run.waypointIndex] - position
		local distance = offset.Magnitude
		if distance <= WAYPOINT_REACHED then
			run.waypointIndex += 1
		else
			local step = math.min(budget, distance)
			local flat = Vector3.new(offset.X, 0, offset.Z)
			if flat.Magnitude > 0.01 then
				run.facing = flat.Unit
			end
			local feet = position + offset.Unit * step
			local center = feet + Vector3.new(0, RIG_SIZE.Y / 2, 0)
			run.rig.CFrame = CFrame.lookAt(center, center + run.facing)
			budget -= step
		end
	end
	-- The end of the route counts as arrival even when the navmesh stops short of the requested point:
	-- that is as close as the creature can get, and waiting there forever would be a stuck state.
	if run.pathGoal and run.waypointIndex > #run.waypoints then
		run.arrived = true
	end
end

local function decide(run: Run, now: number)
	local memory = run.memory
	local heard = run.heard
	local result = EchoRules.step(memory, {
		seen = nil, -- vision arrives with the sensors (S3-03)
		heard = if heard then { position = heard } else nil,
		arrived = run.arrived,
		blocked = run.blocked,
		at = floorPosition(run),
	}, now, Config)
	run.heard = nil
	local wasBlocked = run.blocked
	run.blocked = false

	if result.reason then
		local line = `{memory.state} ({result.reason})`
		run.reason = result.reason
		table.insert(run.transitions, line)
		if #run.transitions > LOG_LIMIT then
			table.remove(run.transitions, 1)
		end
		print(`{LOG_PREFIX} -> {line}`)
		run.searchPoint = nil
		run.arrived = false
		clearRoute(run)
	elseif memory.state == "Patrol" and (run.arrived or wasBlocked) then
		-- Reached this node, or it cannot be reached: head for the next one instead of waiting.
		run.patrolIndex = run.patrolIndex % #run.patrol + 1
		run.arrived = false
		clearRoute(run)
	elseif memory.state == "Search" and (run.arrived or wasBlocked) then
		run.searchPoint = nil
		run.arrived = false
		clearRoute(run)
	end
	requestPath(run, destinationFor(run), now)
end

local MonsterService = {}

function MonsterService.start(options: StartOptions)
	assert(current == nil, "MonsterService.start called while a creature is active")
	assert(#options.patrol > 0, "MonsterService.start needs at least one patrol node")

	-- Temporary rig: a kinematic block with no collision, so it neither blocks its own navigation nor pushes players.
	local rig = Instance.new("Part")
	rig.Name = "ElEco"
	rig.Anchored = true
	rig.CanCollide = false
	rig.CanQuery = false
	rig.CanTouch = false
	rig.Size = RIG_SIZE
	rig.Color = Color3.fromRGB(28, 30, 34)
	rig.Material = Enum.Material.SmoothPlastic
	rig.CFrame = CFrame.new(options.spawn + Vector3.new(0, RIG_SIZE.Y / 2, 0))
	rig.Parent = options.parent

	local now = os.clock()
	local run: Run = {
		rig = rig,
		memory = EchoRules.new(now),
		patrol = options.patrol,
		patrolIndex = 1,
		random = options.random or Random.new(),
		waypoints = {},
		waypointIndex = 1,
		computing = false,
		lastComputeAt = -math.huge,
		pathComputes = 0,
		arrived = false,
		blocked = false,
		facing = Vector3.new(0, 0, -1),
		sinceTick = 0,
		transitions = {},
	}
	current = run
	run.heartbeat = RunService.Heartbeat:Connect(function(dt: number)
		if current ~= run then
			return
		end
		run.sinceTick += dt
		if run.sinceTick >= Config.TickSeconds then
			run.sinceTick = 0
			decide(run, os.clock())
		end
		move(run, dt)
	end)
	print(`{LOG_PREFIX} started in Patrol with {#options.patrol} nodes`)
end

-- Ends the creature and forgets everything it knew: the next start is a fresh expedition memory.
function MonsterService.stop()
	local run = current
	if not run then
		return
	end
	current = nil
	if run.heartbeat then
		run.heartbeat:Disconnect()
	end
	clearRoute(run)
	run.rig:Destroy()
	print(`{LOG_PREFIX} stopped`)
end

-- A trusted, server-derived noise position. The newest one before the next tick wins.
function MonsterService.hear(position: Vector3)
	local run = current
	if run then
		run.heard = position
	end
end

function MonsterService.getDebug(): Debug?
	local run = current
	if not run then
		return nil
	end
	return {
		state = run.memory.state,
		reason = run.reason,
		position = floorPosition(run),
		pathComputes = run.pathComputes,
		transitions = table.clone(run.transitions),
	}
end

return table.freeze(MonsterService)
