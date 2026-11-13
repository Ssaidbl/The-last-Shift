# Mapa A «Doble anillo»: pruebas

Guía para repetir las pruebas del mapa y registro de la última ejecución. Alcance y decisiones: [`DECISIONS.md`](../design/DECISIONS.md), sección «Map A». Nunca uses el lugar de producción: genera una copia local en `work/` (está en `.gitignore`), ábrela en Studio y no la publiques.

## Cómo repetirlas

1. **Build, formato y lint:** los tres comandos de `README.md`.
2. **Datos:** en modo edición, pega `tests/MatchRules.spec.luau` en la barra de comandos. Resultado esperado: `MatchRules.spec PASS (46 checks)`.
3. **Construcción:** pulsa Play y comprueba en el servidor que `Workspace.VesperComplex` tiene 234 piezas (sin contar las anclas `Label`): 39 suelos, 154 muros, 3 vidrios, 34 coberturas, la losa `Ceiling`, `LobbySpawn`, `ExitZone` y `ExitGate`.
4. **Recorrido:** camina los dos anillos y la espina, y busca cada candidato de la tabla de casos.
5. **Servidor y clientes** con 1, 2 y 5 clientes, como en [`SPRINT_2.md`](SPRINT_2.md).

## Casos

| # | Caso | Esperado |
|---|---|---|
| 1 | Datos del mapa | `MatchRules.spec` pasa: extremos de pasillo en puertas, puntos sobre suelo y fuera de cobertura, anclajes fijos en su zona, un rótulo por zona |
| 2 | Construcción | 234 piezas, ninguna pareja coincidente (los bordes compartidos se construyen una sola vez) |
| 3 | Alcance a pie | Desde la inserción hay ruta a los 25 candidatos de objetivo |
| 4 | Compuerta | Con la compuerta cerrada no hay ruta a la zona de salida; abierta, sí |
| 5 | Línea de visión | Cada candidato se puede ver desde varias posiciones a 7 studs |
| 6 | Inicio de expedición | `BRIEFING → INSERTION → ACTIVE`; el grupo aparece en el acceso mirando al norte y los objetos aparecen en candidatos, sin tocar muros ni cobertura |
| 7 | Cada uno de los cinco objetivos, completado a mano | Se completa con las interacciones de Sprint 2 en los puntos nuevos |
| 8 | Extracción | Al completar los objetivos se abre la compuerta y la zona de 60 studs extrae |
| 9 | Vidrio | Se ve a través; no se cruza ni se interactúa a través de él |
| 10 | Losa invisible | No se puede subir a muros ni cobertura; la cámara no se comporta de forma extraña bajo ella |
| 11 | 2 y 5 clientes | Mismo estado para todos; caben por los pasillos de 8 studs |
| 12 | Móvil | Rendimiento aceptable con 234 piezas y 3 vidrios |

## Última ejecución

12 de noviembre de 2026, rama `feature/vesper-map-a`, Roblox Studio con un cliente (Play simple), sobre una copia local construida con Rojo 7.7.1. Los casos 1 a 6 se ejecutaron con scripts desde el MCP de Studio; no los recorrió una persona.

| Caso | Resultado |
|---|---|
| Build, `stylua --check src tests`, `selene src tests` | Correcto: `Built project`, sin salida, 0 errores y 0 avisos |
| 1 | Correcto: `PASS (46 checks)` |
| 2 | Correcto: 234 piezas (39 suelos, 154 muros, 3 vidrios, 34 coberturas, 4 únicas), 0 coincidentes; límites X ±160.5 y Z de −326.5 a 125.5 |
| 3 | Correcto: `PathfindingService` encuentra ruta a 25 de 25 candidatos con radio de agente 2 y también con radio 3 |
| 4 | Correcto: `NoPath` con la compuerta cerrada; ruta de 14 studs al desactivar su colisión |
| 5 | Correcto: el candidato con menos accesos tiene 5 posiciones con línea de visión libre |
| 6 | Correcto: el servidor registró `BRIEFING`, `INSERTION` y `ACTIVE`; el jugador apareció en (−8, 3, −2) mirando a −Z; los diez objetos del run (sensores, fusibles, paneles, muestra, terminal y esclusa) aparecieron en sus candidatos sin solaparse con muros ni cobertura |
| 7 a 12 | **Sin ejecutar.** Necesitan a una persona: las interacciones usan pulsación sostenida, que no se puede simular desde un script |

**Revisión independiente.** `codex review --base origin/main` devolvió un hallazgo: que la losa invisible no cubría la sala de briefing. Se comprobó en Studio y no se reproduce: la losa mide 321×452 studs, llega de Z = −326.5 a 125.5, y un rayo hacia arriba desde el punto de aparición del lobby y desde sus dos esquinas la encuentra a Y = 12. No se cambió código.

Bootstrap del servidor y del cliente sin errores. En la Salida apareció tres veces `ContentId: rbxassetid://203785492 failed`, sin el prefijo `[THE_LAST_SHIFT]`; no se investigó si ya ocurría antes de este cambio.
