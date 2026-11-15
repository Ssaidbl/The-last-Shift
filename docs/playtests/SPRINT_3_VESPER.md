# Sprint 3, segunda entrega — El Eco en Complejo Vesper: plan y pruebas

Lleva El Eco del recinto de prueba ([`SPRINT_3.md`](SPRINT_3.md)) a las expediciones del mapa A y hace variar cada expedición. Decisiones y detalles operativos: [`DECISIONS.md`](../design/DECISIONS.md), sección «Sprint 3, second delivery»; GDD, secciones 4, 5 y 6. El Eco sigue apagado por defecto. Nunca uses el lugar de producción: genera una copia local en `work/` (está en `.gitignore`), ábrela en Studio y no la publiques.

## Plan

| # | Cambio | Criterio de salida | Estado |
|---|---|---|---|
| S3-07 | Reparto aleatorio por expedición con semilla (`ExpeditionPlan`) y comprobación de candidatos sobre el mapa construido | La misma semilla da el mismo reparto; nunca se usa un candidato rechazado o sin comprobar; no repite el reparto anterior si hay otro; sin reparto posible la expedición no empieza | Hecho |
| S3-08 | Candidatos de aparición y circuitos de patrulla en los dos anillos (`VesperLayout`), selector (`EchoPlacement`) | Solo elige un punto usable, lejos de los miembros, fuera de su vista y con ruta; lo revalida después de calcular la ruta; sin punto seguro no hay criatura | Hecho |
| S3-09 | Presencia por expedición (`EchoPresenceService`), apagada por defecto | Aparece 20 s después de `ACTIVE`; un rig por expedición; desaparece al cerrar; con el interruptor apagado el ciclo base no cambia | Hecho |
| S3-10 | Visión a través del cristal marcado | Ve a través de los tres paneles y de nada más; no los atraviesa | Hecho |
| S3-11 | Ruido de las acciones de objetivo aceptadas | Una acción aceptada dentro del alcance lleva a `Investigate (noise)`; fuera del alcance no hay reacción | Hecho |
| S3-12 | Caída de 20 s, rescate sostenido de 3 s y recuperación en solitario | El servidor valida el rescate; cada caída se resuelve una vez; sin rescate posible la expedición no queda retenida; no se pierden ni duplican objetos | Hecho |

## Cómo repetir las pruebas

1. **Build, formato y lint:** los tres comandos de `README.md`.
2. **Suites en modo edición** (barra de comandos o `require` del módulo): `MatchRules.spec PASS (79 checks)`, `EchoRules.spec PASS (82 checks)`, `EchoSenses.spec PASS (25 checks)`, `ExpeditionPlan.spec PASS (23 checks)`, `EchoPlacement.spec PASS (26 checks)` y `MonsterService.spec PASS (27 checks)`.
3. **Geometría:** pulsa Play y ejecuta `tests/VesperGeometry.spec.luau` en el servidor, fuera de una expedición. Resultado esperado: `VesperGeometry.spec PASS (11 checks)`. El arranque debe registrar `Map check: 28/28 candidate points are clear and reachable`.
4. **El Eco activo:** en la copia local, pon el atributo booleano `EchoVesper = true` en `Workspace` (modo edición) y pulsa Play. El arranque registra `El Eco is enabled for Complejo Vesper expeditions`. Inicia una expedición: 20 s después de `ACTIVE` aparece `[THE_LAST_SHIFT][ECHO] expedition <runId>: appeared at (x, z) on attempt N`. El estado se refleja en los atributos de `ServerStorage.EchoDebug` (`Presence`, `Attempts`, `Detail`, `Spawns`, `State`, `Reason`, `Position`, `Seeing`, `NoiseMemory`), que no se replican.
5. **Semilla:** el servidor registra `Objectives: … (seed N)`. Para repetir un reparto, pon el atributo numérico `ExpeditionSeed` en `Workspace` antes de iniciar. Dos expediciones seguidas con la misma semilla no dan el mismo reparto: la segunda evita repetir el anterior.
6. **Rescate:** con dos clientes o más, deja que El Eco alcance a un jugador y mantén **E** tres segundos sobre la marca que queda donde cayó.
7. **El Eco apagado:** sin el atributo `EchoVesper`, el arranque no muestra la línea de El Eco, no existe `ServerStorage.EchoDebug` y el ciclo base se completa como en [`SPRINT_2.md`](SPRINT_2.md).

