# Reglas compartidas para agentes

## Antes de editar

- Lee README.md, CLAUDE.md y los documentos del issue.
- Revisa git status, cambios previos y rama. No sobrescribas ni descartes trabajo existente.
- Usa el GDD y decisiones aprobadas. Si faltan o chocan, solicita definición antes de alterar comportamiento jugable.

## Seguridad y producción

- No integres cambios a main ni publiques a Roblox: el usuario aprueba ambos.
- No añadas secretos, dependencias o servicios externos sin necesidad y justificación.
- No reemplaces lugares, modelos, documentos ni configuración sin respaldo revisable.
- Studio MCP puede modificar el lugar activo; guarda copia antes de cambios sustanciales.

## Calidad

- Ejecuta las verificaciones configuradas de build, formato y análisis estático.
- Para cambios de juego, prueba en Studio, revisa consola y multiplayer cuando aplique; registra qué se ejecutó.
- Pide revisión independiente con `codex review --base origin/main` y resuelve hallazgos. Antes, ejecuta `git fetch origin`; en PowerShell usa `codex.cmd` si la política de scripts bloquea `codex`.

## Convenciones

Ramas: feature/<tema>, fix/<tema>, docs/<tema>, chore/<tema>. Cada PR describe objetivo, pruebas reales, riesgos y reversión. CI nunca publica a Roblox.
