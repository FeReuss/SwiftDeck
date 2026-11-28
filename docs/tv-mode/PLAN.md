# SwiftDeck Frontend (Modo TV) — plan de acción

**SwiftDeck Frontend** (nombre corto **SwiftDeck**) es el fork de Arcane (upstream `Bium23/NxLibrary`) que lo convierte en un **front-end completo de macOS manejado 100 % con mando**. No puede sustituir el shell de macOS, así que se dibuja **encima**: su ventana ocupa la pantalla sin Dock ni barra de menús, y sobre las apps que abre pinta una barra de estado en la franja del menú, sus herramientas y su propio cursor.

**Identidad.** La app se llama SwiftDeck (`AppIdentity.name`; `fullName` = "SwiftDeck Frontend") y la copia de desarrollo `~/Applications/SwiftDeck Dev.app`. Los bundle IDs (`local.nxlibrary*`) y las carpetas de datos (`Application Support/NXLibrary*`) se conservan porque eligen el perfil de datos. El actualizador está apagado (`AppUpdate.defaultRepository = nil`) para que nunca instale el Arcane original encima. Los nombres internos que quedan (temas "Arcane", nivel de logros "Arcano", el botón para apoyar al autor original) son del upstream y se mantienen a propósito.

Este documento es el plan vivo. El estado de cada pieza y lo que falta validar está en [HANDOFF.md](HANDOFF.md). Nada está "hecho" hasta que el maintainer lo prueba (regla de `AGENTS.md`).

## 1. Pedidos

Primera ronda (23 nov 2026):

| # | Pedido | Hito |
|---|---|---|
| 1 | Todas las apps del sistema soportadas | M1 |
| 2 | Abrir una app sin bordes ocupando el espacio de la ventana del proyecto | M1 → M8 (ahora toda la pantalla) |
| 3 | Abrir por defecto a pantalla completa, sin Dock ni barra de menús | M1 |
| 4 | Modo navegación: cursor grande y teclado en pantalla; selección tipo Zelda; scroll con stick derecho; formularios y enlaces con el izquierdo | M2–M4, M8 |
| 5 | Accesibilidad detecta campos de texto y levanta el teclado | M3 |
| 6 | △ / Y / X (Nintendo): atrás universal; mantener = cerrar app | M1, M8, M10 (3 s) |
| 7 | Juegos a pantalla completa; apps normales enmarcadas | M1 |
| 8 | "Spotlight" dentro de la app | M5 |
| 9 | Seleccionar, copiar, cortar y pegar | M5 |
| 10 | Detección del mando o elección del layout | ya existía (Ajustes → Navegación → Nombres de botones) |
| 11 | Inicio tipo Google TV: Recientes, Juegos, Apps + Todas las apps | M1 |
| 12 | Multiventana: dos apps, horizontal o vertical | M6 |
| 13 | DualSense: trackpad = cursor sin herramientas, clic = clic izquierdo; otros mandos: clics con botones | M2 |
| 14 | Filosofía de botones unificada | §3, código en `DesktopControls` |

Segunda ronda (24 nov 2026, tras la primera prueba del maintainer):

