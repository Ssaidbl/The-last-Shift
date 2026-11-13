# Sprint 3 — El Eco: plan y pruebas

Fase 2 del GDD. La primera entrega es una prueba jugable aislada en un recinto de desarrollo; la integración en Complejo Vesper es un paso posterior a su revisión. Decisiones y valores temporales: [`DECISIONS.md`](../design/DECISIONS.md), sección «Sprint 3». Nunca uses el lugar de producción: genera una copia local en `work/` (está en `.gitignore`), ábrela en Studio y no la publiques.

## Plan de la primera entrega

Cada cambio es pequeño, se puede revisar solo y no pasa al siguiente sin cumplir su criterio de salida.

| # | Cambio | Criterio de salida | Estado |
|---|---|---|---|
| S3-01 | Reglas de decisión sin instancias (`EchoRules`), configuración de servidor (`EchoConfig`) y sus pruebas | `EchoRules.spec` pasa en Studio; build, formato y lint correctos; el ciclo base arranca igual | Hecho |
| S3-02 | Recinto de desarrollo, rig temporal y movimiento con `PathfindingService` | Sin estímulos patrulla sus nodos; no recalcula ruta más de una vez por intervalo; con la ruta bloqueada usa la alternativa o cae a `Search` sin atascarse; nunca se desplaza más de lo que permite su velocidad | Hecho |
| S3-03 | Sensores validados por servidor: visión (cono y línea de visión) y `NoiseService` | No ve a través de un muro; un ruido lo lleva a `Investigate`; `RequestNoiseAction` solo acepta tipos permitidos, con límite de frecuencia y posición derivada en servidor | Hecho |
| S3-04 | Ciclo completo en el recinto: `Stalk`, `Chase`, `Attack` y `Cooldown`, con registro de transiciones | Reacciona a pistas, pierde el rastro y vuelve a buscar; aviso antes del ataque y recuperación después; ninguna persecución permanente | Pendiente |
| S3-05 | Avisos de cliente por `MonsterCue` | El cliente muestra el aviso previo al ataque sin recibir estado interno ni posiciones de la IA | Pendiente |
| S3-06 | Reinicio por expedición, criatura desactivada por defecto y cierre | Una expedición nueva empieza con memoria vacía; con la criatura desactivada el ciclo base se completa; revisión de Codex atendida | Pendiente |

El recinto y la criatura solo se activan en Studio y con el atributo `EchoTestRoom` en el `Workspace` de la copia local; por defecto no existen.

## Cómo repetir las pruebas

1. **Build, formato y lint:** los tres comandos de `README.md`. En un checkout de Windows con finales de línea CRLF, `stylua --check` marca todos los archivos; comprueba el contenido que guarda git (LF), que es el que revisa CI.
2. **Reglas:** en modo edición, pega `tests/EchoRules.spec.luau` en la barra de comandos. Resultado esperado: `EchoRules.spec PASS (52 checks)`.
3. **Ciclo base con la criatura apagada:** sin el atributo `EchoTestRoom`, pulsa Play. El arranque no debe mostrar errores `[THE_LAST_SHIFT]` ni la línea `Dev: El Eco test enclosure started`; `Workspace.VesperComplex` debe existir y `Workspace.EchoTestRoom` no. Inicia una expedición y comprueba que llega a `ACTIVE`.
4. **Recinto:** en la copia local, pon el atributo booleano `EchoTestRoom = true` en `Workspace` (modo edición) y pulsa Play. El jugador aparece dentro del recinto, a 600 studs al este de Vesper, y El Eco empieza a patrullar. Los ganchos de prueba son atributos de `ServerStorage.EchoDebug`, que se cambian desde la barra de comandos del servidor:

   ```lua
   local debug = game.ServerStorage.EchoDebug
   debug:SetAttribute("NoiseAt", Vector3.new(40, 0, 0)) -- ruido en coordenadas del recinto
   debug:SetAttribute("BlockA", true)                    -- cierra la puerta A (norte); BlockB cierra la B (sur)
   print(debug:GetAttribute("State"), debug:GetAttribute("Reason"), debug:GetAttribute("PathComputes"))
   ```

   La Salida del servidor registra cada transición como `[THE_LAST_SHIFT][ECHO] -> Estado (motivo)`. `EchoDebug` refleja además `Seeing` (si ve a alguien en este instante) y `NoiseRequests` (solicitudes de ruido aceptadas).
5. **Sentidos:** `tests/EchoSenses.spec.luau` en modo edición; resultado esperado `EchoSenses.spec PASS (25 checks)`. En el recinto, mueve al personaje desde el servidor con `character:PivotTo(CFrame.new(Vector3.new(600, 0, 0) + posición))` y lee `Seeing`. El muro de prueba está en x = −30, z de −10 a 10 (coordenadas del recinto). Para el remote, desde la barra de comandos del cliente:

   ```lua
   game.ReplicatedStorage.Remotes.RequestNoiseAction:FireServer("DevPing")
   ```

Las pruebas de pérdida de rastro, efecto del ataque, avisos de cliente y reinicio de expedición se añadirán aquí con los cambios S3-04 a S3-06.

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

## Última ejecución

13 de noviembre de 2026, rama `feature/s3-el-eco`, Roblox Studio con una sola sesión, sobre la copia local `work/s3_el_eco_test.rbxlx` construida con Rojo 7.7.1. Las pruebas se lanzaron desde el MCP de Studio.

| Prueba | Resultado |
|---|---|
| `rojo build default.project.json` | Correcto: `Built project` |
| `stylua --check src tests` sobre el contenido que guarda git | Correcto, sin salida |
| `selene src tests` | Correcto: 0 errores, 0 avisos |
| `EchoRules.spec` | Correcto: `PASS (52 checks)`. En S3-01 la primera ejecución dio `FAIL (1/50)`: la prueba de recuperación caía justo en el umbral y el redondeo la dejaba corta; se corrigió la prueba, no las reglas |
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

Sin ejecutar todavía: efecto del ataque, pérdida de rastro medida, avisos de cliente y reinicio de expedición (S3-04 a S3-06), y el ciclo base completo hasta la extracción con esta rama. Sigue abierta la validación del ciclo básico en móvil, mando, red lenta y con jugadores reales; una prueba parcial en iPhone XR llegó al briefing con 180 ms por dirección, sin certificar el ciclo completo.
