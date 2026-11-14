# Sprint 3 — El Eco: plan y pruebas

Fase 2 del GDD. La primera entrega es una prueba jugable aislada en un recinto de desarrollo; la integración en Complejo Vesper es un paso posterior a su revisión. Decisiones y valores temporales: [`DECISIONS.md`](../design/DECISIONS.md), sección «Sprint 3». Nunca uses el lugar de producción: genera una copia local en `work/` (está en `.gitignore`), ábrela en Studio y no la publiques.

## Plan de la primera entrega

Cada cambio es pequeño, se puede revisar solo y no pasa al siguiente sin cumplir su criterio de salida.

| # | Cambio | Criterio de salida | Estado |
|---|---|---|---|
| S3-01 | Reglas de decisión sin instancias (`EchoRules`), configuración de servidor (`EchoConfig`) y sus pruebas | `EchoRules.spec` pasa en Studio; build, formato y lint correctos; el ciclo base arranca igual | Hecho |
| S3-02 | Recinto de desarrollo, rig temporal y movimiento con `PathfindingService` | Sin estímulos patrulla sus nodos; no recalcula ruta más de una vez por intervalo; con la ruta bloqueada usa la alternativa o cae a `Search` sin atascarse; nunca se desplaza más de lo que permite su velocidad | Hecho |
| S3-03 | Sensores validados por servidor: visión (cono y línea de visión) y `NoiseService` | No ve a través de un muro; un ruido lo lleva a `Investigate`; `RequestNoiseAction` solo acepta tipos permitidos, con límite de frecuencia y posición derivada en servidor | Hecho |
| S3-04 | Ciclo completo en el recinto: `Stalk`, `Chase`, `Attack` y `Cooldown`, con registro de transiciones | Reacciona a pistas, pierde el rastro y vuelve a buscar; aviso antes del ataque y recuperación después; ninguna persecución permanente | Hecho |
| S3-05 | Avisos de cliente por `MonsterCue` | El cliente muestra el aviso previo al ataque sin recibir estado interno ni posiciones de la IA | Hecho |
| S3-06 | Reinicio por expedición, criatura desactivada por defecto y cierre | Una expedición nueva empieza con memoria vacía; con la criatura desactivada el ciclo base se completa; revisión de Codex atendida | Hecho |

El recinto y la criatura solo se activan en Studio y con el atributo `EchoTestRoom` en el `Workspace` de la copia local; por defecto no existen.

## Cómo repetir las pruebas

1. **Build, formato y lint:** los tres comandos de `README.md`. En un checkout de Windows con finales de línea CRLF, `stylua --check` marca todos los archivos; comprueba el contenido que guarda git (LF), que es el que revisa CI.
2. **Reglas:** en modo edición, pega `tests/EchoRules.spec.luau` en la barra de comandos. Resultado esperado: `EchoRules.spec PASS (82 checks)`.
3. **Ciclo base con la criatura apagada:** sin el atributo `EchoTestRoom`, pulsa Play. El arranque no debe mostrar errores `[THE_LAST_SHIFT]` ni la línea `Dev: El Eco test enclosure started`; `Workspace.VesperComplex` debe existir y `Workspace.EchoTestRoom` no. Inicia una expedición y comprueba que llega a `ACTIVE`.
4. **Recinto:** en la copia local, pon el atributo booleano `EchoTestRoom = true` en `Workspace` (modo edición) y pulsa Play. El jugador aparece dentro del recinto, a 600 studs al este de Vesper, en un rincón amurallado de la sala este que la patrulla no ve; sal por el hueco junto al muro sur. El Eco empieza a patrullar. Un golpe incapacita al instante: el personaje muere y reaparece en el rincón. Los ganchos de prueba son atributos de `ServerStorage.EchoDebug`, que se cambian desde la barra de comandos del servidor:

   ```lua
   local debug = game.ServerStorage.EchoDebug
   debug:SetAttribute("NoiseAt", Vector3.new(40, 0, 0)) -- ruido en coordenadas del recinto
   debug:SetAttribute("BlockA", true)                    -- cierra la puerta A (norte); BlockB cierra la B (sur)
   print(debug:GetAttribute("State"), debug:GetAttribute("Reason"), debug:GetAttribute("PathComputes"))
   ```

   La Salida del servidor registra cada transición como `[THE_LAST_SHIFT][ECHO] -> Estado (motivo)`. `EchoDebug` refleja además `Seeing` (si ve a alguien en este instante), `NoiseRequests` (solicitudes de ruido aceptadas), `AttacksLanded` y `AttacksMissed`.
