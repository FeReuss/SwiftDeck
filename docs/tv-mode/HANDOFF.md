# SwiftDeck (Modo TV) — traspaso entre sesiones

Léelo antes de seguir. Los pedidos, la arquitectura y la filosofía de botones están en [PLAN.md](PLAN.md). Las reglas del repositorio siguen en [AGENTS.md](../../AGENTS.md): verificación manual del maintainer, documentación en el mismo cambio y nada de automatizar la interfaz real. El maintainer autorizó "las pruebas automatizadas que quieras": se usan tests, comprobaciones sin interfaz y renders a PNG con `ImageRenderer`, nunca el control de su pantalla.

## Estado (28 nov 2026)

**Nada está validado del todo.** Primera ronda: el maintainer dijo "parece funcionar" y pidió la segunda ronda (pedidos 15–27 de PLAN.md); tras probarla pidió la tercera (pedidos 28–34: selector del split en la mitad libre, juego sin mando bajo el menú rápido, ubicaciones de juegos, botones de los diálogos, leyenda fija, Atrás 3 s, trackpad → modo cursor). La tercera compila, pasa todas las pruebas automáticas y está instalada, pero **espera su prueba manual** (pasos 44–50 y el 11 y el 12 revisados).

| Pieza | Estado |
|---|---|
| Repositorio | Público en https://github.com/FeReuss/SwiftDeck (rama `main`, con la historia de upstream debajo). Release 0.3.0 con el `.app` firmado ad hoc, sin notarizar. |
| Marca | SwiftDeck Frontend / SwiftDeck. App de desarrollo: `~/Applications/SwiftDeck Dev.app` (bundle ID `local.nxlibrary.development`, el de siempre). |
| Pruebas automáticas | `swift test` verde en Core y Porting; `Tests/CatalogAppChecks/run_*.py` verdes; controles de publicación y de traducciones verdes; build release sin avisos. Render a PNG de la tira, el desbordamiento de la tira y el cursor grande revisados a ojo. |
| Traducciones | 104 textos nuevos de TV en 7 idiomas; 77 textos con la marca pasaron de "Arcane" a "SwiftDeck" en los 7 idiomas. |
| Tercera tanda (misma sesión, sin pedido nuevo) | Lógica del Dock en el Core con tests; fila "Para empezar"; juegos de Mac en la fila Juegos y launchers excluidos; Atrás por botón de la ventana; desplazamiento al borde en modo foco; sonidos en las tiras; cierre forzado de juegos a los 5 s; sección SwiftDeck en el README; suspender el Mac; batería del mando; cursor automático en apps sin controles y modo recordado por app; diálogos propios con el mando como ratón; Chrome vuelve a la normalidad al salir; teclado en pantalla en Buscar un juego; volumen del Mac en el menú rápido; saltos por letra en Todas las apps; teclado en la búsqueda de Ajustes; pista de L3; reordenar apps fijadas; intercambiar lados; **icono propio de SwiftDeck** (`scripts/make_icon_artwork.swift`; el cristal de Arcane queda en el historial de git); la espera de la ventana al abrir una app ya no bloquea la cola de Accesibilidad (antes congelaba el foco y los menús hasta 6 s con apps lentas); los menús de una app se leen al abrir el buscador, no cada vez que pasa al frente, y con un tope de 1,2 s. Después: borde en el panel activo de la pantalla dividida, avisos de mando conectado/desconectado, quitar de Recientes, Vista + Menú como alternativa a Home, el aviso breve ya no se cruza con el aro de cerrar, eventos del mando en segundo plano activados al arrancar (no solo con el driver), receta 11 en `conventions.md` y la guía visual de controles. corregido el doble foco teclado/resultados del buscador (detectado con un render). Pendiente de validación como el resto. |

**Guía visual de controles:** [controles.html](controles.html) (al día con la tercera ronda). Si cambia la tabla de `DesktopControls`, actualizar sus datos `CONTEXTS`.

## Cómo probar (checklist manual, en orden)

Preparación:

