--!strict

-- Server bootstrap for THE LAST SHIFT (GDD v1.2 S0-04, ARCHITECTURE.md section 6).
-- Runs each step once, in a fixed order, and stops with a clear message if the place is misconfigured.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LOG_PREFIX = "[THE_LAST_SHIFT][SERVER]"

type RemoteContracts = {
	FolderName: string,
	ClientToServer: { string },
	ServerToClient: { string },
}

local function fail(message: string)
	error(`{LOG_PREFIX} Bootstrap failed: {message}`, 0)
end

local function requireModule(parent: Instance, name: string): any
	local module = parent:FindFirstChild(name)
	if not (module and module:IsA("ModuleScript")) then
		fail(`ModuleScript {parent:GetFullName()}.{name} is missing; check the Rojo sync`)
	end
	return require(module :: ModuleScript)
end

-- Step 1: configuration and type modules.
local function loadSharedModules(): any
	local Shared = requireModule(ReplicatedStorage, "Shared")
	local sharedModule = ReplicatedStorage:FindFirstChild("Shared") :: ModuleScript
	local typesFolder = sharedModule:FindFirstChild("Types")
	if not typesFolder then
		fail(`{sharedModule:GetFullName()}.Types is missing; check the Rojo sync`)
	end
	requireModule(typesFolder :: Instance, "ExpeditionTypes")
	requireModule(typesFolder :: Instance, "RemoteRequests")
	return Shared
end

-- Step 2: RemoteEvents are declared in default.project.json; the server verifies them and never creates them.
local function verifyRemotes(contracts: RemoteContracts): number
	local folder = ReplicatedStorage:FindFirstChild(contracts.FolderName)
	if not (folder and folder:IsA("Folder")) then
		fail(`Folder ReplicatedStorage.{contracts.FolderName} is missing; check default.project.json and the Rojo sync`)
	end

	local problems = {}
	local verified = 0
	for _, names in { contracts.ClientToServer, contracts.ServerToClient } do
		for _, name in names do
			local remote = (folder :: Folder):FindFirstChild(name)
			if remote == nil then
				table.insert(problems, `{name} is missing`)
			elseif not remote:IsA("RemoteEvent") then
				table.insert(problems, `{name} is a {remote.ClassName}, expected RemoteEvent`)
			else
				verified += 1
			end
		end
	end

	if #problems > 0 then
		fail(`ReplicatedStorage.{contracts.FolderName}: {table.concat(problems, "; ")}`)
	end
	return verified
end

local startedAt = os.clock()
print(`{LOG_PREFIX} Bootstrap started`)

local Shared = loadSharedModules()
print(
	`{LOG_PREFIX} [1/3] Shared modules loaded (party size {Shared.GameConfig.MinPlayers}-{Shared.GameConfig.MaxPlayers})`
)

local remoteCount = verifyRemotes(Shared.RemoteContracts)
print(`{LOG_PREFIX} [2/3] Verified {remoteCount} RemoteEvents in ReplicatedStorage.{Shared.RemoteContracts.FolderName}`)

-- Step 3: services, required here in dependency order. Each later service is added when its sprint begins.
-- Services are module singletons: other server code requires the same module and shares this instance.
local servicesFolder = script:FindFirstChild("Services")
if not servicesFolder then
	fail(`{script:GetFullName()}.Services is missing; check the Rojo sync`)
end
local GameStateService = requireModule(servicesFolder :: Instance, "GameStateService")
local MapService = requireModule(servicesFolder :: Instance, "MapService")
MapService.build()
local MatchService = requireModule(servicesFolder :: Instance, "MatchService")
MatchService.init(ReplicatedStorage:FindFirstChild(Shared.RemoteContracts.FolderName) :: Folder)
print(
	`{LOG_PREFIX} [3/3] GameStateService (state {GameStateService.getState()}), MapService and MatchService initialized`
)

-- Development only: El Eco exists nowhere by default. A local Studio copy that sets the Workspace attribute
-- "EchoTestRoom" gets the isolated enclosure of Dev/EchoTestRoom; a published server never does.
if RunService:IsStudio() and Workspace:GetAttribute("EchoTestRoom") == true then
	local devFolder = script:FindFirstChild("Dev")
	if not devFolder then
		fail(`{script:GetFullName()}.Dev is missing; check the Rojo sync`)
	end
	requireModule(devFolder :: Instance, "EchoTestRoom").start()
	print(`{LOG_PREFIX} Dev: El Eco test enclosure started`)
end

print(`{LOG_PREFIX} Bootstrap complete in {math.round((os.clock() - startedAt) * 1000)} ms`)