5. **Sentidos:** `tests/EchoSenses.spec.luau` en modo edición; resultado esperado `EchoSenses.spec PASS (25 checks)`. En el recinto, mueve al personaje desde el servidor con `character:PivotTo(CFrame.new(Vector3.new(600, 0, 0) + posición))` y lee `Seeing`. El muro de prueba está en x = −30, z de −10 a 10 (coordenadas del recinto). Para el remote, desde la barra de comandos del cliente:

   ```lua
   game.ReplicatedStorage.Remotes.RequestNoiseAction:FireServer("DevPing")
   ```

6. **Avisos:** en el recinto, acércate a El Eco y mira la línea de texto de la parte superior de la pantalla (`PlayerGui.EchoCues`). Para ver exactamente qué llega, conecta en la barra de comandos del cliente `game.ReplicatedStorage.Remotes.MonsterCue.OnClientEvent:Connect(print)`.

7. **Reinicio:** en el recinto, haz ruido varias veces con el gancho `NoiseAt` hasta que `NoiseMemory` suba, e inicia una expedición desde el cliente (`game.ReplicatedStorage.Remotes.RequestStartExpedition:FireServer()`). `Restarts` debe pasar a 1 y `NoiseMemory` a 0, con El Eco de vuelta en su punto de inicio.
8. **Ciclo base completo con la criatura apagada:** como en [`SPRINT_2.md`](SPRINT_2.md), acorta los tiempos de `GameConfig` solo en la copia local y no la guardes.
9. **Rutas tardías:** `tests/MonsterService.spec.luau` en modo edición, sin Play en marcha; tarda unos segundos. Resultado esperado: `MonsterService.spec PASS (21 checks)`. En el recinto, `EchoDebug` refleja `StaleRoutes`, las respuestas de ruta descartadas por llegar tarde.
10. **Varios jugadores en el recinto:** **Prueba → Servidor y clientes** con 2 clientes sobre la copia local con el atributo `EchoTestRoom`.

## Casos de S3-01

`EchoRules.spec` cubre, sin criatura ni mapa:

| Grupo | Qué comprueba |
|---|---|
| Sin estímulos | Una patrulla sin pistas nunca sale de `Patrol` ni guarda pista, destino u objetivo |
| Ruido | `Patrol → Investigate` hacia el ruido; un ruido nuevo cambia el destino; sin confirmación pasa a `Search` y, agotada la búsqueda, vuelve a `Patrol` sin memoria de la pista |
| Visión | La visión confirma la pista (`Stalk`); acercarse, quedarse a la vista o hacer ruido lleva a `Chase`; perder la vista lleva a `Search` |
| Pérdida de rastro | `Chase` sigue la última posición confirmada, no la posición real; sin vista termina en `Search`, y tiene un tiempo máximo |
| Ruta bloqueada | `Investigate` y `Chase` caen a `Search` |
| Ataque | Nada impacta antes de terminar el aviso; salir del alcance, romper la línea de visión o cambiar de jugador hace fallar el golpe |
| Recuperación | No hay ataque nuevo durante `Cooldown`; después reanuda en `Search` o vuelve a `Patrol` según la edad de la pista |
| Memoria | El contador de ruido tiene tope, solo alarga la búsqueda y se vacía con una expedición nueva |

## Casos de S3-02

| # | Caso | Esperado |
|---|---|---|
| 1 | Sin estímulos, 45 s | Solo `Patrol`; visita los cuatro nodos en orden; velocidad ≤ 8 studs/s; una ruta por tramo |
| 2 | Ruido en la otra sala | `Investigate` hacia el ruido, llega, espera unos 3 s, `Search` alrededor y vuelve a `Patrol` |
| 3 | Puerta A cerrada y ruido al otro lado | Rodea por la puerta B y llega |
| 4 | Puerta A cerrada con El Eco en camino hacia ella | Recalcula y rodea por la B |
| 5 | Las dos puertas cerradas y ruido inalcanzable | `Search (path blocked)` alrededor de donde está, sin atravesar el muro ni quedarse quieto; después patrulla los nodos alcanzables |
| 6 | Se abren las puertas | La patrulla vuelve a cruzar |
| 7 | Cliente | Ve el rig, pero no `EchoDebug`, ni atributos de estado, ni los módulos de servidor |
| 8 | Criatura apagada | Sin recinto ni rig; el ciclo base llega a `ACTIVE` |

