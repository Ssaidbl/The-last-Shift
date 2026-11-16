# Sprint de supervivencia: sprint, El Eco y conductos — auditoría y plan

Rama `feature/survival-sprint-echo-vents`, desde `main` en `1e6e599`. Encargo del usuario tras su playtest: movimiento con sprint, mejora de El Eco y rutas de escape por conductos. Este documento es el plan que se revisa antes de implementar; las decisiones que se aprueben pasan a [`DECISIONS.md`](DECISIONS.md) y al GDD antes del código, como pide la regla de control de cambios. El Eco sigue apagado por defecto y nada de esto se publica.

## 1. Auditoría

### Evidencia de la sesión del usuario

Salida del servidor de su copia `s3_vesper_playtest_1e6e599.rbxlx`, leída sin tocar esa ventana. Expedición `dbe56d50…`, semilla `1201160156`, un jugador:

- Cuatro veces seguidas: `Investigate (sight) → Stalk (clue confirmed by sight) → Search (lost sight) → Patrol (search exhausted)`. Ningún `Chase` y ningún `Attack`.
- Después: `Jaimito23462 is incapacitated`, sin `is downed` antes, y `FAILED (incapacitated)`.

### Hipótesis y comprobación

Reproducción sobre `1e6e599` en una copia local propia (`work/survival_sprint_test.rbxlx`), Play simple, un cliente, con un guion del servidor que coloca al jugador. Automatización: nadie jugó a mano. Tiempos del servidor.

| # | Hipótesis | Cómo se comprobó | Resultado |
|---|---|---|---|
| H0 | Control: un jugador quieto y a la vista, fuera de `ExposeDistance`, sí activa la persecución | Quieto a 30 studs | **Confirmado.** `Chase (target exposed)` 4,04 s después de `Stalk` |
| H1 | Salir de la vista antes de 4 s lleva a `Stalk → Search` | Visible 1,25 s a 30 studs y luego oculto | **Confirmado.** `Search (lost sight)` 4,0 s después de la última visión y `Patrol (search exhausted)` 14 s más tarde: la misma secuencia del registro del usuario |
| H2 | Una sola muestra sin visión borra el tiempo de exposición acumulado (Codex) | A 30 studs, 1,2 s visible y 0,25 s oculto, durante 16 s | **Confirmado.** 13 s de visión en 16 s y El Eco siguió en `Stalk`; nunca persiguió. `EchoRules` pone `seenSince` a nil en cualquier tick sin visión |
| H3 | Un único rayo al torso no ve a un jugador asomado en una esquina (Codex) | Muro que tapa el centro del torso por 0,3 studs | **Confirmado.** `Seeing = false` con 6 de 16 partes del cuerpo a la vista de los ojos (brazo, pierna, mano y pie derechos). Al mover el muro 0,6 studs, `Seeing = true` |
| H4 | El tiempo de exposición se pierde si cambia el jugador visible más cercano (Codex) | Lectura de `EchoRules`: `seenSince` se reinicia cuando cambia `seenTargetId` | **Confirmado en código**; ya era una decisión registrada de la primera entrega. Sin prueba en vivo en esta auditoría (hacen falta dos clientes) |
| H5 | `Chase` con ruta bloqueada pasa a `Search` y vuelve a `Chase` al tick siguiente con el contador a cero, así que `ChaseMaxSeconds` no limita nada (Codex) | Simulación de 120 s con el mismo módulo que usa el servidor: objetivo siempre a la vista y ninguna ruta | **Confirmado en reglas.** 232 veces `Search (path blocked)` y 231 `Chase (found by sight)`; `chase timed out` no ocurre nunca. **No reproducido en vivo:** en el mapa no hay un punto visible sin ruta, y Roblox no permite una pieza que bloquee la navegación sin bloquear los rayos |
| H6 | El ataque no fija su objetivo: si otro jugador pasa a ser el más cercano durante el aviso, falla aunque el primero siga a tiro (Codex) | Un paso de `EchoRules` en `Attack` con otro jugador como más cercano | **Confirmado en reglas.** `attack missed` sobre el objetivo original |
| H7 | El ataque no mira la altura (Codex) | Jugador anclado con el torso a 10 studs de altura, 14 studs por delante | **Confirmado.** `Attack (in range)` y golpe: la distancia de ataque se mide en el plano |
| H8 | La incapacitación sin ataque del registro es la muerte del personaje, no El Eco | Matar al personaje lejos de El Eco, en solitario | **Confirmado el camino.** Misma firma: `is incapacitated` sin `is downed`, y `FAILED (incapacitated)`. En el código solo `Humanoid.Died` produce esa línea. **La causa de esa muerte no se puede saber** con el registro: no guarda por qué murió el personaje (reinicio manual, caída u otra) |
| H9 | La búsqueda no pasa primero por la última posición conocida (Codex) | Lectura de `MonsterService.destinationFor`: en `Search` elige un punto al azar a entre `ArriveDistance` y `SearchRadius` del centro | **Confirmado en código.** Sin medición en vivo |

