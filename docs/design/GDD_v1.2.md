# THE LAST SHIFT — GDD v1.2

**Documento de referencia derivado de la versión Word.** Fecha: 6 de noviembre de 2026.

> Este archivo Markdown, junto con `ARCHITECTURE.md` y `DECISIONS.md`, es la fuente de verdad para Codex. El documento Word es la versión de lectura.

**EL TURNO NO TERMINA CUANDO AMANECE.**

Concepto comercial · GDD · Arquitectura técnica · Plan de producción

VERSIÓN 1.2  |  6 DE NOVIEMBRE DE 2026

Decisiones aprobadas: terror cinematográfico y psicológico · 1–5 jugadores · una criatura principal · progresión profunda

Este documento sustituye las propuestas preliminares anteriores.

## Cómo utilizar este documento

Este GDD es la fuente única de verdad para diseñar y construir THE LAST SHIFT. Codex debe consultarlo antes de implementar sistemas y no debe inventar características fuera del alcance aprobado. Cuando una decisión técnica o de diseño cambie, primero se actualiza este documento y después el código.

| Elemento | Decisión actual |
| --- | --- |
| Nombre | THE LAST SHIFT (título de trabajo; verificar disponibilidad antes de publicación). |
| Género | Terror psicológico cinematográfico, supervivencia y cooperación. |
| Jugadores | 1 a 5 por expedición; la experiencia debe ser viable en solitario. |
| Cámara | Primera persona como presentación principal; controles adaptados a PC, móvil y mando. |
| Gancho principal | El Eco interpreta señales y patrones del equipo durante la expedición; no conoce mágicamente la ubicación de todos. |
| Progresión | Niveles, créditos ganados, expedientes/evidencias, contratos, secretos y temporadas futuras. |
| Monetización | Cosméticos y personalización sin ventajas de supervivencia comprables. |
| Primera versión | Una instalación, una criatura, un conjunto de objetivos combinables y un ciclo completo de expedición. |

**REGLA DE PRODUCCIÓN**
> No ampliar contenido hasta que el ciclo básico sea divertido, estable y probado con jugadores reales. No construir temporadas, matchmaking multiserver ni una tienda extensa antes de validar la primera expedición.

## Índice de contenido

- 1–2. Visión comercial, público y diferenciación

- 3–4. Narrativa, instalación y estructura de expedición

- 5–6. Diseño del mapa y comportamiento de El Eco

- 7–8. Progresión, cooperación, interfaz y accesibilidad

- 9–10. Monetización, dirección artística, audio y rendimiento

- 11–12. Arquitectura técnica y estructura del repositorio

- 13–14. Seguridad, remotos, datos persistentes y contratos

- 15–16. Analítica, pruebas, roadmap y primer sprint

- 17–18. Riesgos, decisiones pendientes y referencias oficiales

## 1. Visión del producto y propuesta comercial

**HIGH CONCEPT**
> Un equipo de hasta cinco investigadores acepta un turno nocturno en una instalación clausurada. Deben recuperar pruebas y completar objetivos mientras una entidad aprende, dentro de esa expedición, cómo se mueve y se esconde el equipo.

THE LAST SHIFT busca ofrecer terror cooperativo de alta atmósfera con un motivo de progresión persistente. La promesa no es “más sustos”, sino una experiencia donde cada expedición produce historias emergentes, hallazgos y progreso que el jugador puede conservar.

### Pilares del producto

| Pilar | Promesa al jugador | Cómo se demuestra |
| --- | --- | --- |
| Terror con intención | La amenaza se siente presente incluso cuando no aparece. | Audio espacial, pistas ambientales, silencios, luces y señales legibles. |
| Criatura memorable | El Eco observa, investiga y presiona sin hacer trampas. | Máquina de estados, sensores y adaptación acotada por expedición. |
| Cooperación útil | Los jugadores se necesitan, pero cada uno conserva agencia. | Objetivos compartidos, rescate, comunicación por señales y reparto de tareas. |
| Progreso significativo | Cada sesión deja una huella permanente. | XP, rangos, evidencias, expedientes, contratos y cosméticos. |
| Rejugabilidad justa | Las partidas cambian sin volverse arbitrarias. | Variación de rutas, objetivos, pistas y eventos con reglas comprensibles. |

### Propuesta comercial

Posicionamiento: experiencia premium-feel de terror cooperativo dentro de Roblox, gratuita para entrar, fácil de entender en la primera partida y con profundidad para regresar. La diferenciación debe verse en tres elementos de marca: El Eco, el Archivo Negro y las expediciones con incidentes variables.

Hipótesis comercial a validar: una experiencia de terror con cooperación social y progresión persistente puede atraer tanto a jugadores que buscan una sesión intensa con amigos como a jugadores que disfrutan completar colecciones y objetivos. Esta hipótesis no garantiza descubrimiento, retención ni ingresos; debe validarse con pruebas y Creator Analytics.

## 2. Público, posicionamiento y diferenciación

### Público objetivo primario

- Jugadores de Roblox que disfrutan del terror, la exploración, la resolución de objetivos y las experiencias cooperativas.

- Grupos pequeños de amigos que quieren una experiencia compartida de 10–15 minutos por expedición.

- Jugadores coleccionistas que regresan para completar archivos, contratos, cosméticos y secretos.

### Qué aprendemos del género sin copiar

| Referencia de género | Lección que sí adoptamos | Lo que NO debemos copiar |
| --- | --- | --- |
| Terror por habitaciones / encuentros | Lectura rápida de amenazas y ritmo entre calma y tensión. | Secuencia de puertas o encuentros reconocible como una copia. |
| Supervivencia cooperativa y colección | Roles situacionales, objetivos comunes y desbloqueables deseables. | Personajes, criaturas, sistemas o interfaz distintivos de otro juego. |
| Horror atmosférico y narrativo | Audio, iluminación, misterio ambiental y encuentros impredecibles. | Diseños, mapas, historia, música o assets protegidos de terceros. |

**DIFERENCIADOR CENTRAL**
> El Eco no es un monstruo que corre hacia el jugador al detectarlo. Es una amenaza que reúne pistas, crea falsas certezas y cambia su presión según el comportamiento observado del equipo. Su “aprendizaje” es un sistema de reglas diseñado por nosotros y limitado a la partida actual.

### Principios de diseño comercial

