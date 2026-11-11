# THE LAST SHIFT — Codex Master Brief v1.2

**Fecha:** 6 de noviembre de 2026  
**Fuente de verdad:** [GDD v1.2](GDD_v1.2.md) y [arquitectura técnica](ARCHITECTURE.md), ambos en `docs/design/`.\
**Estado:** Concepto aprobado; MVP por construir.

## Visión aprobada

THE LAST SHIFT es un juego de terror psicológico cinematográfico en Roblox, cooperativo para 1–5 jugadores. Una brigada entra al Complejo Vesper para recuperar evidencias y completar objetivos mientras una entidad llamada **El Eco** interpreta sonidos, pistas visuales y patrones del equipo durante la expedición.

**Tagline:** “El turno no termina cuando amanece.”

### Pilares
1. Terror con intención: atmósfera, audio posicional, tensión y señales legibles.
2. Criatura memorable: IA reactiva y justa; no omnisciente.
3. Cooperación útil: rescate, objetivos compartidos y decisiones de equipo.
4. Progreso significativo: XP, créditos, expedientes, contratos y secretos.
5. Rejugabilidad justa: objetivos y eventos combinables sin azar arbitrario.

## Alcance del MVP

- Una Experience y un Place inicial.
- Cada servidor representa una sesión de 1–5 jugadores; no implementar matchmaking multi-servidor todavía.
- Una instalación: Complejo Vesper.
- Una criatura principal: El Eco.
- Cinco objetivos modulares; elegir tres por expedición.
- Una partida completa: briefing → inserción → investigación → escalada → extracción/derrota → informe.
- Duración objetivo experimental: 10–15 minutos.
- Progreso persistente inicial: nivel, XP, créditos de archivo, evidencias, expedientes y contratos permanentes.
- Contratos diarios/semanales después de validar el ciclo básico; temporadas después del MVP.
- Monetización cosmética más adelante, nunca ventajas de supervivencia.

## El Eco — IA

Máquina de estados: `Patrol`, `Investigate`, `Search`, `Stalk`, `Chase`, `Attack`, `Cooldown`.

Sensores:
- Vista con cono y comprobación de línea de visión.
- Ruido como eventos del servidor: correr, puerta, herramienta, objeto caído.
- Última ubicación conocida con antigüedad; no conocer posición exacta permanente.
- Memoria de patrones limitada a la expedición (p. ej. repetición de escondites), que modifica pesos de búsqueda, nunca revela una ubicación mágicamente.
- Señuelos de audio pregrabados; no clonar ni imitar voz real de jugadores.

La IA y navegación son autoritativas en servidor. Usar `PathfindingService` con recálculo controlado, fallback y telemetría. No calcular rutas en cada frame.

## The Black Archive

- XP: progreso de nivel, no gastable.
- Créditos de Archivo: una sola moneda ganada jugando, para cosméticos.
- Evidencias: documentos, cintas, fotos, muestras.
- Expedientes: conjuntos narrativos y secretos.
- Contratos: diarios, semanales y permanentes; no castigar días ausentes.
- Temporadas: fuera del MVP, sólo cuando haya capacidad de contenido.
- Las derrotas pueden conservar progreso parcial elegible; la extracción entrega bonificación.
- Recompensas siempre validadas por servidor y asociadas a un `runId` único e idempotente.

## Arquitectura técnica

### Decisión inicial
Una Experience / un Place, cada servidor es una expedición de hasta cinco jugadores. Evolución a Hub Place + Expedition Place, `MemoryStoreService` y `TeleportService` sólo cuando las métricas justifiquen el costo operativo.

### Autoridad
- Servidor: GameState, Match, objetivos, IA, inventario, recompensas, contratos, compras, perfiles.
- Cliente: cámara, controles, UI, audio/efectos y presentación.
- `ReplicatedStorage`: tipos, configuración compartida y remotos.
- `ServerStorage`: plantillas de mapas, NPC y objetos no expuestos al cliente.

### Servicios sugeridos
`GameStateService`, `MatchService`, `ObjectiveService`, `InteractionService`, `MonsterService`, `NoiseService`, `InventoryService`, `RewardService`, `ContractService`, `ProfileService`, `PurchaseService`, `AnalyticsService`.

