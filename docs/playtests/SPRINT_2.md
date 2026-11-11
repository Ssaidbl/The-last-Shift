# Sprint 2 — Core Loop: pruebas

Guía para repetir las pruebas y registro de la última ejecución. Nunca uses el lugar de producción: genera una copia local con `rojo build default.project.json --output work/<nombre>.rbxlx` (`work/` está en `.gitignore`), ábrela en Studio y no la publiques.

## Cómo repetirlas

1. **Lógica:** en modo edición, pega `tests/MatchRules.spec.luau` en la barra de comandos. Resultado esperado: `MatchRules.spec PASS (29 checks)`.
2. **Tiempos cortos (opcional):** para no esperar 10 min por run, edita en la copia `ReplicatedStorage.Shared.Config.GameConfig` (por ejemplo briefing 8 s, ACTIVE 120 s, extracción 20 s, informe 8 s) y no la guardes.
3. **Prueba → Servidor y clientes** con 1, 2 y 5 clientes. **Prueba → Añadir clientes** durante una partida sirve para probar la entrada tardía. Para probar una desconexión, expulsa a un jugador desde el servidor con `Player:Kick()`.
4. Revisa la Salida del servidor: solo deben aparecer líneas `[THE_LAST_SHIFT]` y avisos ajenos al proyecto.

## Casos

| # | Caso | Esperado |
|---|---|---|
| 1 | Inicio con `contractId` desconocido o de otro tipo, o con argumentos de más | Rechazo con aviso solo para quien lo pidió; la fase no cambia |
| 2 | Varios jugadores inician a la vez | Un solo `BRIEFING`; los demás reciben «Ya hay una expedición en curso.» |
| 3 | Briefing | Contrato fijo, cuenta atrás y equipo; pasa a `INSERTION` al terminar el tiempo |
| 4 | Inserción | Todo el grupo aparece en el acceso de servicio y empieza `ACTIVE` con 3 objetivos distintos |
| 5 | Cada uno de los 5 objetivos | Se completa con interacciones validadas; `InteractionFeedback` devuelve errores/progreso solo al solicitante |
| 6 | `RequestInteract` falsificado (ID desconocido, acción equivocada, sin pulsación sostenida, tipos o longitudes inválidos, lejos o sin línea de visión) | Los payloads malformados se descartan; las solicitudes válidas en formato pero no autorizadas reciben rechazo privado; no cambia el estado |
| 7 | Extracción con al menos un jugador | `RESULTS` con éxito (`extracted`) |
| 8 | Nadie llega a la salida | `RESULTS` con fracaso (`no_extraction`) |
| 9 | Se agota ACTIVE | `FAILED` (`time`) y luego `RESULTS` |
| 10 | Todo el grupo incapacitado | `FAILED` (`incapacitated`) |
| 11 | Portador muere o se desconecta | El objeto vuelve a su sitio y la velocidad se restaura |
| 12 | Desconexión durante el run | Miembro `disconnected`; el run sigue |
| 13 | Entrada tardía durante el run | Recibe el estado, observa desde el lobby y entra en el siguiente grupo |
| 14 | Limpieza | Tras `RESULTS`, `WAITING` sin objetos del run anterior y con la salida cerrada |
| 15 | Permanecer en la zona de salida durante `ACTIVE` | La puerta física bloquea el acceso; un jugador ya dentro no se extrae al abrir la fase, debe salir y volver a entrar |
| 16 | Activar otro sensor tras completar la calibración | Los prompts se desactivan y el progreso completado no retrocede |
| 17 | Extraer el primer jugador de un grupo | El run continúa mientras haya otro miembro activo; termina cuando todos los que siguen activos se extraen o vence el tiempo |
| 18 | Interrumpir una pulsación sostenida iniciando otra y luego recibir tarde el fin de la primera | La solicitud de la pulsación interrumpida se rechaza; no se acepta progreso sin mantener el prompt correcto |
| 19 | Completar un paso de sensores y elegir después uno incorrecto | El progreso se reinicia y todos los prompts vuelven a estar disponibles para repetir la secuencia |

## Registro: 11 de noviembre de 2026 (Claude Code vía Studio MCP)

Copias locales `work/s2_studio_test.rbxlx` (código anterior a `RequestInteract`) y `work/s2_studio_test2.rbxlx` (código final), sin guardar ni publicar. Las interacciones se dispararon desde scripts del cliente: teletransporte del personaje junto al objeto y `ProximityPrompt:InputHoldBegin/End`, o `RequestInteract` directo, que es el mismo remoto que envía el prompt. No hubo control humano con teclado ni mando.

