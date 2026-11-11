--!strict

-- Shared foundations defined by the GDD v1.2 and technical architecture.
return table.freeze({
	GameConfig = require(script.Config.GameConfig),
	RemoteContracts = require(script.Config.RemoteContracts),
	getRemoteEvent = require(script.Util.getRemoteEvent),
})
