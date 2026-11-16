--!strict

-- Client bootstrap for THE LAST SHIFT (GDD v1.2 S0-04, ARCHITECTURE.md section 6).
-- Waits for the shared modules and remotes with one shared deadline, so a missing instance
-- produces a clear error instead of an infinite wait.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LOG_PREFIX = "[THE_LAST_SHIFT][CLIENT]"
local WAIT_TIMEOUT_SECONDS = 10

type RemoteContracts = {
	FolderName: string,
	ClientToServer: { string },
	ServerToClient: { string },
}

local function fail(message: string)
	error(`{LOG_PREFIX} Bootstrap failed: {message}`, 0)
end

local startedAt = os.clock()
local deadline = startedAt + WAIT_TIMEOUT_SECONDS

local function waitForChild(parent: Instance, name: string): Instance?
	local remaining = deadline - os.clock()
	if remaining <= 0 then
		return parent:FindFirstChild(name)
	end
	return parent:WaitForChild(name, remaining)
end

local function verifyRemotes(contracts: RemoteContracts): number
	local folder = waitForChild(ReplicatedStorage, contracts.FolderName)
	if not (folder and folder:IsA("Folder")) then
		fail(`Folder ReplicatedStorage.{contracts.FolderName} not found within {WAIT_TIMEOUT_SECONDS} s`)
	end

	local problems = {}
	local verified = 0
	for _, names in { contracts.ClientToServer, contracts.ServerToClient } do
		for _, name in names do
			local remote = waitForChild(folder :: Instance, name)
			if remote == nil then
				table.insert(problems, `{name} not found within {WAIT_TIMEOUT_SECONDS} s`)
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

print(`{LOG_PREFIX} Bootstrap started`)

local sharedModule = waitForChild(ReplicatedStorage, "Shared")
if not (sharedModule and sharedModule:IsA("ModuleScript")) then
	fail(`ModuleScript ReplicatedStorage.Shared not found within {WAIT_TIMEOUT_SECONDS} s`)
end
local Shared = require(sharedModule :: ModuleScript) :: any
print(`{LOG_PREFIX} [1/3] Shared modules loaded`)

local remoteCount = verifyRemotes(Shared.RemoteContracts)
print(`{LOG_PREFIX} [2/3] Verified {remoteCount} RemoteEvents in ReplicatedStorage.{Shared.RemoteContracts.FolderName}`)

-- Step 3: controllers, in order. Each later controller is added here when its sprint begins.
local controllers = waitForChild(script, "Controllers")
local remotesFolder = ReplicatedStorage:FindFirstChild(Shared.RemoteContracts.FolderName) :: Folder
for _, name in { "HudController", "InteractionController", "EchoCueController", "MovementController" } do
	local controller = controllers and waitForChild(controllers, name)
	if not (controller and controller:IsA("ModuleScript")) then
		fail(`ModuleScript {script:GetFullName()}.Controllers.{name} not found within {WAIT_TIMEOUT_SECONDS} s`)
	end
	require(controller :: ModuleScript).init(Shared, remotesFolder)
end
print(`{LOG_PREFIX} [3/3] HudController, InteractionController, EchoCueController and MovementController initialized`)

print(`{LOG_PREFIX} Bootstrap complete in {math.round((os.clock() - startedAt) * 1000)} ms`)
