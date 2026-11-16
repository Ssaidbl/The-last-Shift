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
- **Map:** the graybox is built in code by `MapService` from `Map/VesperLayout.luau`, because `.rbxmx` files are git-ignored and the map must be versioned and regenerable. It includes one lobby spawn and the exit zone. Replace it when real map assets exist. The Sprint 2 layout itself is superseded by Map A below; the build approach is unchanged.
- **Not in Sprint 2:** El Eco, `RequestUseItem`, `RequestNoiseAction`, `RequestContractClaim` and `MonsterCue` (wired later), inventory, rewards, analytics events, persistence, first-person camera and final presentation. `Players.MaxPlayers` in the place settings is not in the repository; the server only refuses a start with more than five players.

## Map A "Doble anillo" (approved by the user, 12 November 2026)

The Sprint 2 graybox was a straight spine with two branches: measured on its own data, a player who knows the map finishes the objectives in about 60 seconds, 58% of the route retraces earlier steps, and everything passes through the control lobby. Layout A replaces it. It was chosen from three measured alternatives; the user approved it and its implementation scope.

### Approved

- **Layout:** two rings that leave the service access through different doors, share the control lobby without making it a mandatory passage, and close in the north at the observation lab and the containment chamber. 17 rooms, 22 corridors, 34 cover blocks and three glass panes on a single level.
- **Scope:** geometry and candidate points only. The five objectives, their fixed anchors, the phases, the remotes, the HUD and every `GameConfig` value stay as they are.
- **Service access:** three doors of different widths (control lobby, archive, maintenance). This is the "first decision" of GDD section 3, expressed with geometry alone.
- **Glass:** a solid transparent part. It blocks movement and, through the existing line-of-sight raycast, interaction. El Eco sees through it (decided in the second delivery of Sprint 3).
- **Ceiling:** one invisible collision slab at wall height over the whole footprint. There is no roof and the default jump is 7.2 studs; without the slab, stacked players could climb the walls and leave the map. It is the only addition that is not visible geometry.
- **Floor and wall colours:** unchanged. Zones differ by shape only until the presentation phase.

### Not included

- **Variable blockers, evidence spots and hiding spots.** GDD section 5 names them, but no mechanic is specified. Their candidate positions stay in the design files outside the repository; adding them needs an approved specification.
- **El Eco, patrol nodes, light events, doors with leaves, art, lighting and audio.**

### Implementation choices (not design decisions)

- **Data:** `Map/VesperLayout.luau` was generated once from the approved design layout and is the source of truth from now on, as before. The generator is not part of the repository.
- **Schema:** a room lists doors as `{ side, offset, width, glass }`, several per side if needed, and names its GDD zone; a corridor carries its own width; `Cover`, `ExitGate` and `CeilingY` are new. `DoorWidth`, `CorridorWidth`, `ServiceAccessWidth` and `ExitGateZ` are gone.
- **Shared edges:** three pairs of rooms touch. The room listed later in `Rooms` skips the shared stretch, so walls and glass are built once.
- **Tests:** `MatchRules.spec` also checks the layout data: corridor ends meet doors, every point stands on floor outside cover, fixed anchors sit in their zones, one label per zone.

### Known limits, to validate by playtest

- The shortest full route for a solo player who knows the map is about 149 seconds, against a design target of 150 or more. Real duration depends on searching and on El Eco.
- Two stretches have no fork: archive to the north-west junction, and the north door of the control lobby.
- Passages are at least 7 studs clear. El Eco's size is undefined; a wider agent would need maintenance, the gallery and the archive shelves revisited.
- Sight lines and cover assume the first-person camera, which is not implemented yet.

## Temporary implementation choices (Sprint 3 — El Eco, first delivery in review)

Sprint 3 is GDD phase 2. Its first delivery is an isolated test enclosure; El Eco is not part of Complejo Vesper until that delivery has been reviewed and the open decisions below are settled. Plan, exit criteria and test results: [`docs/playtests/SPRINT_3.md`](../playtests/SPRINT_3.md).

### Approved by the user for the test enclosure (13 November 2026)

- **Attack effect:** a hit that lands incapacitates at once. In the enclosure the character dies and respawns there; in an expedition that is the path `MatchService` already uses to mark a member incapacitated. This is a choice for the test enclosure, not yet a decision for Complejo Vesper, and it does not settle whether rescue exists.