## Casos de S3-03

| # | Caso | Esperado |
|---|---|---|
| 1 | Jugador tras el muro de prueba, dentro del cono y del alcance | `Seeing` falso; sigue en `Patrol` |
| 2 | Jugador a la espalda, a 9 studs y sin obstáculos | `Seeing` falso; sigue en `Patrol` |
| 3 | Jugador delante y sin obstáculos | `Seeing` verdadero; `Investigate (sight)` y después `Stalk` |
| 4 | Puertas cerradas entre El Eco y el jugador | `Seeing` falso |
| 5 | Ráfaga de 10 `RequestNoiseAction("DevPing")` con El Eco a menos de 45 studs | Una sola aceptada; `Investigate (noise)` |
| 6 | Solicitudes inválidas: tipo desconocido, número, tabla, cadena de 4096, sin argumentos, tipo válido con una posición añadida, solo una posición | Ninguna aceptada; sin errores en la Salida |
| 7 | Solicitud válida a más de 45 studs | Aceptada, pero El Eco no reacciona |
| 8 | Criatura apagada | El remote no hace nada; el ciclo base llega a `ACTIVE` |

## Casos de S3-04

| # | Caso | Esperado |
|---|---|---|
| 1 | Jugador quieto en el rincón de inicio durante más de una vuelta de patrulla | Nunca lo ve; sigue en `Patrol`; ningún ataque |
| 2 | Esquiva: alejarse al empezar el aviso | `attack missed`; el jugador sigue vivo |
| 3 | Recuperación: pegarse a El Eco durante `Cooldown` | Ningún ataque durante unos 5 s |
| 4 | Quedarse quieto y a la vista | Aviso de al menos 1,2 s y después `attack landed`; el jugador queda incapacitado y reaparece en el rincón |
| 5 | Pérdida de rastro: esconderse en la otra sala con las puertas cerradas | Va a la última posición vista, no hacia el jugador; `Search (lost trail)` unos 4 s después; vuelve a `Patrol` |
| 6 | Objetivo siempre a la vista y fuera de alcance | `Search (chase timed out)` a los 25 s; ningún ataque |
| 7 | Criatura apagada | Sin recinto ni rig; el ciclo base llega a `ACTIVE` |

## Casos de S3-05

| # | Caso | Esperado |
|---|---|---|
| 1 | Transiciones de El Eco a más de 90 studs del jugador | El cliente no recibe ningún aviso |
| 2 | Jugador quieto delante de El Eco hasta el golpe | Avisos `investigate`, `stalk`, `chase`, `attack_windup` y `recover`, en ese orden |
| 3 | Contenido de cada aviso | Un solo argumento con `cueId` y `position`; `seconds` solo en `attack_windup`; nada más |
| 4 | Aviso de ataque frente al golpe | `attack_windup` llega al menos 1,2 s antes de que el personaje caiga |
| 5 | Presentación | La etiqueta `PlayerGui.EchoCues.Cue` muestra el texto del aviso |
| 6 | El cliente dispara `MonsterCue` hacia el servidor | No pasa nada: ni errores ni cambios en la criatura |
| 7 | Criatura apagada | El cliente arranca con el controlador nuevo, no recibe avisos y el ciclo base llega a `ACTIVE` |

## Casos de S3-06

| # | Caso | Esperado |
|---|---|---|
| 1 | En el recinto, con memoria acumulada, empieza una expedición nueva | La criatura se detiene y vuelve a empezar: `Patrol`, sin pista, memoria de ruido a 0, en su punto de inicio y un solo rig |
| 2 | Después del reinicio | No se reinicia otra vez durante la misma expedición; un ruido nuevo la lleva a `Investigate` y cuenta desde 1 |
| 3 | Criatura apagada, expedición completa | `BRIEFING → INSERTION → ACTIVE → FAILED → RESULTS → WAITING` sin avisos de criatura |
| 4 | Criatura apagada, segunda expedición seguida | Arranca y llega a `ACTIVE` |
| 5 | Archivos del ciclo base | Sin cambios respecto a `origin/main` |