### Remotos
- Cliente pide; servidor valida.
- `RequestStartExpedition`, `RequestInteract`, `RequestUseItem`, `RequestNoiseAction`, `RequestContractClaim`.
- Servidor notifica `MissionStateChanged`, `MonsterCue`.
- Validar tipo/tamaño, permisos, distancia, línea de visión, estado, cooldown y rate limit.
- No aceptar desde cliente: cantidad de XP/créditos, resultado, localización de monstruo o posición libre para sonidos.
- `UnreliableRemoteEvent` sólo para FX no críticos.

### Datos
Usar `DataStoreService` para persistencia y `MemoryStoreService` sólo para datos temporales futuros. Perfil por `UserId`, clave estable; cargar una copia en memoria, `UpdateAsync` cuando corresponda, protección de sesión, retries limitados con backoff/jitter, autosave escalonado, `PlayerRemoving` y `BindToClose`. Separar datos de pruebas y producción.

Campos de perfil conceptuales: `schemaVersion`, `level`, `xp`, `archiveCredits`, `investigatorRank`, `ownedCosmetics`, `equippedCosmetics`, `evidenceDiscovered`, `dossierProgress`, `contracts`, `stats`, `processedRunIds`, `processedPurchaseIds`, `lastDailyReset`, `lastWeeklyReset`.

## Monetización

No en el sprint inicial. Más adelante:
- Game Pass para cosméticos permanentes o privilegios no competitivos.
- Developer Products para compras repetibles bien definidas.
- ProcessReceipt idempotente antes de conceder beneficio.
- No vender daño, velocidad, curaciones, revivir ni ventajas para detectar/evadir al Eco.
- Evitar cajas pagadas aleatorias en MVP.

## Analítica mínima

`expedition_started`, `first_objective_completed`, `entity_first_seen`, `player_down`, `player_rescued`, `expedition_finished`, `archive_progressed`, `contract_completed`, `reward_granted`, `shop_viewed`, `purchase_completed`.

Medir adquisición/play-through, first-play bounce, retención D1/D7/D30, expediciones por sesión, co-play, progreso en contratos y conversión. Primero construir baseline propio; no asumir metas copiadas de otros juegos.

## Orden de implementación

1. Proyecto, Rojo, estructura, README y Bootstrap.
2. Estado de partida, briefing y ciclo de expedición sin monstruo.
3. Interacción y objetivos modulares.
4. El Eco: sensores y estados IA.
5. Prueba multijugador de 1, 2 y 5 clientes.
6. Perfil persistente + The Black Archive.
7. UX/audio/arte/performance móvil.
8. Pruebas cerradas, cumplimiento y lanzamiento controlado.
9. Monetización cosmética y expansión sólo después de validar la retención.

## Prompt de trabajo para Codex

Actúa como ingeniero senior de Roblox especializado en Luau, Rojo, arquitectura cliente-servidor, IA de NPC y sistemas persistentes. Lee primero este documento y el GDD completo. Son la fuente de verdad. Trabaja sólo en la tarea que te indique. Antes de editar, inspecciona el repositorio y presenta un plan corto. Implementa cambios pequeños, modulares y tipados; no uses APIs no verificadas ni dependencias no aprobadas. El servidor debe validar todos los cambios de estado, interacciones, recompensas, economía y perfiles. Después de cada tarea ejecuta las comprobaciones disponibles, explica cómo probar en Roblox Studio, lista los archivos cambiados y marca cada criterio como cumplido/no cumplido. No afirmes pruebas que no ejecutaste ni avances de fase sin mi autorización.

## Documentación oficial a revisar antes de implementar

- Discovery: https://create.roblox.com/docs/discovery
- Client-server security: https://create.roblox.com/docs/scripting/security/client-server-boundary
- Data stores: https://create.roblox.com/docs/cloud-services/data-stores
- Data store best practices: https://create.roblox.com/docs/cloud-services/data-stores/best-practices
- Memory stores: https://create.roblox.com/docs/cloud-services/memory-stores
- Pathfinding: https://create.roblox.com/docs/characters/pathfinding
- Monetization: https://create.roblox.com/docs/production/monetization
- Passes: https://create.roblox.com/docs/production/monetization/passes
- Developer products: https://create.roblox.com/docs/production/monetization/developer-products
- Content maturity: https://create.roblox.com/docs/production/promotion/content-maturity
- Audio assets: https://create.roblox.com/docs/audio/assets
- Studio testing: https://create.roblox.com/docs/studio/testing-modes