## Qué es automatización y qué no

Nadie jugó a mano. Los personajes se movieron con teletransportes desde un guion del servidor, que además colocaba a un jugador delante de El Eco para provocar cada golpe. Las interacciones sin pulsación sostenida se enviaron con `RequestInteract` desde un script del cliente. El rescate se hizo con la tecla E inyectada por el MCP de Studio sobre el prompt real: el juego la recibió como entrada de teclado, pero no había una persona. Los tiempos son los del servidor, en segundos desde que se instaló el registro en cada sesión. Sigue pendiente un playtest humano.

## Resultados

Código probado: commit `eb44754`. Las sesiones de 2 y 5 clientes del 13 y 14 de noviembre se ejecutaron con ese mismo código de `src/` antes de confirmarlo; las de solitario, rechazo y El Eco apagado del 15 de noviembre, sobre una copia construida desde el commit. Copia local `work/s3_echo_vesper_test.rbxlx`, sin guardar ni publicar. En las sesiones con El Eco activo se acortaron `BriefingSeconds` a 5 y `ResultsSeconds` a 8 solo en la copia local; la de El Eco apagado usó los tiempos por defecto.

### Build y suites

| Prueba | Resultado |
|---|---|
| `rojo build default.project.json`, `stylua --check src tests`, `selene src tests` | Correctos: `Built project`, sin salida, 0 errores y 0 avisos |
| Suites en modo edición | `MatchRules 58` (79 tras la corrección del plazo del rescate, más abajo), `EchoRules 82`, `EchoSenses 25`, `ExpeditionPlan 23`, `EchoPlacement 26`, `MonsterService 27`: todas `PASS` |
| `VesperGeometry.spec` en el servidor con Play | `PASS (11 checks)`: 28 candidatos libres y con ruta, 27 tramos de patrulla transitables, ruta de cada punto de aparición a cada circuito, 3 paneles de cristal marcados, visión a través del cristal, muro opaco y cristal con muro detrás bloquean, y la ruta a pie rodea el cristal |
| Mutaciones (se cambia una línea del módulo y la suite debe fallar) | Fallan como se espera al quitar: la distancia mínima, la comprobación de ruta, la revalidación tras la ruta, el reparto por zonas menos usadas, el rechazo del reparto repetido, el filtro de candidatos usables, la condición de objetivo colocable, la lista de cristal en la visión y la regla de solitario |

Un primer Play encontró un fallo real antes de estas ejecuciones: `MapService.getModel` devolvía también el mensaje de `assert`, la consulta de espacio fallaba y la comprobación de candidatos se interrumpía. Está corregido y la comprobación registra `28/28`.

### Reparto con semilla (en vivo, un cliente)

| Paso | Resultado |
|---|---|
| Semilla 10, calculada fuera del juego con `ExpeditionPlan.build` | `CalibrateSensors, ReleaseExtraction, SecureSample`, muestra en (0, −229), sensores Archivo, Laboratorio, Mantenimiento |
| Expedición con `ExpeditionSeed = 10` | El servidor registró `(seed 10)` y colocó exactamente eso |
| Expedición con semilla 17, y otra vez semilla 10 | La 17 colocó la muestra en (14, −320), como predecía el cálculo; la segunda con 10 repitió el reparto de la primera |
| Semilla 10 dos veces seguidas (sesión de 5 clientes y sesión con El Eco apagado) | La segunda dio otro reparto (`RecoverTape, RestorePower, CalibrateSensors`): no repite el anterior |

### Sin reparto posible (en vivo, un cliente)

Solo en la copia local, los 13 candidatos de fusible, cinta y muestra se movieron dentro de un bloque de cobertura.