| # | Pedido | Respuesta |
|---|---|---|
| 15 | El Dock se cuela sobre las apps | `DockAutohide`: ocultación automática del Dock de macOS mientras SwiftDeck corre, devuelta al salir; un marcador la repara tras un cierre inesperado. Ajuste "Ocultar el Dock". |
| 16 | Trackpad DualSense demasiado sensible | `TouchpadSensitivity` (5 niveles; Normal es la mitad que antes) y un anclaje que suma deslizamientos lentos y filtra el ruido. |
| 17 | Vibración en la navegación | `ControllerHaptics`: pulso suave al moverse, más firme al elegir, en toda la app (colgado de los sonidos de navegación) y sobre las apps. Solo con el mando en uso. Ajustes → Mandos → Vibración. |
| 18 | L1/R1 = clics en modo cursor; menú en vez de rueda | L1/R1 = clic izquierdo/derecho con el cursor. Las ruedas pasan a **tiras** tipo selección rápida de Zelda (`DesktopStripView`): herramientas (Menú), edición (RT), menú rápido (Home). |
| 19 | Rebrand a SwiftDeck Frontend | Ver "Identidad". |
| 20 | Pistas de botones poco visibles | Placa oscura difuminada bajo cada grupo de pistas (`HintPlate` en `SeleneHintsBar`) en todas las pantallas; sobre apps aparecen unos segundos y se apartan. |
| 21 | Las apps a pantalla completa (juegos) no se podían cerrar | **Home** abre el menú rápido también sobre juegos: apps abiertas, inicio y cerrar (con segunda A). Home mantenido = inicio. |
| 22 | Alternador tipo Alt-Tab | El menú rápido ordena las apps como ⌘⇥ y abre en la anterior: Home + A vuelve a la app de antes. También "Cambiar de app" en las herramientas. |
| 23 | Ficha antes de abrir | Juegos: su página de Spotlight (capturas, descripción, portada; B vuelve al inicio). Apps: `AppDetailView` con desarrollador, versión, tamaño, última apertura, categoría, valoración, descripción y capturas de la Mac App Store si la app está allí; Abrir / Fijar / Desinstalar (a la Papelera, con confirmación). |
| 24 | Chrome: el foco no entraba en la página | `AXEnhancedUserInterface` en navegadores Chromium y lectura de la página antes que de la barra; el foco empieza en la página. Se apaga mientras se coloca la ventana. |
| 25 | Esquinas redondeadas; que la app cubra la pantalla | El área de la app es toda la pantalla menos la franja de la barra de menús (tapada por la barra de estado de SwiftDeck); las esquinas de la ventana se cubren con cuñas negras. |
| 26 | Atrás mantenido 5 s para cerrar | `DesktopInputMachine.holdThreshold(for: .back)` = 5 s; soltar a medias no hace nada. |
| 27 | Ocultar el cursor de macOS | `SystemCursor` lo oculta mientras el mando maneja una app; SwiftDeck dibuja su cursor grande (`LargePointerView`). Un ratón real lo devuelve 3 s. |

Tercera ronda (24 nov 2026, tras la segunda prueba del maintainer):

| # | Pedido | Respuesta |
|---|---|---|
| 28 | Al dividir pantalla, el lanzador ocupaba toda la pantalla y no se podía enfocar para elegir la segunda app | El selector ya no pasa por la ventana de SwiftDeck: la app actual va a su mitad al momento y la otra mitad muestra una cuadrícula de apps (`SplitPickerView`, capa `.picker`, modelo `DesktopGrid`), manejada por el mando sobre la app. A abre al lado, L1/R1 saltan de letra, B o Atrás devuelven la app sola. |
| 29 | Con el menú rápido sobre un juego, el juego también recibía los botones | Los juegos solo leen el mando siendo la app activa: mientras el menú está abierto SwiftDeck se activa con una ventana vacía en el Space del juego (`GameShieldPanel`) y lo "retiene" (`DesktopSession.heldGame`); al cerrar el menú le devuelve el foco. Las pantallas propias de SwiftDeck no reciben el mando mientras tanto. |
| 30 | La carpeta de juegos de nxnative estaba escondida en Ajustes | **Ubicaciones de juegos** (`GameLocationsView`): última casilla de la fila Juegos ("Añadir juegos") y Ajustes → Modo TV. Lista la carpeta de la biblioteca y las carpetas o apps añadidas (`AppSettings.tvGameLocations`, lógica en `GameLocations`), con añadir (selector del Finder) y quitar. Las compilaciones nxnative de esas ubicaciones entran en la biblioteca; cualquier otra app que haya allí aparece en Juegos como juego de Mac. |
| 31 | En el selector de archivos de una app no había botón para Cancelar ni para Elegir | Cualquier diálogo (hoja, diálogo, panel Abrir/Guardar): **Menú** pulsa su botón por defecto y **Atrás** su Cancelar, por Accesibilidad (`AXDefaultButton`, `AXCancelButton`; Intro y Esc si no los nombra). La leyenda muestra los nombres de esos botones y no se oculta. En los diálogos propios de SwiftDeck lo hace AppKit (`NSSavePanel.ok/cancel`). |
| 32 | La leyenda desaparece y no hay forma de volver a verla | Herramientas → **Leyenda de botones** la fija o la deja momentánea (también Ajustes → Modo TV → Mostrar siempre la leyenda, `tvAlwaysShowHints`). Además reaparece al cambiar de modo foco/cursor. |
| 33 | Cerrar con △ mantenido: 3 s en vez de 5 | `DesktopInputMachine.holdThreshold(for: .back)` = 3 s. |
| 34 | El trackpad movía el cursor pero no activaba el modo cursor (L1/R1 no hacían clic) | Deslizar un dedo por el trackpad pasa la app a modo cursor del todo (`setPointerMode(.cursor, from: .touchpad)`): A, L1 y R1 hacen clic, la app lo recuerda y L3 vuelve a foco. |

