# Sprint 2 — Core Loop: pruebas

Guía para repetir las pruebas y registro de la última ejecución. Nunca uses el lugar de producción: genera una copia local con `rojo build default.project.json --output work/<nombre>.rbxlx` (`work/` está en `.gitignore`), ábrela en Studio y no la publiques.

## Cómo repetirlas

1. **Lógica:** en modo edición, pega `tests/MatchRules.spec.luau` en la barra de comandos. Resultado esperado: `MatchRules.spec PASS (46 checks)` (eran 36 antes del mapa A, que añadió diez comprobaciones de datos).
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

Las pruebas de Studio de la tabla anterior se ejecutaron antes de añadir `InteractionFeedback`; la entrega privada para una respuesta aceptada y otra rechazada se comprobó después, en la verificación multicliente del 12 de noviembre.

La revisión independiente de Codex detectó que la zona de salida era atravesable durante `ACTIVE` y que se podían volver a accionar sensores después de completar el objetivo. Se añadió una barrera física gobernada por servidor, una condición de reingreso para quien ya estuviera dentro de la zona y un cierre de prompts al completar la secuencia. Esos tres casos quedan pendientes de ejecutar en Studio con el commit actualizado. La revisión también observó que la partida termina cuando ya no queda ningún miembro activo durante `EXTRACTION`; esto es intencional: todo superviviente ya se extrajo y el resultado sigue la regla aprobada de éxito si al menos una persona sale. Si todavía queda alguien activo, el ciclo continúa.

La siguiente revisión independiente encontró dos riesgos más: abrir la barrera antes de confirmar `EXTRACTION` y aceptar el estado de una pulsación sostenida interrumpida por eventos fuera de orden. Se reordenó la transición para que el servidor cambie de fase antes de abrir la barrera y se invalida el estado de pulsación ante un fin tardío de otro prompt. Los casos 15–16 y 18 deben repetirse en Studio; la secuencia exacta de transición también se cubre con una prueba multijugador cuando se repita el ciclo completo.

Esa revisión también detectó que al reiniciar una secuencia de sensores después de un error, los prompts de los pasos correctos anteriores seguían desactivados. Ahora se reactivan al reiniciar y se añadió el caso 19; la repetición funcional en Studio queda pendiente.

Tras la revisión de Codex (copia `work/s2_studio_test3.rbxlx`, 1 cliente, ventana en primer plano):

- Pulsación sostenida completa en la cinta: aceptada. El servidor registró `HoldBegan`, `HoldEnded`, `Triggered` y `Request` en ese orden.
- Soltar 1 s antes y falsificar la solicitud: rechazada.
- Pulsar 0,3 s y enviar la solicitud cuando la pulsación ya habría terminado: rechazada.

La Salida del servidor no mostró errores del proyecto. Los únicos errores fueron del propio arnés de pruebas (`AssistantCommand`) y avisos de Studio sin el prefijo `[THE_LAST_SHIFT]`.

### Revisión adicional del commit `f427314` (11 de noviembre de 2026)

En `work/s2_sprint2_review.rbxlx`, sincronizado con el commit actual y ejecutado con un cliente, se volvió a probar el caso 19 (secuencia de sensores incorrecta: reinicia el progreso y reactiva los tres prompts) y después el caso 16 (secuencia correcta: completa el objetivo y desactiva los prompts). Ambos estados se observaron en Studio. La partida seleccionó `RestorePower`, `RecoverTape` y `CalibrateSensors`.

La recogida `fuse_1` se aceptó mediante una solicitud directa del mismo `RequestInteract` que usa el cliente; el HUD confirmó `Llevas: Fusible`. No se completó `panel_1`: se intentó con `ProximityPrompt:InputHoldBegin/End` y con entrada E sostenida, pero el HUD permaneció en `0/2 paneles`. La partida terminó en `FAILED (time)` con el fusible aún en posesión. Por tanto, esta ejecución no acredita la interacción sostenida del panel ni los casos 7–8. No hubo errores de scripts `[THE_LAST_SHIFT]`; Studio repitió tres avisos de tipo de asset `rbxassetid://203785492`, cuyo ID no aparece en el repositorio.

En una segunda partida de la misma copia, con briefing de prueba temporal de 8 s (restaurado a 30 s al volver a Edit), se eligieron `ReleaseExtraction`, `RestorePower` y `CalibrateSensors`. La secuencia correcta de sensores volvió a completar el objetivo. `lever_1` se rechazó mientras el objetivo seguía bloqueado y el cliente mostró la respuesta; el progreso permaneció en `0/2`. Se recogió un fusible, pero `InputHoldBegin/End`, `RequestInteract` después de sostener y la entrada E sostenida no produjeron el estado de pulsación que exige el servidor. Se detuvo la partida antes de completar el ciclo. Esta prueba con un solo cliente no demuestra que `InteractionFeedback` sea invisible para otros clientes.