## Última ejecución

13 de noviembre de 2026, rama `feature/s3-el-eco`, Roblox Studio con una sola sesión, sobre la copia local `work/s3_el_eco_test.rbxlx` construida con Rojo 7.7.1. Las pruebas se lanzaron desde el MCP de Studio.

| Prueba | Resultado |
|---|---|
| `rojo build default.project.json` | Correcto: `Built project` |
| `stylua --check src tests` sobre el contenido que guarda git | Correcto, sin salida |
| `selene src tests` | Correcto: 0 errores, 0 avisos |
| `EchoRules.spec` | Correcto: `PASS (52 checks)` en S3-01 a S3-06; 82 tras las correcciones de más abajo. En S3-01 la primera ejecución dio `FAIL (1/50)`: la prueba de recuperación caía justo en el umbral y el redondeo la dejaba corta; se corrigió la prueba, no las reglas |
| `MatchRules.spec` | Correcto: `PASS (46 checks)` |
| Arranque en Play, un cliente | Correcto: arranque de servidor y cliente sin errores, `VesperComplex` con 234 piezas |
| `codex review --base origin/main` sobre S3-01 | Sin hallazgos |

### S3-02, en el recinto

Un cliente, Play simple. Los casos se midieron con scripts en el servidor que muestrean la posición del rig cada 0,1 s; no los observó una persona.

| Caso | Resultado |
|---|---|
| 1 | Correcto: solo `Patrol`; nodos 3, 4, 1, 2, 3; 353 studs en 45 s (7,8 studs/s de media, 8,2 de máxima muestreada); 5 rutas calculadas |
| 2 | Correcto: `Investigate (noise)` a los 0,1 s, llegó a 0,1 studs del ruido, `Search (clue not confirmed)` a los 9,6 s sin alejarse más de 16 studs, `Patrol (search exhausted)` a los 25,6 s; máxima 10,2 studs/s; 12 rutas en 25 s |
| 3 | Correcto: cruzó el divisor en z = 16 (puerta B) y llegó a 0,1 studs; 2 rutas |
| 4 | Correcto: la puerta se cerró con El Eco en (−13, −25); cruzó por z = 16 a los 7,6 s y llegó a 0,2 studs; 3 rutas |
| 5 | Correcto tras una corrección. Primera ejecución: `Search (path blocked)` a los 0,5 s y sin atravesar el muro, pero se quedó quieto los 22 s de búsqueda porque buscaba alrededor del punto inalcanzable. Se cambió la regla para buscar alrededor de donde está. Segunda ejecución: 140 studs recorridos durante `Search`, a 17 studs como mucho del punto de bloqueo; `Patrol` a los 16,1 s con 183 studs más; 0,45 rutas por segundo (límite 2) |
| 6 | Correcto: cruzó a la otra sala 7,9 s después de abrir |
| 7 | Correcto: el cliente ve el rig sin atributos; no ve `EchoDebug` ni `ServerScriptService.Server` |
| 8 | Correcto: sin recinto, rig ni `EchoDebug`; `BRIEFING → INSERTION → ACTIVE` con 9 objetos del run y el jugador en el Acceso. No se completó la expedición hasta la extracción en esta ejecución |

Un intento del caso 4 no midió nada por un fallo del script de prueba, que terminaba si el estado inicial ya era `Search`; se repitió corregido.

`codex review --base origin/main` sobre S3-01 y S3-02 juntos: sin hallazgos.

### S3-03, sentidos

Un cliente, Play simple, una sola sesión de Studio. Las solicitudes de ruido se enviaron desde el cliente; el resto se midió con scripts en el servidor. No lo observó una persona.