### Implementation choices (not design decisions)

- **Rules without instances:** `Server.Logic.EchoRules` holds the state machine of GDD section 6 as plain functions over a memory table. The runtime feeds it server-confirmed percepts (sight that already passed the view cone and line of sight, noise positions derived on the server) and moves the creature toward `memory.goal`. The rules never read a live player position, which is how fairness invariant 2 of ARCHITECTURE section 8 is enforced.
- **Server-only tuning:** `Server.Config.EchoConfig`, not `Shared.Config`. GDD section 12 puts configuration in Config; AI tuning stays off the client because ARCHITECTURE section 9 forbids exposing internal AI state.
- **How the GDD table was read:**
  - *Patrol → Investigate* on any fresh sight or noise clue.
  - *Investigate → Stalk* when a player is seen; *→ Search* after a short linger at the spot, or at once if no path leads there.
  - *Search → Chase* on sight, *→ Investigate* on a new noise, *→ Patrol* when its time runs out.
  - *Search after a chase that hit `ChaseMaxSeconds`:* the chase resumes only on a sighting that began after the limit, that is, the target left view and was seen again, or another player came into view. The unbroken sighting the chase already had does not restart it, and a noise does not either while that sighting lasts. If the search runs out with the target still in view, the creature returns to `Patrol` and detects from scratch (`Investigate`, then `Stalk` with a full exposure time). This is how "search and chase time out" (ARCHITECTURE section 8, invariant 5) and "no permanent chase lock" are kept; without it the limit lasted one tick.
  - *Stalk → Chase* when the target comes close, stays in sight too long, or noise is heard; *→ Search* after losing sight. The time in sight is counted per player: when the creature starts watching someone else the count starts again, so time spent on one player never exposes another. Coming within `ExposeDistance` still exposes at once.
  - *Chase → Attack* in range; *→ Search* on a lost trail, a blocked path or a maximum chase time. The maximum chase time is checked first, so it wins any tie on the tick that reaches it: a target in range on that tick is not attacked, and a path blocked on that tick still counts as a timed-out chase (searched from where the creature stands), which the sighting it already had cannot restart. One tick earlier, an attack starts and a blocked path recovers as usual. "Maximum" is read as a hard cap: nothing a chase does may begin once its time is up.
  - *Attack → Cooldown* after a wind-up; the hit lands only if the same target is still in range and in sight.
  - *Cooldown → Search* if the last clue is recent, otherwise *→ Patrol*.
