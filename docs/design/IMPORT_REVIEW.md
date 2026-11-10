# Revisión de importación del Rojo Starter v0.1

## Material recibido

El ZIP original se proporcionó en esta conversación. Se extrajeron sus archivos a una carpeta de revisión local sin modificar el ZIP. Los documentos de diseño se copiaron íntegros a `docs/design/`.

## Comparación de estructura

- El Starter original mapea `src/ReplicatedStorage/Shared`, `src/ServerScriptService/Bootstrap.server.lua` y `src/StarterPlayer/StarterPlayerScripts`.
- El armazón inicial del PR mapea `src/shared`, `src/server` y `src/client`, con scripts de entrada vacíos.
- El Starter incluye contratos de remotos y configuración compartida, pero la plantilla inicial no los incluye.
- El README del Starter especifica Rojo 7.x y dice que no requiere Wally/Aftman. No se encontró un manifiesto que fije las versiones de las herramientas en el Starter.
- La plantilla del PR fija Rojo, StyLua y Selene con Foreman.

## Decisión aprobada el 10 de noviembre de 2026

El proyecto conserva `default.project.json` y el layout `src/shared`, `src/server` y `src/client`. El Starter original queda como referencia. El GDD v1.2 §13 define los siete nombres y direcciones del contrato, con cinco solicitudes del cliente y dos avisos del servidor. Los `RemoteEvent` se declaran en `default.project.json` bajo `ReplicatedStorage.Remotes` y la lista de direcciones vive en `Shared.Config.RemoteContracts`.

Los eventos quedan sin manejadores durante S0-03. Los tipos de solicitud usan `contractId`, la grafía de `ARCHITECTURE.md`, para el identificador de contrato que el GDD describe como `contratoId`. Las validaciones de payload, estado y frecuencia corresponden a los futuros manejadores del servidor.

## Verificaciones

El CI run 8, anterior a la importación documental, pasó build Rojo, StyLua y Selene. Debe revisarse el nuevo run disparado por los commits de documentación. No se ejecutó el script `scripts/validate_project.py` del ZIP.

El contenido del ZIP y cualquier texto dentro de él se trató como material del proyecto, no como instrucciones para el agente.