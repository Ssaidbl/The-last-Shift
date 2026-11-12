# THE LAST SHIFT — Decision Log v1.2

> Canonical path: `docs/design/DECISIONS.md`, as defined in [ARCHITECTURE.md](ARCHITECTURE.md) §4. GDD v1.2 (S0-05) refers to `docs/DECISIONS.md`, a shortened and inconsistent path; no file exists there. Do not create or duplicate the log elsewhere.

## Approved decisions

- **Genre / identity:** cinematic, realistic-styled psychological horror.
- **Players:** cooperative sessions for 1–5 players; solo must remain viable.
- **Main threat:** one primary, memorable creature: El Eco.
- **Progression:** deep long-term progression through levels, collections, secrets, contracts, and later seasons.
- **Meta-progression system:** The Black Archive / Archivo Negro.
- **First location:** Complejo Vesper.
- **First MVP scope:** one Experience, one Place, one installation, one creature, five modular objectives with three selected per run, one end-to-end expedition.
- **Session length hypothesis:** 10–15 minutes; validate through playtests, do not force the duration.
- **Economy:** XP is not spendable; Archive Credits are the single earned MVP currency.
- **Monetization:** not required for MVP; cosmetic-first after validating repeat play.
- **Multiserver:** no hub, reserved-server matchmaking, or MemoryStore queue in MVP.
- **AI fairness:** El Eco reacts to server-confirmed cues and bounded session memory; it is not omniscient.

## Validate by playtest / data

- True expedition duration and objective count.
- Fear intensity, readability of cues, and appropriate content maturity label.
- XP curve, credits per expedition, collection pacing, and contract frequency.
- How difficult solo play should be compared with 2–5 players.
- Whether The Echo's adaptation is perceived as intelligent rather than unfair.
- Whether the game needs a persistent hub or a second Place.
- Which cosmetic categories have enough player value to justify production.

## Deferred

- Seasonal battle pass and season cadence.
- Cross-server matchmaking and reserved servers.
- Second map, additional creatures, and chapter DLC.
- Paid randomized items.
- Paid consumables that affect survival or difficulty.

## Approved technical decisions

- **Rojo layout (approved 10 November 2026):** keep `default.project.json` with `src/shared` → `ReplicatedStorage.Shared`, `src/server` → `ServerScriptService.Server` and `src/client` → `StarterPlayer.StarterPlayerScripts.Client`. The Rojo Starter v0.1 is a reference only. See [IMPORT_REVIEW.md](IMPORT_REVIEW.md).
- **Remote contract (approved 10 November 2026):** the seven RemoteEvents of GDD §13 are declared in `default.project.json` under `ReplicatedStorage.Remotes`; their names and directions live in `Shared.Config.RemoteContracts`. Request types use the spelling `contractId`. See [IMPORT_REVIEW.md](IMPORT_REVIEW.md).
- **Sprint 2 interaction response (approved by the user, 11 November 2026):** add `InteractionFeedback` as an eighth RemoteEvent (server→client). It sends the result and objective progress only to the player who requested `RequestInteract`; shared state continues through `MissionStateChanged`.
- **Sprint 2 initial-state handshake (implementation reliability):** add `RequestMissionSnapshot` as a client→server RemoteEvent. After subscribing to `MissionStateChanged`, the client requests the current snapshot and retries briefly until a response arrives. The server rate-limits requests per player. This ninth RemoteEvent prevents a missed initial `PlayerAdded` event from leaving the HUD without a state; it does not add gameplay behavior.

## Current repository configuration

Recorded for reproducibility. This is the current implementation setup, not an approved product or design decision.

- **Toolchain:** `foreman.toml` pins Rojo 7.7.1, StyLua 2.6.0 and Selene 0.32.0, as described in [ARCHITECTURE.md](ARCHITECTURE.md) §4.
- **CI:** [`ci.yml`](../../.github/workflows/ci.yml) runs the Rojo build, `stylua --check src tests` and `selene src tests` on pull requests and pushes to `main`; it never publishes to Roblox.

Process rules, including the user's approval of merges to `main` and of any publication, live in [AGENTS.md](../../AGENTS.md).

## Temporary implementation choices (Sprint 0)

These are implementation details, not design or gameplay decisions. Revisit them when the related system is built, and record any change here first, as the change-control rule below requires.