- La primera experiencia debe ser clara y tensa antes de pedir al jugador que comprenda sistemas profundos.

- El progreso no debe exigir conexión diaria ni castigar pausas; evitar rachas punitivas.

- Las compras no deben vender más posibilidades de sobrevivir ni saltarse el diseño del juego.

- Las actualizaciones deben aportar nuevos incidentes, historias, objetivos o cosméticos, no sólo inflación de números.

## 3. Fantasía, narrativa y mundo

### Premisa

El jugador forma parte de una brigada de recuperación contratada para revisar instalaciones que fueron clausuradas después de un incidente no explicado. Los reportes oficiales son contradictorios. El trabajo parece rutinario: restaurar energía, recuperar registros y asegurar muestras. Durante el turno, los sistemas de megafonía empiezan a reproducir señales que nadie envió.

### La instalación inicial: Complejo Vesper

Complejo Vesper es un centro de observación y contención construido bajo una zona industrial aislada. Su identidad visual mezcla hormigón húmedo, acero pintado, cristales de observación, cableado expuesto, señalética de emergencia y zonas clínicas frías. Debe sentirse diseñado para uso humano y después abandonado con prisa.

| Zona | Función de juego | Lenguaje visual / sonoro |
| --- | --- | --- |
| Acceso de servicio | Tutorial contextual y primera decisión. | Luz industrial estable, zumbido eléctrico, señales de seguridad. |
| Vestíbulo de control | Orientación, panel de objetivos y rutas. | Monitores CRT/LCD envejecidos, ventilación, intercomunicador. |
| Archivo | Evidencias y documentos coleccionables. | Cajones metálicos, papel húmedo, audio muy cercano. |
| Laboratorio de observación | Objetivo de riesgo y línea visual larga. | Vidrio, luces frías, reflejos y siluetas ambiguas. |
| Mantenimiento | Rutas alternativas y suministro eléctrico. | Tuberías, vapor, golpes metálicos y pasillos estrechos. |
| Cámara de contención | Cierre de misión y gran set-piece. | Luz de emergencia, alarma contenida y presencia del Eco. |

### Narrativa por descubrimiento

- La historia principal se cuenta mediante expedientes, grabaciones, señalética, objetos y cambios de entorno.

- Cada expediente completo debe revelar una respuesta concreta y abrir una pregunta posterior.

- Los coleccionables deben ser legibles y breves; no bloquear el ritmo de supervivencia con textos extensos.

- Las grabaciones y voces serán material original o con licencia válida. No imitar voces reales de jugadores.

## 4. Experiencia de juego y estructura de expedición

### Formato de la partida

| Fase | Duración objetivo | Actividad |
| --- | --- | --- |
| Briefing | 30–60 s | Seleccionar contrato, leer condiciones y comprobar equipo. |
| Inserción | 1–2 min | Entrar, orientarse, activar primer sistema y aprender una señal del Eco. |
| Investigación | 5–8 min | Completar objetivos combinados, hallar pruebas y gestionar ruido/recursos. |
| Escalada | 1–3 min | La entidad aumenta presión; rutas seguras dejan de ser confiables. |
| Extracción | 1–2 min | Activar salida, reagruparse y decidir entre asegurar prueba adicional o escapar. |
| Informe | 30–60 s | Resumen, recompensas, progreso de contratos y expedientes. |

Duración total objetivo inicial: aproximadamente 10–15 minutos. Es una hipótesis de diseño para la primera versión y se ajustará con pruebas; no debe imponerse si los jugadores completan los objetivos demasiado rápido o si el ritmo se vuelve tedioso.

### Bucle principal

```text
WAITING / BRIEFING
      ↓
ENTRAR A COMPLEJO VESPER
      ↓
INVESTIGAR + COMPLETAR OBJETIVOS + ENCONTRAR EVIDENCIAS
      ↓
EL ECO INVESTIGA / ACECHA / PERSIGUE
      ↓
EXTRAERSE O SER RESCATADO / PERDER LA EXPEDICIÓN
      ↓
RECOMPENSAS + ARCHIVO NEGRO + CONTRATOS
      ↓
DESBLOQUEAR NUEVA INVESTIGACIÓN → REPETIR
```

### Objetivos de la primera versión

Crear cinco objetivos modulares y seleccionar tres por expedición. La combinación debe cambiar el orden, las rutas recomendadas y las zonas visitadas. Evitar que el objetivo sea simplemente recoger cinco llaves de forma repetitiva.

| Objetivo modular | Acción central | Riesgo / variación |
| --- | --- | --- |
| Restaurar suministro | Encontrar fusibles y activar dos paneles. | El ruido eléctrico revela una zona; paneles en ubicaciones variables. |
| Recuperar cinta de registro | Localizar y extraer una grabación. | La cinta puede estar en un cuarto con línea de visión peligrosa. |
| Calibrar sensores | Alinear tres sensores por secuencia. | La secuencia se comunica por pistas, no por prueba ciega. |
| Asegurar muestra | Localizar un contenedor y transportarlo. | El portador queda limitado o produce señales audibles. |
| Liberar extracción | Restaurar el mecanismo de salida. | Requiere cooperación y activa una fase de presión final. |

### Condiciones de victoria y derrota

Victoria: al menos un jugador se extrae; las pruebas opcionales extraídas dan una bonificación limitada. Derrota: equipo incapacitado o tiempo agotado; se conserva el progreso parcial elegible. El servidor determina el resultado y evita recompensas duplicadas mediante un runId único.

### Incapacitación y rescate (primera versión)

Decidido por el usuario el 13 de noviembre de 2026. Concreta el «sistema de incapacitación breve» de la sección 8; los tiempos son configurables y se ajustan con pruebas.

- Un ataque de El Eco que acierta no elimina: deja al jugador **caído** durante 20 segundos. Un jugador caído no se mueve, no interactúa, no se extrae, suelta lo que lleva (el objeto vuelve a su sitio) y deja de ser un objetivo para El Eco.

- Un compañero activo puede levantarlo con una interacción sostenida de 3 segundos junto a él. El servidor valida la fase, quién rescata y a quién, la distancia, la línea de visión, el tiempo sostenido y que los dos sigan siendo elegibles al terminar. El jugador levantado vuelve a estar activo en el mismo lugar.

- Si los 20 segundos se agotan sin rescate, el jugador queda incapacitado para el resto de la expedición y la observa desde el lobby, como ya ocurría al morir.

