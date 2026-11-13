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
})