Cuarta ronda (28 nov 2026, tras publicar la 0.3.0):

| # | Pedido | Respuesta |
|---|---|---|
| 35 | El cursor del modo cursor es feo y asimétrico; usar como base una flecha negra con contorno blanco grueso | Flecha nueva (`CursorArrowGeometry`): cabeza isósceles con la cola sobre su eje, simétrica, inclinada con el borde izquierdo vertical, contorno redondeado, brillo y sombra (`CursorArrowView`). |
| 36 | Tras elegir tema y fondo en Apariencia, personalizar el cursor: tamaño, color pasivo, color con clic izquierdo y derecho, brillo, grosor y color del contorno | Tercer paso de Menú → Tema (`ThemePickerView+CursorStep`, `CursorStyle` en `tvCursorStyle`): ocho filas, vista previa a tamaño real en reposo y con cada clic; □ vuelve al predeterminado. También Ajustes → Modo TV → Cursor. El cursor toma el color del clic mientras el botón está pulsado. |
| 37 | El teclado solo se podía usar en apps externas; poder llamarlo también en SwiftDeck | `ShellKeyboardModel` + `ShellKeyboardLayer`: el mismo teclado escribe en el campo de texto de SwiftDeck que tenga el foco (por el sistema de texto de AppKit). Se abre solo al enfocar un campo con un mando conectado y con Vista sobre un campo; Buscar un juego y Buscar en Ajustes conservan el suyo. |
| 38 | A veces el cursor de SwiftDeck se dibujaba debajo del de macOS; que siempre esté encima | El cursor de macOS se dibuja siempre sobre cualquier ventana, así que la solución es que nunca se vean los dos: manda el último dispositivo usado (el mando lo recupera al instante; antes un ratón real lo retenía 3 s), el de macOS también se oculta sobre los diálogos propios de SwiftDeck, se vuelve a ocultar tras un clic, un cambio de app o de Space (`SystemCursor.reassert`), y la ventana del cursor sube al nivel de las tecnologías asistivas, sobre menús contextuales y avisos. |

Quinta ronda (28 nov 2026, tras la 0.3.1):

| # | Pedido | Respuesta |
|---|---|---|
| 39 | Al cerrar una app (Chrome) SwiftDeck tarda en mostrarla cerrada: sigue "Volver a la app" y no deja abrirla | "Abierta" pasa a ser `OpenApps.open`: proceso vivo, con al menos una ventana (lista del window server) y sin estar cerrándola SwiftDeck. Cerrar desde SwiftDeck la marca al momento; abrirla mientras sale espera hasta 5 s a que termine. Abrir y Volver reabren la app como el Dock, así Chrome sin ventanas abre una. |
| 40 | Batería en la pantalla principal (rayo y verde cargando, porcentaje y blanco descargando, rojo bajo 20 %), también sobre los juegos a pantalla completa, con colores del tema; reloj 12/24 h y solo hora u hora y fecha; sin icono en un Mac sin batería | `StatusItemsView` (mando, Mac, reloj) en el inicio TV, la barra de Spotlight/Collection, la barra sobre las apps y una cápsula sobre un juego con el menú rápido. `BatteryGlyph` + porcentaje al lado (dentro de la pila no se leía a tamaño pequeño). Ajustes → Apariencia → Formato del reloj y El reloj muestra. |
| 41 | El indicador de batería anterior se quedaba fijo en un número | `BatteryMonitor` relee a cada aviso de IOKit y del mando (KVO) y cada 30 s, en vez de leer dentro de un `TimelineView` de un minuto. |
| 42 | La pantalla dividida apilada no se divide bien comparada con lado a lado | La barra de título solo se esconde bajo la barra de estado en los paneles que la tocan (`DesktopLayout.tucksTitleBar`): antes el panel de abajo subía su barra ~28 pt dentro del de arriba. |
| 43 | Quitar el botón de contribuir (taza de café) de Ajustes y añadir NX Library a los agradecimientos | Botón y su imagen fuera; NX Library de bium encabeza los créditos de Acerca de. |

