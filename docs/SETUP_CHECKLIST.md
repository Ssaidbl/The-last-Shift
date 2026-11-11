# Estado de configuración

## Hecho en esta sesión

- [x] Inspeccionado el chat de referencia, el workspace y las conexiones disponibles.
- [x] Preservados work/ y outputs/; no se reemplazó contenido previo.
- [x] Preparados README, CLAUDE.md, AGENTS.md, Rojo mínimo, reglas de trabajo, checklist, CI y los issues iniciales.
- [x] Añadido e instalado el plugin oficial OpenAI Codex para Claude Code (codex@openai-codex 1.0.6); aparece habilitado.
- [x] Confirmado Claude Code 2.1.317 instalado. `node -v` responde v26.13.0.
- [x] Confirmado Roblox Studio instalado en Windows.

## Pendiente en tu equipo o cuenta

- [x] Ejecutado /codex:setup en Claude Code (10 de noviembre de 2026): instaló Codex CLI 0.167.1 con `npm install -g @openai/codex` y reportó Ready. `codex login status` confirma la sesión con ChatGPT y el plugin codex@openai-codex 1.0.6 sigue habilitado.
- [ ] Plugin oficial de Roblox Studio en Claude Code (`Roblox/roblox-studio-agent-plugin`): pendiente. `claude plugin list` muestra `codex@openai-codex` habilitado y `roblox-dev@synced` cargado (plugin comunitario de skills para Luau/Roblox), pero ningún plugin identificable como el oficial.
- [x] Activado en Roblox Studio Assistant > Configuración > Servidores MCP > Habilitar Studio como servidor MCP. El servidor integrado se inicia con `%LOCALAPPDATA%\Roblox\mcp.bat`.
- [x] Servidor `Roblox_Studio` registrado en Claude Code con alcance local para esta carpeta (`cmd.exe /c cd /d %LOCALAPPDATA%\Roblox && .\mcp.bat`).
- [ ] Conexión MCP de Claude Code con Studio y prueba `/mcp`: pendiente. El 10 de noviembre de 2026, con `Place1` abierto, `claude mcp get Roblox_Studio` devolvió `Status: Failed to connect` e `Issue: CONNECTION_CLOSED`; otro chequeo posterior respondió `Connected`, así que la conexión no es estable. Falta confirmar con `/mcp` en Claude Code.
- [x] Studio MCP conectado desde la sesión de ChatGPT/Codex (verificado por ChatGPT el 10 de noviembre de 2026). Es una conexión aparte de la de Claude Code.
- [x] Verificadas las herramientas locales del Sprint 0: Foreman 1.7.0, Rojo 7.7.1, StyLua 2.6.0 y Selene 0.32.0.
- [x] Crear y verificar el repositorio privado Ssaidbl/The-last-Shift en GitHub.
- [x] Checkout local conectado: `origin` apunta a https://github.com/Ssaidbl/The-last-Shift.git y `git ls-remote origin` responde.
- [ ] Protección de main: no hay regla clásica ni ruleset configurados (verificado en Settings > Branches y Rulesets). GitHub advierte que un ruleset no se aplicaría a este repositorio privado sin GitHub Team; las protecciones clásicas para repositorios privados requieren Pro, Team o Enterprise. [Documentación de ramas protegidas](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches).
- [x] Crear en GitHub los issues iniciales #1–#4.
- [x] Importados GDD v1.2, arquitectura, decisiones y Codex Master Brief en docs/design/; se conservaron los originales.
- [x] Aprobado conservar el proyecto Rojo actual y consultar el Starter v0.1 como referencia.
- [x] Comparado el layout: el Starter usa src/ReplicatedStorage, src/ServerScriptService y src/StarterPlayer, mientras el armazón usa src/shared, src/server y src/client. No se mezclaron automáticamente.
- [x] Confirmado `default.project.json` como mapa ejecutable usado por el build de CI.
- [x] [CI #16](https://github.com/Ssaidbl/The-last-Shift/actions/runs/42922309269) pasó el build de Rojo, StyLua y Selene para el commit `3964414` del PR #6, después de la importación documental.
- [x] Prueba manual de S0-04 en Studio (10 de noviembre de 2026, ejecutada en la sesión de ChatGPT/Codex mediante Studio MCP, revisando Output): Baseplate temporal `Place1` conectado a Rojo y Play simple. Los arranques de servidor y cliente terminaron y cada uno verificó los siete RemoteEvents de `ReplicatedStorage.Remotes`. También apareció el aviso de Studio `ContentId ... Asset type does not match requested type – Studio`, que no viene del proyecto. El lugar no se guardó ni se publicó.
- [x] PR #5–#7 revisados y fusionados a `main` el 11 de noviembre de 2026. Pasaron CI: PR #5 (run #15), PR #6 (run #17) y PR #7 (run #20); también pasó CI del merge de PR #7 en `main` (run #21).
- [ ] PR #8 (S0-05) permanece abierto en borrador y dirigido a `main`. Confirmar CI para su head actualizado antes de fusionar; luego revisar y aprobar el merge.

## Producción

Claude implementa. Codex revisa. ChatGPT apoya arquitectura, planificación y calidad. Tú apruebas merges a main y publicaciones. CI no publica a Roblox.