| Comprobación | Resultado |
|---|---|
| Comprobación de candidatos al arrancar | `Map check: 13 of 28 candidate points are unusable`, con los 13 como `occupied` |
| Solicitud de inicio (dos veces) | Rechazada las dos veces; la sesión siguió en `WAITING`. El servidor registró `only 2 of the 3 objectives a run needs can be placed (RestorePower needs 2 Fuse and 0 are usable; …)` |
| Cliente | Aviso «La instalación no está disponible para una expedición.» |

El caso de la comprobación todavía en curso (ningún candidato aprobado aún) lo cubre `ExpeditionPlan.spec`; en vivo dura menos de dos segundos tras el arranque y no se pudo provocar.

### Solitario con El Eco activo

| Paso | Resultado |
|---|---|
| Aparición | 20,0 s después de `ACTIVE` (5,13 → 25,15), al primer intento, un rig |
| Primer golpe | Aviso de ataque 1,22 s antes de la caída. Personaje anclado; el cliente pasó a `downed` |
| Mientras está caído | El Eco pasó a `Cooldown`, `Search` y `Patrol` junto al jugador sin volver a verlo: un caído no es objetivo |
| Recuperación automática | 20,01 s después de la caída: `active`, sin anclar, en el mismo sitio. El servidor registró `recovered alone (0 recoveries left)` |
| Segundo golpe | `downed` y, en el mismo instante (0,00 a 0,02 s), `FAILED` con `incapacitated`: sin recuperación disponible no espera los 20 s. Rig eliminado y `WAITING` 8 s después |
| Ruido fuera de alcance | Alinear un sensor con El Eco lejos: sin reacción, `NoiseMemory` 0 |
| Ruido dentro de alcance | El jugador esperó tras la compuerta cerrada. Con El Eco patrullando a 28,7 studs del sensor, al otro lado de un muro y sin verlo, la alineación aceptada lo llevó a `Investigate (noise)` 0,25 s después, con `NoiseMemory` 1; cinco segundos más tarde caminaba hacia el sensor |
| Golpe llevando la muestra | La muestra volvió a su sitio, visible, y el cliente dejó de mostrarla como llevada (`Contenedor sin asegurar`) |
| Muerte estando caído | A los 5 s de caer se mató al personaje: `incapacitated`, `FAILED`; el personaje nuevo apareció en el lobby sin anclar; 0 props y 0 rigs |
| Expedición que termina antes de los 20 s | 25 s después seguía sin criatura: `Presence none`, `Spawns` sin cambios, 0 rigs |

Las cuatro primeras filas se repitieron sobre el commit; las demás son de la sesión del 13 de noviembre, anterior a las dos correcciones pedidas por Codex (que no tocan esas rutas).

En dos intentos previos de la prueba de ruido El Eco vio al jugador en el mismo tick en que oyó el ruido. Con las reglas de la primera entrega la visión manda y ese ruido no se registra; por eso el jugador se aparcó después tras la compuerta.

### Servidor y dos clientes con El Eco activo

Tres expediciones seguidas en el mismo servidor; un rig en cada una y `Spawns` 1, 2 y 3. Salida del servidor sin errores.

| Paso | Resultado |
|---|---|
| Aparición (los dos tras la compuerta) | En (156, −143), a 221,4 y 215,7 studs, sin línea de visión con ninguno |
| Expediciones 1 y 2: cae Player1 y el rescate no llega | El Eco vio a Player2 al salir de `Cooldown` y lo derribó 7,1 s y 10,5 s después del primer golpe. Con los dos caídos: `FAILED (incapacitated)` 0,05 s después, los dos liberados |
| Expedición 3: rescate con la tecla E | Player1 cayó en 524,79. El prompt se mostró a Player2 en 524,87, la pulsación empezó en 525,66 y se completó en 528,67. Player1 volvió a `active` en 528,72, en el mismo sitio, 3,9 s después de caer. `Has levantado a Player1.` llegó solo a Player2 |
| El temporizador de esa caída | No actuó: Player1 siguió activo hasta su siguiente caída, 54 s después |
| Segunda caída: solicitudes sin pulsación | La del propio caído y la de Player2 desde lejos: rechazadas con «Mantén pulsado hasta completar la interacción.» |
| Vencimiento | 20,04 s después de caer: `incapacitated`, movido al lobby, marca eliminada; la expedición siguió con Player2 |
| Objetivos y extracción con El Eco activo | Player2 completó tres sensores, muestra y dos palancas; `EXTRACTION`; se extrajo; `success (extracted)`; rig eliminado al entrar en `RESULTS`; `WAITING` |
| Avisos | Player1, cerca, recibió `investigate`, `stalk`, `chase` y `attack_windup` antes de cada golpe; Player2, tras la compuerta, ninguno. Un jugador caído deja de recibir avisos, porque solo se envían a los miembros activos |

