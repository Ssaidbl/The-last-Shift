# THE LAST SHIFT — Technical Architecture v1.2

**Status:** Approved for MVP planning  
**Date:** 6 November 2026  
**Source of truth:** `GDD_v1.2.md`  
**Platform:** Roblox / Luau / Roblox Studio / Rojo

This document defines how the approved game design should be implemented. It is intentionally conservative: the first release must prove one complete expedition before adding cross-server matchmaking, seasonal infrastructure, or a broad commerce layer.

---

## 1. Architecture goals

1. Ship one stable, replayable expedition for 1–5 players.
2. Keep game rules, enemy AI, objectives, rewards, profiles, and purchases server-authoritative.
3. Keep client code focused on controls, camera, interface, audio, and presentation.
4. Make the code modular and testable without creating unnecessary services or dependencies.
5. Persist player progression safely and prevent duplicated rewards.
6. Run acceptably on PC, mobile, and controller.
7. Add a hub/expedition split only when observed player demand makes it worthwhile.

## 2. MVP deployment topology

### Approved for MVP

- One Roblox Experience.
- One Place.
- Each Roblox server instance hosts one independent session for 1–5 players.
- Session flow: `WAITING → BRIEFING → INSERTION → ACTIVE → EXTRACTION/FAILED → RESULTS → WAITING`.
- No global lobby, reserved-server queue, or cross-server matchmaking in the MVP.

This keeps the first deployment simple and lets the team test the full gameplay loop without operating a matchmaking layer.

### Later evolution (not MVP)

If players need a persistent social hub or matchmaking across servers, consider:

- Hub Place + Expedition Place.
- `MemoryStoreService` for temporary queues, reservations, and coordination data.
- `TeleportService` for moving a party to a reserved expedition server.
- A clear party lifecycle, timeout policy, retry policy, and abandoned-ticket cleanup.

`MemoryStoreService` is temporary and expires; it is not a replacement for persistent player profiles. Persistent progression stays in `DataStoreService`.

## 3. Runtime authority model

| Layer | Owns | Must not own |
|---|---|---|
| Server | Expedition state, objective truth, El Eco AI, item inventory, player incapacitation/rescue, rewards, contracts, profile writes, receipt processing | UI presentation and client input rendering |
| Client | Camera, input, HUD, local interaction prompts, animation presentation, local sound/FX, menu navigation | XP/credits values, enemy location, objective completion, damage, purchase grants, or authoritative outcomes |
| ReplicatedStorage | Shared types/config and RemoteEvent contracts | Secrets, server-only rules, data-store keys |
| ServerStorage | Map templates, enemy templates, item templates and server-only assets | Client-accessible state or trusted player data |

**Rule:** the client requests an action; the server decides whether the action is valid and applies the resulting state change.

## 4. Current repository structure

`default.project.json` defines the approved Rojo map. The Rojo Starter v0.1 remains a reference for design and implementation. See [the import review](IMPORT_REVIEW.md) for the layout decision.

```text
THE_LAST_SHIFT/
├── default.project.json
├── README.md
├── foreman.toml
├── selene.toml
├── docs/
│   └── design/
│       ├── GDD_v1.2.md
│       ├── ARCHITECTURE.md
│       ├── DECISIONS.md
│       ├── CODEX_MASTER_BRIEF.md
│       └── IMPORT_REVIEW.md
└── src/
    ├── shared/
    │   ├── init.luau
    │   ├── Config/
    │   │   ├── GameConfig.luau
    │   │   └── RemoteContracts.luau
    │   ├── Types/
    │   │   ├── ExpeditionTypes.luau
    │   │   └── RemoteRequests.luau
    │   └── Util/
    │       └── getRemoteEvent.luau
    ├── server/
    │   └── init.server.luau
    └── client/
        └── init.client.luau
```