- En solitario (expedición con un solo miembro) no hay quien rescate: el jugador se levanta solo al cabo de los 20 segundos, una única vez por expedición. La segunda caída lo incapacita.

- La expedición no termina mientras quede un miembro activo, o un jugador en solitario caído con su recuperación disponible. Si no queda nadie activo y nadie puede levantarse, termina en ese momento sin esperar a que venzan los 20 segundos.

## 5. Diseño de la primera instalación

### Layout de alto nivel

La instalación se construye como un conjunto de zonas conectadas por rutas principales y rutas de servicio. La variación inicial se obtiene cambiando puntos de aparición de objetivos, bloqueos, eventos de luz y ubicación de evidencias. No generar geometría totalmente aleatoria en el MVP: complica navegación, iluminación, pruebas y rendimiento.

| Componente | Requisito de diseño |
| --- | --- |
| Ruta principal | Siempre debe existir una ruta legible entre briefing, objetivos y extracción. |
| Rutas alternativas | Al menos dos conexiones de servicio que permitan rodear o escapar de presión. |
| Puntos de cobertura | Esconderse debe requerir decisión y tiempo; no crear refugios invulnerables repetibles. |
| Líneas de visión | Alternar pasillos largos con interrupciones visuales; evitar embudos injustos. |
| Hitos visuales | Cada zona debe distinguirse por forma, señalética, iluminación y sonido. |
| Puntos de interacción | Todas las interacciones críticas tienen ubicación y distancia validadas en servidor. |

### Variación por expedición (primera versión)

Decidido por el usuario el 13 de noviembre de 2026. La geometría no cambia; cambia lo que hay que encontrar y por dónde ronda El Eco.

- El servidor decide al empezar cada expedición un reparto aleatorio: qué objetivos, en qué candidatos aparecen fusibles, paneles, cinta y muestra, y en qué orden van los sensores. Todo sale de una semilla, de modo que una expedición se puede reproducir en pruebas.

- Solo se usan candidatos comprobados sobre el mapa construido: sin nada que los ocupe y con ruta a pie desde la entrada. Se reparten entre zonas distintas siempre que se puede, y una expedición no repite el reparto completo de la anterior si existe otro válido.

- Los dispositivos que sirven de referencia no se mueven: el terminal y los sensores identificados, la esclusa de muestras y las palancas.

- El punto de aparición de El Eco y el orden de sus circuitos de patrulla también varían en cada expedición (sección 6).

### Movimiento, sprint y conductos (primera versión)

Encargo del usuario tras su playtest del 15 de noviembre de 2026; las tres decisiones marcadas las aprobó ese mismo día. Los valores son configurables y provisionales.

- **Sprint.** El jugador puede correr mientras tenga stamina. Correr gasta stamina; al agotarse hay que esperar a recuperar una parte antes de volver a correr. El servidor autoriza el sprint y lleva la stamina; el cliente adelanta la respuesta para que el control sea inmediato y muestra una barra, sonido de pasos y esfuerzo y efectos moderados, que se pueden reducir.

- **Correr hace ruido.** Los pasos de sprint los oye El Eco. El servidor los deduce del movimiento que él mismo confirma, con cadencia y alcance limitados, solo durante la expedición; el cliente nunca envía posiciones ni velocidades. Caminar no hace ruido. Es la estrategia que se ofrece al jugador: escapar deprisa o pasar desapercibido.

- **Muestra y sprint (aprobado).** Quien lleva la muestra puede correr. La penalización del 30 % se aplica igual al caminar y al correr.

- **Rejillas, conductos y pasos bajos (aprobado).** Se entra con un botón sobre la rejilla, por el contrato de interacción existente; el personaje adopta la postura baja de forma automática. Dentro, el jugador recorre el trayecto por su propio pie, puede retroceder y sale por cualquier boca. Dentro no se corre. Los conductos unen zonas reales de la instalación y ninguno permite rodear la compuerta de extracción.

- **El Eco y los conductos (aprobado).** El Eco no cabe y no entra. Puede golpear a un jugador que está en la boca, entrando o saliendo, si lo percibe y lo tiene a su alcance; la protección física empieza cuando el jugador ya está dentro. Nunca hay daño a través de una pared.

- **El refugio tiene riesgo.** Si El Eco ve u oye a alguien usar una boca, va a investigarla y puede recorrer una ruta real hasta una salida probable de ese conducto. No sabe por cuál sale el jugador: elige a partir de la boca observada y de las rutas válidas, con pesos que cambian con lo que ha visto en esa expedición, y lo señala.

### Diseño de tensión

- Tensión baja: ambiente, ruidos distantes y señales incompletas; no saturar con jumpscares.

- Tensión media: indicios cercanos, luces que cambian, puertas que se mueven y señales que pueden ser falsas.

- Tensión alta: persecución breve con rutas legibles, lectura de peligro y oportunidad de recuperación.

- Recuperación: un periodo de calma después del encuentro para que el susto conserve impacto.

### Reglas de justicia

- El jugador debe poder inferir por qué el Eco lo encontró: ruido, visión, rastro o error de decisión.

- No permitir que el enemigo aparezca frente al jugador sin señal previa ni posibilidad razonable de respuesta.

- La dificultad escala por decisiones y presión, no por reducir controles o falsear input del jugador.

## 6. Diseño de El Eco: comportamiento e inteligencia

**FANTASÍA DEL ENEMIGO**
> El Eco parece conocer la instalación mejor que el equipo. No ve a través de las paredes ni sabe dónde está todo el mundo: interpreta sonidos, rastros y observaciones parciales. Su presencia crea duda, pero sus reglas deben ser consistentes.

### Identidad visual

Silueta alta, delgada y asimétrica; movimiento contenido cuando acecha y abruptamente rápido durante una persecución. La cara no debe depender de gore: la identidad puede surgir de proporciones, postura, pausas antinaturales y una señal sonora reconocible. El modelo debe ser original y legible a distancia.

### Máquina de estados

