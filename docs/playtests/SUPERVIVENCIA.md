# Sprint de supervivencia: registro de pruebas

Plan, auditoría y decisiones: [`PLAN_SUPERVIVENCIA.md`](../design/PLAN_SUPERVIVENCIA.md). Cada hito anota aquí qué se ejecutó, sobre qué commit y qué queda pendiente. Copia local `work/survival_sprint_test.rbxlx`, construida desde la rama, sin guardar ni publicar; la copia del playtest del usuario no se toca. Nunca uses el lugar de producción.

**Qué es automatización.** Salvo que se diga otra cosa, los personajes los mueve un guion del servidor con teletransportes y las interacciones se envían con `RequestInteract` desde un script del cliente. Nadie jugó a mano. Los tiempos son del servidor.

## Cómo repetir

1. **Build, formato y lint:** los tres comandos de `README.md`.
2. **Suites en modo edición:** `MovementRules.spec PASS (38 checks)` y `MovementService.spec PASS (45 checks)`, además de las de [`SPRINT_3_VESPER.md`](SPRINT_3_VESPER.md).
3. **El Eco activo:** atributo booleano `EchoVesper = true` en `Workspace` de la copia local.

## Auditoría (sobre `1e6e599`)

Está en el plan, sección 1, con la tabla de hipótesis y resultados. Resumen de lo ejecutado: dos expediciones en solitario con El Eco activo y un guion por hipótesis (control, salir de la vista, visión intermitente, esquina con un solo rayo, altura en el ataque, muerte sin criatura), y dos simulaciones con el módulo `EchoRules` del servidor (persecución sin ruta y objetivo del ataque).

## Hito 1 — Un solo responsable del movimiento

`MovementService` pasa a ser el único que escribe `Humanoid.WalkSpeed`; `ObjectiveService` y `MatchService` solo le dicen qué modificador aplica.

| Prueba | Resultado |
|---|---|
| `rojo build`, `stylua --check src tests`, `selene src tests` | Correctos |
| `MovementRules.spec` | `PASS (16 checks)`: sin modificadores, carga, caída con carga liberada en los dos órdenes, mismo modificador dos veces, quitar uno ausente, valores inválidos |
| Mutación: el modificador se acumula al ponerlo dos veces | La suite falla (3 de 16), como se espera |
| Demás suites | `MatchRules 79`, `EchoRules 82`, `EchoSenses 25`, `ExpeditionPlan 23`, `EchoPlacement 26`, `MonsterService 27`: `PASS` |
| Studio, un cliente, El Eco activo, semilla 10 | Lobby 16,0 → `ACTIVE` 16,0 → con la muestra 11,2 → tras depositarla 16,0 → caído 0,0 (y anclado) → recuperación automática 16,0 → muerte y reaparición 16,0 → tras la limpieza 16,0 |

### Correcciones tras la revisión de Codex del hito 1

Codex revisó `5bac9ea` y pidió dos cambios: que `MovementService.init` trate igual a un personaje que ya existe al arrancar (su cuerpo podía quedarse en otra velocidad hasta el primer modificador o la siguiente reaparición), y que `MovementRules.set` rechace multiplicadores no finitos (infinito por un modificador 0 da NaN).

| Prueba | Resultado |
|---|---|
| `MovementRules.spec` | `PASS (20 checks)`: infinito y menos infinito rechazados, el rechazo no deja rastro, 0 aceptado |
| `MovementService.spec` (nueva, modo edición, con jugadores simulados) | `PASS (11 checks)`: personaje ya existente a 13 pasa a 16, personaje nuevo empieza limpio, un callback tardío del personaje anterior no borra el estado ni toca ningún cuerpo, y un personaje sustituido mientras cargaba no se escribe |
| Mutaciones | Quitar el rechazo de infinito falla 2 de 20; quitar la comprobación de identidad antes de limpiar falla 2 de 11. Quitar la comprobación de identidad de después de la espera **no** hace fallar la suite: la velocidad siempre se escribe en el personaje actual del jugador, así que esa segunda comprobación solo evita una escritura redundante |
| Demás suites | Todas `PASS`, sin cambios |