| Repository source | Roblox Studio instance |
|---|---|
| `src/shared` | `ReplicatedStorage.Shared` |
| `src/server` | `ServerScriptService.Server` |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` |
| Remote declarations in `default.project.json` | `ReplicatedStorage.Remotes` |

`foreman.toml` pins Rojo 7.7.1, StyLua 2.6.0, and Selene 0.32.0 for local development and CI. See the [README](../../README.md) for setup and synchronization.

As implementation progresses, add server services under `src/server/Services`, client controllers under `src/client/Controllers`, and tests under `tests/` as needed. Keep map, NPC, and item templates in Studio under `ServerStorage`. Create each module when it has a responsibility in the current sprint.

## 5. Service responsibilities and dependencies

| Service | Responsibility | Key dependencies |
|---|---|---|
| `GameStateService` | Single authority for the global expedition state machine; validates transitions | `MatchService`, `ObjectiveService` |
| `MatchService` | Creates `runId`, builds the party/session context, starts briefing and closes results | `GameStateService`, `ObjectiveService`, `AnalyticsService` |
| `ObjectiveService` | Chooses 3 of 5 MVP objectives, tracks server-side progress and completion | `InteractionService`, `RewardService` |
| `InteractionService` | Validates interaction IDs, range, line of sight, player state and cooldown | `InventoryService`, `ObjectiveService`, `NoiseService` |
| `MonsterService` | Runs El Eco state machine, sensor processing, target selection and path requests | `NoiseService`, map tags/waypoints |
| `NoiseService` | Receives trusted game-world noise events and exposes a limited suspicion feed to AI | `MonsterService` |
| `InventoryService` | Owns item definitions, capacity, item use, and server-side item state | `InteractionService` |
| `RewardService` | Computes eligible expedition rewards from server-confirmed events; idempotent grant by `runId` | `ProfileService`, `ObjectiveService`, `AnalyticsService` |
| `ContractService` | Tracks permanent, daily and weekly server-validated challenges | `ProfileService`, `RewardService` |
| `ProfileService` | Loads, validates, migrates, locks, saves, and releases player profiles | `DataStoreService` |
| `AnalyticsService` | Sends privacy-conscious gameplay funnel events and balances event volume | Roblox analytics APIs |

`PurchaseService` is deliberately postponed until the MVP has stable progression and an economy. When introduced, it owns `MarketplaceService` prompts and receipt processing; it must not be mixed into reward calculations.

## 6. Boot sequence

1. Server bootstrap loads configuration and type modules.
2. Bootstrap ensures required RemoteEvents exist and are of the expected class.
3. Bootstrap constructs services in a deterministic order and injects dependencies explicitly.
4. `ProfileService` attaches `PlayerAdded`/`PlayerRemoving` handlers and loads profiles before any profile-dependent rewards can be claimed.
5. `GameStateService` initializes the session as `WAITING`.
6. Client bootstrap waits for shared remotes and initializes controllers; a missing remote should produce a clear diagnostic rather than an infinite wait.

Avoid relying on unspecified script execution order. Avoid module-level side effects during `require()` except for immutable constants.

## 7. Expedition state machine

```text
WAITING
  └─ host/start validation → BRIEFING
       └─ briefing timer / ready validation → INSERTION
            └─ spawn complete → ACTIVE
                 ├─ extraction activated → EXTRACTION
                 │    └─ outcome resolved → RESULTS
                 └─ all players down / time exhausted → FAILED
                      └─ outcome resolved → RESULTS
                           └─ cleanup → WAITING or server shutdown