| Estado | Comportamiento | Transición típica |
| --- | --- | --- |
| Dormant / Patrol | Recorre puntos de patrulla y escucha eventos. | Ruido o evidencia visual → Investigate. |
| Investigate | Se dirige a una ubicación sospechosa y examina el área. | Confirma pista → Stalk; pierde pista → Search. |
| Search | Busca en un área acotada alrededor de la última señal. | Encuentra jugador → Chase; agota búsqueda → Patrol. |
| Stalk | Mantiene distancia, observa y crea presión con señales. | Jugador se expone o hace ruido → Chase. |
| Chase | Persigue al objetivo con pathfinding y reglas de velocidad justas. | Pierde línea/rastro → Search; alcanza objetivo → Attack. |
| Attack | Ejecuta ataque con telegraph / ventana de reacción. | Resuelve ataque → Cooldown. |
| Cooldown | Se recupera y evita repetir ataque instantáneo. | Termina cooldown → Search / Patrol. |

### Sensores y memoria de expedición

- Vista: cono de visión y comprobación de línea de visión; no detección global del jugador.

- Oído: eventos de ruido emitidos por acciones del juego (correr, golpear, puerta, herramienta, objeto caído). El servidor obtiene la posición desde el personaje y el mundo.

- Última ubicación conocida: guardar posición y antigüedad de la pista, no una posición exacta eterna del jugador.

- Memoria de comportamiento: contadores acotados por expedición, como uso repetido de una zona de escondite o ruido frecuente. Modifican pesos de búsqueda, no revelan la ubicación del jugador.

- Señuelos: el Eco puede generar sonidos ambientales pregrabados (pasos, intercomunicador, golpe), nunca clonar voz real del jugador.

### El Eco en Complejo Vesper (primera versión)

Decidido por el usuario el 13 de noviembre de 2026. Alcance, patrulla y avisos son valores configurables de esta versión, no balance cerrado.

- **Aparición:** El Eco no existe durante el briefing ni la inserción. Aparece 20 segundos después de que la expedición entre en su fase activa, en una ubicación elegida al azar entre las seguras: lejos de todos los miembros activos, fuera de su vista, con espacio y con ruta hasta su patrulla, nunca en la sala de briefing ni en el acceso de servicio y nunca en un paso que sea el único entre dos partes del mapa. Si en ese momento ninguna ubicación es segura, espera y vuelve a evaluar un número limitado de veces; si sigue sin haberla, esa expedición transcurre sin criatura y el servidor lo registra. La posición de los jugadores solo se consulta para proteger esa aparición. Una vez activo, El Eco solo se desplaza andando: nunca se recoloca.

- **Patrulla:** recorre circuitos que cubren los dos anillos de la instalación. El orden y el sentido de los circuitos cambian en cada expedición.

- **Cristal:** El Eco ve a través de los paneles de cristal de la instalación, igual que los jugadores, y no puede atravesarlos. Los muros y los marcos opacos siguen ocultando.

- **Ruido:** en esta versión solo hacen ruido las acciones de objetivo que el servidor acepta (recoger, instalar un fusible, extraer la cinta, alinear un sensor, depositar la muestra, activar una palanca). El ruido nace en la posición validada de esa acción y su alcance es configurable por tipo. Correr, puertas, herramientas y objetos caídos quedan para más adelante.

- **Objetivos válidos:** solo los miembros activos de la expedición. Espectadores, caídos, incapacitados y extraídos no son objetivos.

- **Ataque:** conserva el aviso previo y su ventana para esquivar. Lo que hace un golpe que acierta está en la sección 4, «Incapacitación y rescate».

- **Ritmo:** presión y descanso. La espera inicial, el aviso antes del ataque, la recuperación obligatoria tras cada golpe y la vuelta a la patrulla dan al equipo periodos de calma entre encuentros (sección 5, «Diseño de tensión»).

### Adaptación justa

La adaptación debe tener límites y enfriamientos. Si el equipo repite un escondite, el Eco puede inspeccionar esa categoría de lugares con mayor probabilidad, pero no conocer automáticamente cuál jugador está dentro. Cada adaptación debe anunciarse con una pista audiovisual sutil para que el jugador aprenda la regla.

### Requisitos técnicos de IA

- La lógica de decisión y el estado del monstruo viven en el servidor. El cliente sólo presenta animaciones, audio, cámara y efectos.

- PathfindingService se recalcula por cambios relevantes, bloqueo o intervalo controlado; nunca en cada frame.

- Definir fallback cuando el path no exista: último nodo válido, punto alternativo o retorno a Search.

- Registrar telemetría de estado, causa de transición y duración para depurar casos injustos.

- Registrar telemetría del estado, causa de transición y duración; probar la IA primero en una sala aislada antes de integrarla al mapa completo.

## 7. Progresión: THE BLACK ARCHIVE

The Black Archive es el metajuego persistente. El jugador es un investigador que reúne pruebas sobre el Complejo Vesper y sus incidentes. El sistema debe crear objetivos de corto, medio y largo plazo sin exigir sesiones diarias obligatorias.

### Capas de progreso

| Sistema | Qué representa | Recompensas |
| --- | --- | --- |
| Nivel de investigador | Experiencia obtenida por expediciones y objetivos. | Títulos, marcos de perfil, cosméticos y desbloqueos de contratos. |
| Créditos de archivo | Moneda ganada jugando. | Cosméticos, gestos, acabados de linterna y elementos del hub. |
| Expedientes | Colecciones de documentos, cintas, fotos y muestras. | Fragmentos narrativos, insignias y recompensas por completar conjuntos. |
| Contratos | Retos diarios, semanales y permanentes. | XP, créditos y objetos cosméticos; siempre con progreso verificable. |
| Secretos | Hallazgos opcionales y rutas ocultas. | Insignias, títulos, expedientes raros y variantes de apariencia. |
| Temporadas | Arcos temporales de contenido. | Ruta gratuita y, más adelante, ruta premium principalmente cosmética. |

### Recompensa por expedición

- Participación elegible: recompensa base por completar acciones significativas, no por permanecer AFK.

- Objetivos: cada objetivo validado por servidor otorga XP y créditos configurables.

- Evidencias: el hallazgo se registra cuando el jugador interactúa válidamente con el objeto; los hitos de historia pueden requerir extracción para desbloquear la página completa.

- Cooperación: bonificación pequeña por rescates, reagrupación o acciones coordinadas; no premiar spam de interacciones.

- Extracción: bonificación por finalizar; la derrota conserva el progreso parcial elegible para evitar que todo el tiempo se sienta perdido.

### Contratos sugeridos