### Revisión adicional del commit `f427314` (12 de noviembre de 2026)

En la única sesión conectada de Studio, en modo Play con un cliente, se completó una expedición real con entrada de teclado E sobre los prompts (sin disparar `RequestInteract` directamente): `RestorePower` (recogida de fusibles y ambos paneles con pulsación sostenida), `RecoverTape` (pulsación sostenida) y `ReleaseExtraction` (ambas palancas). El servidor pasó por `BRIEFING → INSERTION → ACTIVE → EXTRACTION → RESULTS`, registró al jugador extraído y resultado `success (extracted)`. El HUD mostró los tres objetivos completados y “Expedición completada”; se verificó que `ExitGate.CanCollide` era `false` durante extracción. La consola no mostró errores `[THE_LAST_SHIFT]`; sí repitió tres avisos preexistentes de tipo de asset para `rbxassetid://203785492` (`Asset type does not match requested type`). La prueba fue solo en cliente único y en un archivo de recuperación de revisión; no se guardó ni publicó.

### Verificación multicliente adicional del commit `f427314` (12 de noviembre de 2026)

En el lugar local `s2_sprint2_review_AutoRecovery_0.rbxl`, con un servidor y dos clientes simulados, la partida seleccionó `CalibrateSensors`, `RestorePower` y `ReleaseExtraction`. Se completaron la secuencia de sensores, los dos paneles con fusibles y las palancas usando los prompts E en los clientes. No hubo errores `[THE_LAST_SHIFT]`; Studio volvió a mostrar el aviso ajeno al proyecto para `rbxassetid://203785492`.

- **Caso 15 — pasa con configuración de prueba:** para preparar la condición de jugador que permanece dentro de la salida, coloqué a Player1 en el volumen con una transformación de servidor durante `ACTIVE`; Player2 completó los objetivos. Al pasar a `EXTRACTION`, `ExitGate.CanCollide` cambió de `true` a `false`, pero Player1 siguió en la expedición y no apareció como extraído. Después Player1 salió del volumen y volvió a entrar; el servidor registró `Player1 extracted`. Esto comprueba la regla de salida y reingreso, pero el posicionamiento inicial fue preparado por el arnés de prueba, no caminando a través de la barrera.
- **Caso 17 y vencimiento multicliente — pasa para éxito parcial:** después de extraer Player1, Player2 permaneció activo fuera de la salida. Al vencer el tiempo de `EXTRACTION`, el servidor pasó a `RESULTS` con `success (extracted)` y luego limpió el run hasta `WAITING`. Esto confirma que un miembro extraído mantiene el éxito aunque otro no llegue antes del vencimiento. No equivale a probar `no_extraction` con varios clientes.
- **Respuesta privada de interacción — pasa con dos clientes:** una solicitud inválida de Player1 produjo `rejected` en su cliente y cero respuestas en Player2; una recogida aceptada elevó el contador de respuestas de Player1 a dos y Player2 siguió en cero.
- **Límite de grupo — pasa con seis clientes simulados:** con cinco jugadores el inicio fue aceptado. Player6 intentó iniciarlo al entrar como sexto; recibió `Hacen falta entre 1 y 5 jugadores (hay 6).`, Player1 no recibió aviso y la fase no abrió otro briefing.
- **Desconexión del portador — pasa con cinco clientes:** Player1 recogió la muestra y fue desconectado solo después de comprobar que era el cliente simulado (`UserId < 0`). El servidor lo marcó `disconnected`, mantuvo activos a los otros cuatro y restauró la muestra visible con su prompt y progreso.
- **Resultado `empty` — pasa:** desconecté a los demás clientes simulados; el servidor registró `FAILED → RESULTS`, resultado `failure (empty)`, y no quedó una expedición activa.
- **Caso 18 — pendiente en esas ejecuciones:** en una partida multicliente intenté interrumpir una pulsación sostenida entre dos paneles y enviar un fin tardío. El arnés movió a Player2 y este quedó `incapacitated` antes de validar la secuencia. El HUD devolvió `Mantén pulsado hasta completar la interacción. Progreso actual: 0/2 paneles`; el progreso no cambió, pero la condición del jugador invalida esa ejecución. Repetí en Play Solo con el personaje activo y un observador temporal en el servidor: la entrada produjo `B:panel_1;E:panel_1;`, pero no llegó `B:panel_2`; el rechazo y `0/2 paneles` no prueban el fin tardío fuera de orden. La regresión determinista se añadió y pasó en la suite antes de la reproducción posterior del 13 de noviembre descrita abajo.

### Regresión de pulsación sostenida (12 de noviembre de 2026)