Dos experimentos se descartaron y se repitieron: en el primer intento El Eco giró antes de ver al jugador y no hubo contacto visual. Otro montaje (una jaula que no bloqueara los rayos) no es posible en Roblox y se sustituyó por la simulación de H5.

**Consumo de rutas medido en esa sesión:** 48 cálculos en 140 s. Un tramo de patrulla pide una ruta; una búsqueda de 14 s pide entre 10 y 12.

### Qué explica el playtest y qué no

- Las cuatro secuencias `Stalk → Search` son compatibles con H1, H2 y H3 juntas: un jugador que se mueve rompe la visión continua de 4 s, El Eco no se mueve en `Stalk`, y en las esquinas un solo rayo pierde al jugador. No se puede decir cuál de las tres ocurrió en cada una de las cuatro, porque el registro no guarda tiempos ni posiciones.
- La derrota final fue la muerte del personaje (H8). Falta saber qué lo mató. **Pregunta al usuario:** ¿reiniciaste el personaje, o murió sin que hicieras nada?

## 2. Plan técnico

Sobre la arquitectura actual: reglas puras en `Server/Logic`, servicios únicos en `Server/Services`, datos del mapa en `Server/Map/VesperLayout`, presentación en `Client/Controllers`, valores ajustables en `Config`. Un commit por sistema, cada hito con sus suites y su prueba en Studio antes del siguiente.

### Hito 1 — Un solo responsable del movimiento

| Archivo | Responsabilidad |
|---|---|
| `Server/Logic/MovementRules.luau` (nuevo, puro) | Velocidad a partir del estado (andar, sprint, agotado, carga, conducto, caído) y evolución de la stamina con `dt` |
| `Server/Services/MovementService.luau` (nuevo) | Único que escribe `Humanoid.WalkSpeed` y la postura. Lleva el estado por miembro, lo reaplica al reaparecer y lo limpia al cambiar de fase, de expedición o de personaje |
| `ObjectiveService` | Deja de guardar y restaurar `WalkSpeed`; pide a `MovementService` el modificador de carga |
| `MatchService` | La caída y el rescate dejan de anclar por su cuenta el movimiento: pasan por `MovementService` (el anclaje se conserva como garantía del servidor) |

Criterio de aceptación: una suite que recorre todas las combinaciones (carga + sprint, caída con carga, rescate, muerte, reaparición, extracción, cambio de expedición) y termina siempre en la velocidad base; en Studio, la muestra sigue frenando al portador y la velocidad vuelve a 16 en cada salida.

### Hito 2 — Sprint y stamina

| Archivo | Responsabilidad |
|---|---|
| `Shared/Config/GameConfig` | Valores: velocidad de sprint, stamina máxima, gasto, regeneración, espera antes de regenerar, umbral para volver a correr |
| Remote nuevo `RequestSprint` (cliente → servidor) | Solo la intención: un booleano. Límite de frecuencia y validación de fase, miembro activo y stamina |
| `MovementService` | Autoriza el sprint, lleva la stamina y publica `Stamina`, `Sprinting` y `Exhausted` como atributos del jugador |
| `NoiseService` + `MovementService` | Pasos de sprint: el servidor mide el desplazamiento real del personaje y, solo si está en sprint autorizado y se mueve, emite un ruido en su posición con cadencia y alcance limitados. Andar no hace ruido |
| `Client/Controllers/MovementController.luau` (nuevo) | Entrada (Mayús izquierda, botón táctil, mando), predicción local de la velocidad para que responda al instante, barra de stamina y efectos moderados con opción de reducirlos |

