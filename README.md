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

### Sincronizar con Roblox Studio

1. Si el plugin de Rojo falta en Studio, ejecuta `rojo plugin install` y vuelve a abrir Studio.
2. Desde la raíz del repositorio, ejecuta `rojo serve default.project.json` y deja el proceso en ejecución.
3. Abre el lugar local de trabajo en modo edición. En **Plugins → Rojo**, usa el host `localhost` y el puerto `34872`, y pulsa **Connect**.
4. Revisa la vista previa y pulsa **Accept** si corresponde al proyecto `THE_LAST_SHIFT`. Comprueba en Explorer que aparezcan `ReplicatedStorage.Shared` y `ReplicatedStorage.Remotes`, con un solo `Server` en `ServerScriptService` y un solo `Client` en `StarterPlayerScripts`.
5. Al terminar, pulsa **Disconnect** y detén `rojo serve` con Ctrl+C.

Si Studio agota el tiempo de espera con la configuración predeterminada en Windows, prueba `rojo serve default.project.json --address ::1` y vuelve a conectar a `localhost:34872`.

## Conexiones

- Plugin oficial Codex para Claude Code: https://github.com/openai/codex-plugin-cc
- Plugin oficial Roblox Studio: https://github.com/Roblox/roblox-studio-agent-plugin
- Revisa docs/WORKFLOW.md, docs/QUALITY_CHECKLIST.md y docs/SETUP_CHECKLIST.md.