Para hacer determinista el caso 18, se extrajo el seguimiento de inicio/fin de pulsación a `MatchRules.beginHold` y `MatchRules.endHold`, que consume `ObjectiveService`. En el Studio conectado se ejecutó la suite contra una copia temporal del módulo actualizado: **`PASS (33 checks)`** antes de incorporar el handshake de estado descrito abajo. Las cuatro aserciones nuevas verifican reemplazo de la pulsación anterior, invalidación por un fin tardío de otro prompt, registro de un fin coincidente y rechazo de un fin duplicado. El módulo de revisión temporal se eliminó al terminar; el lugar no se guardó. Esta prueba confirma la regla de estado y su uso por el servicio en código. La ejecución del 13 de noviembre reprodujo ese orden en Studio con dos clientes y ajustes temporales de los prompts.

### Sincronización inicial del HUD (12 de noviembre de 2026)

La revisión independiente detectó que el primer `MissionStateChanged` podía llegar antes de que el cliente instalara su listener. Se añadió `RequestMissionSnapshot`: el cliente lo solicita después de suscribirse y reintenta brevemente; el servidor limita las solicitudes a una cada 0,5 s por jugador. En Studio, la suite actualizada pasó **`PASS (36 checks)`** contra copias temporales de los módulos actuales. También inicié Play simple en el lugar de revisión: servidor y cliente verificaron los nueve RemoteEvents y el HUD mostró fase `En espera` y el botón `Iniciar expedición`, confirmando que recibió estado inicial. Detuve Play; no guardé ni publiqué el lugar. El aviso de asset `203785492` aún aparece en Studio, pero no hay ninguna propiedad del DataModel ni referencia de texto en el repositorio con ese ID.

Las sesiones multicliente se detuvieron y cerraron; quedó abierto únicamente el archivo local de revisión. No guardé el lugar ni publiqué.

### Regresiones multijugador en Vesper (13 de noviembre de 2026)

Pruebas del 13 de noviembre de 2026 en `work/vesper_map_a_test.rbxlx`, con un servidor local y dos clientes de Roblox Studio.

| Caso | Resultado |
| --- | --- |
| Vencimiento sin extracciones (caso 8) | Pasó. Se completaron la cinta, los paneles y las palancas. Ambos personajes permanecieron fuera de la zona de salida. Los dos clientes recibieron `RESULTS`, `failure` y `no_extraction`. El cliente observado volvió después a `WAITING`. |
| Desconexión durante `INSERTION` | Pasó. Se retrasó temporalmente la aparición de Player2 para mantener abierta la fase de inserción. El servidor registró `INSERTION`, marcó a Player2 como `disconnected` tras desconectarlo y pasó a `ACTIVE` con Player1. El estado recibido por Player1 conservó los dos estados esperados: `active` y `disconnected`. |
| Fin tardío de una pulsación anterior (caso 18) | Pasó con instrumentación de Studio. El servidor recibió `B:panel_1`, `B:panel_2`, `E:panel_1` y `E:panel_2` de Player1. Rechazó el intento del segundo panel con el mensaje de pulsación incompleta. Ambos clientes conservaron `0/2 paneles` y la respuesta fue privada para Player1. |

Para reproducir el orden del caso 18, se acercaron los dos paneles en la simulación, se habilitó la visualización simultánea de los prompts y se asignaron teclas distintas. La entrada automatizada activó los eventos reales de los prompts; un observador del servidor registró su orden. El primer intento con ambos prompts en la misma tecla solo produjo eventos del panel 1. Los ajustes se descartaron al detener Play.

Los casos 15 y 17 se verificaron en la sesión multicliente del 12 de noviembre. Los casos 16 y 19 se probaron contra `f427314` el 11 de noviembre.

### Límites y casos no verificados

- **Sin control humano:** no se jugó a mano con teclado, táctil ni mando; la legibilidad de la interfaz se revisó con capturas en PC, no en móvil ni con el emulador de dispositivos.
- **Ejecución actual de teclado:** el 12 de noviembre se usó la entrada de teclado E por MCP en clientes reales de Studio y se completó el ciclo. La entrega privada de respuestas también se comprobó con dos clientes, como se detalla arriba.
- **Prompts en ventanas sin foco:** con 5 clientes, en las ventanas en segundo plano Studio a veces no activó el ProximityPrompt (`PromptTriggered` no se disparó). Además, tras un teletransporte largo el servidor tardó más de 1,5 s en ver la nueva posición y rechazó la interacción por distancia, como corresponde. Se completó con `RequestInteract` directo y esperas de 3 s. Es una limitación del arnés, pero falta repetir esos objetivos jugando a mano con varios clientes.
- **No ejecutado:**
  - Controles táctiles y mando, rendimiento en móvil, red lenta y pruebas con jugadores reales.
- Las sesiones del 12 de noviembre con 2 y 5 clientes usaron tiempos acortados. Las sesiones del mapa A del 13 de noviembre se ejecutaron con la configuración de la copia local de Vesper.
