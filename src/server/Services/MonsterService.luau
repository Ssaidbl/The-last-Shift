--!strict

-- Runs El Eco on the server (GDD v1.2 section 6, ARCHITECTURE sections 5 and 8): it turns what the creature can
-- see and hear into server-confirmed percepts for Logic/EchoRules, moves a temporary rig along PathfindingService
-- routes and logs every transition.
-- Server-only singleton. Nothing starts it by default: a caller decides where and when the creature exists.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RemoteRequests = require(ReplicatedStorage.Shared.Types.RemoteRequests)

local Config = require(script.Parent.Parent.Config.EchoConfig)
local EchoRules = require(script.Parent.Parent.Logic.EchoRules)
local EchoSenses = require(script.Parent.Parent.Logic.EchoSenses)
local NoiseService = require(script.Parent.NoiseService)

local LOG_PREFIX = "[THE_LAST_SHIFT][ECHO]"
local RIG_SIZE = Vector3.new(3, Config.AgentHeight, 3)
local LOG_LIMIT = 50
local WAYPOINT_REACHED = 0.25

-- What each state looks like from outside. The cue never says who the target is or what the creature knows.
local CUE_BY_STATE: { [EchoRules.State]: RemoteRequests.MonsterCueId } = {
	Patrol = "retreat",
	Investigate = "investigate",
	Search = "search",
	Stalk = "stalk",
	Chase = "chase",
	Attack = "attack_windup",
	Cooldown = "recover",
}

-- Someone the creature may see. The server reads the position from the character itself.
export type Target = { id: number, character: Model }

-- Yields, then returns the route's waypoints, or nil when there is no route. The Path, when there is one, is
-- watched for Path.Blocked.
export type ComputePath = (from: Vector3, to: Vector3) -> ({ Vector3 }?, Path?)

export type StartOptions = {
	spawn: Vector3, -- floor-level position
	patrol: { Vector3 }, -- floor-level nodes, walked in order
	parent: Instance,
	targets: () -> { Target }, -- who can be seen right now; the caller applies phase and party rules
	onAttack: (targetId: number, hit: boolean) -> (), -- a wind-up ended; the caller decides what a hit does
	cue: RemoteEvent?, -- the MonsterCue remote; without it clients get no cues
	seeThrough: { Instance }?, -- solid parts that do not block sight (glass panes); everything else does
	random: Random?,
	computePath: ComputePath?, -- tests replace PathfindingService to decide when and how a request answers
}

