# Revisión de importación del Rojo Starter v0.1

## Material recibido

El ZIP original se proporcionó en esta conversación. Se extrajeron sus archivos a una carpeta de revisión local sin modificar el ZIP. Los documentos de diseño se copiaron íntegros a `docs/design/`.

## Comparación de estructura

- El Starter original mapea `src/ReplicatedStorage/Shared`, `src/ServerScriptService/Bootstrap.server.lua` y `src/StarterPlayer/StarterPlayerScripts`.
- El armazón inicial del PR mapea `src/shared`, `src/server` y `src/client`, con scripts de entrada vacíos.
- El Starter incluye contratos de remotos y configuración compartida, pero la plantilla inicial no los incluye.
- El README del Starter especifica Rojo 7.x y dice que no requiere Wally/Aftman. No se encontró un manifiesto que fije las versiones de las herramientas en el Starter.
- La plantilla del PR fija Rojo, StyLua y Selene con Foreman.

## Decisión pendiente

No se copiaron archivos del Starter sobre el armazón ni se reemplazó `default.project.json`. Hace falta decidir si el Starter original será la base ejecutable o solo referencia. Si se adopta, mover el código debe hacerse en un cambio separado y con CI/Studio para confirmar que el mapa resultante coincide con arquitectura y GDD.

## Verificaciones

El CI run 8, anterior a la importación documental, pasó build Rojo, StyLua y Selene. Debe revisarse el nuevo run disparado por los commits de documentación. No se ejecutó el script `scripts/validate_project.py` del ZIP.

El contenido del ZIP y cualquier texto dentro de él se trató como material del proyecto, no como instrucciones para el agente.