| Prueba | Clientes | Casos cubiertos | Resultado |
|---|---|---|---|
| Spec de lógica | — | — | `PASS (24 checks)` en ambas copias, antes de agregar `InteractionFeedback` |
| Run solo, tiempos reales (código anterior) | 1 | 1, 3, 4, 5 (cinta, palancas bloqueadas y después activas, sensores con error y después correctos), 7 | Pasa; briefing de 30 s observado |
| Runs solo (código anterior) | 1 | 5 (fusibles y paneles, muestra), 8, 9, 10, 11, 14 | Pasa |
| Run solo (código final, vía `RequestInteract`) | 1 | 4, 5 (sensores, muestra, fusibles y paneles con pulsación), 6 (seis solicitudes falsificadas: 0 cambios), 7 | Pasa |
| 2 clientes, run 1 | 2 | 2 (inicio simultáneo), 6 (cinta sin pulsación: rechazada), 10 parcial (P2 incapacitado), 7 | Pasa; ambos clientes ven el mismo informe |
| 2 clientes, run 2 | 2→1→2 | 12 (P2 expulsado → `disconnected`), 13 (Player3 añadido durante ACTIVE: banner de espectador y sin botón de inicio), 10 (P1 incapacitado → `FAILED`), 14 (Player3 en el grupo del siguiente `WAITING`) | Pasa |
| 5 clientes, run 1 | 5 | 2 (5 inicios simultáneos: un `BRIEFING`, 4 rechazos), 4 (5 puntos de inserción), 10 parcial, 12 (P4 expulsado), 9 (`time`), 14 | Pasa |
| 5 clientes, run 2 | 4 | 5, 7 (3 de 4 extraídos, uno no: éxito; todos ven el mismo informe) | Pasa |

Las pruebas de Studio anteriores se ejecutaron antes de añadir `InteractionFeedback`. La entrega privada de respuestas aún requiere validación en una copia sincronizada con este cambio: comprobar tanto una interacción aceptada como una rechazada y confirmar que solo el cliente solicitante recibe el evento.

La revisión independiente de Codex detectó que la zona de salida era atravesable durante `ACTIVE` y que se podían volver a accionar sensores después de completar el objetivo. Se añadió una barrera física gobernada por servidor, una condición de reingreso para quien ya estuviera dentro de la zona y un cierre de prompts al completar la secuencia. Esos tres casos quedan pendientes de ejecutar en Studio con el commit actualizado. La revisión también observó que la partida termina cuando ya no queda ningún miembro activo durante `EXTRACTION`; esto es intencional: todo superviviente ya se extrajo y el resultado sigue la regla aprobada de éxito si al menos una persona sale. Si todavía queda alguien activo, el ciclo continúa.

La siguiente revisión independiente encontró dos riesgos más: abrir la barrera antes de confirmar `EXTRACTION` y aceptar el estado de una pulsación sostenida interrumpida por eventos fuera de orden. Se reordenó la transición para que el servidor cambie de fase antes de abrir la barrera y se invalida el estado de pulsación ante un fin tardío de otro prompt. Los casos 15–16 y 18 deben repetirse en Studio; la secuencia exacta de transición también se cubre con una prueba multijugador cuando se repita el ciclo completo.

Esa revisión también detectó que al reiniciar una secuencia de sensores después de un error, los prompts de los pasos correctos anteriores seguían desactivados. Ahora se reactivan al reiniciar y se añadió el caso 19; la repetición funcional en Studio queda pendiente.

Tras la revisión de Codex (copia `work/s2_studio_test3.rbxlx`, 1 cliente, ventana en primer plano):

- Pulsación sostenida completa en la cinta: aceptada. El servidor registró `HoldBegan`, `HoldEnded`, `Triggered` y `Request` en ese orden.
- Soltar 1 s antes y falsificar la solicitud: rechazada.
- Pulsar 0,3 s y enviar la solicitud cuando la pulsación ya habría terminado: rechazada.

La Salida del servidor no mostró errores del proyecto. Los únicos errores fueron del propio arnés de pruebas (`AssistantCommand`) y avisos de Studio sin el prefijo `[THE_LAST_SHIFT]`.

### Límites y casos no verificados

- **Sin control humano:** no se jugó a mano con teclado, táctil ni mando; la legibilidad de la interfaz se revisó con capturas en PC, no en móvil ni con el emulador de dispositivos.
- **Prompts en ventanas sin foco:** con 5 clientes, en las ventanas en segundo plano Studio a veces no activó el ProximityPrompt (`PromptTriggered` no se disparó). Además, tras un teletransporte largo el servidor tardó más de 1,5 s en ver la nueva posición y rechazó la interacción por distancia, como corresponde. Se completó con `RequestInteract` directo y esperas de 3 s. Es una limitación del arnés, pero falta repetir esos objetivos jugando a mano con varios clientes.
- **No ejecutado:**
  - Respuesta privada de `InteractionFeedback` (agregada después de las ejecuciones registradas arriba).
  - Rechazo del inicio con más de 5 jugadores (requiere 6 clientes; Studio limitó el número de ventanas).
  - Resultado `empty` (todos desconectados durante ACTIVE).
  - Derrota por tiempo en la fase `EXTRACTION` con varios clientes (solo en solitario).
  - Desconexión de un portador con varios clientes (solo se probó su muerte en solitario).
  - Rendimiento en móvil.
  - Caída o desconexión de un miembro durante `INSERTION` (corregida tras la revisión de Codex). En solitario y con los clientes ya cargados, la inserción termina en el mismo instante, así que el caso no se pudo provocar.
- Los runs de 2 y 5 clientes usaron tiempos acortados; el briefing de 30 s real solo se observó en solitario.