Sexta ronda (28 nov 2026, tras la 0.3.2):

| # | Pedido | Respuesta |
|---|---|---|
| 44 | Todo el texto en una escala de grises de blanco a negro según el mayor contraste con lo que tenga debajo, por etiqueta entera | `.seleneInk` sustituye a las 401 tintas fijas del tema; `ContrastSampler` captura lo que dibuja la propia ventana a 1/8 cuando la pantalla se asienta y cada etiqueta elige su gris (`AdaptiveInk`), con jerarquía para los secundarios e histéresis. |
| 45 | Que el contraste adaptativo sea opcional | Ajustes → Apariencia → Contraste adaptativo del texto (activado por defecto); apagado pinta exactamente la tinta de antes. |
| 46 | Finder no aparecía en las apps | Su Info.plist declara `CFBundlePackageType = FNDR`; el escáner aceptaba solo `APPL`. |
| 47 | Otra fuente de fondos con muchas resoluciones y contenido NSFW, estáticos o dinámicos | Konachan (estáticos, HD a 8K) y Danbooru Live (vídeos MP4 horizontales ≤ 90 s). |
| 48 | Filtro NSFW activado salvo que el usuario lo desactive en Ajustes | `wallpaperSafeFilter` (activado; cualquier valor que no sea un `false` explícito lo mantiene) en todas las fuentes con contenido adulto. |

## 2. Arquitectura

| Capa | Dónde | Qué |
|---|---|---|
| Core, área `Desktop` | `Sources/NXLibraryCore/Desktop/` | Catálogo de apps (`MacAppScanner`), recientes (`DesktopRecents`), filas del inicio y su foco (`TVHome`), geometría (`DesktopLayout`), física del puntero y del trackpad (`PointerMotion`, `TouchpadSensitivity`), máquina de entrada (`DesktopInputMachine`), **tabla de la filosofía de botones** (`DesktopControls`), teclado (`OnScreenKeyboard`), tiras y alternador (`DesktopMenus`: `DesktopMenu`, `DesktopTool`, `EditTool`, `QuickMenuItem`, `AppSwitcher`), foco espacial (`SpatialFocus`), roles AX y navegadores Chromium (`AXRoles`), buscador (`AppCommandSearch`), ficha de app (`AppStoreListing`/`AppStoreLookup`, `AppFacts`). Todo con XCTest. |
| App, servicios | `Sources/NXLibrary/Services/Desktop/` | AX (`AXElement`, `AccessibilityAccess`), eventos (`SystemEventPoster`), ventanas (`WindowPlacer`), foco (`AXFocusWatcher`, `AXFocusNavigator`), menús (`MenuCommandReader`), sesión (`DesktopSession` + `+Commands`), mando (`DesktopInputDriver`), apps (`MacAppCatalogModel`), panel y cursor (`DesktopOverlayController`), Dock (`DockAutohide`), vibración (`ControllerHaptics`), cursor del sistema (`SystemCursor`). |
| App, vistas | `Views/Desktop/`, `Views/Home/`, `ViewModels/AppDetailModel.swift` | Panel sobre las apps, tiras, teclado, buscador; inicio TV, Todas las apps, ficha de app. |

### Flujo de una app

