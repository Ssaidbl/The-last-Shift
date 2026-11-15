# Sprint de supervivencia: registro de pruebas

Plan, auditoría y decisiones: [`PLAN_SUPERVIVENCIA.md`](../design/PLAN_SUPERVIVENCIA.md). Cada hito anota aquí qué se ejecutó, sobre qué commit y qué queda pendiente. Copia local `work/survival_sprint_test.rbxlx`, construida desde la rama, sin guardar ni publicar; la copia del playtest del usuario no se toca. Nunca uses el lugar de producción.

**Qué es automatización.** Salvo que se diga otra cosa, los personajes los mueve un guion del servidor con teletransportes y las interacciones se envían con `RequestInteract` desde un script del cliente. Nadie jugó a mano. Los tiempos son del servidor.

## Cómo repetir

1. **Build, formato y lint:** los tres comandos de `README.md`.
2. **Suites en modo edición:** `MovementRules.spec PASS (16 checks)`, además de las de [`SPRINT_3_VESPER.md`](SPRINT_3_VESPER.md).
3. **El Eco activo:** atributo booleano `EchoVesper = true` en `Workspace` de la copia local.

## Auditoría (sobre `1e6e599`)

Está en el plan, sección 1, con la tabla de hipótesis y resultados. Resumen de lo ejecutado: dos expediciones en solitario con El Eco activo y un guion por hipótesis (control, salir de la vista, visión intermitente, esquina con un solo rayo, altura en el ataque, muerte sin criatura), y dos simulaciones con el módulo `EchoRules` del servidor (persecución sin ruta y objetivo del ataque).

## Hito 1 — Un solo responsable del movimiento

`MovementService` pasa a ser el único que escribe `Humanoid.WalkSpeed`; `ObjectiveService` y `MatchService` solo le dicen qué modificador aplica.

| Prueba | Resultado |
|---|---|
| `rojo build`, `stylua --check src tests`, `selene src tests` | Correctos |
| `MovementRules.spec` | `PASS (16 checks)`: sin modificadores, carga, caída con carga liberada en los dos órdenes, mismo modificador dos veces, quitar uno ausente, valores inválidos |
| Mutación: el modificador se acumula al ponerlo dos veces | La suite falla (3 de 16), como se espera |
| Demás suites | `MatchRules 79`, `EchoRules 82`, `EchoSenses 25`, `ExpeditionPlan 23`, `EchoPlacement 26`, `MonsterService 27`: `PASS` |
| Studio, un cliente, El Eco activo, semilla 10 | Lobby 16,0 → `ACTIVE` 16,0 → con la muestra 11,2 → tras depositarla 16,0 → caído 0,0 (y anclado) → recuperación automática 16,0 → muerte y reaparición 16,0 → tras la limpieza 16,0 |

**Pendiente de este hito:** la caída mientras se lleva la muestra solo la cubre la suite; en vivo la muestra ya estaba entregada cuando llegó el golpe. Se repetirá en el hito 2 junto con el sprint del portador, que es donde el usuario pidió probarlo.
