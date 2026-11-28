import CoreGraphics
import XCTest
@testable import NXLibraryCore

/// The controller side of TV mode: readings → events → the button philosophy's commands, and the geometry.
final class DesktopControlsTests: XCTestCase {
    // MARK: Input machine

    func testBackTapAndTheThreeSecondHold() {
        var machine = DesktopInputMachine()
        XCTAssertEqual(machine.step(DesktopPad(buttons: [.back]), at: 0, stickSteps: false), [.press(.back)])
        XCTAssertEqual(machine.holdProgress(of: .back, at: 1.5) ?? 0, 0.5, accuracy: 0.001)
        XCTAssertEqual(machine.step(DesktopPad(), at: 0.2, stickSteps: false), [.tap(.back), .release(.back, held: false)])

        // Let go half way: neither back nor close.
        _ = machine.step(DesktopPad(buttons: [.back]), at: 1, stickSteps: false)
        XCTAssertEqual(machine.step(DesktopPad(), at: 3, stickSteps: false), [.release(.back, held: false)])

        _ = machine.step(DesktopPad(buttons: [.back]), at: 10, stickSteps: false)
        XCTAssertEqual(machine.step(DesktopPad(buttons: [.back]), at: 12.9, stickSteps: false), [])
        XCTAssertEqual(machine.step(DesktopPad(buttons: [.back]), at: 13, stickSteps: false), [.hold(.back)])
        XCTAssertNil(machine.holdProgress(of: .back, at: 13.1))
        XCTAssertEqual(machine.step(DesktopPad(), at: 13.2, stickSteps: false), [.release(.back, held: true)])
    }

    func testHomeAndViewHoldQuickly() {
        var machine = DesktopInputMachine()
        _ = machine.step(DesktopPad(buttons: [.home]), at: 0, stickSteps: false)
        XCTAssertEqual(machine.step(DesktopPad(buttons: [.home]), at: 0.6, stickSteps: false), [.hold(.home)])
    }

    func testPlainButtonsHaveNoTap() {
        var machine = DesktopInputMachine()
        XCTAssertEqual(machine.step(DesktopPad(buttons: [.confirm]), at: 0, stickSteps: false), [.press(.confirm)])
        XCTAssertEqual(machine.step(DesktopPad(), at: 0.1, stickSteps: false), [.release(.confirm, held: false)])
    }

    func testDpadRepeatsAfterADelay() {
        var machine = DesktopInputMachine()
        let down = DesktopPad(buttons: [.right])
        XCTAssertEqual(machine.step(down, at: 0, stickSteps: false), [.step(.right, fromStick: false)])
        XCTAssertEqual(machine.step(down, at: 0.2, stickSteps: false), [])
        XCTAssertEqual(machine.step(down, at: 0.4, stickSteps: false), [.step(.right, fromStick: false)])
        XCTAssertEqual(machine.step(down, at: 0.45, stickSteps: false), [])
        XCTAssertEqual(machine.step(down, at: 0.5, stickSteps: false), [.step(.right, fromStick: false)])
        XCTAssertEqual(machine.step(DesktopPad(), at: 0.6, stickSteps: false), [])
    }

    func testLeftStickStepsOnlyWhenAsked() {
        var machine = DesktopInputMachine()
        let tilted = DesktopPad(leftStick: CGVector(dx: 0, dy: 0.9))
        XCTAssertEqual(machine.step(tilted, at: 0, stickSteps: false), [])
        XCTAssertEqual(machine.step(tilted, at: 0.1, stickSteps: true), [.step(.up, fromStick: true)])
        XCTAssertEqual(machine.step(DesktopPad(leftStick: CGVector(dx: 0, dy: 0.4)), at: 0.2, stickSteps: true), [])
        XCTAssertEqual(machine.step(DesktopPad(), at: 0.3, stickSteps: true), [])
        XCTAssertEqual(machine.step(DesktopPad(leftStick: CGVector(dx: -0.8, dy: 0.1)), at: 0.4, stickSteps: true),
                       [.step(.left, fromStick: true)])
    }

    // MARK: Button philosophy

    private func commands(_ event: DesktopInputEvent, _ layer: DesktopLayer = .app,
                          _ mode: PointerMode = .focus) -> [DesktopCommand] {
        DesktopControls.commands(for: event, layer: layer, mode: mode)
    }