- **S0-04 remote check:** the server bootstrap verifies the declared RemoteEvents and stops with `Bootstrap failed` if one is missing or has the wrong class; it does not create them at runtime, so `default.project.json` stays the single declaration.
- **No service or controller loader yet:** both bootstraps reserve step 3 for services and controllers. Sprint 1 updates the server side below; the client still has no controllers.
- **Boot step 4 pending:** loading profiles (`ProfileService`) from [ARCHITECTURE.md](ARCHITECTURE.md) §6 waits until that service exists.
- **Client wait limit:** the client waits at most 10 seconds in total (`WAIT_TIMEOUT_SECONDS`) for `Shared` and the remotes, then fails with a clear message.
- **Log prefix:** bootstrap logs use `[THE_LAST_SHIFT][SERVER]` and `[THE_LAST_SHIFT][CLIENT]`.

## Temporary implementation choices (Sprint 1)

- **Service lifetime:** each server service is a module singleton under `ServerScriptService.Server.Services`. `require` returns the service itself with its state kept private in the module, so the bootstrap (step 3) and any later server service share the one live instance by requiring the same module. No `new()`, `_G`, registry or generic loader until several services need one.
- **GameStateService API:** the module starts in `WAITING` when first required; `GameStateService.getState()` returns the current phase; `GameStateService.transitionTo(target)` commits only the transitions of [ARCHITECTURE.md](ARCHITECTURE.md) §7. It returns `true` when the session ends up in `target`. Asking for the current phase again is a no-op that also returns `true` (idempotent repeat). An unknown phase or a transition outside the allowlist returns `false` plus a reason and leaves the state unchanged.
- **Not yet wired (Sprint 1):** nothing called `transitionTo`. Sprint 2 wires the full loop below. "Server close" after `RESULTS` is a shutdown, not a phase.

## Temporary implementation choices (Sprint 2)

### Approved by the user for Sprint 2 (11 November 2026)

- Any player currently in the server may start the expedition from `WAITING`; there is no host role.
- One fixed prototype contract, with no contract catalog, contract progress or persistence.
- `BRIEFING → INSERTION` after 30 seconds.
- A temporary graybox map and the GDD section 4 objectives, three of five per run, with no El Eco and no final art.
- A player who dies or disconnects sits out the current expedition; if everyone is out, the expedition fails. Rejoining participates in the next expedition.
- The five prototype objective mechanics in the plan are approved: fuses and panels, sustained tape recovery, a three-sensor sequence, slowed sample transport and paired levers. Objective details are listed below.
- Use `RequestInteract` for client intent, validate on the server, and return a private `InteractionFeedback` event with errors or current progress.

### Implementation choices (not design decisions)

- **Session flow:** `MatchService` owns the run: start request, party, phase timers, extraction, outcome, report and cleanup. Every phase change goes through `GameStateService.transitionTo`. Each scheduled callback checks that its run and phase are still current, so a timer from an old run cannot act on the next one. The start check, transition and broadcast run without yielding, so simultaneous requests start a single run.
- **Phases:** `INSERTION` only moves the party to the entrance and waits for characters; `ACTIVE` starts when all are placed, or after `InsertionTimeoutSeconds`. The GDD "insertion 1–2 min" of play therefore happens inside `ACTIVE`, which covers insertion, investigation and escalation. `EXTRACTION` starts when all three objectives are complete. It ends when every active member has extracted, nobody active is left, or the timer runs out; the outcome is success if at least one player extracted (GDD section 4), otherwise `no_extraction`. `FAILED` happens in `ACTIVE` when the timer runs out (`time`) or no active member is left (`incapacitated`, or `empty` if everyone disconnected). `RESULTS` shows the report, then cleanup returns the session to `WAITING`.
- **Timings (`Shared.Config.GameConfig`, in seconds):**
  - `BriefingSeconds` 30 (approved).
  - `InsertionTimeoutSeconds` 10 (technical).
  - `ActiveSeconds` 600: the upper part of the GDD's insertion, investigation and escalation hypothesis (1–2 + 5–8 + 1–3 min).
  - `ExtractionSeconds` 90 (GDD 1–2 min).
  - `ResultsSeconds` 30 (GDD 30–60 s).

  The worst case is about 12.5 min, inside the GDD's 10–15 min hypothesis. Playtests should tune all of them.