**Pendiente de este hito:** la caída mientras se lleva la muestra solo la cubre la suite; en vivo la muestra ya estaba entregada cuando llegó el golpe. Se repetirá en el hito 2 junto con el sprint del portador, que es donde el usuario pidió probarlo.

## Hito 2 — Sprint y stamina

El servidor autoriza el sprint y lleva la stamina; el cliente solo envía la intención y adelanta la respuesta. Los pasos de sprint son ruido para El Eco. Detalle de las reglas en `DECISIONS.md`, «Survival sprint».

### Suites y build

| Prueba | Resultado |
|---|---|
| `rojo build`, `stylua --check src tests`, `selene src tests` | Correctos |
| `MovementRules.spec` | `PASS (38 checks)`: velocidades con sprint, carga y caída; 5 s de sprint con la barra llena; agotamiento; espera y umbral de recuperación |
| `MovementService.spec` | `PASS (45 checks)`, con un jugador simulado que el propio test desplaza: petición mal formada, sprint válido, agotamiento aunque el cliente insista, pulsar y soltar en el mismo instante, segunda pulsación dentro del límite, intención borrada con personaje nuevo y al acabar la expedición, `BaseSpeed` sin el sprint, sin pasos en el aire, sin pasos al teletransportar ni al cubrir poco terreno, carga con sprint y caída |
| `MatchRules.spec` | `PASS (81 checks)`: diez remotes, `RequestSprint` solo de cliente a servidor |
| Demás suites | `EchoRules 82`, `EchoSenses 25`, `ExpeditionPlan 23`, `EchoPlacement 26`, `MonsterService 27`: `PASS` |
| Mutaciones | Fallan como se espera al quitar: el bloqueo por agotamiento, la exigencia de movimiento, el apoyo en el suelo, el límite de teletransporte, la parada sin límite de frecuencia, la exclusión del sprint en `BaseSpeed` y el borrado de la intención con personaje nuevo |

Dos comprobaciones de las suites nuevas estaban mal planteadas en su primera pasada (esperaban la stamina a cero tres segundos después de agotarse, y un paso en la posición final del recorrido); se corrigieron las comprobaciones, no las reglas.

### Studio, un cliente, sin El Eco: teclas reales

Teclas inyectadas por el MCP de Studio, que el juego recibe como entrada de teclado y de mando; no las pulsó una persona. La dirección de la marcha la puso W o, en el recorrido de ida y vuelta, un script del cliente con `Humanoid:MoveTo`. Velocidad «observada»: desplazamiento medido por el servidor en ventanas de 0,5 s.

| Paso | Resultado |
|---|---|
| W 1,5 s y después W + Mayús izquierda 2 s, en línea recta | Andando, 14,7 a 17,4 studs/s observados. Mayús en 12,45: velocidad local 22 en 12,46 (mismo frame); el servidor fijó 22 en 12,50. Observado 20,7 a 23,0. Stamina de 100 a 58 en 2 s. Al soltar: local 16 en 14,47, servidor en 14,56 |
| Pulsar y soltar Mayús sin espera | El cliente no llegó a enviar nada y el servidor nunca tuvo la intención activa |
| Clic del stick izquierdo (`ButtonL3`), dos veces | La primera activa el sprint (local 22 en 0,03 s, servidor 0,13 s después) y la segunda lo quita |
| Mayús mantenida 8 s caminando de un lado a otro | `Sprinting` durante 4,98 s y `Exhausted`; el servidor volvió a 16 con la tecla aún pulsada; el cliente borró su intención y el sprint no se reanudó solo |
| Con la muestra (decisión 2) | Andando 11,2 (observado 10,7 a 11,8); con Mayús, el servidor fijó 15,4 (observado 15,2 a 16,9); al soltar 11,2; tras depositar, `BaseSpeed` y `WalkSpeed` 16 |
| Consola | Sin avisos de permisos ni de recursos del controlador de movimiento. El sonido de respiración cargó (`rbxasset://sounds/action_falling.ogg`) |

### Studio, un cliente, con El Eco activo