-- Server-side view for tests and telemetry. It never leaves the server.
export type Debug = {
	state: EchoRules.State,
	reason: string?,
	position: Vector3,
	pathComputes: number,
	staleRoutes: number, -- answers dropped because their route had been invalidated meanwhile
	routeGoal: Vector3?, -- destination of the route being walked, if any
	seeing: boolean,
	noiseCount: number, -- the expedition memory: both are empty right after a start
	hasClue: boolean,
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
	failedGoal: Vector3?, -- destination of the last request that found no path, and when it failed
	failedAt: number,
	searchCentreVisited: boolean, -- a search goes to its centre (the last known position) before sampling around it
	path: Path?,
	blockedConnection: RBXScriptConnection?,
	computePath: ComputePath,
	computing: boolean,
	routeToken: number, -- changes whenever the route is invalidated; an answer with an old token is stale
	lastComputeAt: number,
	pathComputes: number,
	staleRoutes: number,
	arrived: boolean,
	blocked: boolean,
	targets: () -> { Target },
	onAttack: (targetId: number, hit: boolean) -> (),
	cue: RemoteEvent?,
	sightParams: RaycastParams,
	seeThrough: { Instance },
	seeing: boolean,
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

-- Drops the route and disowns any request still in flight: its answer belongs to a destination the creature
-- no longer has, so it must neither be walked nor count as a blocked path.
local function invalidateRoute(run: Run)
	clearRoute(run)
	run.routeToken += 1
	run.computing = false
end

local function computeWithPathfinding(from: Vector3, to: Vector3): ({ Vector3 }?, Path?)
	local path = PathfindingService:CreatePath({
		AgentRadius = Config.AgentRadius,
		AgentHeight = Config.AgentHeight,
		AgentCanJump = false,
	})
	local ok = pcall(function()
		path:ComputeAsync(from, to)
	end)
	if not (ok and path.Status == Enum.PathStatus.Success) then
		return nil, nil
	end
	local waypoints = {}
	for _, waypoint in path:GetWaypoints() do
		table.insert(waypoints, waypoint.Position)
	end
	return waypoints, path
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
		if center and not run.searchCentreVisited then
			return center -- first where the clue pointed; only then around it
		end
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
		invalidateRoute(run)
		return
	end
	local goal = run.pathGoal
	if goal and (destination - goal).Magnitude <= Config.RepathDistance then
		return
	end
	if run.computing or now - run.lastComputeAt < Config.RepathSeconds then
		return
	end
	-- No path was found to this same place a moment ago: wait, unless the destination has really moved.
	local failed = run.failedGoal
	if
		failed
		and (destination - failed).Magnitude <= Config.RepathDistance
		and now - run.failedAt < Config.BlockedRetrySeconds
	then
		return
	end
	run.computing = true
	run.lastComputeAt = now
	run.pathComputes += 1
	local from = floorPosition(run)
	local target: Vector3 = destination
	local token = run.routeToken
	task.spawn(function()
		local waypoints, path = run.computePath(from, target)
		if current ~= run then
			return -- stopped while the request was in flight
		end
		if token ~= run.routeToken then
			run.staleRoutes += 1 -- invalidated while in flight: neither a route nor a blocked path for the new state
			return
		end
		run.computing = false
		clearRoute(run)
		if not waypoints then
			local wanted = destinationFor(run)
			if wanted and (wanted - target).Magnitude > Config.RepathDistance then
				run.staleRoutes += 1 -- the destination moved on meanwhile: this is not a blocked path for the new one
				return
			end
			run.blocked = true -- no route: the rules decide whether to wait or to fall back
			run.failedGoal = target
			run.failedAt = os.clock()
			return
		end
		run.failedGoal = nil
		run.waypoints = waypoints
		run.waypointIndex = math.min(2, #waypoints) -- the first waypoint is where it already stands
		run.pathGoal = target
		run.path = path
		run.arrived = false
		if path then
			run.blockedConnection = path.Blocked:Connect(function(blockedIndex: number)
				if current == run and blockedIndex >= run.waypointIndex then
					invalidateRoute(run) -- something closed the way ahead: stop and ask again on the next tick
				end
			end)
		end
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

-- The parts a sight ray is aimed at: the torso, the head and both arms, under the names either rig type uses.
-- A character has at most four of them. Rays go to real parts only, never to the air beside a target.
local SIGHT_PARTS = { "HumanoidRootPart", "Head", "LeftUpperArm", "RightUpperArm", "Left Arm", "Right Arm" }

-- Every living target inside the view cone with a clear line from the creature's eyes to the centre of its torso,
-- its head or one of its arms, closest first: somebody leaning out of a corner is seen, somebody wholly behind it is
-- not. Walls and cover block the rays; the targets' characters and the caller's see-through parts do not. Being
-- close never grants sight through a wall.
local function see(run: Run): { EchoRules.Sighting }
	local feet = floorPosition(run)
	local eye = feet + Vector3.new(0, Config.EyeHeight, 0)
	local targets = run.targets()
	local characters: { Instance } = table.clone(run.seeThrough)
	for _, target in targets do
		table.insert(characters, target.character)
	end
	run.sightParams.FilterDescendantsInstances = characters

	local visible: { EchoRules.Sighting } = {}
	for _, target in targets do
		local root = target.character:FindFirstChild("HumanoidRootPart")
		local humanoid = target.character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			local position = root.Position
			local inCone =
				EchoSenses.inViewCone(eye, run.facing, position, Config.VisionRange, Config.VisionHalfAngleDegrees)
			local clear = false
			if inCone then
				for _, name in SIGHT_PARTS do
					local part = target.character:FindFirstChild(name)
					if
						part
						and part:IsA("BasePart")
						and Workspace:Raycast(eye, part.Position - eye, run.sightParams) == nil
					then
						clear = true
						break
					end
				end
			end
			if clear then
				-- The route goes along the floor, so the clue is the target's floor point at the creature's own
				-- height; `vertical` keeps how far above or below that floor the target's feet really are.
				-- An R6 humanoid reports no hip height: its root is three studs above its feet.
				local standing = if humanoid.RigType == Enum.HumanoidRigType.R6
					then 3
					else humanoid.HipHeight + root.Size.Y / 2
				table.insert(visible, {
					targetId = target.id,
					position = Vector3.new(position.X, feet.Y, position.Z),
					distance = Vector3.new(position.X - feet.X, 0, position.Z - feet.Z).Magnitude,
					vertical = math.abs(position.Y - standing - feet.Y),
				})
			end
		end
	end
	table.sort(visible, function(a: EchoRules.Sighting, b: EchoRules.Sighting): boolean
		return a.distance < b.distance
	end)
	return visible
end

-- The nearest noise since the last tick that carries as far as the creature.
local function hear(run: Run): { position: Vector3 }?
	local feet = floorPosition(run)
	local nearest, nearestDistance = nil, math.huge
	for _, noise in NoiseService.drain() do
		local distance = Vector3.new(noise.position.X - feet.X, 0, noise.position.Z - feet.Z).Magnitude
		if EchoSenses.audible(feet, noise.position, noise.radius) and distance < nearestDistance then
			nearest, nearestDistance = Vector3.new(noise.position.X, feet.Y, noise.position.Z), distance
		end
	end
	return if nearest then { position = nearest } else nil
end

-- Tells the players near the creature what it is visibly doing now.
local function sendCue(run: Run)
	local remote = run.cue
	if not remote then
		return
	end
	local state = run.memory.state
	local position = floorPosition(run)
	local payload: RemoteRequests.MonsterCue = {
		cueId = CUE_BY_STATE[state],
		position = position,
		seconds = if state == "Attack" then Config.AttackWindupSeconds else nil,
	}
	for _, target in run.targets() do
		local player = Players:GetPlayerByUserId(target.id)
		local root = target.character:FindFirstChild("HumanoidRootPart")
		if player and root and root:IsA("BasePart") then
			local offset = root.Position - position
			if Vector3.new(offset.X, 0, offset.Z).Magnitude <= Config.CueRadius then
				remote:FireClient(player, payload)
			end
		end
	end
end

local function decide(run: Run, now: number)
	local memory = run.memory
	local visible = see(run)
	local seen = visible[1]
	run.seeing = seen ~= nil
	-- An arrival counts only for the place the rules want now: a clue that moved on has not been reached yet.
	local arrived = run.arrived
	local goal, reached = memory.goal, run.pathGoal
	if memory.state == "Investigate" and goal then
		arrived = arrived and reached ~= nil and (goal - reached).Magnitude <= Config.RepathDistance
	end
	local result = EchoRules.step(memory, {
		seen = seen,
		visible = visible,
		heard = hear(run),
		arrived = arrived,
		blocked = run.blocked,
		at = floorPosition(run),
	}, now, Config)
	local wasBlocked = run.blocked
	run.blocked = false
	local attack = result.attack
	if attack then
		task.spawn(run.onAttack, attack.targetId, attack.hit) -- the effect must not be able to stall the tick
		if current ~= run then
			return -- the effect ended the expedition, and the creature with it
		end
	end

	if result.reason then
		local line = `{memory.state} ({result.reason})`
		run.reason = result.reason
		table.insert(run.transitions, line)
		if #run.transitions > LOG_LIMIT then
			table.remove(run.transitions, 1)
		end
		print(`{LOG_PREFIX} -> {line}`)
		sendCue(run)
		run.searchPoint = nil
		run.searchCentreVisited = false
		run.arrived = false
		invalidateRoute(run)
	elseif memory.state == "Patrol" and (run.arrived or wasBlocked) then
		-- Reached this node, or it cannot be reached: head for the next one instead of waiting.
		run.patrolIndex = run.patrolIndex % #run.patrol + 1
		run.arrived = false
		invalidateRoute(run)
	elseif memory.state == "Search" and (run.arrived or wasBlocked) then
		run.searchCentreVisited = true -- reached, or cannot be reached: from here on, around it
		run.searchPoint = nil
		run.arrived = false
		invalidateRoute(run)
	end
	-- While it stands watching or winding up, or chasing with nowhere to walk, it turns toward the last confirmed
	-- position: a target it cannot reach does not leave its view by stepping aside. Turning is not moving.
	local clue = memory.clue
	local standing = memory.state == "Stalk"
		or memory.state == "Attack"
		or (memory.state == "Chase" and run.waypointIndex > #run.waypoints)
	if clue and standing then
		local feet = floorPosition(run)
		local toward = Vector3.new(clue.position.X - feet.X, 0, clue.position.Z - feet.Z)
		if toward.Magnitude > 0.5 then
			run.facing = toward.Unit
			run.rig.CFrame = CFrame.lookAt(run.rig.Position, run.rig.Position + run.facing)
		end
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

	local sightParams = RaycastParams.new()
	sightParams.FilterType = Enum.RaycastFilterType.Exclude
	NoiseService.reset() -- a new creature starts with nothing heard

	local now = os.clock()
	local run: Run = {
		rig = rig,
		memory = EchoRules.new(now),
		patrol = options.patrol,
		patrolIndex = 1,
		random = options.random or Random.new(),
		waypoints = {},
		waypointIndex = 1,
		computePath = options.computePath or computeWithPathfinding,
		computing = false,
		routeToken = 0,
		lastComputeAt = -math.huge,
		failedAt = -math.huge,
		searchCentreVisited = false,
		pathComputes = 0,
		staleRoutes = 0,
		arrived = false,
		blocked = false,
		targets = options.targets,
		onAttack = options.onAttack,
		cue = options.cue,
		sightParams = sightParams,
		seeThrough = options.seeThrough or {},
		seeing = false,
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
		staleRoutes = run.staleRoutes,
		routeGoal = run.pathGoal,
		seeing = run.seeing,
		noiseCount = run.memory.noiseCount,
		hasClue = run.memory.clue ~= nil,
		transitions = table.clone(run.transitions),
	}
end

return table.freeze(MonsterService)