| Caso | Resultado |
|---|---|
| `EchoSenses.spec` | Correcto: `PASS (25 checks)`; `EchoRules.spec` 52 y `MatchRules.spec` 46 siguen pasando |
| 1 | Correcto: 9 de 9 muestras con el jugador dentro del cono geométrico y `Seeing` falso en todas; `Patrol` |
| 2 | Correcto: 8 muestras, ninguna dentro del cono, `Seeing` falso; `Patrol` |
| 3 | Correcto: visto a los 0,2 s; `Investigate (sight)`, `Stalk (clue confirmed by sight)`, `Chase (target exposed)` a los 0,4 s, `Attack (in range)` a los 1,4 s, `Cooldown (attack landed)` a los 2,6 s y `Search` a los 7,6 s. El golpe todavía no afecta al jugador |
| 4 | Correcto: 20 muestras con las dos puertas cerradas, `Seeing` falso en todas |
| 5 | Correcto: `NoiseRequests` pasó de 0 a 1; `Investigate (noise)` y, con las puertas cerradas, `Search (path blocked)` sin cruzar el divisor |
| 6 | Correcto: tras las siete solicitudes inválidas `NoiseRequests` siguió en 1; sin errores ni avisos del proyecto en la Salida |
| 7 | Correcto: a 107 studs la solicitud se aceptó (`NoiseRequests` = 2) y El Eco siguió en `Patrol` |
| 8 | Correcto: sin recinto, rig ni `EchoDebug`; una solicitud válida y otra inválida no produjeron nada; `BRIEFING → INSERTION → ACTIVE` con 7 objetos del run |

`codex review --base origin/main` sobre S3-01 a S3-03: sin hallazgos.

Al arrancar el recinto, El Eco vio al jugador recién aparecido y lo atacó antes de que empezara la prueba; al mover al jugador, el golpe falló (`attack missed`), como debe.

### S3-04, ciclo completo

Un cliente, Play simple, una sola sesión de Studio. El jugador se movió desde el servidor con `PivotTo`; no lo manejó una persona.

| Caso | Resultado |
|---|---|
| 1 | Correcto: 52 s, El Eco entró dos veces en la sala este y pasó a 12 studs; `Seeing` falso en todas las muestras, solo `Patrol`, 0 ataques |
| 2 | Correcto: aviso a los 1,39 s, duró 1,3 s, `attack missed`; vida 100 |
| 3 | Correcto: `Cooldown` de 5,04 s con el jugador a 2,9 studs; ningún ataque; vida 100 |
| 4 | Correcto: aviso a los 7,96 s y vida 0 a los 9,23 s (1,27 s de aviso); `attack landed`. Reapareció vivo en (52, 35) |
| 5 | Correcto: llegó a la última posición vista (distancia mínima 0) y nunca estuvo a menos de 91 studs del jugador; `Search (lost trail)` 4,14 s después de esconderse; buscó a 17 studs como mucho de esa posición; `Patrol` a los 18,6 s; no cruzó el divisor ni atacó |
| 6 | Correcto: 25,0 s de `Chase` con el objetivo visible en las 228 muestras y a 8,2 studs como mínimo; `Search (chase timed out)`; 0 ataques; velocidad máxima muestreada 17,4 studs/s |
| 7 | Correcto: sin recinto, rig ni `EchoDebug`; `BRIEFING → INSERTION → ACTIVE` con 7 objetos del run |

Las tres suites siguen pasando (52, 25 y 46 comprobaciones). La Salida solo muestra las transiciones `[THE_LAST_SHIFT][ECHO]` y el aviso ajeno del recurso `203785492`.

`codex review --base origin/main` sobre S3-01 a S3-04: sin hallazgos.

**Fallo encontrado y corregido en S3-04.** En la primera ejecución el jugador aparecía en una esquina por la que pasa la patrulla. Antes de que empezara la prueba, El Eco lo había visto y golpeado nueve veces seguidas, porque reaparecía en el mismo sitio a la vista. Las reglas actuaban como deben; lo injusto era el punto de aparición del recinto. Se añadió un rincón amurallado para empezar y se repitieron todas las pruebas, que son las de la tabla.

### S3-05, avisos de cliente

Un cliente, Play simple, una sola sesión de Studio. Una grabadora en el cliente anotó cada `MonsterCue` recibido; no lo observó una persona.

| Caso | Resultado |
|---|---|
| 1 | Correcto: `Investigate`, `Search` y `Patrol` a 110, 121 y 115 studs del jugador (mínimo 107); el registro del cliente quedó vacío |
| 2 | Correcto: `investigate`, `stalk`, `chase`, `attack_windup` y `recover`, en ese orden |
| 3 | Correcto: cada aviso llegó con un argumento y las claves `cueId` y `position`; `attack_windup` añadió `seconds = 1.2` |
| 4 | Correcto: `attack_windup` a los 80,91 s y caída del personaje a los 82,13 s del reloj del cliente: 1,22 s de aviso |
| 5 | Correcto: la etiqueta mostró «Algo investiga cerca», «Algo te observa», «Te persigue», «¡Va a atacar!» y «Se recupera», visible en cada aviso |
| 6 | Correcto: sin errores en la Salida y sin transiciones nuevas |
| 7 | Correcto: `[3/3] HudController, InteractionController and EchoCueController initialized`; 0 avisos en 38 s; etiqueta oculta; `BRIEFING → INSERTION → ACTIVE` |

