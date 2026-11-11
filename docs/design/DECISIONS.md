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

## Current repository configuration

Recorded for reproducibility. This is the current implementation setup, not an approved product or design decision.

- **Toolchain:** `foreman.toml` pins Rojo 7.7.1, StyLua 2.6.0 and Selene 0.32.0, as described in [ARCHITECTURE.md](ARCHITECTURE.md) §4.
- **CI:** [`ci.yml`](../../.github/workflows/ci.yml) runs the Rojo build, `stylua --check src` and `selene src` on pull requests and pushes to `main`; it never publishes to Roblox.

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
- **Not yet wired (Sprint 1):** nothing called `transitionTo`. Sprint 2 wires the start request below. "Server close" after `RESULTS` is a shutdown, not a phase.

## Temporary implementation choices (Sprint 2)

- **Who may start (approved by the user, 11 November 2026):** any player currently in the server may send `RequestStartExpedition` while the session is `WAITING`. There is no host role.
- **Start flow:** `MatchService` owns the handler. It validates, in order: rate limit, arguments, `WAITING`, sender still in the server, and player count against `GameConfig.MinPlayers`–`MaxPlayers`. It then calls `GameStateService.transitionTo("BRIEFING")`, creates the run context (`runId` from `HttpService:GenerateGUID`, requesting user ID, party user IDs) and fires `MissionStateChanged` to all clients. The check, transition and broadcast run without yielding, so two requests cannot both start a run. `MatchService.init(remotesFolder)` is called once from bootstrap step 3; `MatchService.getContext()` returns the frozen context, or `nil` before a start.
- **Rate limit:** one start request per player every 2 seconds (`START_REQUEST_INTERVAL_SECONDS` in `MatchService`). Requests over the limit are dropped without a log line. Revisit when a design value exists.
- **Contracts fail closed:** the GDD allows an optional `contractId` but defines no catalog. Until one is approved, only a missing or empty `contractId` is accepted; any other value is rejected with `contracts are not defined yet`.
- **Rejections:** the server logs a `warn` with the user ID and the reason. Nothing is sent back to the client, since no reply remote is approved.
- **`MissionStateChanged` payload:** `{ phase = <ExpeditionPhase> }` only (type `RemoteRequests.MissionStateChanged`). The `runId` stays on the server until a client needs it. Players who join later do not receive the current phase yet.
- **BRIEFING does not advance:** no briefing timer, ready check or `BRIEFING → INSERTION` exists yet; the session stays in `BRIEFING` until those are specified.

## Change-control rule

Update this decision log and the GDD before changing architecture or implementation. Codex must not treat deferred ideas as approved requirements.