| Tipo | Ejemplo | Regla |
| --- | --- | --- |
| Diario | Registrar dos evidencias o completar un objetivo de energía. | Rotación diaria del servidor; no se pierde el progreso histórico por faltar. |
| Semanal | Extraer tres expediciones o rescatar a un compañero dos veces. | Ventana semanal amplia; progreso acumulativo. |
| Permanente | Completar el expediente del primer incidente. | Nunca caduca; sostiene el progreso de nuevos jugadores. |
| De escuadrón | Completar una expedición con 2–5 jugadores. | Recompensa por cooperación real, no sólo por estar en el mismo servidor. |

### Economía inicial y límites

- Usar una sola moneda ganada en juego para la primera versión: Créditos de Archivo.

- XP no se puede gastar; determina nivel y desbloqueos de rango.

- No vender créditos por Robux durante el primer lanzamiento; primero medir la economía orgánica.

- No vender curaciones, revivir, más velocidad, detección de monstruo ni ventajas de supervivencia.

- Toda recompensa se concede en servidor, se identifica por ID de expedición y es idempotente para prevenir duplicados.

### Temporadas

No incluir temporadas en el MVP. Antes de anunciar una temporada, debe existir capacidad real de producir contenido nuevo en fechas consistentes. La primera temporada debe añadir un pequeño arco narrativo, contratos, expedientes y cosméticos, no un calendario que obligue a conectarse todos los días.

## 8. Cooperación, interfaz y accesibilidad

### Cooperación

- Todos los jugadores pueden interactuar con los objetivos; algunos pasos pueden ser más rápidos o seguros cuando dos jugadores colaboran.

- Sistema de incapacitación breve en lugar de eliminación inmediata, con ventana de rescate por compañero.

- El jugador incapacitado puede observar y emitir señales limitadas; evitar información que revele injustamente la posición del Eco.

- El juego debe escalar la presión de forma configurable para 1, 2, 3, 4 y 5 jugadores.

### Interfaz esencial

| Pantalla | Información imprescindible |
| --- | --- |
| Briefing | Contrato activo, dificultad, equipo, botón iniciar y estado de jugadores. |
| HUD de expedición | Objetivo actual, estado del equipo, herramientas, indicadores de interacción y avisos diegéticos. |
| Inventario | Herramientas limitadas con iconografía clara; no abrir menús complejos durante persecución. |
| Archivo Negro | Nivel, créditos, expedientes, contratos y colección; navegación simple y legible. |
| Informe | Resultado, objetivos, evidencias, recompensas y progreso de contratos. |

### Accesibilidad y plataforma

- Controles para teclado/ratón, táctil y mando; evitar que una interacción crítica requiera una tecla exclusiva.

- Subtítulos para señales narrativas y audio importante; opción de reducir temblor de cámara y destellos intensos.

- Ofrecer indicadores visuales discretos para señales importantes que también llegan por audio; adaptar la UI a móvil y probar en dispositivos modestos.

## 9. Economía y monetización

### Principio

**FREE-TO-PLAY JUSTO**
> La expedición principal, el monstruo, los objetivos y el progreso básico deben estar disponibles sin pagar. La monetización inicial vende expresión e identidad, no poder ni menor dificultad.

| Producto | Modelo a evaluar | Condición |
| --- | --- | --- |
| Máscaras / uniformes | Game Pass o producto cosmético permanente según catálogo. | Sólo apariencia; sin hitbox, camuflaje funcional ni ventaja de detección. |
| Gestos / animaciones de lobby | Developer Product o bundle cosmético. | No interrumpen interacciones ni bloquean visión. |
| Acabados de linterna | Cosmético permanente. | No aumentar alcance, brillo funcional ni visibilidad. |
| Paquete de coleccionista | Bundle cosmético. | Mostrar claramente contenido y precio antes de comprar. |
| Temporada premium | Evaluar cuando exista cadencia de contenido. | Ruta gratuita siempre jugable; recompensas premium cosméticas. |

### Implementación comercial segura

- Game Passes para privilegios o artículos permanentes de una sola compra; Developer Products para compras repetibles.

- Las compras de Developer Products se procesan con ProcessReceipt y se registran de forma idempotente antes de conceder el beneficio.

- No diseñar cajas de recompensa pagadas aleatorias en el MVP.

- No implementar precios fijos globales sin revisar las herramientas actuales de precios regionales y reglas de Roblox.

- Registrar conversión y gasto sólo con las herramientas permitidas; medir por cohortes, no por suposiciones.

La monetización no comienza en el sprint inicial. Primero se valida que los jugadores quieren repetir la expedición y que la economía de créditos ganados tiene ritmo estable.

## 10. Dirección artística, audio y rendimiento

### Dirección visual

- Realismo estilizado compatible con Roblox: materiales creíbles, geometría limpia y siluetas legibles; no perseguir fotorrealismo costoso.

- Paleta base fría y desaturada; acentos cálidos sólo para señales importantes, emergencia o interacción.

- Iluminación cinematográfica con contraste, manteniendo rutas legibles; El Eco debe leerse por postura y movimiento incluso con poca luz, sin depender de efectos pesados.

### Diseño sonoro

- Audio posicional para pistas, pasos y actividad del Eco; capas ambientales separadas por zona.

- Cada sonido de amenaza debe tener intención: indicar aproximación, investigación, señuelo, persecución o retirada.

- No depender exclusivamente de sonidos fuertes o jumpscares; la ausencia de sonido también comunica.

- Utilizar audio propio, autorizado o del Creator Store con permisos válidos para la experiencia.

### Rendimiento

- Priorizar estabilidad en móvil; limitar luces dinámicas simultáneas, partículas, sombras y transparencias costosas.

- Usar StreamingEnabled cuando el tamaño del mapa lo justifique y verificar que objetivos/NPCs funcionen con streaming.

- No ejecutar loops de IA o pathfinding sin throttling; evitar conexiones duplicadas y tareas que no se cancelen al terminar la expedición.

- Medir con profiler y dispositivos de gama baja antes de añadir efectos visuales adicionales.

### Madurez y cumplimiento

El juego incluye miedo, tensión, criatura, persecuciones, respiración y sustos. Antes de publicar, completar el cuestionario vigente de Madurez y Cumplimiento con respuestas fieles al contenido final. Evitar gore realista para mantener una clasificación menos restrictiva cuando sea coherente con el diseño; no manipular la descripción para conseguir una etiqueta más baja.

