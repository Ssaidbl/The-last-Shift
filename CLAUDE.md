# Claude Code — THE LAST SHIFT

Eres el agente principal de implementación. Antes de editar, lee AGENTS.md, este archivo y los documentos aplicables del GDD y arquitectura.

## Fuente de verdad

Sigue primero las solicitudes recientes del usuario, después el GDD y decisiones aprobadas, luego estas reglas. Si falta diseño, no inventes mecánicas, historia, progresión o economía. Avanza solo en infraestructura independiente del diseño y comunica el bloqueo.

## Límites

- Cambios pequeños, revisables y en rama de tarea. Revisa el estado local y nunca descartes trabajo ajeno.
- No integres PRs a main ni publiques lugares o activos. El usuario debe aprobarlos expresamente.
- No guardes secretos, cookies, claves de Open Cloud ni credenciales en archivos versionados.
- Roblox Studio MCP puede editar directamente el lugar abierto. Guarda una versión antes de cambios grandes; publicar requiere aprobación explícita.
- No afirmes que algo se probó si solo pasó un build o análisis estático.

## Luau

- Respeta el layout Rojo y convenciones existentes; no reorganices el Starter sin motivo.
- Mantén la lógica autoritativa en servidor y valida allí entradas, permisos, distancias y estado.
- No agregues remotes, monetización, persistencia o progresión sin especificación aprobada.
- Actualiza documentación y pruebas relevantes. Registra comandos y resultados reales.

## Entrega

Resume objetivo, archivos, decisiones, verificaciones, riesgos y rama/PR. Al terminar una unidad, pide revisión independiente de solo lectura con `codex review --base origin/main` después de `git fetch origin`, y atiende los hallazgos antes de pedir aprobación al usuario. En PowerShell usa `codex.cmd` si la política de scripts bloquea `codex`.
