# Issues iniciales (creados en GitHub)

La integración de GitHub no mostró repositorios accesibles y no ofrece crear repositorios. Crear estos issues al conectar el repo privado.

## Importar fuentes de diseño
Etiquetas: documentation, blocking. Incorporar el GDD v1.2 y Rojo Starter v0.1 originales sin cambios, comparar layout/dependencias/convenciones y registrar contradicciones. Aceptación: copias originales respaldadas, gaps listados y sin mecánicas inventadas. Bloqueado hasta localizar ambos archivos.

## #1 — Conectar el checkout local y proteger main
Etiquetas: infrastructure. Crear THE-LAST-SHIFT privado, conectar este checkout y proteger main con PR y CI requeridos; sin force-push ni publicación automática. Verificar visibilidad privada.

## #2 — Validar Rojo, formato y análisis estático en CI
Etiquetas: infrastructure, quality. Confirmar versiones y layout tras importar el Starter. Aceptación: build desde checkout, formato/análisis en CI; ningún despliegue a Roblox.

## Conectar Studio MCP
Etiquetas: integration, security. Configurar el plugin oficial de Roblox y probar lectura de la instancia de Studio de desarrollo. Guardar versión antes de editar; no publicar.
