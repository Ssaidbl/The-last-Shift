--!strict

-- Shared foundations defined by the GDD v1.2 and technical architecture.
return table.freeze({
	GameConfig = require(script.Config.GameConfig),
	RemoteContracts = require(script.Config.RemoteContracts),
	Contracts = require(script.Config.Contracts),
	Objectives = require(script.Config.Objectives),
	getRemoteEvent = require(script.Util.getRemoteEvent),
})