- **Expedition memory:** the last clue (position and time) and a capped count of heard noises that only lengthens searches. `EchoRules.new` starts it empty. Memory of hiding-spot categories waits for a hiding specification.
- **Runtime:** `Server.Services.MonsterService` (the name ARCHITECTURE section 5 gives it) steps the rules on a fixed tick, moves the creature and logs every transition with its reason under `[THE_LAST_SHIFT][ECHO]`. Nothing starts it by default.
- **Temporary rig:** one anchored block with no collision, moved by the server along the route by at most `speed × dt` per frame, so it cannot jump or teleport. It has no model, animation or sound, and players can walk through it.
- **Navigation:** `PathfindingService`, with at most one request per `RepathSeconds` and none while the destination moved less than `RepathDistance`. A route that closes ahead (`Path.Blocked`) is dropped and requested again under the same limit. Whenever the route is dropped (a transition, the next patrol or search point, a closed way, nothing to walk to) the request still in flight is disowned: its answer, success or failure, is discarded and counted in `staleRoutes`, and the route is asked again for the current destination. `StartOptions.computePath` exists so that `tests/MonsterService.spec.luau` can answer a request late; nothing else sets it. With no route, the rules fall back to `Search` centred on where the creature stands; a patrol node that cannot be reached is skipped.
- **Vision:** a cone on the X/Z plane from the creature's eyes (`Logic.EchoSenses`), then one raycast per candidate from `MonsterService`. Anything solid blocks it, except the parts its caller marks as see-through (the glass panes in Complejo Vesper, second delivery); other characters do not. The caller of `MonsterService.start` supplies who can be seen, so phase and party rules stay outside the creature.
- **Noise:** `Server.Services.NoiseService` keeps a bounded queue of noises, each a type from `EchoConfig.NoiseTypes` and a position the server derived. El Eco drains it every tick and reacts to the nearest one that carries as far as it stands.
- **`RequestNoiseAction`:** connected only by whoever calls `NoiseService.init`, with a predicate for who may make noise; by default nothing listens to the remote, as before. A request is rate limited per player first, then must be exactly one short string naming a noise marked `client`, from a living character. The position is the character's, read on the server; an extra argument such as a position rejects the request. Rejections are silent.
- **Attack:** `MonsterService` reports the end of every wind-up to its caller as `onAttack(targetId, hit)` and applies nothing itself, so the effect stays a decision of whoever starts the creature. A dead character is no longer a target.
- **Cues:** on every transition `MonsterService` fires the existing `MonsterCue` remote, only to the players within `CueRadius` of the creature, measured on the server. The payload (`Shared.Types.RemoteRequests.MonsterCue`) is a cue id, the creature's own position and, for the attack wind-up, how long the warning lasts. It never carries a target, a clue position or a timer other than that warning. There is one cue per state, so a nearby player can tell what the creature is visibly doing; that is the readable telegraph and signalled pressure GDD section 6 asks for.
- **Cue presentation:** `Client.Controllers.EchoCueController` shows a placeholder line of text per cue and ignores anything that is not a known cue. No sound, animation or camera effect yet. The server does not listen to `MonsterCue`, so a client cannot emit cues or steer the creature through it.
- **Expedition boundary:** `MonsterService.stop` followed by `start` is a new creature with an empty memory, back at its spawn, with pending noises dropped. The enclosure does that whenever `MatchService.getContext()` reports a new `runId`, so the memory never outlives an expedition. It reads the existing interface; `MatchService` and `GameStateService` are not modified.
- **Test enclosure:** `Server.Dev.EchoTestRoom` builds two rooms joined by two doorways, 600 studs east of Vesper. The bootstrap starts it only when `RunService:IsStudio()` is true and the place sets the Workspace attribute `EchoTestRoom`; a published server never builds it, and the repository's own project file does not set the attribute. Its test hooks and the state mirror are attributes on `ServerStorage.EchoDebug`, which does not replicate. Testers start in a walled corner that no patrol leg looks into; the first version started them in the open and the creature caught them on every respawn.

### Temporary values, not approved balance

Every number in `EchoConfig` is a placeholder for the test enclosure. None of them is a design decision.

### Decisions still open (they change gameplay)

Settled for Complejo Vesper in the second delivery below: what a hit does and how rescue works, glass, which actions make noise, when and where El Eco appears, and its patrol. Still open:

- El Eco's size and speeds, view range and angle, and hearing radius per noise: the values in `EchoConfig` are configurable placeholders, to tune by playtest.
- Noise from running, doors, tools and dropped items. None of those actions exists yet, and there is no sprint.
- How cues look and sound on the client, which cues players should get at all, and how far they carry. Today there is placeholder text for all seven states within 90 studs.

## Sprint 3, second delivery — El Eco in Complejo Vesper

Plan and test results: [`docs/playtests/SPRINT_3_VESPER.md`](../playtests/SPRINT_3_VESPER.md). The GDD was updated first (sections 4, 5 and 6), as the change-control rule requires. El Eco stays off by default.

### Approved by the user (13 November 2026)

- **Random layout per expedition:** the server decides a random, seed-reproducible layout for every expedition: objectives, where fuses, panels, tape and sample appear, and the sensor order. It only uses candidates that are free and reachable, spreads them over different zones, and does not repeat the previous expedition's whole layout when another valid one exists. The fixed reference devices stay where they are (terminal, labelled sensors, sample lock, levers). Geometry is unchanged.
- **Appearance:** El Eco appears 20 seconds after the expedition enters `ACTIVE`, at a random location among the safe ones: far from every active member and out of their sight. With no safe location it waits and evaluates again a limited number of times, then the run goes on without a creature and says so in the log. An active Eco is never teleported.
- **Patrol:** circuits in both rings, outside the briefing room and the service access.
- **Glass:** sight passes through the glass panes of Complejo Vesper; they stay a physical barrier for the creature and for players. Opaque walls and frames hide. Only Vesper's panes are marked, and the sight raycast excludes exactly those.
- **Noise:** only objective actions accepted by the server make noise, at the validated position of the action, with a configurable reach. No `DevPing` in the map.
- **Hit and rescue:** a hit that lands downs the player for 20 seconds. An active teammate can rescue them with a sustained interaction of 3 seconds. Solo, one automatic recovery per expedition. The run must not fail early while that recovery is available, must not be held when everybody is out and no rescue is possible, and must not lose or duplicate items or get stuck on death or disconnection.
- **Targets:** only active members. Spectators, downed, incapacitated and extracted players are not targets.
- **Tuning:** reach, patrol and cues are configurable for this version; the attack warning and its dodge window stay.

