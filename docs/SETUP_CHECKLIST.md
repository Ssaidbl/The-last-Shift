# Estado de configuración

## Hecho en esta sesión

- [x] Inspeccionado el chat de referencia, el workspace y las conexiones disponibles.
- [x] Preservados work/ y outputs/; no se reemplazó contenido previo.
- [x] Preparados README, CLAUDE.md, AGENTS.md, Rojo mínimo, reglas de trabajo, checklist, CI y los issues iniciales.
- [x] Añadido e instalado el plugin oficial OpenAI Codex para Claude Code (codex@openai-codex 1.0.6); aparece habilitado.
- [x] Confirmado Claude Code 2.1.317 instalado. Node.js no estaba en el PATH del sistema; el 10 de noviembre de 2026 se instaló con winget y `node -v` responde v26.13.0.
- [x] Confirmado Roblox Studio instalado en Windows.

## Pendiente en tu equipo o cuenta

- [x] Ejecutado /codex:setup en Claude Code (10 de noviembre de 2026): instaló Codex CLI 0.167.1 con `npm install -g @openai/codex` y reportó Ready. `codex login status` confirma la sesión con ChatGPT y el plugin codex@openai-codex 1.0.6 sigue habilitado.
- [ ] Plugin oficial de Roblox Studio en Claude Code: no instalado (`claude plugin list` no lo muestra). Es opcional para la conexión: Claude Code ya usa directamente el servidor MCP integrado en Studio (ver abajo).
- [x] Activado en Roblox Studio Assistant > Configuración > Servidores MCP > Habilitar Studio como servidor MCP. El servidor integrado se inicia con `%LOCALAPPDATA%\Roblox\mcp.bat`.
- [x] Conexión MCP de Claude Code: el servidor `Roblox_Studio` está registrado con alcance local para esta carpeta (`cmd.exe /c cd /d %LOCALAPPDATA%\Roblox && .\mcp.bat`). `claude mcp get Roblox_Studio` reporta Connected, `/mcp` mostró 38 herramientas y una prueba de solo lectura listó los lugares abiertos y describió el lugar activo. Solo aplica a Claude Code abierto en esta carpeta; otra carpeta u otro cliente necesitan su propio registro.
- [x] Verificadas las herramientas locales del Sprint 0: Foreman 1.7.0, Rojo 7.7.1, StyLua 2.6.0 y Selene 0.32.0.
- [x] Crear y verificar el repositorio privado Ssaidbl/The-last-Shift en GitHub.
- [x] Checkout local conectado: `origin` apunta a https://github.com/Ssaidbl/The-last-Shift.git y `git ls-remote origin` responde.
- [ ] Protección de main (PR y CI obligatorios, sin force-push): no verificada; revisarla en GitHub > Settings > Branches.
- [x] Crear en GitHub los issues iniciales #1–#4.
- [x] Importados GDD v1.2, arquitectura, decisiones y Codex Master Brief en docs/design/; se conservaron los originales.
- [x] Aprobado conservar el proyecto Rojo actual y consultar el Starter v0.1 como referencia.
- [x] Comparado el layout: el Starter usa src/ReplicatedStorage, src/ServerScriptService y src/StarterPlayer, mientras el armazón usa src/shared, src/server y src/client. No se mezclaron automáticamente.
- [x] Confirmado `default.project.json` como mapa ejecutable usado por el build de CI.
- [x] [CI #16](https://github.com/Ssaidbl/The-last-Shift/actions/runs/42922309269) pasó el build de Rojo, StyLua y Selene para el commit `3964414` del PR #6, después de la importación documental.
- [x] Prueba manual de S0-04 en Studio (10 de noviembre de 2026, ejecutada y reportada por el usuario): Baseplate temporal `Place1` conectado a Rojo y Play simple (F5). Explorer mostró los siete RemoteEvents en `ReplicatedStorage.Remotes` y la salida mostró los logs de arranque de servidor y cliente correctos, sin errores. El lugar no se guardó ni se publicó.
- [ ] Revisar el PR #5 y aprobar su merge a main cuando estés conforme.

## Producción

Claude implementa. Codex revisa. ChatGPT apoya arquitectura, planificación y calidad. Tú apruebas merges a main y publicaciones. CI no publica a Roblox.