1. Inicio → A sobre una app → su ficha → Abrir: `DesktopSession.open`.
2. `WindowPlacer` coloca la primera ventana en el área de la app (toda la pantalla menos la franja del menú y un Dock que no se oculte); una barra de título simple sube bajo la barra de estado; un juego va a pantalla completa.
3. `DesktopOverlayController` muestra la barra de estado, las cuñas de las esquinas, las pistas (unos segundos) y las capas abiertas; su cursor grande va en otra ventanita.
4. `DesktopInputDriver` → `DesktopInputMachine` → `DesktopControls` → `DesktopSession.run`.
5. Home: menú rápido; Home mantenido o cerrar la última app: SwiftDeck vuelve al inicio.

### Decisiones y por qué

- **Dock oculto con el ajuste de macOS** mientras SwiftDeck corre (pedido del maintainer): el Dock se superpone a cualquier ventana y no hay forma pública de impedirlo de otro modo. Se devuelve al salir; solo se toca si SwiftDeck lo cambió.
- **Ventana de SwiftDeck a pantalla completa "en el mismo Space"**, no la pantalla completa nativa: con un Space propio las apps abiertas aparecerían sobre el escritorio.
- **No se pueden quitar los bordes de otra app**: la barra de título simple se esconde bajo la barra de estado; las barras unificadas (Safari, Chrome) quedan visibles porque tienen controles; las esquinas se tapan.
- **Atrás y edición por ítem de menú vía AX** (independiente de la distribución del teclado); texto como Unicode.
- **Nunca dos cursores**: el de macOS se dibuja por encima de cualquier ventana (es un plano aparte del window server), así que "el de SwiftDeck siempre encima" solo se logra ocultando el de macOS mientras se ve el de SwiftDeck; manda el último dispositivo que se movió.
- **Cursor del sistema oculto en segundo plano** con la propiedad privada del window server `SetsCursorInBackground`, buscada en tiempo de ejecución: es lo que usan las utilidades de cursor; si un macOS la quita, solo se oculta con SwiftDeck delante.
- **Menú rápido sobre juegos activando SwiftDeck**: macOS no deja capturar el mando de otra app, pero los juegos (GameController, SDL) solo lo leen siendo la app activa. SwiftDeck se activa con su ventana escudo ya como ventana clave en el Space del juego, para que macOS no cambie de Space a su ventana principal.
- **Ficha de app con la Mac App Store**: solo salen el bundle ID y la región; respuesta guardada una semana; nada para las apps de macOS.

## 3. Filosofía de botones ("un botón, un significado")

Los nombres son por **significado**; cada uno sigue la etiqueta impresa de cada marca. Atrás es siempre el botón **superior**.