| Paso | Resultado |
|---|---|
| Portador de la muestra junto al sensor de Archivo, alternando 7 s andando y 3 s de sprint (tecla real), ocho veces | El servidor alternó 11,2 y 15,4 |
| El Eco acechando (`Stalk`) a 25-31 studs, con la visión intermitente, mientras el jugador **anda** 7 s | Sin reacción: sigue en `Stalk` |
| El jugador empieza a correr | `Chase (target made noise)` 0,45 s después, con `seeing = false`: el primer paso de sprint |
| Golpe mientras corre con la muestra | `BaseSpeed` 0 y `WalkSpeed` 0, anclado; la muestra vuelve a su sitio, visible |
| Recuperación automática 20,0 s después | `BaseSpeed` 16 y `WalkSpeed` 16: ninguna velocidad antigua (ni 11,2 ni 15,4). `SprintWanted` falso |
| Salida del servidor | Sin errores |

### Pendiente de este hito

- **`Patrol → Investigate (noise)` por pasos de sprint:** no se vio aislado; en esta sesión la visión llegó en el mismo tick. El camino del ruido es el mismo que el de las acciones de objetivo, ya probado, y la reacción en `Stalk` sí se vio.
- **Presentación sin comprobar a la vista:** inclinación al correr, respiración y cambio de campo de visión están implementados y cargan sin avisos, pero no hay captura ni observación de cómo se ven y suenan. `GuiService.ReducedMotionEnabled` se lee bien (valor `false` en esta máquina); no se probó con el ajuste activado.
- **Botón táctil:** no existe en escritorio; sin dispositivo ni emulador en estas pruebas.
- **Pérdida de foco de la ventana:** el cliente borra la intención en `WindowFocusReleased`; no se puede provocar desde el MCP.
- **Latencia:** sin probar con retardo de red simulado. Cambiar ese ajuste toca la configuración de Studio del usuario y no se hizo sin pedirlo.
- **Playtest humano:** si el sprint se siente fluido, si 5 s y 22 studs/s son los valores, si la barra se entiende.

## Hito 3 — El Eco: percepción y persecución

Cierra las hipótesis H1, H2, H3, H5, H6, H7 y H9 de la auditoría y deja registrada la causa de H8. Reglas en `DECISIONS.md`, «Survival sprint», entradas «El Eco, …». Valores nuevos, provisionales: gracia de visión 0,6 s, alcance vertical del ataque 8 studs, pausa de reintento sin ruta 2 s.

### Suites y build

| Prueba | Resultado |
|---|---|
| `rojo build`, `stylua --check src tests`, `selene src tests` | Correctos |
| `EchoRules.spec` | `PASS (128 checks)` (antes 82). Nuevo: hueco dentro de la gracia y fuera de ella, el hueco no cuenta como tiempo visto, visión intermitente 1,2 s / 0,25 s al ritmo del servidor (persigue entre 4 y 5,5 s), oclusión larga repetida 30 s (nunca persigue por tiempo), cruce de dos jugadores (cada uno conserva su tiempo, se persigue al que lo cumplió y la persecución sigue en él en los ticks siguientes), persecución sin ruta con el blanco a la vista (se mantiene y acaba una sola vez en `chase timed out` a los 25 s), sin ruta y sin visión en esos ticks (vuelve a `Search` y el reloj original sigue contando), el mismo avistamiento tras un rodeo por ruta fallida y ruido (mismo reloj), jugador apartado por el límite (ni perseguido ni atacado mientras se persigue a otro; un ruido investigado no lo reactiva; el descanso acaba a su hora aunque haga ruido; después, detección desde cero y reloj nuevo), persecución tras un ataque (reloj nuevo), objetivo fijado durante el aviso con otro jugador más cerca o con el objetivo oculto, y altura (no ataca ni acierta por encima del alcance; ataca al que está en el suelo) |
| `MonsterService.spec` | `PASS (48 checks)` (antes 27). Nuevo: un pilar estrecho delante del torso no oculta a quien asoma un brazo y sí a quien no asoma nada; un muro que acaba 0,3 studs más allá del cuerpo lo oculta; la primera ruta de una búsqueda va a la última posición conocida y la siguiente a un punto alrededor; con el blanco a la vista y sin ruta, la persecución se mantiene, no se repite la petición durante la pausa, se repite una vez después, se pide de inmediato si el blanco se mueve y El Eco gira para seguir mirándolo; en una investigación cuya pista cambia, haber llegado a la pista anterior no cuenta y un fallo tardío de la ruta anterior no es un camino bloqueado |
| Demás suites | `EchoSenses 25`, `MovementRules 38`, `MovementService 45`, `MatchRules 81`, `ExpeditionPlan 23`, `EchoPlacement 26` y, en Play, `VesperGeometry 11`: `PASS` |
| Mutaciones (19) | Fallan como se espera. Reglas (15): cualquier hueco reinicia; la gracia no caduca; el hueco cuenta como visto; el tiempo del más cercano vale para todos; sin ruta y a la vista cae a `Search`; sin alcance vertical; los avistamientos apartados se atienden; el descanso no acaba; el límite no aparta a nadie; el reloj de la persecución no se hereda; el ataque conserva el reloj; la persecución sigue al más cercano; el aviso mira al más cercano; el ruido cuenta con alguien a la vista; la búsqueda encuentra antes de agotarse. `MonsterService` (4): sin pausa de reintento; la persecución parada no gira; la llegada antigua cuenta; el fallo tardío bloquea. Otras dos (un solo rayo al torso; la búsqueda no pasa por su centro) se ejecutaron sobre la versión anterior a las correcciones de la revisión y no se repitieron; esas líneas no cambiaron |