1. Abrir `~/Applications/SwiftDeck Dev.app`. Es un inicio limpio: el primer arranque pregunta por Steam y la carpeta de juegos.
2. Ajustes del Sistema → Privacidad y seguridad → **Accesibilidad**: activar *SwiftDeck Dev* (la fila **Para empezar** del inicio lleva allí). Con firma ad hoc **cada compilación pide el permiso otra vez**: `scripts/build_app.sh` borra la entrada caducada de la copia de desarrollo (`tccutil reset Accessibility local.nxlibrary.development`) para que macOS la pida limpia, sin tener que quitarla a mano. Para no tener que darlo nunca más, crear un certificado de firma propio (Acceso a Llaveros → Asistente para certificados → Crear un certificado → *Firma de código*, p. ej. "SwiftDeck Local") y compilar con `ARCANE_SIGN_IDENTITY="SwiftDeck Local" bash scripts/build_app.sh`.

| # | Acción | Esperado |
|---|---|---|
| 1 | Abrir SwiftDeck Dev | Pantalla completa sin barra de menús; **el Dock pasa a ocultarse solo** (se reinicia un instante). Al salir de SwiftDeck vuelve como estaba. |
| 2 | Inicio → fila Apps → Safari → A | Se abre la **ficha** de Safari (icono, Apple, versión, tamaño, última apertura). A en "Abrir" lo abre. |
| 3 | Safari abierto | Ocupa **toda la pantalla** menos la franja de arriba, donde va la barra de estado de SwiftDeck (app, modo, hora). Esquinas en ángulo recto. El Dock no aparece. El cursor de macOS no se ve. |
| 4 | Pistas | Aparecen abajo unos segundos sobre una placa oscura y se apartan; vuelven al cerrar una tira o el teclado. |
| 5 | Stick izquierdo (foco) en Chrome | El anillo empieza **dentro de la página** y recorre enlaces y campos; también llega a la barra de Chrome. |
| 6 | L3 → modo cursor | Aparece un **cursor grande** (flecha blanca). Stick mueve; A y **L1** = clic izquierdo; X/□ y **R1** = clic derecho. Mover un ratón real devuelve el cursor de macOS. |
| 7 | Trackpad DualSense | Más suave que antes. Ajustes → Modo TV → Sensibilidad del trackpad: Muy baja…Muy alta. Dos dedos = scroll. |
| 8 | Menú (Start) | **Tira de herramientas** abajo-centro tipo Zelda: izq./der. mueve, A elige, B o Menú cierra. |
| 9 | RT | Tira de edición (copiar, cortar, pegar, todo, deshacer, rehacer). |
| 10 | Home en una app | **Menú rápido**: apps abiertas (la de delante primero), inicio, cerrar. Abre sobre la app anterior: Home + A vuelve a ella. |
| 11 | Abrir un juego a pantalla completa → Home | El menú rápido se dibuja **sobre el juego** y **el juego deja de recibir los botones** (SwiftDeck toma el foco sin cambiar de Space; muchos juegos se pausan solos). B lo cierra y el juego vuelve a tener el mando. "Cerrar <juego>" pide una segunda A, lo cierra y vuelve al inicio. Home mantenido = inicio. |
| 12 | △/Y/X en una app | Toque = atrás. Mantener: aparece el aro "Mantén para cerrar" y **a los 3 s** se cierra. Soltar antes no hace nada. |
| 13 | Vibración | El mando vibra suave al moverse por el inicio, Ajustes, tiras, teclado y foco; más firme al elegir. Ajustes → Mandos → Vibración la apaga. No vibra al usar ratón o teclado. |
| 14 | Inicio → fila Juegos → A | Abre la **página del juego** en Spotlight (capturas, descripción, portada, Jugar). B vuelve al inicio. Contexto (X/□) en el inicio ofrece Jugar directamente. |
| 15 | Ficha de una app de la Mac App Store | Descripción y capturas de la tienda, desarrollador real, valoración. |
| 16 | Ficha → Desinstalar | Pide confirmación (A mueve a la Papelera, B cancela). Si la app está abierta, pide cerrarla antes. Las apps de macOS no tienen el botón. |
| 17 | Pistas en Spotlight o Ajustes con un fondo claro | Se leen sobre su placa oscura. |
| 18 | Teclado, buscador, dividir pantalla, Ajustes → Modo TV | Como en la primera ronda (ver PLAN.md §3). |
| 19 | Sin permiso de Accesibilidad (tras compilar de nuevo) | Arriba del inicio aparece **Para empezar → Permitir Accesibilidad**; A abre la lista. Al volver con el permiso dado, la fila desaparece. |
| 20 | Una web larga, stick abajo hasta el último enlace visible | La página baja media pantalla y el foco sigue en el siguiente enlace. |
| 21 | Atrás en una app sin ⌘[ pero con flecha Atrás en su barra | Pulsa esa flecha. |
| 22 | Fila Juegos | Incluye juegos de Mac instalados fuera de Steam (p. ej. Ajedrez); la app Juegos de Apple y Steam siguen siendo apps. |
| 23 | Tiras | Suenan al abrir, moverse, elegir y cerrar. |
| 24 | Menú rápido → Cerrar un juego que no responde | Se fuerza a los 5 s, como el Cerrar juego de la biblioteca. |
| 25 | Menú rápido → Suspender (o Menú → Encendido → Suspender en SwiftDeck) | Pide una segunda A y el Mac se suspende. |
| 26 | Batería | Con un mando inalámbrico, su batería aparece en la barra de estado y en la cabecera del inicio (rojo por debajo del 15 %). |
| 27 | Una app sin controles accesibles (un lienzo) → stick izquierdo | Pasa sola a cursor con el aviso "Nada que enfocar en esta app: cursor". |
| 28 | L3 en una app, cambiar a otra y volver | Cada app conserva el modo (foco o cursor) que elegiste en ella durante la sesión. |
| 29 | Añadir juego → Elegir archivo (o cualquier selector de carpeta de Ajustes) con el mando | Stick mueve el cursor, A/L1 clic, X/R1 clic derecho, B cancela (Esc), D-pad recorre la lista, stick derecho hace scroll. |
| 30 | Spotlight → mantener Vista (Buscar un juego) → Vista | Se abre el teclado en pantalla; escribir filtra; RT abre el primer resultado; Atrás o Vista lo cierran. |
| 31 | Menú rápido → arriba / abajo | Sube / baja el volumen del Mac (16 pasos, como las teclas); barra visible sobre la tira. Con una salida sin volumen propio (HDMI), aviso. |
| 32 | Todas las apps → L1 / R1 | Salta a la primera app de la letra anterior / siguiente (los acentos cuentan como su letra). |
| 33 | Ajustes → Buscar → A | Se abre el teclado en pantalla bajo el campo; escribir filtra; RT pasa a los resultados; Atrás lo cierra. |
| 34 | Pistas sobre una app | Incluyen "L3 · Cursor" (o "L3 · Foco") para descubrir el cambio de modo. |
| 35 | Inicio → fila Apps → Contexto sobre una app fijada | "Mover a la izquierda / derecha" la cambia de sitio; el foco la sigue. |
| 36 | Pantalla dividida → Menú → Intercambiar lados | Las dos apps cambian de lado; el foco sigue en la misma app. |
| 37 | Icono | SwiftDeck Dev muestra el icono nuevo (mazo de cartas y mando) en el Dock y en Finder; si se ve el viejo, salir y volver a abrir. |
| 38 | Pantalla dividida | El panel que maneja el mando lleva un borde del color de foco; Cambiar panel lo mueve. |
| 39 | Apagar el mando con una app delante | Aviso "Mando desconectado"; al volver, "<mando> conectado". |
| 40 | Inicio → fila Recientes → Contexto sobre una app | "Quitar de Recientes". |
| 41 | Ajustes → Navegación → Nombres de botones con una app abierta | Las pistas sobre la app cambian al momento. |
| 42 | En un juego: mantener Vista + Menú medio segundo | Se abre el menú rápido sobre el juego (alternativa a Home). Otra vez lo cierra. |
| 43 | Ajustes → Modo TV → Pantalla (con una tele conectada) | SwiftDeck pasa a ocupar la tele al momento; las apps se abren allí y el marco se dibuja allí. "Pantalla principal" lo devuelve. |
| 44 | Safari abierto → Menú → Dividir pantalla | Safari pasa al momento a la mitad izquierda; en la derecha aparece "Elige la segunda app" con la cuadrícula de apps. Stick o D-pad mueven el anillo, L1/R1 saltan de letra, A abre la app en esa mitad. B o △ devuelven Safari a toda la pantalla. |
| 45 | Juego a pantalla completa → Home → mover por el menú rápido | El juego no reacciona a los botones mientras el menú está abierto, y la pantalla **no salta al escritorio de SwiftDeck**. Elegir otra app la trae; elegir el juego o cerrar con B lo devuelve. |
| 46 | Inicio → fila Juegos → última casilla "Añadir juegos" | Lista "Carpeta de la biblioteca" y las ubicaciones añadidas, con cuántos juegos hay en cada una. A en "Añadir una carpeta o un juego" abre el Finder (carpetas y apps, varias a la vez); □/X quita una ubicación (no borra nada). Las compilaciones nxnative de una ubicación aparecen en la biblioteca; otras apps, en Juegos como juego de Mac. También en Ajustes → Modo TV → Ubicaciones de juegos. |
| 47 | En el Finder que abre el paso 46 (o cualquier "Abrir…" de una app, p. ej. TextEdit → Abrir) | La leyenda muestra **Menú = <botón por defecto>** ("Abrir", "Elegir", "Añadir") y **△ = Cancelar**, y no se oculta. Menú elige; △ cancela. El stick y el D-pad se mueven por la lista. |
| 48 | Una hoja "¿Guardar cambios?" de una app (TextEdit con texto → mantener △ 3 s, o ⌘W) | Menú pulsa "Guardar"; △ pulsa "Cancelar". |
| 49 | Menú → Leyenda de botones | Aviso "Leyenda de botones: siempre visible"; las pistas ya no se apartan. Otra vez: "visible un momento". Igual que Ajustes → Modo TV → Mostrar siempre la leyenda. |
| 50 | En modo foco, deslizar un dedo por el trackpad del DualSense | Aviso "Cursor", el anillo de foco desaparece y el cursor grande sigue al dedo; A, L1 y R1 hacen clic. L3 vuelve a foco. |
| 51 | Cualquier campo de texto en una app → teclado en pantalla abajo | La fila inferior del teclado (?123, espacio, Intro) queda por encima de la leyenda de botones, sin taparse (antes la leyenda pisaba esa fila a 1080p). |
| 52 | Release 0.3.0: descargar `SwiftDeck-0.3.0.dmg` de GitHub, arrastrar a Aplicaciones y abrir | macOS avisa que no puede verificar al desarrollador; Ajustes → Privacidad y seguridad → Abrir igualmente la abre. Pide Accesibilidad para *SwiftDeck* (no *SwiftDeck Dev*); usa los datos de `Application Support/NXLibrary`, no los de la copia de desarrollo. |

Si algo falla, anotar app, mando (marca), paso y lo que se vio.

## Riesgos conocidos

- **Cursor oculto en segundo plano**: usa la propiedad privada del window server `SetsCursorInBackground` (buscada en tiempo de ejecución). Si macOS la ignora, el cursor del sistema solo se oculta con SwiftDeck delante y se verán los dos cursores.
- **Ratón real**: se distingue del cursor del mando por la marca `SystemEventPoster.marker` en los eventos sintéticos. Si macOS no la conserva, el cursor del sistema se mostraría al mover con el stick: revisar `DesktopSession.configure`.
- **Dock**: SwiftDeck cambia la preferencia `com.apple.dock autohide` y reinicia el Dock (`killall Dock`); la devuelve al salir y, tras un cierre inesperado, al siguiente arranque. Si se desactiva Modo TV, también se devuelve.
- **Menú rápido sobre juegos**: SwiftDeck se activa con su ventana escudo (`GameShieldPanel`, en todos los Spaces) como ventana clave para que el juego deje de leer el mando. Riesgo principal sin probar: que macOS cambie igualmente al Space de la ventana principal de SwiftDeck (se vería el inicio en vez del juego). Un juego que lea el mando por HID directo y con eventos en segundo plano seguiría recibiéndolo. Si macOS se reserva Home (macOS 26 puede usarlo para su superposición de Juegos), **Vista + Menú mantenidos medio segundo** abren el mismo menú.
- **Diálogos de otras apps**: se reconocen por la hoja (`AXSheet`), el subrol `AXDialog`/`AXSystemDialog` o por tener botones por defecto y Cancelar. Los paneles Abrir/Guardar de apps con sandbox viven en otro proceso: si no exponen esos botones, Menú y △ envían Intro y Esc.
- **Chrome con `AXEnhancedUserInterface`**: conocido por animar los cambios de ventana; se apaga mientras se coloca la ventana y al salir de SwiftDeck. Si Chrome se nota lento con SwiftDeck abierto, es el primer sospechoso.
- **Barra de título**: las ventanas con barra simple se suben bajo la barra de estado; si macOS no lo permite en alguna app, se verá parte de la barra.
- **Ficha de app**: la consulta a la Mac App Store envía el bundle ID y la región (nada para apps de macOS); se guarda una semana en `Caches/NXLibrary-Development/appstore`.
- **Campos de contraseña**: macOS puede bloquear el texto sintético con la entrada segura activa. Por probar.
- **CI en GitHub**: corre en runners alojados (Ubuntu para los controles de publicación, `macos-26` para Swift). El `macos-26` de GitHub aún trae Xcode 26.6 y el código necesita 27.2: los pasos de Swift se saltan con un aviso hasta que la imagen lo tenga; mientras tanto `swift test` se corre en local (también lo hace `release.sh`).

## Siguientes pasos

0. Confirmar con el maintainer la receta 11 de `docs/working-on-it/conventions.md` (reglas del área Desktop), escrita como propuesta.

1. Validación manual de la tabla; corregir lo que falle en su capa.
2. Decidir con el maintainer si SwiftDeck se actualiza solo desde https://github.com/FeReuss/SwiftDeck (`AppUpdate.defaultRepository`; hoy `nil`, sin actualizaciones automáticas). El repositorio y la release 0.3.0 ya están publicados.
3. M7 de PLAN.md.

## Mapa rápido del código

| Qué | Dónde |
|---|---|
| Filosofía de botones | `Sources/NXLibraryCore/Desktop/DesktopControls.swift` |
| Toques, holds (Atrás 3 s), repetición | `Sources/NXLibraryCore/Desktop/DesktopInput.swift` |
| Selector del split (cuadrícula sobre la mitad libre) | Core `DesktopGrid` en `DesktopMenus.swift`, `Views/Desktop/SplitPickerView.swift` |
| Diálogos (Menú = por defecto, Atrás = Cancelar) | `AXFocusWatcher.dialog(of:)`, `DesktopSession.answerDialog` |
| Juego retenido bajo el menú rápido | `DesktopSession.holdGame/releaseGame`, `GameShieldPanel` en `DesktopOverlayController.swift` |
| Ubicaciones de juegos | Core `GameLocations.swift`, `MacAppScanner.scan(…games:)`, `Views/Home/GameLocationsView.swift`, `ImportService.scan` (acepta apps sueltas) |
| Tiras y alternador | `Sources/NXLibraryCore/Desktop/DesktopMenus.swift`, `Views/Desktop/DesktopStripView.swift` |
| Lectura del mando y mapeo físico | `Services/Desktop/DesktopInputDriver.swift` |
| Ejecución de comandos | `Services/Desktop/DesktopSession+Commands.swift` |
| Apps abiertas, división, app al frente, cursor del sistema | `Services/Desktop/DesktopSession.swift`, `SystemCursor.swift` |
| Panel sobre las apps y cursor grande | `Services/Desktop/DesktopOverlayController.swift`, `Views/Desktop/DesktopOverlayView.swift` |
| Dock, vibración | `Services/Desktop/DockAutohide.swift`, `ControllerHaptics.swift` |
| Foco (Chrome incluido) | `Services/Desktop/AXFocusNavigator.swift`, `AXFocusWatcher.swift`, `AXRoles.chromiumBrowsers` |
| Ficha de app | `Views/Home/AppDetailView.swift`, `ViewModels/AppDetailModel.swift`, Core `AppStoreListing.swift`, `AppFacts.swift` |
| Inicio y Todas las apps | `Views/Home/TVHomeView.swift`, `AppLauncherView.swift` |
| Ajustes | `AppSettings` (`tv…`, `controllerVibration`), `SettingsTVModeSection.swift`, `SettingsControllersSection.swift` |
| Marca | `AppIdentity` (`name`, `fullName`), `scripts/build_app.sh`, `Resources/Selene/palettes.json` (tema por defecto "SwiftDeck") |
