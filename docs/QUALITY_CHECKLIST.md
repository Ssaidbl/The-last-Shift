# Lista de calidad

## Antes de editar
- [ ] Leí GDD, arquitectura e issue vigentes.
- [ ] Confirmé rama y cambios locales existentes.
- [ ] Criterios de aceptación definidos.
- [ ] Respaldo del lugar de Studio disponible si aplica.

## Revisión
- [ ] Diff limitado al issue.
- [ ] Servidor valida acciones que alteran estado; casos de salida/desconexión tratados.
- [ ] Sin remotes, monetización, persistencia o dependencias no aprobadas.
- [ ] Documentación actualizada; sin credenciales.
- [ ] Revisión Codex hecha y hallazgos resueltos o explicados.

## Automatización
- [ ] rojo build default.project.json --output build.rbxlx pasa.
- [ ] StyLua y Selene pasan en Luau modificado.
- [ ] GitHub Actions pasa en el PR.

## Roblox Studio, cuando aplique
- [ ] Play local y consola revisados.
- [ ] Dos o más jugadores probados si afecta red/servidor.
- [ ] Controles/dispositivos afectados revisados.
- [ ] Límites y desconexiones probados; resultados anotados.

## Producción
- [ ] Usuario aprobó el PR antes del merge.
- [ ] Usuario aprobó expresamente publicar lugar o activos.