## 11. Arquitectura técnica en Roblox

### Estrategia de despliegue

**DECISIÓN PARA EL MVP**
> Una sola Experience y un solo Place inicial. Cada servidor aloja una sesión independiente de 1 a 5 jugadores: Briefing → Expedición → Informe → nueva sesión. Evitar un lobby global y teletransporte entre servidores en la primera versión.

Esta decisión reduce infraestructura y tiempo de depuración. Cuando retención y demanda justifiquen la complejidad, se puede evolucionar a un Place de Hub y un Place de Expedición con servidores reservados, MemoryStore para coordinación temporal y TeleportService. Ese salto será una fase posterior, no un requisito del prototipo.

### Modelo de autoridad

| Capa | Responsabilidad | No debe hacer |
| --- | --- | --- |
| Servidor (ServerScriptService) | Estado de partida, IA del Eco, objetivos, inventario, recompensas, progreso, validación de compras y guardado. | Confiar en cantidades, ubicaciones o recompensas enviadas por el cliente. |
| Cliente (StarterPlayerScripts / StarterGui) | Cámara, controles, HUD, animaciones, efectos, sonido local y presentación. | Decidir daño, conceder moneda, desbloquear expedientes o alterar el estado autoritativo. |
| ReplicatedStorage | Contratos de remotos, configuraciones compartidas y módulos sin secretos. | Contener lógica sensible o claves privadas. |
| ServerStorage | Plantillas no visibles al cliente: mapas, NPC y assets de servidor. | Ser leído directamente por el cliente. |

### Servicios y uso previsto

| Servicio | Uso en THE LAST SHIFT | Momento |
| --- | --- | --- |
| DataStoreService | Perfil persistente, colección, XP, créditos, contratos y recibos. | MVP |
| MemoryStoreService | Cola de matchmaking o tickets temporales entre servidores. | Fase posterior |
| PathfindingService | Rutas de El Eco alrededor de obstáculos. | MVP |
| MarketplaceService | Game Passes y Developer Products; ProcessReceipt. | Tras validar MVP |
| CollectionService | Etiquetar objetivos, escondites, nodos de patrulla y zonas. | MVP |
| AnalyticsService / Creator Analytics | Eventos de embudo, sesiones, objetivos, retención y monetización. | MVP |
| TeleportService | Mover grupos a servidores reservados si el juego se divide en Hub/Expedition. | Fase posterior |

### Estados globales de partida

```text
WAITING -> BRIEFING -> INSERTION -> ACTIVE
ACTIVE -> EXTRACTION -> RESULTS
ACTIVE -> FAILED -> RESULTS
RESULTS -> WAITING / SERVER CLOSE
```

El GameStateService es la única autoridad que cambia el estado global. Los otros servicios consultan el estado y emiten solicitudes controladas. No crear varios scripts independientes que puedan iniciar o terminar una expedición al mismo tiempo.

## 12. Estructura de carpetas y responsabilidades

Usar Rojo para mantener código fuente en archivos y sincronizarlo con Roblox Studio. El proyecto debe ser modular, tipado cuando sea práctico y fácil de probar. Mantener arte y assets dentro de Roblox Studio/ServerStorage mientras el código vive en el repositorio.

La estructura completa del repositorio está definida en `ARCHITECTURE.md`. Separar Shared/Remotes, ServerScriptService/Services, ServerStorage (assets sólo de servidor), StarterPlayer/Controllers y tests. Crear módulos a medida que cada sprint los necesite; evitar carpetas llenas de scripts vacíos.

### Reglas de módulos

- Cada Service tiene una sola responsabilidad principal y una API pública pequeña.

- Bootstrap crea e inicializa servicios en orden definido; no depender del orden accidental de scripts.

- Configuración balanceable vive en Config, no duplicada en scripts.

- Evitar ModuleScripts con efectos secundarios al requerirse, salvo inicialización explícita.

- Documentar tipos de datos y contratos de funciones; usar --!strict donde sea razonable.

## 13. Seguridad, remotos y autoridad del servidor

El servidor es árbitro de toda acción que cambie estado compartido, economía, progreso, inventario o resultado. El cliente pide realizar una acción; el servidor valida si puede ocurrir.

### Contrato inicial de remotos

| Remote | Dirección | Payload mínimo | Validación del servidor |
| --- | --- | --- | --- |
| RequestStartExpedition | Cliente → servidor | Sin parámetros o contratoId permitido. | Estado WAITING, jugadores presentes, contrato válido, rate limit. |
| RequestInteract | Cliente → servidor | interactionId, actionId. | ID dentro de allowlist, distancia, línea de visión, estado vivo, cooldown y objetivo activo. |
| RequestUseItem | Cliente → servidor | itemId, targetId opcional. | Ítem en inventario, tipo permitido, rango, cooldown y estado de jugador. |
| RequestNoiseAction | Cliente → servidor | noiseType permitido. | Derivar posición del Character en servidor; no aceptar posición libre enviada por cliente. |
| RequestContractClaim | Cliente → servidor | contractId. | Contrato completado según datos de servidor y recompensa no reclamada. |
| MissionStateChanged | Servidor → clientes | Estado / resumen validado. | Sólo servidor publica cambio de estado. |
| MonsterCue | Servidor → clientes | cueId y parámetros visuales limitados. | No enviar estado interno completo ni permitir que el cliente controle al NPC. |

### Controles obligatorios

- Validar tipos, tamaño y estructura de cada payload; rechazar valores fuera de allowlist.

- Aplicar rate limit del lado servidor a cada acción que pueda ser abusada.

- Validar distancia y estado en servidor incluso cuando se use ProximityPrompt; no confiar sólo en MaxActivationDistance.

- No permitir que el cliente mande cantidades de XP, créditos, posiciones del enemigo ni resultados de objetivos.

- No permitir rutas arbitrarias, nombres de instancias ni ModuleScript IDs recibidos desde clientes.

- Usar UnreliableRemoteEvent sólo para efectos frecuentes no críticos; nunca para recompensas, compras o cambios de inventario.

- Registrar rechazos sospechosos con límites para no saturar logs ni exponer datos privados.

## 14. Datos persistentes y contratos

### Perfil persistente propuesto