### Servidor y cinco clientes con El Eco activo

Tres expediciones en el mismo servidor. Salida del servidor sin errores. Con seis ventanas de Studio el equipo iba muy cargado: los clientes recibían los cambios hasta 2,4 s tarde.

| Paso | Resultado |
|---|---|
| Aparición con el equipo repartido (cuatro miembros sobre candidatos, uno tras la compuerta) | Intentos 1 y 2, a los 20 s y 25 s: `near a member 10`, sin criatura. Se reagrupó al equipo y el intento 3 la creó en (112, −113), a 161,1 studs del más cercano y fuera de la vista de todos |
| Cae Player1; dos rescatadores | Las pulsaciones por script no dispararon el prompt (fallo del arnés). El Eco derribó a Player3; los dos caídos vencieron a los 20 s (20,2 s el segundo) y pasaron al lobby |
| Un caído abandona el servidor | Player4 cayó y se le expulsó 5 s después: `disconnected`, marca eliminada, la expedición siguió |
| Un incapacitado intenta interactuar | Rechazado con «No puedes interactuar en este momento.» |
| Objetivos y extracción | Player2 y Player5 completaron sensores, muestra y palancas; `EXTRACTION`; Player2 se extrajo |
| Último miembro activo cae durante la extracción | Player5 cayó sin nadie que pudiera rescatarlo: `RESULTS` con `success (extracted)` 0,15 s después, sin esperar los 20 s |
| Expediciones 2 y 3 (cuatro miembros) | Un rig en cada una, `Spawns` 2 y 3. En la 2 cayeron dos miembros y vencieron a los 20,2 s y 19,9 s; los otros dos siguieron activos y la expedición terminó `failure (time)` al agotarse `ActiveSeconds`. La 3 terminó igual sin que nadie actuara. Rig eliminado y `WAITING` en ambas |

**Rescate con cinco clientes (sesión aparte, 15 de noviembre, sobre `cb6abc6`, mismo código de `src/`).** Dos expediciones en el mismo servidor; Salida del servidor sin errores.

| Paso | Resultado |
|---|---|
| Expedición 1: el rescatador queda en el límite de alcance | Player2 se colocó a 8,9 studs del caído. El prompt aparecía y desaparecía y la pulsación no llegó a empezar; fallo de colocación del guion. El Eco derribó después a Player5 y a Player2, y los tres vencieron a los 20,02 s, 19,95 s y 19,97 s |
| Un caído mantiene E sobre su propia marca | Con la tecla real y la pulsación completa de 3 s, cinco veces: el servidor respondió «No puedes interactuar en este momento.» las cinco |
| Solicitud de otro miembro cuando la caída ya se resolvió | «Esta interacción ya no está disponible.» |
| Expedición 2: rescate con la tecla E | Player1 cayó en 369,85. Player2, a 3,5 studs, vio el prompt en 369,88, empezó a pulsar en 370,65 y completó en 373,67. Player1 volvió a `active` 3,83 s después de caer, en el mismo sitio. `Has levantado a Player1.` llegó solo a Player2 |
| Solicitud tardía de Player3 tras ese rescate | «Esta interacción ya no está disponible.»: la caída se resolvió una sola vez |
| El temporizador de esa caída | No actuó: 30 s después Player1 seguía activo |
| El Eco elige al miembro visible más cercano | Tras el `Cooldown` derribó a Player5, que estaba a 3,2 studs, y no al rescatador, a 6,2; Player5 venció a los 20,0 s |