Las tres suites siguen pasando (52, 25 y 46 comprobaciones).

**Revisión independiente de S3-05.** `codex review --base origin/main` devolvió un hallazgo: que un golpe podría acertar a un objetivo cercano que ya no está a la vista al terminar el aviso. No se reproduce. La regla de `EchoRules` solo da el golpe por acertado si el objetivo sigue visto (`seen ~= nil`), es el mismo jugador y está dentro del alcance; `EchoRules.spec` lo cubre con «breaking line of sight during the wind-up dodges», y en el recinto la esquiva dio `attack missed`. No se cambió código.

Con un solo cliente no se pudo comprobar que, de dos jugadores, solo reciba el aviso el que está cerca; el alcance se midió con el mismo jugador lejos y cerca.

### S3-06, reinicio y cierre

Un cliente, Play simple, una sola sesión de Studio, con scripts; no lo observó una persona.

| Caso | Resultado |
|---|---|
| 1 | Correcto: antes, `Investigate`, memoria de ruido 3, con pista, en (58, 24). Tras `RequestStartExpedition`: `Patrol`, memoria 0, sin pista, en (−45, −25), un rig, 1 reinicio. La Salida registró `[ECHO] stopped` y `[ECHO] started in Patrol with 4 nodes` justo después de `entered BRIEFING` |
| 2 | Correcto: tras un ruido, `Investigate` con memoria 1; 3 s después seguía en 1 reinicio |
| 3 | Correcto, con `BriefingSeconds` 5, `ActiveSeconds` 12 y `ResultsSeconds` 5 solo en la copia local sin guardar: `BRIEFING` 0 s, `INSERTION` y `ACTIVE` 5 s, `FAILED` y `RESULTS` 17 s con `failure/time`, `WAITING` 22 s; el servidor registró `cleaned up; session is WAITING`; 0 avisos de criatura |
| 4 | Correcto: segunda expedición con otro `runId`, `ACTIVE` a los 5 s de pedirla |
| 5 | Correcto: `git diff origin/main` no muestra cambios en `MatchService`, `ObjectiveService`, `MapService`, `GameStateService`, `MatchRules`, `Map/`, `Shared/Config`, `HudController` ni `InteractionController` |

Las tres suites siguen pasando (52, 25 y 46 comprobaciones).

El caso 3 recorre el ciclo por la vía del tiempo agotado. La vía de éxito con extracción no se repitió en esta rama; quedó certificada en `main` con 1, 2 y 5 clientes (ver [`MAPA_A.md`](MAPA_A.md)) y esta rama no toca esos archivos.

`codex review --base origin/main` sobre la rama completa, S3-01 a S3-06: sin hallazgos.

## Correcciones tras la revisión de Codex de S3-01 a S3-04

Codex revisó el PR 15 en `d55330c` y encontró tres fallos. Los tres se reprodujeron con una prueba antes de corregirlos.

| # | Fallo | Corrección |
|---|---|---|
| 1 | El tiempo que El Eco llevaba viendo a un jugador se heredaba al pasar a ver a otro: con A a la vista 3,9 s, B aparecía a 35 studs y entraba en `Chase` al instante | `EchoRules` guarda de quién es la observación en curso (`seenTargetId`) y reinicia `seenSince` cuando cambia. La exposición por cercanía (`ExposeDistance`) sigue siendo inmediata |
| 2 | A los 25 s `Chase` pasaba a `Search`, y el mismo objetivo todavía a la vista reactivaba `Chase` en el tick siguiente | Tras agotar el tiempo, `Search` solo reanuda la persecución con una observación que empiece después del límite: el objetivo se pierde y vuelve a verse, o aparece otro jugador. Un ruido no la reanuda mientras dure la observación antigua. Si la búsqueda se agota con el objetivo a la vista, vuelve a `Patrol` y detecta desde cero |
| 3 | Una respuesta tardía de `ComputeAsync` para un estado anterior se instalaba como ruta, o marcaba como bloqueado el estado nuevo | `MonsterService` numera las rutas: al invalidar una ruta descarta también la solicitud en vuelo, cuya respuesta se ignora (y se cuenta en `staleRoutes`), y vuelve a pedir la ruta del destino actual |