### Operational details (defined here, as the user asked; to validate by playtest)

- **"Solo"** means an expedition whose party, fixed at `INSERTION`, has exactly one member. A party of two or more never recovers automatically, even after a teammate leaves. The other reading (the last member standing also recovers alone) was not taken because the user's wording does not ask for it; it is a one-line change in `MatchRules.downExpiry`.
- **Downed state** (`MemberStatus` `"downed"`, shown by the HUD): the character's root part is anchored by the server, so neither the player nor an exploiting client can move it. What the member carried returns to its spot through the existing `ObjectiveService.releasePlayer`, exactly as when a carrier dies, so nothing is lost or duplicated. A downed member cannot interact or extract, and is not handed to El Eco as a target.
- **Rescue** uses the existing `RequestInteract` contract, with no new remote: interaction id `rescue_<userId>`, action `rescue`, hold `GameConfig.RescueHoldSeconds`. It goes through the same request checks as an objective interaction: rate limit, allowlisted id and action of the current run, an uninterrupted hold measured on the server from the prompt's replicated hold events, the phase (`ACTIVE` or `EXTRACTION`), the rescuer being an active member with a living character, distance and line of sight to the marker left where the member fell. The handler then checks that the member is still down from that same fall and that the rescuer is somebody else. The rescued member is active again in place. A rescue makes no noise.
- **Each fall resolves once.** A fall is one record, identified with its run. The rescue, the 20-second timer, death, disconnection and the end of the run all check that identity before acting, and none of them yields between the check and the change; two rescuers finishing together get one rescue and one "no longer available". The rescue request and the timer go through the same pure function, `MatchRules.resolveFall`, which records the outcome on the fall and refuses to decide twice.
- **The 20 seconds are the server clock, not the timer.** A rescue counts only while `now - downedAt < DownedSeconds` when the request is resolved. A request resolved at the limit or later is never accepted, even if the timer callback has not run yet in that frame: it expires the fall through the same path as the timer (incapacitated in a party), the rescuer gets a "too late" message, and the timer then finds the fall resolved.
- **Expiry:** with no rescue, a member of a party is incapacitated for the rest of the run and is moved to the lobby as a spectator; a solo member with the recovery left gets up where they fell and the recovery is spent.
- **No rescue possible:** when no member is active, nobody can rescue. Unless the solo recovery applies, every downed member is incapacitated at once and the run ends (`incapacitated` in `ACTIVE`; in `EXTRACTION` the outcome is resolved, so a run with somebody already extracted is still a success). The rule is `MatchRules.partyCanContinue`.
- **Death or disconnection while downed** ends that fall: the member becomes `incapacitated` or `disconnected` as before, and the marker and prompt are removed. The end of the run releases every downed member and removes El Eco; `cleanup` does it again, harmlessly.
- **Getting up next to El Eco:** a member who recovers or is rescued stands where they fell and can be detected again from scratch (`Investigate`, then `Stalk` with its full exposure time). There is no grace period, because none was specified.

### Implementation choices (not design decisions)