### Servidor y dos clientes con El Eco apagado

Sin el atributo `EchoVesper`, tiempos por defecto, semilla 10.

| Momento (s) | Qué pasó |
|---|---|
| 0 | Player1 pide la expedición; `BRIEFING` |
| 30,1 | `INSERTION` y `ACTIVE` |
| 30,8 a 36,9 | Tres sensores (Player1) y muestra asegurada (Player2) |
| 63,4 | Dos palancas; `EXTRACTION` |
| 66,0 | Los dos extraídos; `RESULTS`: `success (extracted)` |
| 96,0 | `WAITING` |
| 101,9 a 132,0 | Player2 pide otra expedición; llega a `ACTIVE` con otro reparto |

| Comprobación | Resultado |
|---|---|
| Sin criatura | 0 rigs y sin `ServerStorage.EchoDebug` al arrancar, 25 s dentro de `ACTIVE`, tras `RESULTS` y 25 s dentro de la segunda expedición; el arranque no mostró la línea de El Eco |
| Sin avisos | 0 `MonsterCue` en los dos clientes; etiqueta de avisos oculta |
| Sin errores del juego | La Salida del servidor solo muestra el arranque, `Map check: 28/28` y las fases de las dos expediciones |

## Corrección tras la revisión de Codex del PR 16: plazo del rescate

