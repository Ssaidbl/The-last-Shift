# Estado de configuración

## Hecho en esta sesión

- [x] Inspeccionado el chat de referencia, el workspace y las conexiones disponibles.
- [x] Preservados work/ y outputs/; no se reemplazó contenido previo.
- [x] Preparados README, CLAUDE.md, AGENTS.md, Rojo mínimo, reglas de trabajo, checklist, CI y los issues iniciales.
- [x] Añadido e instalado el plugin oficial OpenAI Codex para Claude Code (codex@openai-codex 1.0.6); aparece habilitado.
- [x] Confirmado Claude Code 2.1.317 y Node.js 24 instalados.
- [x] Confirmado Roblox Studio instalado en Windows.

## Pendiente en tu equipo o cuenta

- [ ] En Claude Code, recargar plugins y ejecutar /codex:setup. Completar inicio de sesión de Codex si lo solicita; instalar no confirma autenticación.
- [ ] En Claude Code, abrir /plugin, buscar Roblox Studio e instalar el plugin oficial de Roblox.
- [ ] Abrir Roblox Studio, iniciar sesión y habilitar Assistant > Settings > MCP Servers > Enable Studio as MCP server. El servidor local no apareció en su ubicación estándar.
- [ ] Verificar la conexión con /mcp en Claude Code y pedir que liste las ventanas abiertas de Roblox Studio.
- [x] Verificadas las herramientas locales del Sprint 0: Foreman 1.7.0, Rojo 7.7.1, StyLua 2.6.0 y Selene 0.32.0.
- [x] Crear y verificar el repositorio privado Ssaidbl/The-last-Shift en GitHub.
- [ ] Conectar esta carpeta local con el repo y configurar protección de main: PR y CI obligatorios, sin force-push.
- [x] Crear en GitHub los issues iniciales #1–#4.
- [x] Importados GDD v1.2, arquitectura, decisiones y Codex Master Brief en docs/design/; se conservaron los originales.
- [x] Aprobado conservar el proyecto Rojo actual y consultar el Starter v0.1 como referencia.
- [x] Comparado el layout: el Starter usa src/ReplicatedStorage, src/ServerScriptService y src/StarterPlayer, mientras el armazón usa src/shared, src/server y src/client. No se mezclaron automáticamente.
- [x] Confirmado `default.project.json` como mapa ejecutable usado por el build de CI.
- [x] [CI #16](https://github.com/Ssaidbl/The-last-Shift/actions/runs/42922309269) pasó el build de Rojo, StyLua y Selene para el commit `3964414` del PR #6, después de la importación documental.
- [ ] Abrir el proyecto en Studio y completar una prueba manual.
- [ ] Revisar el PR #5 y aprobar su merge a main cuando estés conforme.

## Producción

Claude implementa. Codex revisa. ChatGPT apoya arquitectura, planificación y calidad. Tú apruebas merges a main y publicaciones. CI no publica a Roblox.
