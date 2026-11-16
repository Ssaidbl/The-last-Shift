--!strict

-- Balanceable values (GDD v1.2 section 12: configuration lives in Config).
-- Values the GDD does not fix are prototype defaults recorded in docs/design/DECISIONS.md (Sprint 2).
return table.freeze({
	MinPlayers = 1,
	MaxPlayers = 5,

	-- Objectives chosen per run out of the five modular objectives (GDD section 4).
	ObjectivesPerRun = 3,

	-- Phase timings in seconds.
	BriefingSeconds = 30, -- approved by the user
	InsertionTimeoutSeconds = 10, -- technical wait for party characters to spawn
	ActiveSeconds = 600, -- GDD section 4: insertion 1-2 + investigation 5-8 + escalation 1-3 min
	ExtractionSeconds = 90, -- GDD section 4: extraction 1-2 min
	ResultsSeconds = 30, -- GDD section 4: report 30-60 s

	-- Movement. MovementService is the only writer of Humanoid.WalkSpeed; this is its base speed.
	WalkSpeed = 16,

	-- Sprint and stamina (GDD section 5, "Movimiento, sprint y conductos"). The server authorizes the sprint and owns
	-- the stamina; the client reads these to predict and to draw the bar. Provisional values, to tune by playtest.
	SprintSpeedMultiplier = 1.375, -- 22 studs/s from the base 16; El Eco chases at 17
	StaminaMax = 100,
	StaminaDrainPerSecond = 20, -- 5 s of continuous sprint
	StaminaRegenPerSecond = 12.5, -- 8 s from empty to full
	StaminaRegenDelaySeconds = 1, -- rest this long before it starts coming back
	StaminaResumeThreshold = 30, -- after running dry, no sprint until this much is back
	SprintRequestIntervalSeconds = 0.05,
	MovementTickSeconds = 0.1,

	-- Requests and interactions.
	StartRequestIntervalSeconds = 2,
	InteractionMaxDistance = 10,
	InteractionCooldownSeconds = 0.5,
	PanelHoldSeconds = 1.5,
	TapeHoldSeconds = 3,
	SampleCarrierSpeedMultiplier = 0.7,
	LeverWindowSeconds = 20,
	ExtractionCheckSeconds = 0.25,

	-- A hit from El Eco (GDD section 4, "Incapacitación y rescate"; approved by the user).
	DownedSeconds = 20,
	RescueHoldSeconds = 3,
	SoloAutoRecoveries = 1, -- only in an expedition with a single member
})