- **Layout plan:** `Server.Logic.ExpeditionPlan.build(seed, input)` is a pure function. `MatchService` draws the seed and builds the plan when the start request arrives, before `BRIEFING`; it logs the seed with the objectives, and keeps the last plan's signature in memory to avoid repeating it (a repeat is re-rolled up to 32 times). On a local Studio copy the Workspace attribute `ExpeditionSeed` fixes the seed. `ObjectiveService.start` now receives the plan instead of a `Random`.
- **Never a rejected candidate:** a plan only selects objectives whose movable props all fit in approved candidates, and only places props on approved candidates. When fewer objectives than a run needs can be placed, `build` returns no plan and the reason. `MatchService` then refuses the start request: the session stays in `WAITING`, the player gets a notice and the server log says what is missing. The plan is decided at the request, not at `ACTIVE`, because the state machine has no way out of `INSERTION` other than `ACTIVE`; a run that cannot be laid out therefore never starts.
- **Zones:** `MapService.getArea` names the GDD zone of a point, or the room for a connector. Each prop goes to one of the areas the plan has used least so far.
- **Candidate check:** after building the map, the bootstrap runs `MapService.checkCandidates` in the background: free space (a box query) and a `PathfindingService` route from the entrance for every movable candidate and every Eco spawn. The result is logged. `MapService.isUsable` is true only for a candidate the check approved: one it rejected, has not reached yet or never looked at reads as not usable, so nothing is laid out on unchecked candidates and a start request that arrives before the check ends is refused with a "try again in a few seconds" notice (`MapService.isCheckFinished` tells the two cases apart). One prop-sized box is used for all prop kinds.
- **Presence:** `Server.Services.EchoPresenceService` owns El Eco inside an expedition. `MatchService` calls `begin` when the run turns `ACTIVE` and `stop` when it closes; both do nothing unless the bootstrap enabled it. Spawn choice is `Server.Logic.EchoPlacement.chooseSpawn` (pure): candidates in random order, rejected when unusable, within `SpawnMinDistance` of a member, in a member's line of sight (glass does not hide it), or with no route to the patrol.
- **Last check before appearing:** the route check is the only step that yields, and the team keeps moving while it runs. Members are therefore read again on every check, and a candidate whose route is known is checked once more for space, distance and sight against the members as they are then. Nothing yields between that check and `MonsterService.start`. A candidate that stopped being safe meanwhile is discarded (counted as `moved` in the diagnostic) and the evaluation goes on with the remaining candidates under the same rule; with none left the attempt fails and the retries apply. The run guard is unchanged: an evaluation that outlives its expedition creates nothing.
- **"Not the only way through":** spawn candidates are data in `Map/VesperLayout`. `tests/EchoPlacement.spec.luau` requires each one to be inside a room, clear of walls, cover, props and doorways, outside the briefing room and the service access, and in a room whose removal leaves the rest of the map connected. The rig has no collision, so it never blocks a passage physically.
- **Patrol:** two circuits (`AnilloOeste`, `AnilloEste`) joined into one patrol; their order and direction are random per expedition, and the first circuit starts at its node nearest to the spawn.
- **Spawn protection is the only use of member positions.** `EchoPresenceService` reads them once per evaluation, for distance and line of sight; `MonsterService` still receives nothing but server-confirmed percepts.
- **Glass:** `MapService` sets the attribute `SeeThrough` on the three panes it builds and returns them with `getGlassPanes`; `MonsterService.StartOptions.seeThrough` adds them to the exclusion list of the sight raycast. Navigation is untouched, so the creature walks around them. The interaction raycast is unchanged: nobody interacts through glass.
- **Noise:** `ObjectiveService` reports an accepted objective action through the optional hook `onObjectiveAction(actionId, position)`, with the position of the prop the request was validated against. `EchoConfig.ObjectiveNoise` maps the action to a noise type of `EchoConfig.NoiseTypes`; all of them are closed to `RequestNoiseAction`, which nothing connects in Complejo Vesper. Noise made before El Eco appears is dropped when it does.
- **Switch:** `EchoConfig.Vesper.Enabled` (false), or the Workspace attribute `EchoVesper` on a local Studio copy. The test enclosure of the first delivery still exists behind `EchoTestRoom`; the two exclude each other because there is one creature.
- **Extra interactions:** `ObjectiveService.addInteraction` and `removeInteraction` host an allowlisted interaction that belongs to no objective. ARCHITECTURE section 5 names an `InteractionService` for this; it does not exist yet and one rescue prompt does not justify creating it.
- **Rhythm:** pressure and release come from the 20-second delay, the wind-up warning, the mandatory cooldown after every hit and the return to patrol. No pacing director was added: one that reacted to how the team is doing would need rules the GDD does not define.
- **A creature stopped by its own hit:** when a hit ends the expedition, `MonsterService` stops inside its own decision step and now returns at once instead of finishing that step on a removed rig.

### Temporary values, not approved balance

`EchoConfig.Vesper` (`SpawnMinDistance` 100, `SpawnRetrySeconds` 5, `SpawnMaxAttempts` 6) and the reach of each objective noise (30 to 70 studs). `SpawnDelaySeconds` 20, `GameConfig.DownedSeconds` 20, `RescueHoldSeconds` 3 and `SoloAutoRecoveries` 1 are the approved numbers.

