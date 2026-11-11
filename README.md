# THE LAST SHIFT

Repositorio de trabajo para una experiencia cooperativa de terror para Roblox.

## Estado

El GDD v1.2 y los documentos de diseño originales están en [`docs/design/`](docs/design/). El proyecto conserva `src/shared`, `src/server` y `src/client` como base de Rojo. El Starter v0.1 queda como referencia de diseño.

**El juego completó Sprint 0 (fundaciones), está en Sprint 2 y todavía no tiene loop jugable.** Solo existen la estructura Rojo, la configuración y los contratos compartidos, los siete `RemoteEvent` declarados en `default.project.json` y los arranques de servidor y cliente (S0-04). Sprint 1 añadió `GameStateService`, que inicia la sesión en `WAITING`. Sprint 2 añade `MatchService`: cualquier jugador puede enviar `RequestStartExpedition` sin contrato y, si el servidor lo valida, la sesión pasa a `BRIEFING` y se publica `MissionStateChanged`; todavía no hay interfaz ni nada que la haga avanzar después de `BRIEFING`. No hay mapa, objetivos, El Eco, interfaz, inventario ni progreso persistente: al pulsar Play solo aparecen los logs de arranque descritos abajo.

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
stylua --check src
selene src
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
   [THE_LAST_SHIFT][SERVER] [2/3] Verified 7 RemoteEvents in ReplicatedStorage.Remotes
   [THE_LAST_SHIFT][SERVER] [3/3] GameStateService (state WAITING) and MatchService initialized
   [THE_LAST_SHIFT][SERVER] Bootstrap complete in N ms
   [THE_LAST_SHIFT][CLIENT] Bootstrap started
   [THE_LAST_SHIFT][CLIENT] [1/3] Shared modules loaded
   [THE_LAST_SHIFT][CLIENT] [2/3] Verified 7 RemoteEvents in ReplicatedStorage.Remotes
   [THE_LAST_SHIFT][CLIENT] [3/3] No controllers registered in Sprint 0
   [THE_LAST_SHIFT][CLIENT] Bootstrap complete in N ms
   ```

   Si falta un módulo o un remote, aparece `[THE_LAST_SHIFT][SERVER] Bootstrap failed: …` o `[THE_LAST_SHIFT][CLIENT] Bootstrap failed: …` con el detalle. Los avisos de Studio sin el prefijo `[THE_LAST_SHIFT]` no vienen del proyecto.
7. Detén Play con **Shift+F5** o el botón de detener.
8. Al terminar, pulsa **Disconnect** en el panel de Rojo y detén `rojo serve` con Ctrl+C. Cierra Studio sin publicar: publicar en Roblox requiere aprobación expresa del usuario.

Si Studio agota el tiempo de espera con la configuración predeterminada en Windows, prueba `rojo serve default.project.json --address ::1` y vuelve a conectar a `localhost:34872`.

## Conexiones

- Plugin oficial Codex para Claude Code: https://github.com/openai/codex-plugin-cc
- Plugin oficial Roblox Studio: https://github.com/Roblox/roblox-studio-agent-plugin
- Revisa [docs/WORKFLOW.md](docs/WORKFLOW.md), [docs/QUALITY_CHECKLIST.md](docs/QUALITY_CHECKLIST.md), [docs/SETUP_CHECKLIST.md](docs/SETUP_CHECKLIST.md) y [docs/design/DECISIONS.md](docs/design/DECISIONS.md).