### Pruebas

13 de noviembre de 2026, copia local `work/s3_el_eco_test.rbxlx`, lanzadas desde el MCP de Studio; una sola sesión de prueba cada vez.

| Prueba | Resultado |
|---|---|
| `EchoRules.spec` con las regresiones nuevas y las reglas sin corregir | `FAIL (12/73)`: fallan las de los fallos 1 y 2 |
| `EchoRules.spec` con las reglas corregidas | `PASS (73 checks)` |
| `MonsterService.spec` (nueva; modo edición, cálculo de ruta controlado por la prueba) | `PASS (21 checks)`: éxito tardío y fallo tardío descartados, la ruta se vuelve a pedir para el destino nuevo y se instala, una respuesta tardía no altera la solicitud en vuelo, y un fallo vigente sigue cayendo a `Search` |
| `MonsterService.spec` contra una copia temporal del servicio sin el descarte | `FAIL (10/21)`: la prueba detecta el fallo 3. La copia se eliminó y el lugar no se guardó |
| `EchoSenses.spec`, `MatchRules.spec` | `PASS (25 checks)`, `PASS (46 checks)` |
| `rojo build default.project.json`; `stylua --check src tests` y `selene src tests` sobre el contenido que guarda git | Correctos: `Built project`, sin salida, 0 errores y 0 avisos |

**Recinto con un servidor y dos clientes** (`StudioTestService:ExecuteMultiplayerTestAsync(2, …)` desde la ventana de edición, equivalente a **Prueba → Servidor y clientes**). Un guion en el servidor colocó a los dos personajes, anclados, y leyó `EchoDebug`; no lo manejó una persona.

| Escenario | Resultado |
|---|---|
| Fallo 1: Player1 a la vista a 34,6 studs; a los 3,02 s de `Stalk` se oculta y en el mismo fotograma aparece Player2 en ese punto | Correcto: siguió en `Stalk` y pasó a `Chase (target exposed)` 4,13 s después del cambio (7,15 s después de empezar `Stalk`). Con el fallo habría sido alrededor de 1 s |
| Fallo 1, cercanía: Player1 a la vista a 35 studs; 1,5 s después aparece Player2 a 12 studs | Correcto: `Chase (target exposed)` a los 0,17 s |
| Fallo 2: Player1 siempre a la vista y fuera de alcance | Correcto: `Chase` duró 25,06 s y pasó a `Search (chase timed out)`. Siguió 5,02 s en `Search` con `Seeing` verdadero sin interrupción, sin `Chase` y sin ataques |
| Fallo 2, reanudación: Player1 se oculta 0,6 s (`Seeing` falso) y vuelve a aparecer | Correcto: `Chase (found by sight)` a los 0,13 s |
| Fallo 2, primera pasada, sin registro de `Seeing` | La persecución duró 25,17 s y se reanudó 7,17 s después del límite; en esa ventana hubo 6 lecturas sin visión (la criatura giró al cambiar de punto de búsqueda), así que no sirve como prueba limpia y se repitió como figura arriba |
| Fallo 3 en vivo | 245 rutas calculadas y 2 respuestas tardías descartadas (`StaleRoutes`) en la sesión; El Eco siguió llegando a sus destinos. La Salida del servidor solo mostró transiciones `[THE_LAST_SHIFT][ECHO]` y el aviso ajeno del recurso `203785492` |
| Avisos con dos clientes: Player1 a 32,6 studs y Player2 a 108 o más durante 45 s | Correcto: Player1 recibió 21 avisos (`cueId` y `position`; `seconds` solo en los 5 `attack_windup`) y Player2 ninguno |
| Criatura apagada (sin el atributo, Play simple) | Correcto: sin recinto, sin rig, sin `EchoDebug`; arranque de servidor y cliente sin errores |

En el escenario de avisos Player1 quedó quieto y anclado dentro de la zona de búsqueda: El Eco lo encontró y lo golpeó cada 7 s aproximadamente (`Cooldown → Search → Chase → Attack`). Es el comportamiento que ya describen las reglas para un objetivo que no se mueve, no un cambio de esta corrección.