    func testBackIsUniversalAndHoldClosesTheApp() {
        XCTAssertEqual(commands(.tap(.back)), [.back])
        XCTAssertEqual(commands(.tap(.back), .keyboard), [.closeKeyboard])
        XCTAssertEqual(commands(.tap(.back), .search), [.closeSearch])
        XCTAssertEqual(commands(.tap(.back), .toolMenu), [.closeMenu])
        for layer in [DesktopLayer.app, .keyboard, .search, .toolMenu, .editMenu, .quickMenu] {
            XCTAssertEqual(commands(.hold(.back), layer), [.closeApp], "\(layer)")
        }
    }

    func testAGameKeepsTheControllerButHome() {
        XCTAssertEqual(commands(.hold(.back), .passthrough), [])
        XCTAssertEqual(commands(.press(.confirm), .passthrough), [])
        XCTAssertEqual(commands(.tap(.home), .passthrough), [.openQuickMenu], "the quick menu opens over games")
        XCTAssertEqual(commands(.hold(.home), .passthrough), [.goHome])
        XCTAssertEqual(commands(.tap(.home), .keyboard), [.openQuickMenu])
        XCTAssertEqual(commands(.tap(.home), .quickMenu), [.closeMenu])
    }

    func testShouldersClickWithThePointer() {
        XCTAssertEqual(commands(.press(.lb), .app, .cursor), [.mouse(.left, down: true)])
        XCTAssertEqual(commands(.release(.lb, held: false), .app, .cursor), [.mouse(.left, down: false)])
        XCTAssertEqual(commands(.press(.rb), .app, .cursor), [.mouse(.right, down: true)])
        XCTAssertEqual(commands(.release(.rb, held: false), .app, .cursor), [.mouse(.right, down: false)])
        XCTAssertEqual(commands(.release(.lb, held: false), .app, .focus), [])
    }

    func testConfirmAndContextClickInCursorModeAndActInFocusMode() {
        XCTAssertEqual(commands(.press(.confirm), .app, .cursor), [.mouse(.left, down: true)])
        XCTAssertEqual(commands(.release(.confirm, held: false), .app, .cursor), [.mouse(.left, down: false)])
        XCTAssertEqual(commands(.press(.context), .app, .cursor), [.mouse(.right, down: true)])
        XCTAssertEqual(commands(.press(.confirm), .app, .focus), [.focusActivate])
        XCTAssertEqual(commands(.press(.context), .app, .focus), [.focusContext])
        // The touchpad clicks in either mode.
        XCTAssertEqual(commands(.press(.touchpad), .app, .focus), [.mouse(.left, down: true)])
    }

    func testAppLayerTable() {
        XCTAssertEqual(commands(.press(.cancel)), [.key(KeyChord(.escape))])
        XCTAssertEqual(commands(.step(.down, fromStick: true)), [.focusMove(.down)])
        XCTAssertEqual(commands(.step(.down, fromStick: false)), [.arrow(.down)])
        XCTAssertEqual(commands(.press(.ls)), [.togglePointerMode])
        XCTAssertEqual(commands(.press(.rb)), [.key(KeyChord(.tab, control: true))])
        XCTAssertEqual(commands(.press(.lb)), [.key(KeyChord(.tab, shift: true, control: true))])
        XCTAssertEqual(commands(.press(.lt)), [.shiftLayer(true)])
        XCTAssertEqual(commands(.release(.lt, held: false)), [.shiftLayer(false)])
        XCTAssertEqual(commands(.press(.rt)), [.openEditMenu])
        XCTAssertEqual(commands(.tap(.view)), [.openKeyboard])
        XCTAssertEqual(commands(.hold(.view)), [.openSearch])
        XCTAssertEqual(commands(.press(.menu)), [.openToolMenu])
    }

    func testADialogsButtonsAreMenuAndBack() {
        func dialog(_ event: DesktopInputEvent, _ mode: PointerMode = .focus) -> [DesktopCommand] {
            DesktopControls.commands(for: event, layer: .app, mode: mode, dialog: true)
        }
        for mode in PointerMode.allCases {
            XCTAssertEqual(dialog(.press(.menu), mode), [.dialogConfirm], "\(mode)")
            XCTAssertEqual(dialog(.tap(.back), mode), [.dialogCancel], "\(mode)")
            XCTAssertEqual(dialog(.hold(.back), mode), [.closeApp], "holding Back still closes the app")
        }
        // The rest moves through the dialog as through any window.
        XCTAssertEqual(dialog(.step(.down, fromStick: true)), [.focusMove(.down)])
        XCTAssertEqual(dialog(.press(.confirm)), [.focusActivate])
        XCTAssertEqual(dialog(.press(.cancel)), [.key(KeyChord(.escape))])
        // Without a dialog nothing changes.
        XCTAssertEqual(commands(.press(.menu)), [.openToolMenu])
        XCTAssertEqual(commands(.tap(.back)), [.back])
    }