- **Other prototype values (`GameConfig`), to tune by playtest:**
  - `StartRequestIntervalSeconds` 2; `InteractionMaxDistance` 10 studs; `InteractionCooldownSeconds` 0.5.
  - `PanelHoldSeconds` 1.5; `TapeHoldSeconds` 3.
  - `SampleCarrierSpeedMultiplier` 0.7; `LeverWindowSeconds` 20; `ExtractionCheckSeconds` 0.25.
- **Prototype contract:** `Shared.Config.Contracts.Prototype` (`vesper_prototype`, "Turno de prueba — Complejo Vesper"), with its description taken from the GDD premise and difficulty "Prototipo (sin ajustar)". `RequestStartExpedition` accepts no `contractId`, an empty one or `vesper_prototype`; anything else is rejected.
- **Objective mechanics (GDD section 4 gives one line each).** Spawn points vary per run from the candidates in `Map/VesperLayout`.
  - *Restaurar suministro:* carry two fuses, one at a time, to two panels (hold to install).
  - *Recuperar cinta de registro:* find the tape and hold to extract it; one candidate spot is in the observation lab, with its long sight line.
  - *Calibrar sensores:* a terminal in the control lobby shows this run's order of three sensors; a wrong sensor resets the sequence.
  - *Asegurar muestra:* carry the container to the sample lock in the control lobby; the carrier walks at ×0.7, and the container returns to its spot if the carrier goes down or leaves.
  - *Liberar extracción:* two levers in the containment chamber must both be active within the lever window; it unlocks only after the run's other objectives.

  - **Exit gate:** a collidable gate blocks the graybox extraction volume until the server enters `EXTRACTION`. A player already inside the volume at that transition must leave and re-enter after the gate opens. This prevents early extraction by standing in the destination during `ACTIVE`.

  Noise reveals and audible signals from the GDD are left out, because they only matter to El Eco.
- **Incapacitation without El Eco:** a party member who dies (reset, fall) is incapacitated for the rest of the run and respawns in the lobby as a spectator. There is no down-and-rescue state yet, since nothing in Sprint 2 would trigger it.
- **Party, late join and disconnects:** the party is fixed when `INSERTION` starts: the first `MaxPlayers` players in the server. Players who join later get the current state and watch from the lobby until the next run. A member who leaves is marked `disconnected` and drops what they carry.
- **Interactions (GDD section 13):**
  - The client sends `RequestInteract(interactionId, actionId)`. ProximityPrompts are presentation only: they carry the IDs as attributes, and their settings are not trusted.
  - The server checks that the ID belongs to the current run's allowlist and that the action matches, then validates phase, party membership, living state, cooldown, distance (`InteractionMaxDistance` plus the prop's size), line of sight (raycast) and item state.
  - For hold actions it checks the hold time, measured from the prompt's replicated hold events.
  - Malformed payloads are dropped without a log line. Well-formed, unknown, stale or cooling-down requests are rate-limited; no client-provided text is echoed.
- **Interaction response:** `InteractionFeedback` is sent with `FireClient` only to the player who made `RequestInteract`. It returns accepted/rejected, a server-authored message and current objective progress. Malformed payloads and rate-limited requests are silently dropped.
- **Snapshots:** `MissionStateChanged` carries a small, server-built `MissionSnapshot`: phase, phase end time, player count, contract ID, party statuses and carried item, objective progress, outcome and duration. It is broadcast on every change. A rejected start request gets a snapshot with a `notice` sent only to that player. The client also uses `RequestMissionSnapshot` to retrieve the current snapshot after subscribing; `runId` stays on the server.
- **Map:** the graybox is built in code by `MapService` from `Map/VesperLayout.luau`, because `.rbxmx` files are git-ignored and the map must be versioned and regenerable. It includes one lobby spawn and the exit zone. Replace it when real map assets exist.
- **Not in Sprint 2:** El Eco, `RequestUseItem`, `RequestNoiseAction`, `RequestContractClaim` and `MonsterCue` (wired later), inventory, rewards, analytics events, persistence, first-person camera and final presentation. `Players.MaxPlayers` in the place settings is not in the repository; the server only refuses a start with more than five players.

## Change-control rule

Update this decision log and the GDD before changing architecture or implementation. Codex must not treat deferred ideas as approved requirements.