```text
PlayerProfile = {
  schemaVersion = 1,
  level = 1,
  xp = 0,
  archiveCredits = 0,
  investigatorRank = "Recruit",
  ownedCosmetics = {},
  equippedCosmetics = {},
  evidenceDiscovered = {},
  dossierProgress = {},
  contracts = { daily = {}, weekly = {}, permanent = {} },
  stats = { expeditions = 0, extractions = 0, rescues = 0 },
  processedRunIds = {},
  processedPurchaseIds = {},
  lastDailyReset = 0,
  lastWeeklyReset = 0
}
```

Esquema conceptual; Codex debe definir límites, valores por defecto, validación, migración y versión antes de escribir datos reales. Mantener los registros dentro de límites de tamaño razonables. No guardar estado temporal de la expedición como perfil persistente.

### Política de guardado

- Un perfil por UserId bajo una clave estable, por ejemplo User_<UserId>; no usar nombre visible como clave.

- Cargar al unirse y mantener copia de trabajo en memoria del servidor; no escribir DataStore en cada objetivo o moneda.

- Usar UpdateAsync cuando la escritura dependa del valor existente o haya concurrencia; pcall, reintentos limitados y backoff con jitter para fallos transitorios.

- Implementar bloqueo de sesión / protección contra dos servidores modificando el mismo perfil a la vez.

- Guardar en checkpoints críticos, intervalo escalonado, PlayerRemoving y BindToClose; no asumir que PlayerRemoving siempre se ejecuta.

- Separar los almacenes de prueba y producción; no habilitar Studio API access contra datos live.

### Recompensas sin duplicación

Cada expedición tiene un runId único generado por el servidor. RewardService calcula resultado desde objetivos confirmados y guarda el recibo de la recompensa con una operación idempotente. Si un jugador se desconecta y reconecta o el servidor reintenta el guardado, la misma expedición no puede pagar dos veces.

### Temporizadores diarios y semanales

Usar timestamps y ventanas definidas por servidor, no el reloj local del cliente. La rotación debe tener tolerancia a reconexión y no borrar progreso ya reclamado. Mantener contratos permanentes para jugadores que regresan después de un descanso.

## 15. Analítica, pruebas y criterios de éxito

### Eventos mínimos

| Evento | Propiedades útiles | Pregunta que responde |
| --- | --- | --- |
| expedition_started | runId, partySize, contractId, difficulty. | ¿Cuántos equipos inician? |
| first_objective_completed | timeFromJoin, objectiveType. | ¿Entienden la primera tarea? |
| entity_first_seen | elapsedTime, encounterState. | ¿La criatura aparece con el ritmo correcto? |
| player_down / player_rescued | partySize, elapsedTime. | ¿La cooperación se usa y se entiende? |
| expedition_finished | outcome, duration, objectivesCompleted. | ¿Se termina la partida? |
| archive_progressed | evidenceId, dossierId. | ¿El progreso motiva exploración? |
| contract_completed | contractType, duration. | ¿Los contratos se sienten alcanzables? |
| reward_granted | rewardType, amount, runId. | ¿La economía recompensa correctamente? |
| shop_viewed / purchase_completed | productId, productType. | ¿Hay interés real en cosméticos? |

### Métricas que importan

- Adquisición y play-through: portada, título, descripción y miniaturas comunican con honestidad qué juego es.

- First-play bounce y tutorial completion: descubrir dónde abandonan los nuevos jugadores.

- Retención D1, D7 y D30: medir si los jugadores regresan, segmentado por cohortes y fuente de adquisición.

- Expediciones por usuario y por sesión: comprobar si el ciclo invita a repetir.

- Co-play / invitaciones: observar si los jugadores regresan con amigos.

- Conversión y gasto: revisar después de validar la experiencia central; nunca optimizar ingresos a costa de retención o confianza.

No fijar metas de retención o ingresos basadas en ejemplos de juegos exitosos ajenos. Primero crear una línea base propia y después definir experimentos con hipótesis, segmentos y un periodo de medición.

### Plan de pruebas

| Prueba | Qué comprobar | Criterio de salida |
| --- | --- | --- |
| Prueba de servidor local | Estados, interacción, objetivos y recompensa. | Sin errores críticos ni transiciones dobles. |
| Prueba multicliente | 1, 2 y 5 jugadores; altas/bajas y desconexiones. | Todos ven el mismo estado; sin duplicación ni bloqueo. |
| Prueba de IA | Pistas visuales/sonoras, búsqueda, persecución y fallback. | El Eco nunca teletransporta ni conoce ubicación sin pista. |
| Prueba de datos | Guardar, salir, reconectar, fallos y cierre de servidor. | Sin pérdida ni duplicación en escenarios de recuperación. |
| Prueba de dispositivo | PC, móvil táctil y mando; red lenta. | UI/control usable y rendimiento aceptable. |
| Prueba externa | 20–30 jugadores de prueba con observación y encuesta breve. | La mayoría entiende el objetivo inicial; registrar motivos de abandono y deseo de repetir. |

## 16. Roadmap y primer sprint técnico

El trabajo avanza por puertas de calidad. Cada fase termina con una build jugable y una prueba; no se inicia la siguiente sólo porque el código “compila”.

| Fase | Alcance | Entregable / puerta de calidad |
| --- | --- | --- |
| 0. Fundaciones | Repositorio, Rojo, estructura, convenciones y documentación. | Proyecto sincroniza; README permite arrancar desde cero. |
| 1. Core Loop | Estado de partida, briefing, interacción, objetivos y resultados. | Una expedición completa sin criatura y sin progreso persistente. |
| 2. El Eco | Sensores, estados, pathfinding, cues, ataque y cooldown. | La criatura investiga, acecha y persigue con reglas justas. |
| 3. The Black Archive | Perfil, XP, créditos, evidencias y contratos permanentes. | Progreso persiste y no duplica recompensas. |
| 4. Presentación | Cámara, HUD, audio, luces, animaciones y calidad móvil. | Primera experiencia coherente y legible. |
| 5. Beta cerrada | Pruebas, correcciones, analítica, clasificación y contenido. | Sin bugs críticos; resultados de prueba documentados. |
| 6. Lanzamiento inicial | Página de experiencia, icono, thumbnails, descripción y comunidad. | Publicación controlada y monitoreo de métricas. |
| 7. Escalamiento | Monetización cosmética, contenido adicional y posible hub separado. | Sólo si la retención y operación justifican complejidad. |

### Sprint 0 / primer sprint de Codex