    func testTheSplitPickerIsAGrid() {
        XCTAssertEqual(commands(.step(.down, fromStick: true), .picker), [.menuMove(.down)])
        XCTAssertEqual(commands(.step(.left, fromStick: false), .picker), [.menuMove(.left)])
        XCTAssertEqual(commands(.press(.confirm), .picker), [.menuChoose])
        XCTAssertEqual(commands(.press(.cancel), .picker), [.closeMenu])
        XCTAssertEqual(commands(.tap(.back), .picker), [.closeMenu])
        XCTAssertEqual(commands(.press(.rb), .picker), [.letterJump(forward: true)])
        XCTAssertEqual(commands(.press(.lb), .picker), [.letterJump(forward: false)])
        XCTAssertEqual(commands(.tap(.home), .picker), [.openQuickMenu])
        XCTAssertTrue(DesktopControls.leftStickSteps(layer: .picker, mode: .cursor))
        XCTAssertFalse(DesktopControls.rightStickScrolls(layer: .picker))
    }

    func testGridMovesClampsAndJumpsByLetter() {
        let names = ["Books", "Calendar", "Chess", "Contacts", "Maps", "Music", "Notes"]
        var grid = DesktopGrid(items: names, names: names, columns: 3)
        XCTAssertFalse(grid.move(.left))
        XCTAssertFalse(grid.move(.up))
        XCTAssertTrue(grid.move(.right))
        XCTAssertTrue(grid.move(.right))
        XCTAssertFalse(grid.move(.right), "the row ends at its last column")
        XCTAssertTrue(grid.move(.down))
        XCTAssertEqual(grid.selected, "Music")
        XCTAssertTrue(grid.move(.down), "down onto a shorter last row lands on its last item")
        XCTAssertEqual(grid.selected, "Notes")
        XCTAssertFalse(grid.move(.down))
        XCTAssertTrue(grid.move(.up))
        XCTAssertEqual(grid.selected, "Contacts")

        var letters = DesktopGrid(items: names, names: names, columns: 3)
        XCTAssertTrue(letters.jump(forward: true))
        XCTAssertEqual(letters.selected, "Calendar")
        XCTAssertTrue(letters.jump(forward: true))
        XCTAssertEqual(letters.selected, "Maps")
        XCTAssertTrue(letters.jump(forward: false))
        XCTAssertEqual(letters.selected, "Calendar")
        XCTAssertNil(DesktopGrid<String>(items: [], names: [], columns: 3).selected)
    }

    func testKeyboardLayerTable() {
        XCTAssertEqual(commands(.press(.confirm), .keyboard), [.keyboardPress])
        XCTAssertEqual(commands(.press(.cancel), .keyboard), [.keyboardDelete])
        XCTAssertEqual(commands(.press(.context), .keyboard), [.keyboardSpace])
        XCTAssertEqual(commands(.press(.rt), .keyboard), [.keyboardReturn])
        XCTAssertEqual(commands(.step(.left, fromStick: true), .keyboard), [.keyboardMove(.left)])
    }

    func testStrips() {
        for layer in [DesktopLayer.toolMenu, .editMenu, .quickMenu] {
            XCTAssertEqual(commands(.step(.right, fromStick: false), layer), [.menuMove(.right)])
            XCTAssertEqual(commands(.step(.left, fromStick: true), layer), [.menuMove(.left)])
            XCTAssertEqual(commands(.press(.confirm), layer), [.menuChoose])
            XCTAssertEqual(commands(.press(.cancel), layer), [.closeMenu])
            XCTAssertTrue(DesktopControls.leftStickSteps(layer: layer, mode: .cursor))
        }
        XCTAssertEqual(commands(.press(.menu), .toolMenu), [.closeMenu], "the button that opened it closes it")
        XCTAssertEqual(commands(.press(.rt), .editMenu), [.closeMenu])
        XCTAssertEqual(commands(.press(.menu), .editMenu), [])
        XCTAssertFalse(DesktopControls.rightStickScrolls(layer: .quickMenu), "never scrolls a game under the menu")
        XCTAssertTrue(DesktopControls.leftStickPoints(layer: .app, mode: .cursor))
        XCTAssertFalse(DesktopControls.leftStickPoints(layer: .keyboard, mode: .cursor))
        XCTAssertTrue(DesktopTool.tools(split: true).contains(.swapPane))
        XCTAssertFalse(DesktopTool.tools(split: false).contains(.swapPane))
        XCTAssertTrue(DesktopTool.tools(split: false).contains(.switchApp))
        XCTAssertTrue(DesktopTool.tools(split: false).contains(.hints), "the hints come back from any app")
        XCTAssertTrue(DesktopTool.tools(split: true).contains(.hints))
    }