## Survival sprint — sprint, El Eco and ducts (branch `feature/survival-sprint-echo-vents`)

Audit and plan: [`PLAN_SUPERVIVENCIA.md`](PLAN_SUPERVIVENCIA.md). The GDD was updated first (section 5, "Movimiento, sprint y conductos"). El Eco stays off by default.

### Approved by the user (15 November 2026)

- **Scope:** sprint with stamina, sprint footsteps as noise, ducts with a crawling posture, a review of how El Eco perceives, chases and searches, and its evidence-based behaviour at duct mouths. This widens "only objective actions make noise" from the second delivery of Sprint 3: sprint footsteps now do too.
- **Ducts are entered through a prompt** on the grille, using the existing `RequestInteract` contract; the posture is automatic. The player then walks the duct physically and can turn back.
- **The sample carrier may sprint.** The 30 % penalty applies to walking and to sprinting alike.
- **El Eco may hit a player at a duct mouth**, entering or leaving, when it perceives them and they are within reach. Physical protection applies only once the player is inside. No damage through walls.
- **Presentation is part of the scope:** a distinct running animation, footstep and effort sounds and moderate effects, with their source recorded and a fallback. Inside ducts, a lowered camera with the legs through the floor is not an acceptable result: the collision profile must be real and the posture must look credible.
- **The cause of the character death in the user's playtest stays unknown.** The mechanism is isolated (a character death, not an attack) and does not block the work.

### Implementation choices (not design decisions)

