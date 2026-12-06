import AppKit
import SwiftUI

/// Menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, checked: Bool = false, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        state = checked ? .on : .off
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func run() { handler() }
}

/// Content view of the overlay window: drag anywhere to move it,
/// drag the bottom-right corner to resize it.
final class InteractionView: NSView {
    static let gripSize: CGFloat = 24

    var onResizeBegin: (() -> Void)?
    var onResize: ((CGFloat) -> Void)?   // new width / width at drag start
    var onResizeEnd: (() -> Void)?
    var onHover: ((Bool) -> Void)?

    private var resizeStart: (mouse: NSPoint, width: CGFloat)?
    private var trackingArea: NSTrackingArea?

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func inGrip(_ event: NSEvent) -> Bool {
        let p = convert(event.locationInWindow, from: nil)
        return p.x > bounds.maxX - Self.gripSize && p.y < bounds.minY + Self.gripSize
    }

    override func mouseDown(with event: NSEvent) {
        if inGrip(event) {
            resizeStart = (NSEvent.mouseLocation, bounds.width)
            onResizeBegin?()
        } else {
            NSCursor.closedHand.set()
            window?.performDrag(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = resizeStart, start.width > 0 else { return }
        let dx = NSEvent.mouseLocation.x - start.mouse.x
        onResize?((start.width + dx) / start.width)
    }

    override func mouseUp(with event: NSEvent) {
        if resizeStart != nil {
            resizeStart = nil
            onResizeEnd?()
        }
        updateCursor(event)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true); updateCursor(event) }
    override func mouseMoved(with event: NSEvent) { updateCursor(event) }
    override func mouseExited(with event: NSEvent) {
        if resizeStart == nil { onHover?(false) }
        NSCursor.arrow.set()
    }

    private func updateCursor(_ event: NSEvent) {
        if inGrip(event) {
            if #available(macOS 15.0, *) {
                NSCursor.frameResize(position: .bottomRight, directions: .all).set()
            } else {
                NSCursor.crosshair.set()
            }
        } else {
            NSCursor.openHand.set()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    enum Mode: String { case always, onLayer }

    private static let minScale = 0.5
    private static let maxScale = 2.5

    private let model = OverlayModel()
    private let hid = HIDLink()
    private let defaults = UserDefaults.standard
    private var panel: NSPanel!
    private var hosting: NSHostingView<OverlayView>!
    private var statusItem: NSStatusItem!
    private var resizeStartScale = 1.0

    private var mode: Mode {
        get { Mode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .always }
        set { defaults.set(newValue.rawValue, forKey: "mode"); refresh() }
    }
    private var opacity: Double {
        get { defaults.object(forKey: "opacity") as? Double ?? 0.9 }
        set { defaults.set(newValue, forKey: "opacity"); refresh() }
    }
    private var scale: Double {
        get { defaults.object(forKey: "scale") as? Double ?? 1.0 }
        set {
            let clamped = min(max(newValue, Self.minScale), Self.maxScale)
            defaults.set(clamped, forKey: "scale")
            model.scale = clamped
            resizeKeepingTopLeft()
        }
    }
    /// Locked: the overlay ignores the mouse (clicks go to the window below).
    private var locked: Bool {
        get { defaults.bool(forKey: "locked") }
        set { defaults.set(newValue, forKey: "locked"); refresh() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.scale = scale
        setupPanel()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "⌨︎"

        hid.onConnectionChange = { [weak self] connected in
            self?.model.connected = connected
            if !connected { self?.model.keyboardLayer = .base }
            self?.refresh()
        }
        hid.onState = { [weak self] state in self?.apply(state) }
        hid.start()
        refresh()
    }

    // MARK: Keyboard state

    private func apply(_ state: HIDLink.State) {
        model.keyboardLayer = LayerID(rawValue: state.highestLayer) ?? .base
        let def = state.defaultLayerState == 0 ? 0 : 31 - state.defaultLayerState.leadingZeroBitCount
        model.defaultLayer = LayerID(rawValue: def) ?? .base
        updateVisibility()
    }

    // MARK: Panel

    private func setupPanel() {
        hosting = NSHostingView(rootView: OverlayView(model: model))
        let size = hosting.fittingSize
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = true

        let container = InteractionView(frame: NSRect(origin: .zero, size: size))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        container.onHover = { [weak self] hovering in self?.model.hovering = hovering }
        container.onResizeBegin = { [weak self] in
            guard let self else { return }
            self.resizeStartScale = self.scale
        }
        container.onResize = { [weak self] factor in
            guard let self else { return }
            self.scale = self.resizeStartScale * Double(factor)
        }
        container.onResizeEnd = { [weak self] in self?.refresh() }
        panel.contentView = container

        panel.alphaValue = 0
        panel.setFrameOrigin(savedOrigin(for: size) ?? defaultOrigin(for: size))
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.defaults.set(NSStringFromPoint(self.panel.frame.origin), forKey: "origin")
        }
    }

    private func defaultOrigin(for size: NSSize) -> NSPoint {
        let frame = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        return NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 24)
    }

    private func savedOrigin(for size: NSSize) -> NSPoint? {
        guard let string = defaults.string(forKey: "origin") else { return nil }
        let origin = NSPointFromString(string)
        let rect = NSRect(origin: origin, size: size)
        return NSScreen.screens.contains { $0.frame.intersects(rect) } ? origin : nil
    }

    private func resizeKeepingTopLeft() {
        let old = panel.frame
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        let origin = NSPoint(x: old.minX, y: old.maxY - size.height)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        defaults.set(NSStringFromPoint(origin), forKey: "origin")
    }

    private func updateVisibility() {
        let show = model.previewLayer != nil || mode == .always || !model.shownLayer.isBaseLike
        // Hidden or locked: let clicks through to the windows below.
        panel.ignoresMouseEvents = locked || !show
        let target = show ? opacity : 0
        guard abs(panel.alphaValue - target) > 0.001 else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = show ? 0.05 : 0.15
            panel.animator().alphaValue = target
        }
    }