    // MARK: Pointer

    func testPointerDeadzoneAndDirection() {
        XCTAssertEqual(PointerMotion.pointerDelta(CGVector(dx: 0.1, dy: 0), speed: .normal, elapsed: 1), .zero)
        let delta = PointerMotion.pointerDelta(CGVector(dx: 0, dy: 1), speed: .normal, elapsed: 0.5)
        XCTAssertEqual(delta.dx, 0, accuracy: 0.001)
        XCTAssertEqual(delta.dy, -PointerSpeed.normal.maximum / 2, accuracy: 0.001)
        XCTAssertGreaterThan(PointerMotion.scrollDelta(CGVector(dx: 0, dy: 1), elapsed: 0.1).dy, 0)
    }

    func testTouchpadSlidesButNeverJumpsOrJitters() {
        XCTAssertNil(PointerMotion.touchDelta(from: .zero, to: CGPoint(x: 0.5, y: 0.5)))
        XCTAssertNil(PointerMotion.touchDelta(from: CGPoint(x: -0.8, y: 0), to: CGPoint(x: 0.8, y: 0)))
        XCTAssertNil(PointerMotion.touchDelta(from: CGPoint(x: 0.1, y: 0.1), to: CGPoint(x: 0.101, y: 0.1)), "noise")
        let slide = PointerMotion.touchDelta(from: CGPoint(x: 0.1, y: 0.1), to: CGPoint(x: 0.2, y: 0.2))
        XCTAssertNotNil(slide)
        XCTAssertGreaterThan(slide?.dx ?? 0, 0)
        XCTAssertLessThan(slide?.dy ?? 0, 0)
        let gentle = PointerMotion.touchDelta(from: CGPoint(x: 0.1, y: 0), to: CGPoint(x: 0.2, y: 0), sensitivity: .veryLow)
        let quick = PointerMotion.touchDelta(from: CGPoint(x: 0.1, y: 0), to: CGPoint(x: 0.2, y: 0), sensitivity: .veryHigh)
        XCTAssertLessThan(gentle?.dx ?? 0, quick?.dx ?? 0)
        XCTAssertLessThan(TouchpadSensitivity.normal.span, 1100, "Normal is gentler than the first version")
    }

    // MARK: Layout