Valores iniciales propuestos, todos configurables: andar 16, sprint 22 (El Eco persigue a 17), 5 s de sprint continuo, regeneración completa en unos 8 s tras 1 s de espera, y sin sprint desde el agotamiento hasta recuperar el 30 %.

Criterios de aceptación: el cliente no envía ni velocidad ni posiciones; con la stamina a cero el servidor deja de autorizar aunque el cliente insista; un sprint de 5 s gana unos 25 studs a El Eco en línea recta; los pasos de sprint llevan a El Eco a `Investigate (noise)` o, si acechaba, a `Chase (target made noise)`, y andar no; funciona con teclado, táctil y mando.

Recursos: animación de carrera y sonido de pasos de serie del personaje de Roblox, que ya se aceleran con la velocidad. No hay recursos propios de respiración ni de animación; se registra la procedencia y lo que falte queda como arte pendiente.

### Hito 3 — El Eco: percepción y persecución

| Cambio | Dónde | Hipótesis que cierra |
|---|---|---|
| Exposición acumulada por jugador con una gracia corta y acotada: un hueco de visión menor que la gracia no borra lo acumulado; sin visión más tiempo, decae | `EchoRules` | H2, H4 |
| Varios rayos por candidato, al centro de partes reales del cuerpo (torso, cabeza y brazos), solo para quien ya está dentro del cono | `MonsterService`, `EchoSenses` | H3 |
| Al perder de vista en `Stalk`, ir primero a la última posición conocida y después muestrear alrededor | `EchoRules`, `MonsterService` | H1, H9 |
| `Chase` sin ruta: esperar y reintentar solo con evidencia nueva o ruta nueva, con el mismo límite de persecución, sin rebote `Search ↔ Chase` | `EchoRules` | H5 |
| El ataque fija su objetivo durante el aviso | `MonsterService` (percepción del objetivo fijado) | H6 |
| El ataque respeta la altura | `EchoRules`, `MonsterService` | H7 |
| Registro de la causa de cada salida de la expedición (muerte, caída, desconexión) | `MatchService` | H8 |

Criterios de aceptación: regresiones de visión intermitente, cruce de dos jugadores y una oclusión larga; el guion de la auditoría, repetido, termina en `Chase`; la simulación de H5 termina en `chase timed out` y no rebota; sin detección a través de muros (la proximidad no da visión); el aviso de ataque, el enfriamiento, el límite de persecución y el rescate siguen como están.

### Hito 4 — Conductos y pasos estrechos

| Archivo | Responsabilidad |
|---|---|
| `Map/VesperLayout` | Datos de cada conducto: bocas, tramos, ancho y alto. Las puertas ganan una altura opcional para abrir un hueco bajo en el muro |
| `MapService` | Construye el hueco en el muro, el dintel, y suelo, paredes y techo del conducto |
| `MovementService` | Postura de conducto: el servidor la pone al entrar en la zona de un conducto y la quita al salir si hay altura libre. Dentro, velocidad reducida y sin sprint |
| `Client/Controllers/MovementController` | Cámara y transición suave de la postura |
| `EchoPlacement`, `MonsterService` | Ninguna ruta de El Eco pasa por dentro: la navegación lo excluye por altura y además se rechaza cualquier tramo que cruce una zona de conducto |

Propuesta de trazado, a validar con geometría: (1) Vestíbulo de control ↔ Archivo, 20 studs; (2) Mantenimiento ↔ galería de servicio este, 32 studs; (3) un conducto en T con tres bocas entre el recodo sur, el Laboratorio de observación y el pasillo que los une. Ninguna boca en la sala de briefing ni en el acceso de servicio, de modo que la compuerta de extracción no se puede rodear.

Criterios de aceptación: se recorren en los dos sentidos y se puede retroceder; caben avatares de distinta complexión; dos jugadores no se bloquean dentro; no hay ruta de navegación de El Eco por el interior y sí hasta cada boca; el estado de postura se limpia al morir, caer, reaparecer, extraerse y cambiar de expedición; la suite del mapa comprueba que cada boca cae en un muro real y que ninguna da a la zona de salida.