Codex revisó el PR en `17d8ef0` (CI #50 en verde) y encontró un caso: el manejador del rescate solo comprobaba que la caída siguiera abierta. Si el reloj del servidor ya había llegado a `downedAt + DownedSeconds` pero el callback del temporizador aún no había corrido, una solicitud podía levantar al miembro fuera de plazo.

**Corrección.** La solicitud de rescate y el temporizador resuelven la caída por la misma función pura, `MatchRules.resolveFall`, que decide con el reloj del servidor y deja el resultado anotado en la caída. Antes de los 20 s la solicitud rescata; en el límite o después la caída vence por el camino de siempre (incapacitado en un grupo), el rescatador recibe «Demasiado tarde: ya no se le puede levantar.» y el temporizador, cuando corre, la encuentra resuelta. Lo que llegue segundo no cambia nada. Siguen igual los guards de expedición y de caída, la pulsación sostenida de 3 s y la recuperación automática en solitario.

| Prueba | Resultado |
|---|---|
| `MatchRules.spec` con las 21 comprobaciones nuevas y el comportamiento anterior (la solicitud no mira el reloj) | `FAIL (5/79)`: rescate en el límite, después del límite y solicitud tardía antes de que corra el temporizador |
| `MatchRules.spec` con la corrección | `PASS (79 checks)`. Cubre: antes del límite, en el límite y después; solicitud y luego temporizador; temporizador y luego solicitud; solicitud tardía antes del temporizador; dos solicitudes; solitario con y sin recuperación; y que una segunda resolución no cambia el resultado |
| Otras dos mutaciones | Fallan como se espera: aceptar el rescate justo en el límite (`<=`) y quitar la resolución única |
| Demás suites | `EchoRules 82`, `EchoSenses 25`, `ExpeditionPlan 23`, `EchoPlacement 26`, `MonsterService 27`: `PASS` |
| `rojo build`, `stylua --check src tests`, `selene src tests` | Correctos |
| Servidor y dos clientes, El Eco activo: rescate con la tecla E | Player1 cayó en 41,61. Player2, a 3,5 studs, empezó a pulsar en 42,06 y completó en 45,07. Player1 volvió a `active` 3,47 s después de caer, en el mismo sitio; `Has levantado a Player1.` llegó a Player2. El temporizador de esa caída no actuó después |
| Misma sesión: caída sin rescate | 20,02 s después: `incapacitated`, movido al lobby; la expedición siguió con Player2. Una solicitud de Player2 enviada entonces recibió «Esta interacción ya no está disponible.» |
| Salida del servidor | Sin errores |

**Qué no se probó en vivo.** La carrera exacta (una solicitud resuelta en el mismo frame en que vence el plazo, antes del callback) no se puede provocar con dos clientes: depende del orden en que el motor atiende el evento remoto y el temporizador. La cubre la regresión determinista, que ejercita la misma función que usa `MatchService`; el paso de `MatchService` a esa función no tiene prueba propia, porque los servicios no se pueden cargar en modo edición.

## Revisión independiente

- **Intermedia (Codex, sobre el trabajo sin confirmar):** dos hallazgos, los dos corregidos antes de `eb44754`. El reparto volvía a usar candidatos rechazados cuando un grupo se quedaba corto, y la aparición leía las posiciones de los miembros antes de un cálculo de ruta que cede la ejecución. Sus regresiones están en `ExpeditionPlan.spec` y `EchoPlacement.spec`.
- **Final, sobre `6b25496`, tras `git fetch origin`:** `codex review --base origin/main` no pudo leer el repositorio. El sandbox de Codex se ejecuta con otro usuario de Windows y git rechaza este worktree por propiedad dudosa; aceptarlo exige cambiar la configuración de git de ese usuario, que no se tocó. En su lugar se ejecutó `codex exec --sandbox read-only` con el diff contra `origin/main` en un archivo y el árbol de trabajo a la vista. Resultado: sin hallazgos de corrección en `src/` y `tests/`. Fue una revisión estática.
- **Tras la corrección del plazo del rescate, sobre `694dfed`, tras `git fetch origin`:** `codex review --base origin/main` volvió a fallar por la misma causa. `codex exec --sandbox read-only` sobre el diff completo y sobre el diff de la corrección: sin hallazgos. Confirmó que el rescate solo se acepta con `now < downedAt + DownedSeconds` y que la primera resolución gana. Revisión estática.

## Incidencias de las pruebas

- **Latencia del arnés.** Entre dos llamadas mías al MCP pasaron de 20 s a varios minutos. El primer intento de rescate falló por eso: la tecla llegó 20 s tarde. Funcionó dejando la tecla ciclando en el cliente antes de provocar la caída.
- **Teletransportes.** Un personaje recién teletransportado por el servidor puede seguir, para el servidor, en su posición anterior durante una fracción de segundo. Un aviso de `Cooldown` no llegó a un rescatador teletransportado 0,1 s antes; no es el caso de un jugador que camina.
- **Sesión de 5 clientes.** El rescate necesitó cinco intentos. En el primero la pulsación empezó tarde; en el segundo las teclas inyectadas no llegaron al cliente (ningún `KEY E` registrado); el tercero se cortó al lanzar las ventanas; en el cuarto el rescatador quedó en el límite de alcance del prompt. Funcionó en el quinto, con el rescatador a 3,5 studs del caído y la tecla ya ciclando en su cliente antes de la caída.
- **Señal de teclas.** Para saber desde el servidor que la tecla ya ciclaba, el cliente hacía saltar al personaje. `Humanoid.Jump = true` no sirve, porque el módulo de control del jugador lo sobrescribe cada frame; hubo que usar `ChangeState(Jumping)`.

## Pendiente

- **Dos pulsaciones de rescate que terminan en el mismo instante.** No se pudo provocar con prompts reales. Sí se comprobó en vivo, dos veces, que una solicitud que llega después de resolverse la caída recibe «Esta interacción ya no está disponible.». El servidor atiende las solicitudes de una en una y el manejador no cede entre la comprobación y el cambio, así que el caso simultáneo se reduce a ese.
- **Expedición sin criatura tras agotar los reintentos.** En vivo se vieron dos intentos fallidos y la aparición en el tercero; el estado final `absent` lo cubre solo `EchoPlacement.spec`.
- **Un playtest humano**, con 2 y con 5 jugadores: ritmo, si los 20 s y los 3 s se sienten bien, si levantarse junto a El Eco es justo (en solitario lo volvió a detectar 1,5 s después de levantarse, con el tiempo completo de `Stalk` por delante).
- **Móvil, mando y red lenta.**
- Valores de `EchoConfig` (velocidades, alcance de visión y de cada ruido, distancia de aparición): provisionales.