    func testAppAreaFillsWhatTheMenuBarAndDockLeave() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        XCTAssertEqual(DesktopLayout.appArea(screen: screen, visible: CGRect(x: 0, y: 0, width: 1000, height: 770)),
                       CGRect(x: 0, y: 0, width: 1000, height: 770), "the whole screen but the menu bar's strip")
        XCTAssertEqual(DesktopLayout.appArea(screen: screen, visible: screen, fraction: 0.9),
                       CGRect(x: 50, y: 40, width: 900, height: 720))
        // A 90-point Dock at the bottom and a 30-point menu bar at the top.
        let visible = CGRect(x: 0, y: 90, width: 1000, height: 680)
        let area = DesktopLayout.appArea(screen: screen, visible: visible)
        XCTAssertEqual(area.minY, 90)
        XCTAssertEqual(area.height, 680)
        XCTAssertTrue(visible.contains(area))
    }

    func testSplitPanes() {
        let area = CGRect(x: 0, y: 0, width: 1012, height: 512)
        let horizontal = DesktopLayout.panes(in: area, count: 2, orientation: .horizontal)
        XCTAssertEqual(horizontal, [CGRect(x: 0, y: 0, width: 500, height: 512), CGRect(x: 512, y: 0, width: 500, height: 512)])
        let vertical = DesktopLayout.panes(in: area, count: 2, orientation: .vertical)
        XCTAssertEqual(vertical[0].minY, 262, "the first pane is the top one in AppKit's y-up space")
        XCTAssertEqual(DesktopLayout.panes(in: area, count: 1, orientation: .vertical), [area])
    }

    func testCoordinateFlipsRoundTrip() {
        let rect = CGRect(x: 10, y: 20, width: 300, height: 200)
        let ax = DesktopLayout.axRect(fromAppKit: rect, mainHeight: 1000)
        XCTAssertEqual(ax, CGRect(x: 10, y: 780, width: 300, height: 200))
        XCTAssertEqual(DesktopLayout.appKitRect(fromAX: ax, mainHeight: 1000), rect)
    }

    func testATelevisionBesideTheMacKeepsItsOwnLocalCoordinates() {
        // A 1920 × 1080 television to the right of a 1470 × 956 display, bottoms aligned (AppKit, y up).
        let tv = CGRect(x: 1470, y: 0, width: 1920, height: 1080)
        XCTAssertEqual(DesktopLayout.local(CGRect(x: 1470, y: 1050, width: 1920, height: 30), in: tv),
                       CGRect(x: 0, y: 0, width: 1920, height: 30), "the strip at the television's top")
        XCTAssertEqual(DesktopLayout.local(CGRect(x: 1570, y: 0, width: 100, height: 50), in: tv),
                       CGRect(x: 100, y: 1030, width: 100, height: 50))
        let area = DesktopLayout.appArea(screen: tv, visible: CGRect(x: 1470, y: 0, width: 1920, height: 1050))
        XCTAssertEqual(area, CGRect(x: 1470, y: 0, width: 1920, height: 1050))
    }

    func testTitleBarConcealment() {
        let pane = CGRect(x: 100, y: 100, width: 800, height: 600)
        XCTAssertEqual(DesktopLayout.concealingTitleBar(pane: pane, titleBar: 28),
                       CGRect(x: 100, y: 72, width: 800, height: 628))
        XCTAssertNil(DesktopLayout.concealingTitleBar(pane: pane, titleBar: 52), "a toolbar stays visible")
        // Only a pane under the status bar hides its title bar: in a stacked split the lower pane keeps its own,
        // which would otherwise ride into the upper pane.
        let area = CGRect(x: 0, y: 0, width: 1920, height: 1048)
        let sideBySide = DesktopLayout.panes(in: area, count: 2, orientation: .horizontal)
        XCTAssertEqual(sideBySide.map { DesktopLayout.tucksTitleBar(pane: $0, area: area) }, [true, true])
        let stacked = DesktopLayout.panes(in: area, count: 2, orientation: .vertical)
        XCTAssertEqual(stacked.map { DesktopLayout.tucksTitleBar(pane: $0, area: area) }, [true, false])
        XCTAssertTrue(DesktopLayout.tucksTitleBar(pane: area, area: area))
        XCTAssertLessThanOrEqual(stacked[1].maxY + DesktopLayout.splitGap, stacked[0].minY + 1, "the halves never overlap")
        XCTAssertEqual(DesktopLayout.titleBarHeight(window: CGRect(x: 0, y: 200, width: 500, height: 400),
                                                    closeButton: CGRect(x: 8, y: 208, width: 12, height: 12)), 28)
    }

    // MARK: Spatial focus

    func testSpatialFocusPrefersAlignedNeighbours() {
        let current = CGRect(x: 0, y: 0, width: 100, height: 30)
        let candidates = [
            FocusCandidate(id: 1, frame: CGRect(x: 120, y: 0, width: 100, height: 30)),   // right, aligned
            FocusCandidate(id: 2, frame: CGRect(x: 110, y: 200, width: 100, height: 30)), // right, far below
            FocusCandidate(id: 3, frame: CGRect(x: 0, y: 60, width: 100, height: 30)),    // below
            FocusCandidate(id: 4, frame: CGRect(x: 300, y: 50, width: 100, height: 30)),  // below, far right
        ]
        XCTAssertEqual(SpatialFocus.next(from: current, direction: .right, among: candidates)?.id, 1)
        XCTAssertEqual(SpatialFocus.next(from: current, direction: .down, among: candidates)?.id, 3)
        XCTAssertNil(SpatialFocus.next(from: current, direction: .left, among: candidates))
        XCTAssertNil(SpatialFocus.next(from: current, direction: .up, among: candidates))
        XCTAssertEqual(SpatialFocus.initial(among: candidates, in: CGRect(x: 0, y: 0, width: 500, height: 500))?.id, 1)
    }

    func testAXRoles() {
        XCTAssertTrue(AXRoles.isTextInput(role: "AXTextField", subrole: nil))
        XCTAssertTrue(AXRoles.isTextInput(role: "AXTextField", subrole: "AXSecureTextField"))
        XCTAssertFalse(AXRoles.isTextInput(role: "AXButton", subrole: nil))
        let window = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        XCTAssertTrue(AXRoles.isNavigable(role: "AXLink", subrole: nil, pressable: true,
                                          frame: CGRect(x: 10, y: 10, width: 80, height: 20), window: window))
        XCTAssertFalse(AXRoles.isNavigable(role: "AXGroup", subrole: nil, pressable: true,
                                           frame: CGRect(x: 0, y: 0, width: 900, height: 900), window: window))
        XCTAssertTrue(AXRoles.isNavigable(role: "AXGroup", subrole: nil, pressable: true,
                                          frame: CGRect(x: 0, y: 0, width: 90, height: 90), window: window))
        XCTAssertFalse(AXRoles.isNavigable(role: "AXButton", subrole: nil, pressable: true,
                                           frame: CGRect(x: 2000, y: 0, width: 90, height: 90), window: window))
    }
}