- **One owner of `Humanoid.WalkSpeed`:** `Server.Services.MovementService`. Other services name what applies to a player (`carry`, `downed`, later `sprint` and `duct`) and the speed is the base speed (`GameConfig.WalkSpeed`) times those modifiers (`Server.Logic.MovementRules`). Nothing saves a speed to restore it, so a fall while carrying, a rescue, a death or the end of a run can never bring back a stale value. A new character always starts clean. The downed state still anchors the root part as well: that is the server's guarantee against a client that ignores its speed.
- **Sprint remote (the tenth RemoteEvent):** `RequestSprint`, client to server, exactly one boolean: the player wants to sprint or stops wanting to. Nothing else is accepted. Stopping is idempotent and always taken; only starting is rate limited. The server publishes the intent it holds (`SprintWanted`), and the client repeats its request until both agree, so a dropped request or a press and a release that arrive together cannot leave the sprint on.
- **Who sprints:** `MovementService` asks a policy set by `MatchService`: an active member, in `ACTIVE` or `EXTRACTION`, with a character and not stopped by another modifier. Stamina (`Logic.MovementRules.stepStamina`) drains only while the server sees the character move; running dry blocks the sprint until `StaminaResumeThreshold` is back. Outside an expedition the bar is full and the intent is cleared; a new character, the end of the run and leaving the expedition clear the intent too, and the client clears its own on death, a new character, exhaustion, losing the window focus and whenever the server stops offering the sprint.
- **Attributes instead of a state remote:** the server publishes `BaseSpeed`, `SprintWanted`, `SprintAllowed`, `Sprinting`, `Exhausted` and `Stamina` on the Player. `BaseSpeed` is the authorized speed without the sprint; the client predicts from that one value (`BaseSpeed` or `BaseSpeed` times the multiplier) and never divides a speed that already includes the sprint.
- **Sprint footsteps:** every movement tick (0.1 s) the server compares the character's position with the previous one. A footstep is emitted only while the sprint is authorized, the observed speed is at least `SprintStepMinSpeedFraction` of the authorized one, a short ray under the root part finds ground, and `SprintStepSeconds` passed since the last one. It is a `SprintStep` noise at the character's own position, closed to `RequestNoiseAction`. A jump, a fall, a teleport and walking make none. Emitted only while El Eco is part of the run.
- **Presentation and its sources.** Nothing was uploaded and no third-party asset is used. Running animation: the default Roblox character animation, which already speeds up with the walk speed, plus a forward lean of the root joint applied by every client to every sprinting character. Footsteps: the character's own default footstep sound (`rbxasset://sounds/action_footsteps_plastic.mp3`) at a faster cadence. Effort: a breathing pulse made from the character's own default wind sound (`rbxasset://sounds/action_falling.ogg`), slowed and muffled, louder as the stamina runs low. Effects: a field-of-view change of 6 degrees. Lean, breathing and field of view are skipped when Roblox's own Reduce Motion setting is on (`GuiService.ReducedMotionEnabled`). The stamina bar says "Sin aliento" in text, not only in colour. A custom sprint animation and a recorded breath are art still to be made.
- **Input:** Left Shift held on a keyboard; the left stick click (`ButtonL3`) and a touch button toggle.
- **El Eco, watch time per player (milestone 3):** `EchoRules` keeps, for every target in view, how long it has been watched (`memory.exposure`). Time adds up only between two consecutive steps with the target in view. A gap no longer than `SightGraceSeconds` keeps what the target had and is not counted itself; a longer gap forgets it. Nothing is known about a target while it is out of view: the grace never moves a clue or a goal. Another player coming closer does not reset anybody: each has their own time, and in `Stalk` the one chased is the nearest among those exposed (within `ExposeDistance`, or watched for `StalkExposeSeconds`). The percept carries every target in view (`visible`); `seen` is still the nearest.
- **El Eco, sight rays:** for a target already inside the view cone, `MonsterService` casts up to four rays from the eyes, to the centre of real parts of the character: torso, head and both arms (upper arms on R15). The first clear one counts, so a player leaning out of a corner is seen and a player wholly behind it is not; no ray is aimed at the air beside a target. Legs, hands and feet are not sampled. Walls still block every ray and distance alone never grants sight.
- **El Eco, search:** a search goes first to its centre, the last known position, and samples points around it only after reaching it or finding no route to it.
- **El Eco, a chase with no route:** while the target is in view, a failed route does not end the chase: it holds, turns to keep facing the clue while it has nowhere to walk, and keeps its clock, so it still ends at `ChaseMaxSeconds`. `MonsterService` does not ask again for a destination that just failed until `BlockedRetrySeconds` have passed or the destination has moved more than `RepathDistance`. With nobody in view, a failed route still falls back to `Search`.
- **El Eco, the chase limit belongs to the sighting:** the clock of a chase is kept with the sighting it follows. A chase that is interrupted without reaching anybody (a route that failed, a noise that was looked into) and comes back on the same sighting carries on with that clock; a chase that reached an attack is over and the next one starts its own. When a chase runs out of time, everybody in view at that moment is set aside for the length of a search: not chased, not attacked and not used as a clue, in any state and whoever else is chased meanwhile. They are still watched, so staying in view does not make a new sighting. The rest ends when it was due (noises cannot stretch it), when the sighting is broken for longer than the grace, or when the search runs out; detection then starts from scratch. A search that has run out ends before it looks at who is in view.
- **El Eco, who is chased:** a chase stays on its target while that target is in view, even with another player nearer; it turns to the nearest player in view only when its target is not. Anybody not set aside who comes within reach of a chase is attacked. A noise counts only with nobody at all in view, as before.
- **El Eco, a clue that moves on:** in `Investigate`, an arrival counts only at the clue the rules want now, and a route to the previous clue that fails late is discarded as stale instead of counting as a blocked path.
- **El Eco, attack:** the wind-up keeps its target. The hit lands only if that same target is in view within `AttackRange` and within `AttackVerticalReach` of the creature's floor when the wind-up ends; a nearer player neither takes the hit nor cancels it, and the creature keeps facing its target. With its target out of view, the wind-up does not turn to another player and ends as a miss. A target above or below that reach does not start an attack either. The reach is higher than a jump, so jumping at the end of the warning does not dodge the hit: this stops hits through a ceiling or a floor and adds no way to evade. Under the 12-stud ceiling of Complejo Vesper no standing or jumping player gets their feet that high; a map with taller rooms needs this value looked at again. `MonsterService` measures the height from the target's feet (root position minus hip height and half the root; three studs for an R6 rig).
- **El Eco, temporary values, not approved balance:** `SightGraceSeconds` 0.6, `AttackVerticalReach` 8 and `BlockedRetrySeconds` 2.
- **Why a member left the run:** `MatchService` logs the position and the phase when a member's character dies, so a death that El Eco did not cause can be told apart from a hit afterwards.

## Change-control rule

Update this decision log and the GDD before changing architecture or implementation. Codex must not treat deferred ideas as approved requirements.
