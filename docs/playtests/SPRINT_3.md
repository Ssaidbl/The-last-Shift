# Sprint 3 — El Eco: plan y pruebas

Fase 2 del GDD. La primera entrega es una prueba jugable aislada en un recinto de desarrollo; la integración en Complejo Vesper es un paso posterior a su revisión. Decisiones y valores temporales: [`DECISIONS.md`](../design/DECISIONS.md), sección «Sprint 3». Nunca uses el lugar de producción: genera una copia local en `work/` (está en `.gitignore`), ábrela en Studio y no la publiques.

## Plan de la primera entrega

Cada cambio es pequeño, se puede revisar solo y no pasa al siguiente sin cumplir su criterio de salida.

| # | Cambio | Criterio de salida | Estado |
|---|---|---|---|
| S3-01 | Reglas de decisión sin instancias (`EchoRules`), configuración de servidor (`EchoConfig`) y sus pruebas | `EchoRules.spec` pasa en Studio; build, formato y lint correctos; el ciclo base arranca igual | Hecho |
| S3-02 | Recinto de desarrollo, rig temporal y movimiento con `PathfindingService` | Sin estímulos patrulla sus nodos; no recalcula ruta más de una vez por intervalo; con la ruta bloqueada usa la alternativa o cae a `Search` sin atascarse; nunca se desplaza más de lo que permite su velocidad | Pendiente |
| S3-03 | Sensores validados por servidor: visión (cono y línea de visión) y `NoiseService` | No ve a través de un muro; un ruido lo lleva a `Investigate`; `RequestNoiseAction` solo acepta tipos permitidos, con límite de frecuencia y posición derivada en servidor | Pendiente |
| S3-04 | Ciclo completo en el recinto: `Stalk`, `Chase`, `Attack` y `Cooldown`, con registro de transiciones | Reacciona a pistas, pierde el rastro y vuelve a buscar; aviso antes del ataque y recuperación después; ninguna persecución permanente | Pendiente |
| S3-05 | Avisos de cliente por `MonsterCue` | El cliente muestra el aviso previo al ataque sin recibir estado interno ni posiciones de la IA | Pendiente |
| S3-06 | Reinicio por expedición, criatura desactivada por defecto y cierre | Una expedición nueva empieza con memoria vacía; con la criatura desactivada el ciclo base se completa; revisión de Codex atendida | Pendiente |

El recinto y la criatura solo se activan en Studio y con un atributo en `Workspace` de la copia local; por defecto no existen.

## Cómo repetir las pruebas

1. **Build, formato y lint:** los tres comandos de `README.md`. En un checkout de Windows con finales de línea CRLF, `stylua --check` marca todos los archivos; comprueba el contenido que guarda git (LF), que es el que revisa CI.
2. **Reglas:** en modo edición, pega `tests/EchoRules.spec.luau` en la barra de comandos. Resultado esperado: `EchoRules.spec PASS (50 checks)`.
3. **Ciclo base:** pulsa Play; el arranque de servidor y cliente no debe mostrar errores `[THE_LAST_SHIFT]` y `Workspace.VesperComplex` debe existir.

Las pruebas de El Eco en el recinto (sin estímulos, ruido, visión con muro, pérdida de rastro, ruta bloqueada, aviso y recuperación tras ataque, reinicio de expedición) se añadirán aquí cuando existan los cambios S3-02 a S3-06.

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

## Última ejecución

13 de noviembre de 2026, rama `feature/s3-el-eco`, Roblox Studio con una sola sesión, sobre la copia local `work/s3_el_eco_test.rbxlx` construida con Rojo 7.7.1. Las pruebas se lanzaron desde el MCP de Studio.

| Prueba | Resultado |
|---|---|
| `rojo build default.project.json` | Correcto: `Built project` |
| `stylua --check src tests` sobre el contenido que guarda git | Correcto, sin salida |
| `selene src tests` | Correcto: 0 errores, 0 avisos |
| `EchoRules.spec` | Correcto: `PASS (50 checks)`. La primera ejecución dio `FAIL (1/50)`: la prueba de recuperación caía justo en el umbral y el redondeo la dejaba corta; se corrigió la prueba, no las reglas |
| `MatchRules.spec` | Correcto: `PASS (46 checks)` |
| Arranque en Play, un cliente | Correcto: arranque de servidor y cliente sin errores, `VesperComplex` con 234 piezas |
| `codex review --base origin/main` sobre S3-01 | Sin hallazgos |

Sin ejecutar todavía: todo lo que necesita criatura (S3-02 a S3-06). Sigue abierta la validación del ciclo básico en móvil, mando, red lenta y con jugadores reales; una prueba parcial en iPhone XR llegó al briefing con 180 ms por dirección, sin certificar el ciclo completo.
