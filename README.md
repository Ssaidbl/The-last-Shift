# THE LAST SHIFT

Repositorio de trabajo para una experiencia cooperativa de terror para Roblox.

## Estado

El GDD v1.2 y los documentos de diseño originales están en [`docs/design/`](docs/design/). El proyecto conserva `src/shared`, `src/server` y `src/client` como base de Rojo. El Starter v0.1 queda como referencia de diseño.

**Sprint 2 (fase 1 «Core Loop») está integrado en `main`: hay un prototipo jugable de principio a fin, sin El Eco y sin progreso persistente.** El mapa A «Doble anillo» está integrado en `main` desde el [PR #12](https://github.com/Ssaidbl/The-last-Shift/pull/12) y sustituye al graybox inicial. La primera entrega de Sprint 3 (El Eco en un recinto de prueba aislado) está integrada desde el [PR #15](https://github.com/Ssaidbl/The-last-Shift/pull/15). La segunda entrega, en revisión en la rama `feature/s3-echo-vesper`, lleva El Eco a las expediciones de Complejo Vesper; sigue **apagado por defecto**.

Qué incluye:

- **Flujo de sesión autoritativo en servidor:** `WAITING → BRIEFING (30 s) → INSERTION → ACTIVE → EXTRACTION o FAILED → RESULTS → WAITING` (`GameStateService`, `MatchService`). Cualquier jugador puede iniciar desde el lobby; el servidor valida fase, número de jugadores (1–5), argumentos y frecuencia.
- **Contrato único de prototipo** (`vesper_prototype`), mostrado en el briefing sin selector.
- **Graybox de Complejo Vesper (mapa A «Doble anillo»)**, generado en código desde `src/server/Map/VesperLayout.luau`: las seis zonas del GDD y la sala de briefing, dos anillos que salen del acceso por puertas distintas, cobertura y tres ventanales. No requiere pasos manuales en Studio. Alcance y límites en `DECISIONS.md` («Map A»); pruebas en [`docs/playtests/MAPA_A.md`](docs/playtests/MAPA_A.md).
- **Los cinco objetivos modulares del GDD** (`ObjectiveService`); cada run selecciona tres sin repetir. Las interacciones llegan por `RequestInteract` y se validan en servidor.
- **Reparto aleatorio por expedición** (`Logic/ExpeditionPlan`): objetivos, candidatos de fusibles, paneles, cinta y muestra y orden de sensores salen de una semilla que el servidor registra. Solo usa candidatos que la comprobación del mapa aprobó; si no alcanzan para una expedición, la solicitud de inicio se rechaza.
- **El Eco en Complejo Vesper, apagado por defecto** (`EchoPresenceService`): aparece 20 s después de `ACTIVE` en un punto seguro al azar, patrulla los dos anillos, ve a través del cristal y oye las acciones de objetivo aceptadas. Un golpe deja al jugador caído 20 s; un compañero lo levanta con una pulsación sostenida de 3 s y en solitario hay una recuperación automática. Se activa con `EchoConfig.Vesper.Enabled` o, en una copia local de Studio, con el atributo `EchoVesper` de `Workspace`. Decisiones en `DECISIONS.md` («Sprint 3, second delivery»); pruebas en [`docs/playtests/SPRINT_3_VESPER.md`](docs/playtests/SPRINT_3_VESPER.md).
- **Sincronización inicial y respuesta privada:** el cliente solicita un snapshot tras suscribirse a `MissionStateChanged`, por si el evento inicial de `PlayerAdded` llega demasiado pronto. `InteractionFeedback` devuelve resultado y progreso solo al jugador que pidió la interacción.
- **Puerta de extracción autoritativa:** el volumen está bloqueado físicamente hasta `EXTRACTION`; el servidor exige que se entre en la zona ya abierta.
- **Fin del run:** extracción (gana el equipo si al menos un jugador se extrae), derrota por equipo incapacitado o tiempo agotado, informe y limpieza.
- **Entrada tardía y desconexiones:** quien entra durante la expedición la observa desde el lobby y juega la siguiente; quien se desconecta queda marcado y suelta lo que llevaba.
- **Interfaz de cliente** (`HudController`): lobby, briefing, objetivos, equipo, extracción, espectador e informe.

Por defecto no hay El Eco; tampoco hay inventario, recompensas, persistencia, tienda, matchmaking ni arte final. Las elecciones de implementación y los valores que el GDD no fija están en `DECISIONS.md` (Sprint 2); las pruebas ejecutadas, en [`docs/playtests/SPRINT_2.md`](docs/playtests/SPRINT_2.md).

Las decisiones aprobadas y las elecciones temporales de implementación están en [`docs/design/DECISIONS.md`](docs/design/DECISIONS.md). El GDD v1.2 (S0-05) lo llama `docs/DECISIONS.md`; la ruta canónica es `docs/design/DECISIONS.md` y no hay otro registro.

## Responsabilidades

- Claude Code: implementación principal.
- Codex con el plugin oficial para Claude Code: revisión independiente y de solo lectura, salvo delegación expresa del usuario.
- ChatGPT: arquitectura, planificación, decisiones de diseño y revisión de calidad.
- Usuario: dirección del producto y aprobación de merges a main y publicaciones.

## Inicio

1. El código vive en el repositorio privado `Ssaidbl/The-last-Shift`. En una instalación nueva, clónalo con `git clone https://github.com/Ssaidbl/The-last-Shift.git`; si ya tienes un checkout, comprueba con `git remote -v` que `origin` apunte a esa URL.
2. Consultar el GDD v1.2, la arquitectura y la revisión del Starter en `docs/design/`.
3. Instalar Foreman y las herramientas fijadas (ver *Herramientas*).
4. Compilar y revisar formato y lint (ver *Build, formato y lint*).
5. Trabajar en ramas feature/*, fix/*, docs/* o chore/* y abrir PR a main.
6. Pasar CI, checklist y revisión Codex. Para la revisión, ejecuta `git fetch origin` y luego `codex review --base origin/main` desde la raíz del repositorio, en tu rama de trabajo (en PowerShell con scripts bloqueados, usa `codex.cmd`). Es de solo lectura: no publica ni integra cambios. El usuario aprueba el merge y toda publicación a Roblox.

### Herramientas

`foreman.toml` fija Rojo 7.7.1, StyLua 2.6.0 y Selene 0.32.0, las mismas versiones que usa CI.

1. Instala Foreman (verificado con 1.7.0) desde https://github.com/Roblox/foreman/releases y deja `foreman` en el PATH.
2. Desde la raíz del repositorio, ejecuta `foreman install`. Las herramientas quedan en `%USERPROFILE%\.foreman\bin` en Windows (`~/.foreman/bin` en macOS/Linux); agrega esa carpeta al PATH y abre una terminal nueva.
3. Comprueba con `foreman list`, `rojo --version` (`Rojo 7.7.1`), `stylua --version` (`stylua 2.6.0`) y `selene --version` (`selene 0.32.0`).

### Build, formato y lint

Son los mismos pasos que `.github/workflows/ci.yml`. Desde la raíz del repositorio:

```text
rojo build default.project.json --output build.rbxlx
stylua --check src tests
selene src tests
```

Resultado esperado: `Built project to build.rbxlx`, `stylua --check` sin salida y `selene` con `0 errors`, `0 warnings` y `0 parse errors`. `build.rbxlx` está en `.gitignore`. Para corregir el formato, ejecuta `stylua src`.

### Sincronizar con Roblox Studio

1. Si el plugin de Rojo falta en Studio, ejecuta `rojo plugin install` y vuelve a abrir Studio.
2. Desde la raíz del repositorio, ejecuta `rojo serve default.project.json` y deja el proceso en ejecución.
3. Abre un lugar local de pruebas en modo edición, por ejemplo un **Baseplate** nuevo. En **Plugins → Rojo**, usa el host `localhost` y el puerto `34872`, y pulsa **Connect**.
4. Revisa la vista previa y pulsa **Accept** si corresponde al proyecto `THE_LAST_SHIFT`. Comprueba en Explorer que aparezcan `ReplicatedStorage.Shared` y `ReplicatedStorage.Remotes`, con un solo `Server` en `ServerScriptService` y un solo `Client` en `StarterPlayerScripts`.
5. Abre **Vista → Salida** y pulsa **F5** (Play simple). Para esta comprobación no hace falta el modo de servidor y varios clientes.
6. En Salida deben aparecer estas líneas, sin errores en rojo. Las de servidor y cliente pueden intercalarse y los milisegundos varían:

   ```text
   [THE_LAST_SHIFT][SERVER] Bootstrap started
   [THE_LAST_SHIFT][SERVER] [1/3] Shared modules loaded (party size 1-5)
   [THE_LAST_SHIFT][SERVER] [2/3] Verified 10 RemoteEvents in ReplicatedStorage.Remotes
   [THE_LAST_SHIFT][SERVER] [3/3] GameStateService (state WAITING), MapService and MatchService initialized
   [THE_LAST_SHIFT][SERVER] Bootstrap complete in N ms
   [THE_LAST_SHIFT][CLIENT] Bootstrap started
   [THE_LAST_SHIFT][CLIENT] [1/3] Shared modules loaded
   [THE_LAST_SHIFT][CLIENT] [2/3] Verified 10 RemoteEvents in ReplicatedStorage.Remotes
   [THE_LAST_SHIFT][CLIENT] [3/3] HudController, InteractionController and EchoCueController initialized
   [THE_LAST_SHIFT][CLIENT] Bootstrap complete in N ms
   ```

   Aparecerás en la sala de briefing con el botón **Iniciar expedición** (también **Y** en mando). Al pulsarlo, el servidor registra `Expedition <runId> entered BRIEFING` y cada cambio de fase posterior. Los prompts de interacción usan la tecla **E**, toque o mando.

   Si falta un módulo o un remote, aparece `[THE_LAST_SHIFT][SERVER] Bootstrap failed: …` o `[THE_LAST_SHIFT][CLIENT] Bootstrap failed: …` con el detalle. Los avisos de Studio sin el prefijo `[THE_LAST_SHIFT]` no vienen del proyecto.
7. Detén Play con **Shift+F5** o el botón de detener.
8. Al terminar, pulsa **Disconnect** en el panel de Rojo y detén `rojo serve` con Ctrl+C. Cierra Studio sin publicar: publicar en Roblox requiere aprobación expresa del usuario.

Si Studio agota el tiempo de espera con la configuración predeterminada en Windows, prueba `rojo serve default.project.json --address ::1` y vuelve a conectar a `localhost:34872`.

### Pruebas

- **Lógica:** `tests/MatchRules.spec.luau` valida la selección de objetivos, reglas, mapa y contrato de remotos en Studio; CI revisa su formato y lint. Tras sincronizar o abrir un `rojo build`, pega su contenido en la barra de comandos de Studio en modo edición; debe imprimir `[THE_LAST_SHIFT][TEST] MatchRules.spec PASS (79 checks)`. `tests/EchoRules.spec.luau` valida de la misma forma las reglas de decisión de El Eco y debe imprimir `EchoRules.spec PASS (82 checks)`, `tests/EchoSenses.spec.luau` sus sentidos y la validación de `RequestNoiseAction` (`EchoSenses.spec PASS (25 checks)`), y `tests/MonsterService.spec.luau` que una ruta pedida para un destino anterior no se use ni bloquee el estado nuevo y que la visión solo atraviese el cristal marcado (`MonsterService.spec PASS (27 checks)`; tarda unos segundos y necesita que no haya criatura activa); plan y resultados en [`docs/playtests/SPRINT_3.md`](docs/playtests/SPRINT_3.md). De la segunda entrega: `tests/ExpeditionPlan.spec.luau` (reparto con semilla, `PASS (23 checks)`) y `tests/EchoPlacement.spec.luau` (aparición, patrulla y reglas de los candidatos, `PASS (26 checks)`) en modo edición, y `tests/VesperGeometry.spec.luau` (espacio, rutas y cristal sobre el mapa construido, `PASS (11 checks)`), que se ejecuta en el servidor con Play en marcha; resultados en [`docs/playtests/SPRINT_3_VESPER.md`](docs/playtests/SPRINT_3_VESPER.md).
- **Juego y multijugador:** sigue [`docs/playtests/SPRINT_2.md`](docs/playtests/SPRINT_2.md), que también registra los resultados de la última ejecución. Usa **Prueba → Servidor y clientes** con 1, 2 y 5 clientes. Para acelerar las pruebas, puedes bajar los tiempos de `Shared.Config.GameConfig` solo en la copia local, sin guardarla.

## Conexiones

- Plugin oficial Codex para Claude Code: https://github.com/openai/codex-plugin-cc
- Plugin oficial Roblox Studio: https://github.com/Roblox/roblox-studio-agent-plugin
- Revisa [docs/WORKFLOW.md](docs/WORKFLOW.md), [docs/QUALITY_CHECKLIST.md](docs/QUALITY_CHECKLIST.md), [docs/SETUP_CHECKLIST.md](docs/SETUP_CHECKLIST.md) y [docs/design/DECISIONS.md](docs/design/DECISIONS.md).