### Studio, un cliente, El Eco activo: el guion de la auditoría repetido

Guion autónomo del servidor en mi copia local, dos expediciones en solitario. El jugador se coloca con `PivotTo`; no lo movió una persona. Tiempos del reloj del servidor.

| Experimento | Antes (`1e6e599`) | Ahora |
|---|---|---|
| A. Control: quieto y visible a 26 studs | `Chase` a los 4,04 s | `Chase (target exposed)` a los 3,93 s |
| B. Visible 2 s a 30 studs y después oculto (H1, H9) | `Stalk → Search`; la búsqueda muestreaba alrededor | `Search (lost sight)` y El Eco llega a 3,2 studs de la última posición conocida antes de muestrear |
| C. Visión intermitente, 1,2 s visible / 0,25 s oculto (H2) | 16 s sin perseguir | `Chase (target exposed)` a los 5,08 s y, en la segunda expedición, a los 5,20 s |
| C2. Oclusión larga, 2 s visible / 1 s oculto, 12 s | — | Sigue en `Stalk`: el tiempo no se acumula a través de huecos mayores que la gracia |
| D. Esquina, jugador de frente: muro que tapa el centro del torso y la cabeza (H3) | `Seeing = false` con 6 de 16 partes a la vista | Borde a 0,3 studs del centro: `Seeing = true` (6 de 16 partes, brazo izquierdo); borde a 1,0: `true` (3 de 16, brazo izquierdo); cuerpo tapado entero: `false` (0 de 16) |
| F. Altura (H7): jugador sostenido 14 studs por delante | Con el torso a 10 studs: `Attack (in range)` y golpe | Con los pies a 8,4 studs: `Chase`, El Eco llega debajo (0,2 studs en el plano) y en 9 s no inicia ataque. Al bajarlo a 7 studs (lo que sube un salto): `Attack (in range)` 0,1 s después y `attack landed` |
| H. Muerte del personaje lejos de El Eco (H8) | Solo `is incapacitated` | `Jaimito23462 died at (0, 3, 10) during ACTIVE` antes de `is incapacitated` |

Tras las correcciones de la revisión (apartado siguiente) se repitieron las suites, `VesperGeometry.spec` (11) y los experimentos A, C, D y F sobre el código final: A, `Chase` a los 4,03 s; C, `Chase` a los 5,28 s; D, visto con el brazo izquierdo fuera (6 de 16 partes) y no visto con el cuerpo tapado; F, sin ataque en 8 s con los pies a 8,4 studs y golpe al bajar a 7 (avatar R15, cadera 2,0). B, C2 y H no se repitieron en esa última pasada.

