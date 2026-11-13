--!strict

-- El Eco tuning (GDD v1.2 section 6, ARCHITECTURE section 8). Server-only on purpose: clients never see AI internals.
-- Every value is a temporary default for the isolated test enclosure, not approved balance.
-- See docs/design/DECISIONS.md (Sprint 3) before using any of them in Complejo Vesper.
return table.freeze({
	-- Stalk: the target is "exposed" when it comes this close, or stays in sight this long.
	ExposeDistance = 18,
	StalkExposeSeconds = 4,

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
	NoiseTypes = table.freeze({
		DevPing = table.freeze({ radius = 45, client = true }),
	}),
	NoiseRequestIntervalSeconds = 1,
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
	RepathDistance = 4,
	ArriveDistance = 3,
	SearchRadius = 20,
	AgentRadius = 2,
	AgentHeight = 7,
})