### Hito 5 — El Eco y los conductos: evidencia y adaptación

- Si El Eco ve u oye a un miembro entrar por una boca, guarda esa evidencia (qué boca, cuándo) y va a investigarla.
- Desde ahí puede recorrer una ruta real hasta una salida probable del mismo conducto. La salida se elige con pesos y azar a partir de la boca observada y de las rutas válidas; nunca se consulta por dónde va el jugador.
- Memoria acotada por expedición: contadores por boca, que solo cambian pesos de búsqueda, con un aviso de adaptación para que el jugador aprenda la regla.

Criterios de aceptación: sin evidencia no va a ninguna boca; con evidencia va a la boca observada y, con una fracción configurable, a otra salida del mismo conducto; con varias salidas no acierta siempre; la memoria empieza vacía en cada expedición.

### Hito 6 — Criterio integral y medición

Detectar → perseguir → ganar distancia con sprint → cruzar un conducto → El Eco pierde el rastro, investiga la boca y busca una salida → el jugador retoma objetivos y se extrae. En solitario y con varios clientes, con rescate y extracción. Se mide el número de rutas por minuto y el tiempo de frame del servidor con El Eco activo. Build, StyLua, Selene y todas las suites en cada hito.

### Riesgos

- **Postura sin animación propia.** Sin una animación de gateo, la postura se consigue bajando el personaje; las piernas atravesarán el suelo a la vista. Funciona, pero se ve tosco hasta tener arte.
- **Complexión de los avatares.** La altura libre del conducto tiene que servir para avatares altos; se medirá con varios.
- **Predicción del sprint.** El cliente adelanta la velocidad y el servidor corrige; con mala red puede notarse un tirón al agotarse.
- **Equilibrio.** Sprint, gracia de visión y refugios cambian mucho la dificultad a la vez; los valores son provisionales hasta un playtest.
- **Coste de visión.** Más rayos por candidato; se acota a quien está en el cono y se mide.

### Cambios de diseño nuevos que este plan introduce

1. Sprint con stamina y un remote nuevo, `RequestSprint`.
2. Los pasos de sprint hacen ruido: amplía la decisión «solo las acciones de objetivo hacen ruido».
3. Conductos y postura de conducto; nueva geometría en el mapa A.
4. El Eco acumula exposición con gracia, usa varios rayos y cambia cómo busca y cómo trata una persecución sin ruta.
5. Evidencia de entrada en conductos y memoria por boca.

## 3. Decisiones

Aprobadas por el usuario el 15 de noviembre de 2026, ya en el GDD (sección 5) y en `DECISIONS.md`:

1. **Entrada a conductos:** con un botón sobre la rejilla, por `RequestInteract`, y postura automática. Después se recorre a pie y se puede retroceder.
2. **Muestra y sprint:** el portador puede correr; la penalización del 30 % vale para caminar y para correr.
3. **El Eco en las bocas:** puede golpear a quien está entrando o saliendo si lo percibe y lo tiene a su alcance; dentro hay protección física. Sin daño a través de paredes.
4. **Presentación:** animación de carrera diferenciada, pasos y esfuerzo, efectos moderados, con procedencia y alternativa. En conductos no vale una cámara baja con las piernas atravesando el suelo: perfil de colisión real y postura visible creíble.
5. **La muerte del playtest original** queda como desconocida; el mecanismo está aislado y no bloquea.

Cambios respecto al plan inicial: la postura deja de activarse sola al entrar en una zona y pasa a pedirse con el prompt de la rejilla; el portador de la muestra sí corre; y el hito 4 no se cierra con la postura provisional que este plan daba por aceptable.

## 4. Estado de los hitos

| Hito | Estado |
|---|---|
| 1. Un solo responsable del movimiento | Hecho; ver el registro de pruebas |
| 2. Sprint y stamina | Candidato; ver el registro de pruebas y sus pendientes |
| 3. El Eco: percepción y persecución | Candidato; ver el registro de pruebas y sus pendientes |
| 4. Conductos y pasos estrechos | Pendiente |
| 5. El Eco y los conductos | Pendiente |
| 6. Criterio integral y medición | Pendiente |
