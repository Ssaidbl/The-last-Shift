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
- **No service or controller loader yet:** both bootstraps reserve step 3 for services and controllers. Their initialization and dependency-injection API will be defined with the first service in Sprint 1.
- **Boot steps 4–5 pending:** loading profiles (`ProfileService`) and starting the session as `WAITING` (`GameStateService`) from [ARCHITECTURE.md](ARCHITECTURE.md) §6 wait until those services exist.
- **Client wait limit:** the client waits at most 10 seconds in total (`WAIT_TIMEOUT_SECONDS`) for `Shared` and the remotes, then fails with a clear message.
- **Log prefix:** bootstrap logs use `[THE_LAST_SHIFT][SERVER]` and `[THE_LAST_SHIFT][CLIENT]`.

## Change-control rule

Update this decision log and the GDD before changing architecture or implementation. Codex must not treat deferred ideas as approved requirements.