```

Only `GameStateService` may commit transitions. Transitions must be validated against an allowlist and should be idempotent. Cleanup must cancel AI tasks, disconnect event listeners, clear temporary expedition state, and release session resources.

## 8. El Eco — AI architecture

### State machine

`Patrol → Investigate → Search → Stalk → Chase → Attack → Cooldown`, with controlled transitions back to `Search` or `Patrol` when evidence expires.

### Evidence sources

- **Vision:** server-side field-of-view and line-of-sight checks; no global detection through walls.
- **Noise:** server events for running, doors, tools, impacts, or dropped items. Derive positions from server-known character/world state; do not accept arbitrary client-supplied coordinates.
- **Last known position:** keep a position plus timestamp/confidence that decays over time.
- **Behavior memory:** short-lived counters for repeated hiding areas or noisy behavior during the current expedition. Change search weights only; never reveal a player's live location.
- **Decoys:** authored/pre-recorded environmental cues (footsteps, intercom, knock), never cloned live player voices.

### Fairness invariants

1. The enemy must have a valid clue before investigating a player or area.
2. It must not acquire exact live positions without a fresh server-confirmed sight/noise clue.
3. Adaptation is bounded and signaled; repeated hiding can change search probability, not guarantee discovery.
4. Attacks need a readable telegraph and a reasonable response window.
5. Search and chase time out; a lost target returns to a known search area rather than tracking forever.
6. No arbitrary teleporting in front of players.

### Navigation

Use `PathfindingService` only on meaningful state/target changes, blocked paths, or a controlled interval. Do not compute paths every frame. Define fallback behavior for a failed path and record transition reasons for debugging. Test the enemy in an isolated greybox room before the full map.

## 9. Remote contracts

Client-to-server requests are intent only. Use allowlisted IDs and small, typed payloads.

| Remote | Direction | Minimal payload | Server validation |
|---|---|---|---|
| `RequestStartExpedition` | Client → Server | No arbitrary data; optional allowlisted contract ID | Session state, host/permission, party size, rate limit |
| `RequestInteract` | Client → Server | `interactionId`, `actionId` | Allowlist, active objective, distance, line of sight, living state, cooldown, rate limit |
| `RequestUseItem` | Client → Server | `itemId`, optional `targetId` | Item exists in server inventory, type, range, player state, cooldown |
| `RequestNoiseAction` | Client → Server | Allowlisted `noiseType` only | Derive source position on server; throttle action; never trust a free position |
| `RequestContractClaim` | Client → Server | `contractId` | Server-computed progress complete, reward unclaimed, profile loaded |
| `MissionStateChanged` | Server → Client(s) | Small state/summary payload | Server publishes validated state only |
| `MonsterCue` | Server → Client(s) | `cueId` and presentation-safe parameters | Never expose internal target/AI state or accept client control |

### Mandatory validation layers

- Validate data type, structure, string length, numeric bounds, and allowed enum values.
- Validate player permissions and state: alive/downed, current phase, active contract, correct inventory.
- Validate range and line of sight on the server for interactions.
- Enforce server-side rate limits and minimum action timing.
- Reject stale, duplicate, or already-consumed interaction IDs.
- Never accept reward amounts, XP, currency, objective completion, enemy position, or final result from a client.
- Validate `ProximityPrompt.Triggered` on the server too; prompt distance settings are not a security boundary.
- Use unreliable remotes only for non-critical high-frequency presentation effects, never for persistence or rewards.

## 10. Persistent profile model

Conceptual profile (Codex must add strict validation, defaults, bounds, migrations, and serialization rules before live use):

```lua
PlayerProfile = {
    schemaVersion = 1,
    level = 1,
    xp = 0,
    archiveCredits = 0,
    investigatorRank = "Recruit",
    ownedCosmetics = {},
    equippedCosmetics = {},
    evidenceDiscovered = {},
    dossierProgress = {},
    contracts = {
        daily = {},
        weekly = {},
        permanent = {},
    },
    stats = {
        expeditions = 0,
        extractions = 0,
        rescues = 0,
    },
    processedRunIds = {},
    processedPurchaseIds = {},
    lastDailyReset = 0,
    lastWeeklyReset = 0,
}
```

### Storage rules

- Use one stable key per player, e.g. `User_<UserId>`, in a small fixed set of DataStores.
- Keep related player progression in one record while it remains within Roblox's size limits and reasonable update frequency.
- Load a profile when a player joins, validate schema, run migrations, and keep a working copy in server memory.
- Use `UpdateAsync` when writes depend on the current record or concurrent writes are possible.
- Wrap network calls in `pcall`; retry transient errors with bounded exponential backoff and jitter. Do not retry invalid requests indefinitely.
- Process writes in order for each player key; do not let an older retry overwrite newer state.
- Use a session lock/lease so two servers do not simultaneously mutate one profile.
- Save at controlled checkpoints, stagger periodic autosaves, on `PlayerRemoving`, and on `BindToClose`; do not rely on one shutdown event alone.
- Separate Studio test data from production data. Never enable Studio access against live player data during routine development.
- Do not save a whole profile for every noise event or frame. Batch progression deltas at expedition/report checkpoints.

### Expedition reward idempotency

- Generate `runId` on the server at expedition creation.
- RewardService computes rewards only from server-confirmed objectives, evidence, rescues, and outcome.
- Persist the processed run ID with the reward grant in the same profile update whenever practical.
- If a retry repeats the same grant, detect the processed run ID and do not pay again.
- A loss may still preserve eligible partial progress; extraction grants a capped completion bonus.

## 11. Contracts and progression

- XP determines levels and is never spendable.
- Archive Credits are the single earnable MVP currency and fund cosmetics.
- Evidence unlocks dossier pages; some narrative milestones can require extraction.
- Permanent contracts provide long-term goals.
- Daily/weekly contracts should be introduced only after the basic progression is stable; absence should not erase permanent progress or create a punitive streak.
- Seasonal content is post-MVP and should not be scheduled until the team has a reliable content pipeline.
- Server is authoritative for progress, reset windows, claims, and all payouts.

## 12. Monetization boundary (post-MVP)

- No monetization dependency in the first build.
- Consider Game Passes for permanent cosmetic entitlements and Developer Products for clearly described repeatable cosmetic bundles or lobby expression.
- Do not sell damage, movement speed, healing, revives, enemy tracking, or escape advantages.
- `MarketplaceService.ProcessReceipt` must be implemented in one server-side owner script.
- Validate user ID, product ID, and `PurchaseId`; persist purchase handling idempotently before acknowledging a successful receipt.
- If profile/data persistence is unavailable, do not grant the item or acknowledge success; let Roblox retry the receipt according to the API contract.
- Re-check current Roblox policy, price optimization, regional pricing, age/region restrictions, and randomized virtual item rules before publishing.

## 13. Analytics event contract

Events should be small, consistent, and sent at meaningful state changes, not every frame.

| Event | Useful properties | Why it exists |
|---|---|---|
| `expedition_started` | `runId`, `partySize`, `contractId`, `difficulty` | Measure starts and group size |
| `first_objective_completed` | `timeFromJoin`, `objectiveType` | Identify early confusion or pacing problems |
| `entity_first_seen` | `elapsedTime`, `encounterState` | Check whether first encounter timing works |
| `player_down` / `player_rescued` | `partySize`, `elapsedTime` | Validate co-op value and rescue balance |
| `expedition_finished` | `outcome`, `duration`, `objectivesCompleted` | Measure completion and session loop |
| `archive_progressed` | `evidenceId`, `dossierId` | See if collection motivates exploration |
| `contract_completed` | `contractType`, `duration` | Check challenge fairness |
| `reward_granted` | `rewardType`, `amount`, `runId` | Verify economy and idempotency |
| `shop_viewed` / `purchase_completed` | `productId`, `productType` | Evaluate optional commerce after MVP |

Do not assume external genre benchmarks are this game's targets. Establish a baseline by acquisition source and cohort; then run one controlled design experiment at a time.

## 14. Test plan and release gates

| Test | Cases | Exit condition |
|---|---|---|
| Server/local | State transitions, interactions, objective completion, reward calculation | No critical errors or double transitions |
| Multiplayer | 1, 2, and 5 clients; join/leave/disconnect during each phase | All clients see the same authoritative state; no duplicated reward |
| AI | Vision, sound, lost target, hiding, path blocked, cooldown, reset | No wall-hacks, teleport scares, or permanent chase lock |
| Persistence | New profile, existing profile, migration, save retry, leave, shutdown | No lost or duplicated progression in tested recovery cases |
| UI/device | Keyboard/mouse, touch, controller, small screens | Critical actions are usable on all supported platforms |
| Performance | Low-end mobile, lighting, particles, NPC navigation | No sustained frame or server-time spikes beyond project budget |
| External playtest | 20–30 players as an exploratory first cohort | Record tutorial completion, confusion, repeat intent, and technical issues |

### Phase gates

- **Gate 0 — Foundations:** Rojo syncs and clean bootstrap starts.
- **Gate 1 — Core loop:** a full expedition can finish without El Eco or persistent progression.
- **Gate 2 — Creature:** El Eco senses, searches, stalks, chases, attacks, and resets fairly.
- **Gate 3 — Progression:** profiles save; collection and rewards cannot duplicate.
- **Gate 4 — Presentation:** audio, lighting, UI, animation and mobile controls meet quality goals.
- **Gate 5 — Closed beta:** playtest evidence and no critical issues.
- **Gate 6 — Launch:** accurate metadata, content maturity questionnaire, creator assets, support and analytics ready.

## 15. Official technical references

Checked 6 November 2026; re-check before shipping because platform APIs and policies can change.

- [Discovery](https://create.roblox.com/docs/discovery) — recommendation signals and Creator Analytics.
- [Securing the client-server boundary](https://create.roblox.com/docs/scripting/security/client-server-boundary) — validation, permissions, rate limits, and remote security.
- [Data stores](https://create.roblox.com/docs/cloud-services/data-stores) — persistent player state.
- [Data store best practices](https://create.roblox.com/docs/cloud-services/data-stores/best-practices) — `UpdateAsync`, retries, backoff, and key organization.
- [Memory stores](https://create.roblox.com/docs/cloud-services/memory-stores) — temporary cross-server queues and data.
- [Developer Products](https://create.roblox.com/docs/production/monetization/developer-products) — `ProcessReceipt` and purchase handling.
- [Pathfinding](https://create.roblox.com/docs/characters/pathfinding) — NPC navigation.
- [Studio testing modes](https://create.roblox.com/docs/studio/testing-modes) — local server and multi-client tests.