final class DesktopPromptTests: XCTestCase {
    func testBackIsTheTopButtonOnEveryBrand() {
        XCTAssertEqual(DesktopButton.back.prompt(nintendo: false), .y, "Xbox Y, PlayStation triangle")
        XCTAssertEqual(DesktopButton.back.prompt(nintendo: true), .x, "Nintendo X")
        XCTAssertEqual(DesktopButton.context.prompt(nintendo: false), .x)
        XCTAssertEqual(DesktopButton.context.prompt(nintendo: true), .y)
        XCTAssertTrue(DesktopButton.nintendoPrompts(style: .automatic, connected: .nintendo))
        XCTAssertFalse(DesktopButton.nintendoPrompts(style: .xbox, connected: .nintendo))
        XCTAssertTrue(DesktopButton.nintendoPrompts(style: .nintendo, connected: .xbox))
    }
}

final class BackButtonTests: XCTestCase {
    func testFindsBackButtonsByLabelOrIdentifierInSeveralLanguages() {
        XCTAssertTrue(AXRoles.isBackButton(role: "AXButton", labels: ["Back"], identifier: nil))
        XCTAssertTrue(AXRoles.isBackButton(role: "AXButton", labels: [nil, " Atrás "], identifier: nil))
        XCTAssertTrue(AXRoles.isBackButton(role: "AXButton", labels: ["返回"], identifier: nil))
        XCTAssertTrue(AXRoles.isBackButton(role: "AXButton", labels: [], identifier: "BackButton"))
        XCTAssertTrue(AXRoles.isBackButton(role: "AXButton", labels: [], identifier: "toolbar_back"))
        XCTAssertFalse(AXRoles.isBackButton(role: "AXButton", labels: ["Backup"], identifier: "backupNow"))
        XCTAssertTrue(AXRoles.isBackButton(role: "AXButton", labels: [], identifier: "navigation-go-back"))
        XCTAssertFalse(AXRoles.isBackButton(role: "AXLink", labels: ["Back"], identifier: nil), "a page's link is the page's")
        XCTAssertFalse(AXRoles.isBackButton(role: "AXButton", labels: ["Background"], identifier: "color"))
    }
}

final class QuickMenuChordTests: XCTestCase {
    func testViewAndMenuHeldTogetherOpenTheQuickMenuEvenInAGame() {
        var machine = DesktopInputMachine()
        _ = machine.step(DesktopPad(buttons: [.view]), at: 0, stickSteps: false)
        _ = machine.step(DesktopPad(buttons: [.view, .menu]), at: 0.1, stickSteps: false)
        XCTAssertEqual(machine.step(DesktopPad(buttons: [.view, .menu]), at: 0.4, stickSteps: false), [])
        XCTAssertEqual(machine.step(DesktopPad(buttons: [.view, .menu]), at: 0.6, stickSteps: false), [.chord])
        XCTAssertEqual(machine.step(DesktopPad(buttons: [.view, .menu]), at: 1.5, stickSteps: false), [],
                       "once, and View's own hold never fires")
        XCTAssertEqual(machine.step(DesktopPad(), at: 1.6, stickSteps: false),
                       [.release(.view, held: true), .release(.menu, held: true)], "no tap either")
        XCTAssertEqual(DesktopControls.commands(for: .chord, layer: .passthrough, mode: .focus), [.openQuickMenu])
        XCTAssertEqual(DesktopControls.commands(for: .chord, layer: .quickMenu, mode: .focus), [.closeMenu])
    }
}