    private func refresh() {
        updateVisibility()
        statusItem.menu = buildMenu()
    }

    // MARK: Menu

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let status = NSMenuItem(title: model.connected
                                ? "Corne verbunden"
                                : "Corne nicht verbunden (Overlay-Firmware geflasht?)",
                                action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        menu.addItem(ActionItem("Immer anzeigen", checked: mode == .always) { [weak self] in self?.mode = .always })
        menu.addItem(ActionItem("Nur beim Halten eines Layers", checked: mode == .onLayer) { [weak self] in self?.mode = .onLayer })

        let sizeMenu = NSMenu()
        for (title, value) in [("Klein", 0.8), ("Mittel", 1.0), ("Groß", 1.25), ("Sehr groß", 1.5)] {
            sizeMenu.addItem(ActionItem(title, checked: abs(scale - value) < 0.01) { [weak self] in self?.scale = value; self?.refresh() })
        }
        menu.addItem(submenu("Größe", sizeMenu))

        let opacityMenu = NSMenu()
        for value in [0.5, 0.7, 0.9, 1.0] {
            opacityMenu.addItem(ActionItem("\(Int(value * 100)) %", checked: abs(opacity - value) < 0.01) { [weak self] in self?.opacity = value })
        }
        menu.addItem(submenu("Deckkraft", opacityMenu))

        menu.addItem(ActionItem("Fixieren (Klicks durchlassen)", checked: locked) { [weak self] in
            guard let self else { return }
            self.locked.toggle()
        })
        menu.addItem(ActionItem("Position und Größe zurücksetzen") { [weak self] in
            guard let self else { return }
            self.defaults.removeObject(forKey: "origin")
            self.scale = 1.0
            self.panel.setFrameOrigin(self.defaultOrigin(for: self.panel.frame.size))
            self.refresh()
        })

        let previewMenu = NSMenu()
        previewMenu.addItem(ActionItem("Aus (der Tastatur folgen)", checked: model.previewLayer == nil) { [weak self] in
            self?.model.previewLayer = nil; self?.refresh()
        })
        previewMenu.addItem(.separator())
        for layer in LayerID.allCases {
            previewMenu.addItem(ActionItem(layer.name, checked: model.previewLayer == layer) { [weak self] in
                self?.model.previewLayer = layer; self?.refresh()
            })
        }
        menu.addItem(submenu("Layer-Vorschau", previewMenu))

        menu.addItem(.separator())
        menu.addItem(ActionItem("Beenden", key: "q") { NSApp.terminate(nil) })
        return menu
    }

    private func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }
}

// `KeyboardOverlay --render <dir>` writes one PNG per layer (for checking the look) and exits.
if let flag = CommandLine.arguments.firstIndex(of: "--render"), flag + 1 < CommandLine.arguments.count {
    let dir = URL(fileURLWithPath: CommandLine.arguments[flag + 1])
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    MainActor.assumeIsolated {
    for layer in LayerID.allCases {
        let model = OverlayModel()
        model.connected = true
        model.keyboardLayer = layer
        let renderer = ImageRenderer(content: OverlayView(model: model))
        renderer.scale = 2
        if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: dir.appendingPathComponent("\(layer.rawValue)-\(layer.name).png"))
        }
    }
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
