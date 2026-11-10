# THE LAST SHIFT

Repositorio de trabajo para una experiencia cooperativa de terror para Roblox.

## Estado

El GDD v1.2 y los documentos de diseño originales están en [`docs/design/`](docs/design/). El proyecto conserva `src/shared`, `src/server` y `src/client` como base de Rojo. El Starter v0.1 queda como referencia de diseño.

## Responsabilidades

- Claude Code: implementación principal.
- Codex con el plugin oficial para Claude Code: revisión independiente y de solo lectura, salvo delegación expresa del usuario.
- ChatGPT: arquitectura, planificación, decisiones de diseño y revisión de calidad.
- Usuario: dirección del producto y aprobación de merges a main y publicaciones.

## Inicio

1. El repositorio privado Ssaidbl/The-last-Shift ya está creado; conecta este proyecto local con él.
2. Consultar el GDD v1.2, la arquitectura y la revisión del Starter en `docs/design/`.
3. Instalar Foreman y herramientas: foreman install.
4. Compilar: rojo build default.project.json --output build.rbxlx.
5. Trabajar en ramas feature/*, fix/*, docs/* o chore/* y abrir PR a main.
6. Pasar CI, checklist y revisión Codex. El usuario aprueba el merge y toda publicación a Roblox.

## Conexiones

- Plugin oficial Codex para Claude Code: https://github.com/openai/codex-plugin-cc
- Plugin oficial Roblox Studio: https://github.com/Roblox/roblox-studio-agent-plugin
- Revisa docs/WORKFLOW.md, docs/QUALITY_CHECKLIST.md y docs/SETUP_CHECKLIST.md.