| ID | Tarea | Aceptación |
| --- | --- | --- |
| S0-01 | Auditar entorno local, instalar/verificar Rojo y documentar versiones. | Codex informa qué existe, qué falta y no sobrescribe archivos sin revisar. |
| S0-02 | Crear default.project.json y estructura src. | Rojo sirve y sincroniza; no hay scripts duplicados. |
| S0-03 | Crear Shared Config/Types/Util y contratos de remotos vacíos. | Módulos requieren correctamente; tipos básicos definidos. |
| S0-04 | Crear Bootstrap del servidor y del cliente. | Logs de inicio claros; inicialización ordenada y sin errores. |
| S0-05 | Crear README y docs/DECISIONS.md. | Pasos reproducibles de instalación, sync y test. |
| S0-06 | Ejecutar prueba en Studio y registrar limitaciones. | Informe de prueba, archivos cambiados y pasos para verificar. |

### Prompt maestro para Codex

**Actúa como ingeniero senior de Roblox (Luau, Rojo, multiplayer e IA). Lee el GDD y la arquitectura: son la fuente de verdad.**
> Trabaja sólo en la tarea solicitada. Antes de editar, inspecciona el repo y presenta un plan breve. Haz cambios pequeños, modulares y tipados; verifica APIs y dependencias.
> El servidor controla estado, IA, interacciones, inventario, recompensas y perfiles. Valida cada remoto, aplica rate limits y nunca confíes en cantidades/resultados enviados por el cliente. Protege DataStore con UpdateAsync, sesión e idempotencia.
> Al terminar, ejecuta las pruebas disponibles y reporta archivos modificados, resultados reales, cómo probar en Studio, errores pendientes y criterios cumplidos/no cumplidos. Considera terminada la tarea sólo si el código está en la carpeta correcta, Rojo sincroniza, no hay errores de sintaxis o require, los remotos se validan en servidor, existe una prueba reproducible y no afirmas pruebas que no ejecutaste. No avances de fase sin autorización.

## 17. Riesgos y decisiones pendientes

| Riesgo | Impacto | Mitigación |
| --- | --- | --- |
| Alcance excesivo | No llegar a una expedición completa. | Una instalación y una criatura en MVP; posponer temporadas y multiserver. |
| IA injusta o impredecible | Jugadores sienten que el monstruo hace trampa. | Telemetría de causas, pistas legibles y adaptación acotada. |
| Progreso duplicado o perdido | Pérdida de confianza y reseñas negativas. | Perfil con bloqueo de sesión, UpdateAsync, runId e idempotencia. |
| Bajo rendimiento móvil | Abandono y mala experiencia. | Presupuesto de efectos, profiling y pruebas con móviles modestos. |
| Retención insuficiente | No hay base comercial sostenible. | Playtests, métricas por cohorte y iteración de primer ciclo. |
| Monetización prematura | Percepción pay-to-win o rechazo. | Lanzamiento sin tienda extensa; cosméticos después de validar valor. |
| Clasificación de contenido incorrecta | Restricción de público o incumplimiento. | Completar questionnaire con contenido final y revisar cambios de política. |
| Dependencia de assets externos | Assets retirados, sin permiso o problemas de autoría. | Assets propios o con permiso; mantener registro de licencias. |

### Decisiones cerradas

- Identidad: terror cinematográfico realista y psicológico.

- Multiplayer: cooperativo de 1 a 5 jugadores.

- Enemigo: una criatura principal extremadamente inteligente y memorable, El Eco.

- Progresión: niveles, colecciones, secretos, contratos y temporadas (temporadas posteriores al MVP).

- Nombre de sistema de progreso: The Black Archive / Archivo Negro.

- Primera instalación: Complejo Vesper.

### Decisiones que se validan con pruebas

- Duración real de expedición; dificultad; cantidad de objetivos por partida; tamaño y forma final del mapa.

- Curva de XP, frecuencia de créditos, objetivos diarios/semanales y ritmo de desbloqueo.

- Nivel de miedo apropiado y clasificación de madurez; opciones accesibles.

- Cuándo dividir el proyecto en Place de Hub y Place de Expedición.

- Qué cosméticos tienen valor suficiente para monetizar sin afectar el balance.

## 18. Referencias técnicas oficiales

Consultadas el 6 de noviembre de 2026. Las APIs, políticas y criterios de descubrimiento pueden cambiar; volver a comprobar la documentación antes de publicar o implementar monetización.

1. Discovery: Roblox Creator Hub — Discovery. Recomendaciones personalizadas y señales de engagement, retención, monetización y juego social. Abrir documentación

2. Seguridad cliente-servidor: Roblox Creator Hub — Securing the client-server boundary. Validación de remotos, permisos, rate limiting y protección de interacciones. Abrir documentación

3. Data stores: Roblox Creator Hub — Data stores. Persistencia de datos por jugador y diferencias con Memory Stores. Abrir documentación

4. Best practices para Data Stores: Roblox Creator Hub — Best practices for data stores. UpdateAsync, buffers, retry/backoff y organización de claves. Abrir documentación

5. Memory Stores: Roblox Creator Hub — Memory stores. Datos temporales compartidos entre servidores y colas. Abrir documentación

6. Pathfinding: Roblox Creator Hub — Pathfinding. Creación y visualización de rutas para NPCs. Abrir documentación

7. Monetization: Roblox Creator Hub — Monetization. Opciones de monetización y persistencia de compras. Abrir documentación

8. Passes: Roblox Creator Hub — Passes. Compras únicas para privilegios permanentes. Abrir documentación

9. Developer Products: Roblox Creator Hub — Developer Products. Compras repetibles y procesamiento mediante recibos. Abrir documentación

10. Madurez y cumplimiento: Roblox Creator Hub — Content maturity and compliance. Declaración de intensidad de miedo y clasificación. Abrir documentación

11. Audio assets: Roblox Creator Hub — Audio assets. Uso de audio propio o con permiso y privacidad de assets. Abrir documentación

12. Studio testing modes: Roblox Creator Hub — Studio testing modes. Pruebas multicliente, simulación de dispositivos y red. Abrir documentación

**CIERRE**
> THE LAST SHIFT se construirá por evidencia: una expedición divertida, una criatura justa y memorable, progreso persistente y pruebas con jugadores. La popularidad y los ingresos son objetivos comerciales, no resultados garantizados por este documento.
