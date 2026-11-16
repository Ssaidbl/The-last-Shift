--!strict

-- El Eco tuning (GDD v1.2 section 6, ARCHITECTURE section 8). Server-only on purpose: clients never see AI internals.
-- Every value is a temporary default for the isolated test enclosure, not approved balance.
-- See docs/design/DECISIONS.md (Sprint 3) before using any of them in Complejo Vesper.
return table.freeze({
	-- Stalk: the target is "exposed" when it comes this close, or stays in sight this long.
	ExposeDistance = 18,
	StalkExposeSeconds = 4,
	-- A gap in view no longer than this keeps the watch time a target had (a blink at a corner, a pillar, another
	-- player crossing); a longer one starts it over. Time out of view is never counted.
	SightGraceSeconds = 0.6,

	-- Stalk and Chase give up after this long without a fresh sighting.
	LoseSightSeconds = 4,

	-- Investigate: time spent examining the suspicious spot before widening into a search.
	InvestigateLingerSeconds = 3,

	-- Search: base duration, plus a bounded bonus per remembered noise (the expedition memory).
	SearchSeconds = 14,
	SearchSecondsPerNoise = 2,
	NoiseMemoryCap = 4,

	-- Chase never locks on forever.
	ChaseMaxSeconds = 25,

	-- Attack: readable wind-up before the hit can land, then a recovery with no new attack.
	AttackRange = 6,
	-- A hit also needs the target's feet within this height of the creature's floor: no hits through a ceiling.
	-- Higher than a jump (7.2 studs), so jumping at the end of the warning is not a dodge.
	AttackVerticalReach = 8,
	AttackWindupSeconds = 1.2,
	CooldownSeconds = 5,

	-- After recovering, a clue older than this is not worth a new search.
	ClueMaxAgeSeconds = 20,

	-- Vision: a cone on the X/Z plane from the creature's eyes, then a line-of-sight raycast.
	VisionRange = 60,
	VisionHalfAngleDegrees = 60,
	EyeHeight = 5.5,

	-- Noise. `radius` is how far it carries; `client` lets RequestNoiseAction ask for it.
	-- DevPing only exists to exercise the pipeline in the test enclosure: no player action makes noise yet.
	-- The other types are objective actions the server accepted in Complejo Vesper; no client can ask for them.
	NoiseTypes = table.freeze({
		DevPing = table.freeze({ radius = 45, client = true }),
		ItemPickup = table.freeze({ radius = 30, client = false }),
		PanelInstall = table.freeze({ radius = 70, client = false }),
		TapeExtract = table.freeze({ radius = 45, client = false }),
		SensorAlign = table.freeze({ radius = 45, client = false }),
		SampleDeposit = table.freeze({ radius = 45, client = false }),
		LeverPull = table.freeze({ radius = 70, client = false }),
		-- A sprint footstep, derived by the server from the movement it observes. Walking makes no noise.
		SprintStep = table.freeze({ radius = 40, client = false }),
	}),
	-- Which noise an accepted objective action makes, by RequestInteract action id. An action missing here is silent.
	ObjectiveNoise = table.freeze({
		pickup = "ItemPickup",
		install = "PanelInstall",
		extract = "TapeExtract",
		align = "SensorAlign",
		deposit = "SampleDeposit",
		pull = "LeverPull",
	}),
	NoiseRequestIntervalSeconds = 1,
	-- Sprint footsteps: at most one every SprintStepSeconds per player, and only while the server sees the character
	-- cover at least this fraction of the speed it authorized.
	SprintStepSeconds = 0.4,
	SprintStepMinSpeedFraction = 0.6,
	NoiseQueueLimit = 16,

	-- Cues reach only the players this close to the creature.
	CueRadius = 90,

	-- Movement of the temporary rig, in studs per second (players walk at 16).
	PatrolSpeed = 8,
	InvestigateSpeed = 10,
	SearchSpeed = 10,
	ChaseSpeed = 17,

	-- Decisions run on a fixed tick, not every frame.
	TickSeconds = 0.1,

	-- Navigation: at most one path request per RepathSeconds, and none while the goal moved less than RepathDistance.
	RepathSeconds = 0.5,
	-- After a route request found no path, the same destination is not asked again for this long: a target in view
	-- that cannot be reached is waited for, not hammered with requests. A destination that moved is asked at once.
	BlockedRetrySeconds = 2,
	RepathDistance = 4,
	ArriveDistance = 3,
	SearchRadius = 20,
	AgentRadius = 2,
	AgentHeight = 7,

	-- El Eco inside Complejo Vesper expeditions (GDD section 6, "El Eco en Complejo Vesper"). Off by default.
	Vesper = table.freeze({
		Enabled = false,
		-- It appears this long after the expedition enters ACTIVE (approved: 20 s).
		SpawnDelaySeconds = 20,
		-- A spawn is safe only this far from every active member; kept above CueRadius so nobody is in cue range.
		SpawnMinDistance = 100,
		-- With no safe spawn it waits and evaluates again, this many times in total; then the run has no creature.
		SpawnRetrySeconds = 5,
		SpawnMaxAttempts = 6,
	}),
})