**Corrección durante la prueba.** La primera versión lanzaba los rayos laterales a un punto a 1 stud del centro del torso. En la esquina, con el jugador de perfil y 0 de 16 partes a la vista, `Seeing` era `true`: veía el aire junto al cuerpo. Se cambió a rayos al centro de partes reales (torso, cabeza y brazos), se añadió el caso a `MonsterService.spec` y se repitió D con el resultado de la tabla.

### Revisión independiente y correcciones

`codex review --base origin/main` no se pudo ejecutar: la CLI de Codex respondió que había alcanzado su límite de uso. En su lugar, un agente revisor de solo lectura (Claude, sin acceso a mis conclusiones) leyó los archivos del hito sobre `400187d`. No sustituye a la revisión de Codex. Hallazgos y qué se hizo:

| Hallazgo | Resultado |
|---|---|
| Un ruido oído mientras el blanco se ocultaba un tick convertía una persecución agotada en otra nueva de 25 s sobre el mismo avistamiento (y lo mismo con una ruta fallida) | Cierto. El límite pasa a pertenecer al avistamiento: el reloj de la persecución se guarda con él, y al agotarse se aparta a quien estaba a la vista durante lo que dura una búsqueda, por cualquier camino |
| El objetivo elegido al empezar la persecución duraba un tick: después seguía al visible más cercano, incluido el jugador que el límite acababa de retirar | Cierto. La persecución sigue a su objetivo mientras esté a la vista y solo cambia al más cercano si no lo está; los apartados no se persiguen ni se atacan |
| Una persecución parada (blanco a la vista, sin ruta) no giraba, y el blanco salía del cono dando un paso lateral | Cierto. Gira hacia la pista mientras no tiene por dónde andar |
| En `Investigate`, al cambiar la pista seguía contando la llegada a la anterior, y un fallo tardío de la ruta anterior contaba como camino bloqueado | Cierto y anterior a este hito; más frecuente desde que los pasos de sprint son ruido. Corregido |
| Una comprobación de tiempos de `MonsterService.spec` no tenía margen | Cierto. Márgenes ampliados |
| Con 8 studs de alcance vertical, un jugador subido a algo de 0,8 studs podría esquivar saltando | No aplica en este mapa: con el techo a 12 studs nadie sube los pies tan alto. Anotado en `DECISIONS.md` para mapas con salas más altas |
| Una comprobación de `EchoRules.spec` pasaba también con la regla rota, y otra comparaba con un valor que ya era el inicial | Cierto. Reescritas; la mutación correspondiente ahora las hace fallar |
| Durante el aviso, con el objetivo oculto, El Eco giraba hacia otro jugador visible | Cierto. El aviso solo mira a su objetivo |

Cambio de comportamiento que conviene conocer: tras agotarse una persecución, el jugador apartado deja de ser ignorado a la hora prevista (14 s, más 2 s por ruido recordado en ese momento) aunque El Eco siga investigando ruidos; antes de este hito, un ruido bastaba para reiniciar la detección.

### Pendiente de este hito

- **Persecución sin ruta en vivo (H5):** no se puede montar en el mapa algo que corte la navegación sin cortar la visión; queda cubierta por `EchoRules.spec` (simulación de 60 s) y por `MonsterService.spec` con una ruta que el test hace fallar, no por una expedición real.
- **Dos jugadores en vivo:** el cruce y el objetivo fijado del ataque están probados en las reglas, no con dos clientes. Va en la sesión multicliente del hito 6.
- **Piernas, manos y pies:** no se muestrean. Quien solo asome una pierna o un pie no es visto. Es un límite conocido, a valorar en playtest.
- **El Eco debajo de un jugador fuera de alcance:** se queda en `Chase` hasta el límite de 25 s. En el mapa actual (un nivel, techo a 12 studs) solo ocurre con un jugador subido a algo de más de 8 studs.
- **R6:** en estas pruebas el avatar era R15 (cadera 2,0). Para R6, que no informa de altura de cadera, el servidor usa 3 studs fijos entre la raíz y los pies; ese camino no se probó con un avatar R6 real.
- **Playtest humano:** si El Eco se siente más peligroso sin ser injusto, y si 0,6 s de gracia y 4 s de exposición son los valores.