| Significado | Xbox | PlayStation | Nintendo | En una app | En el teclado | En SwiftDeck |
|---|---|---|---|---|---|---|
| **Confirmar** | A | ✕ | A (derecha) | Clic izquierdo (cursor) / activar (foco). Mantener + mover = arrastrar | Escribir tecla | Abrir / elegir |
| **Cancelar** | B | ○ | B (abajo) | Esc | Borrar | Volver |
| **Atrás** | Y | △ | X (arriba) | Toque: atrás (⌘[); en un diálogo, su Cancelar. **Mantener 3 s: cerrar la app** | Toque: cerrar teclado | Volver |
| **Contexto** | X | □ | Y (izquierda) | Clic derecho / menú contextual | Espacio | Opciones (fijar app…) |
| Menú (Start) | ≡ | Options | + | **Tira de herramientas**; en un diálogo, su botón por defecto (Abrir, Elegir, Guardar) | — | Centro de control |
| Vista (Select) | ⧉ | Create | − | Toque: teclado. Mantener: buscar en la app | Cerrar teclado | Todas las apps; sobre un campo de texto, el teclado |
| Home | Xbox | PS | Home | Toque: **menú rápido** (apps abiertas, inicio, cerrar, suspender; arriba/abajo = volumen), también sobre juegos. Mantener: inicio. **Vista + Menú mantenidos** hacen lo mismo que el toque, por si macOS se queda Home | igual | Ir al inicio |
| LB / RB | LB/RB | L1/R1 | L/R | Foco: pestaña anterior/siguiente. **Cursor: clic izquierdo/derecho** | Mover cursor de texto | Cambiar fila |
| LT | LT | L2 | ZL | Mantener = Mayús (selección con D-pad) | Mayúsculas | — |
| RT | RT | R2 | ZR | **Tira de edición** (copiar, cortar, pegar, todo, deshacer, rehacer) | Intro | — |
| Stick izq. | | | | Foco: saltar entre controles/enlaces. Cursor: mover puntero | Mover por teclas | Navegar |
| L3 | | | | Alternar foco ↔ cursor | Símbolos | — |
| Stick der. | | | | Scroll vertical y horizontal | Scroll | — |
| R3 | | | | Clic central | — | — |
| D-pad | | | | Flechas (con LT: seleccionar) | Mover por teclas | Navegar |
| Trackpad (PS) | | | | Deslizar: pasa a modo cursor y lo mueve. Clic: clic izquierdo. Dos dedos: scroll | igual | igual |
| En las tiras | | | | Izq./der. mueven, A elige, B o Atrás cierran; el botón que la abrió también la cierra | | |
| Selector del split | | | | Cuadrícula: stick o D-pad mueven, A abre al lado, L1/R1 saltan de letra, B o Atrás vuelven a la app sola | | |

En un juego SwiftDeck solo escucha **Home** (y la combinación Vista + Menú).

## 4. Hitos

| Hito | Contenido | Estado |
|---|---|---|
| **M0** | Clon, rama `console/tv-mode`, plan, filosofía | hecho |
| **M1 – Shell** | Modo TV, presentación sin Dock/menú, catálogo de apps, inicio con filas, lanzador, abrir apps / juegos, marco, Atrás, Home, Accesibilidad | primera prueba del maintainer: "parece funcionar"; pendiente de validación completa |
| **M2 – Puntero** | Cursor, stick, clics, arrastre, scroll, trackpad | pendiente de validación |
| **M3 – Teclado** | Teclado en pantalla y apertura automática | pendiente de validación |
| **M4 – Foco espacial** | Navegación por controles y enlaces | pendiente de validación |
| **M5 – Buscar y editar** | Buscador de comandos, buscar en la página, edición, LT como Mayús | pendiente de validación |
| **M6 – Multiventana** | Dividir, girar, cambiar panel, terminar | pendiente de validación |
| **M8 – Segunda ronda** | Pedidos 15–27 | código en esta rama, pendiente de validación |
| **M9 – Tercera tanda** | Dock testeable, "Para empezar", juegos de Mac en Juegos (sin launchers), Atrás por botón de ventana, desplazamiento al borde, sonidos de las tiras, cierre forzado de juegos, README, suspender el Mac, batería del mando, volumen, cursor automático, diálogos propios con el mando, teclado en Buscar un juego y en Ajustes, saltos por letra, pista de L3, reordenar apps fijadas, intercambiar lados, icono propio | código en esta rama, pendiente de validación |
| **M10 – Tercera ronda** | Pedidos 28–34 | código en esta rama, pendiente de validación |
| **M11 – Cuarta ronda** | Pedidos 35–38 (cursor nuevo y personalizable, teclado en SwiftDeck, cursor siempre encima); release 0.3.1 | código publicado, pendiente de validación |
| **M12 – Quinta ronda** | Pedidos 39–43 (apps cerradas al momento, baterías y reloj, split apilado, Acerca de); release 0.3.2 | código publicado, pendiente de validación |
| **M13 – Sexta ronda** | Pedidos 44–48 (contraste adaptativo, Finder, Konachan y Danbooru Live, filtro NSFW); release 0.3.3 | código publicado, pendiente de validación |
| **M7 – Pulido** | Canal de actualizaciones propio si se publica; Atrás por app donde ni ⌘[ ni un botón Atrás sirvan. Teclado radial: descartado salvo petición (la rueda de herramientas no convenció) | propuesto |

## 5. Criterios de aceptación (manuales)

La lista completa, con el resultado esperado de cada paso, está en [HANDOFF.md](HANDOFF.md#cómo-probar-checklist-manual-en-orden).
