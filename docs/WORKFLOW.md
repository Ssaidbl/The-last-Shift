# Flujo, ramas y recuperación

El repositorio privado de GitHub es la fuente central; conecta y usa el checkout local. Los commits y PRs conservan historia revisable; mantén respaldos/exportaciones aparte de los archivos binarios de Studio.

## Ramas

- main: estable, cambios mediante PR aprobado.
- feature/<tema>, fix/<tema>, docs/<tema>, chore/<tema>: ramas de tarea.
- Una tarea por rama. No reescribir historia compartida ni forzar main.

## PR

Describe qué cambia, por qué, pruebas ejecutadas y resultados, capturas relevantes, riesgos y reversión. CI debe pasar. Claude implementa y Codex revisa. El usuario inspecciona y aprueba el merge a main.

## Roblox Studio

El MCP integrado controla el lugar abierto y puede editarlo directamente. Guarda/exporta una copia antes de cambios sustanciales. Sincroniza con Rojo de forma deliberada. CI solo valida; no despliega. Publicar requiere aprobación del usuario.

## Recuperación

Revisa git status antes de cada tarea. Commitea cada unidad en su rama y guarda copia del lugar antes de cambios de Studio. Para revertir código integrado, usa un PR de reversión, nunca un reset forzado de main.