`codex review --base origin/main` sobre la rama con las tres correcciones (`b372aae`), tras `git fetch origin`: sin hallazgos.

### Cuarta corrección: empates en el tick del límite

Codex verificó las 165 comprobaciones y el CI #45 (en verde sobre `5382ef8`) y encontró un caso más: si la ruta quedaba bloqueada justo en el tick que alcanza `ChaseMaxSeconds`, el bloqueo se procesaba antes que el límite, `Search` empezaba sin la marca de persecución agotada y el mismo jugador, que nunca dejó de verse, reactivaba `Chase` en el tick siguiente.

**Corrección.** En `Chase` el límite se comprueba primero y gana cualquier empate en su tick. Con la ruta bloqueada en ese tick la persecución termina como `chase timed out` y la búsqueda se centra donde está la criatura. Se revisó también el ataque: antes, un objetivo dentro del alcance en el tick del límite iniciaba `Attack`; ahora la persecución ya ha terminado y no inicia nada. Un tick antes del límite, tanto el ataque como la recuperación por ruta bloqueada funcionan como siempre. La regla está en [`DECISIONS.md`](../design/DECISIONS.md).

| Prueba | Resultado |
|---|---|
| `EchoRules.spec` con las 9 regresiones nuevas y las reglas sin corregir | `FAIL (5/82)`: bloqueo en el tick del límite (3) y ataque en el tick del límite (2). Las de antes del límite ya pasaban |
| `EchoRules.spec` con la regla corregida | `PASS (82 checks)` |
| `EchoSenses.spec`, `MatchRules.spec`, `MonsterService.spec` | `PASS (25 checks)`, `PASS (46 checks)`, `PASS (21 checks)` |
| `rojo build default.project.json`; `stylua --check src tests` y `selene src tests` sobre el contenido que guarda git | Correctos: `Built project`, sin salida, 0 errores y 0 avisos |
| Recinto, Play simple, un cliente: objetivo siempre a la vista y fuera de alcance | Correcto: `Chase` duró 25,03 s y pasó a `Search (chase timed out)`; 5,02 s más en `Search` sin cambios de `Seeing`, sin `Chase` y sin ataques |
| Recinto, mismo Play: objetivo quieto a 13 studs | Correcto: `Attack (in range)` a los 0,77 s de persecución y `Cooldown (attack landed)` tras el aviso |

Revisión independiente con `codex review --base origin/main` sobre `b73190e`, tras `git fetch origin`: sin hallazgos.

El empate exacto (ruta bloqueada o alcance en el mismo tick que el límite) no se puede provocar a voluntad en el recinto; lo cubren las regresiones de `EchoRules.spec`. En vivo solo se comprobó que el límite y el ataque normal siguen funcionando.

**Limitaciones.** El fallo 3 depende de cuánto tarde `ComputeAsync`; en el recinto no se puede forzar, así que el éxito y el fallo tardíos se cubren con `MonsterService.spec` y en vivo solo se observó que ocurren y se descartan. Si dos jugadores a la vista se alternan como el más cercano, el tiempo de observación se reinicia en cada cambio; la exposición por cercanía no cambia. El estado de CI no se puede leer desde este equipo (repositorio privado, sin GitHub CLI): el CI #45 lo confirmaron el usuario y Codex, y el del commit de la cuarta corrección queda por confirmar.

## Estado de la primera entrega

Los seis cambios están hechos y cada uno cumplió su criterio de salida en el recinto. Queda fuera de esta entrega, y pendiente:

- Una partida manejada por una persona dentro del recinto: todo se midió con scripts que mueven al personaje desde el servidor.
- El Eco con más de dos jugadores, y con jugadores que se muevan por su cuenta. Con dos clientes se comprobaron el cambio de objetivo observado y el alcance de los avisos.
- La integración en Complejo Vesper, que espera a la revisión de esta entrega y a las decisiones abiertas de [`DECISIONS.md`](../design/DECISIONS.md).
- Modelo, animación y sonido de la criatura; hoy es un bloque sin colisión.
- La validación del ciclo básico en móvil, mando, red lenta y con jugadores reales. Una prueba parcial en iPhone XR llegó al briefing con 180 ms por dirección, sin certificar el ciclo completo.
