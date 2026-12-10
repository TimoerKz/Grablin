import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit
import UniformTypeIdentifiers
import ServiceManagement
import SwiftUI

// Fill in your donation page (Ko-fi, GitHub Sponsors, ...). Empty = menu item hidden.
let coffeeURL = "https://ko-fi.com/timoer"

enum Prefs {
    static let d = UserDefaults.standard
    static func registerDefaults() {
        d.register(defaults: [
            "copyToClipboard": true, "autoSave": false, "showThumbnail": true,
            "thumbnailSeconds": 5, "historyLimit": 25, "showCursor": false, "showInDock": false,
            "openSettingsOnLaunch": true,
            "saveFolder": NSHomeDirectory() + "/Pictures"
        ])
    }
    static func bool(_ key: String) -> Bool { d.bool(forKey: key) }
    static var historyLimit: Int { d.integer(forKey: "historyLimit") }
    static let historyChoices = [0, 10, 25, 50]
    static var seconds: Int { d.integer(forKey: "thumbnailSeconds") }
    static let durations = [5, 10, 30, 60, 120, 300, 0]
    static func durationTitle(_ s: Int) -> String {
        s == 0 ? "Until dismissed" : s < 60 ? "\(s) seconds" : s == 60 ? "1 minute" : "\(s / 60) minutes"
    }
    static var folder: URL { URL(fileURLWithPath: d.string(forKey: "saveFolder") ?? NSHomeDirectory()) }
    static func fileName() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
        return "Snip \(f.string(from: Date())).png"
    }
}

struct Shortcut {
    var keyCode: UInt32
    var modifiers: UInt32   // Carbon flags
    var key: String

    var display: String {
        var t = ""
        if modifiers & UInt32(controlKey) != 0 { t += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { t += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { t += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { t += "⌘" }
        return t + key
    }
}

enum Action: Int, CaseIterable {
    case region = 1, fullScreen = 2, history = 3

    var title: String {
        switch self {
        case .region: return "New Snip"
        case .fullScreen: return "Capture Full Screen"
        case .history: return "Recent Snips"
        }
    }
    var fallback: Shortcut {
        let mods = UInt32(cmdKey | shiftKey)
        switch self {
        case .region: return Shortcut(keyCode: UInt32(kVK_ANSI_2), modifiers: mods, key: "2")
        case .fullScreen: return Shortcut(keyCode: UInt32(kVK_ANSI_1), modifiers: mods, key: "1")
        case .history: return Shortcut(keyCode: UInt32(kVK_ANSI_H), modifiers: UInt32(controlKey | optionKey), key: "H")
        }
    }
    var shortcut: Shortcut {
        guard let d = UserDefaults.standard.dictionary(forKey: "shortcut\(rawValue)"),
              let code = d["code"] as? Int, let mods = d["mods"] as? Int, let key = d["key"] as? String
        else { return fallback }
        return Shortcut(keyCode: UInt32(code), modifiers: UInt32(mods), key: key)
    }
    func save(_ s: Shortcut) {
        UserDefaults.standard.set(["code": Int(s.keyCode), "mods": Int(s.modifiers), "key": s.key],
                                  forKey: "shortcut\(rawValue)")
    }
}

func shortcut(from event: NSEvent) -> Shortcut? {
    let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15"]
    let flags = event.modifierFlags
    var mods = 0
    if flags.contains(.command) { mods |= cmdKey }
    if flags.contains(.shift) { mods |= shiftKey }
    if flags.contains(.option) { mods |= optionKey }
    if flags.contains(.control) { mods |= controlKey }
    let code = Int(event.keyCode)
    if let name = functionKeys[code] {
        return Shortcut(keyCode: UInt32(code), modifiers: UInt32(mods), key: name)
    }
    // Other keys need Cmd, Option or Control, otherwise normal typing would be captured.
    guard mods & (cmdKey | optionKey | controlKey) != 0 else { return nil }
    var key = (event.characters(byApplyingModifiers: []) ?? "").uppercased()
    if code == kVK_Space { key = "Space" }
    guard !key.isEmpty else { return nil }
    return Shortcut(keyCode: UInt32(code), modifiers: UInt32(mods), key: key)
}

final class SettingsModel: ObservableObject {
    unowned let app: AppDelegate
    init(app: AppDelegate) { self.app = app }
    func refresh() { objectWillChange.send() }

    func flag(_ key: String) -> Binding<Bool> {
        Binding(get: { Prefs.bool(key) }, set: { value in
            Prefs.d.set(value, forKey: key)
            if key == "showInDock" { self.app.dockSettingChanged() }
            self.refresh()
        })
    }
    var login: Binding<Bool> {
        Binding(get: { SMAppService.mainApp.status == .enabled },
                set: { self.app.setLogin($0); self.refresh() })
    }
    var historyLimit: Binding<Int> {
        Binding(get: { Prefs.historyLimit },
                set: { Prefs.d.set($0, forKey: "historyLimit"); self.app.history.trim(); self.refresh() })
    }
    var seconds: Binding<Int> {
        Binding(get: { Prefs.seconds },
                set: { Prefs.d.set($0, forKey: "thumbnailSeconds"); self.refresh() })
    }
}

struct GeneralView: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        VStack(spacing: 0) {
            form
            if !coffeeURL.isEmpty { supportBar }
        }
    }

    private var supportBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Enjoying Grablin?").font(.system(size: 13, weight: .semibold))
                Text("It's free. A small donation keeps it going.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: { model.app.coffee() }) {
                Label("Support Grablin", systemImage: "heart.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Capsule().fill(LinearGradient(colors: [Color(red: 1.0, green: 0.67, blue: 0.27), Color(red: 0.94, green: 0.38, blue: 0.25)],
                                                              startPoint: .top, endPoint: .bottom)))
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var form: some View {
        Form {
            Section("Startup") {
                Toggle("Start Grablin at login", isOn: model.login)
                Toggle("Show this window when Grablin starts", isOn: model.flag("openSettingsOnLaunch"))
            }
            Section("Appearance") {
                Toggle("Show icon in the Dock", isOn: model.flag("showInDock"))
            }
            Section {
                LabeledContent("Take a screenshot now") {
                    Button("New Snip") { model.app.startSnip() }.buttonStyle(.borderedProminent)
                }
            }
        }.formStyle(.grouped)
    }
}

struct CaptureView: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        Form {
            Section("After capture") {
                Toggle("Copy to clipboard", isOn: model.flag("copyToClipboard"))
                Toggle("Show preview", isOn: model.flag("showThumbnail"))
                Picker("Preview stays for", selection: model.seconds) {
                    ForEach(Prefs.durations, id: \.self) { Text(Prefs.durationTitle($0)).tag($0) }
                }.disabled(!Prefs.bool("showThumbnail"))
            }
            Section {
                Picker("Keep recent snips", selection: model.historyLimit) {
                    ForEach(Prefs.historyChoices, id: \.self) { Text($0 == 0 ? "Off" : "Last \($0)").tag($0) }
                }
                LabeledContent("Stored on this Mac only") {
                    Button("Show Recent Snips") { model.app.showHistory() }
                    Button("Clear") { model.app.history.clear() }
                }
            } header: {
                Text("History")
            }
            Section("Saving") {
                Toggle("Save every snip automatically", isOn: model.flag("autoSave"))
                LabeledContent("Folder") {
                    Text(Prefs.folder.path).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                    Button("Choose…") { model.app.chooseFolder() }
                }
            }
            Section("Image") {
                Toggle("Include mouse pointer", isOn: model.flag("showCursor"))
            }
        }.formStyle(.grouped)
    }
}

struct ShortcutsView: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        Form {
            Section {
                ForEach(Action.allCases, id: \.rawValue) { action in
                    LabeledContent(action.title) {
                        Button {
                            model.app.record(action)
                        } label: {
                            Text(model.app.recording == action ? "Press shortcut…" : action.shortcut.display)
                                .frame(minWidth: 130)
                        }
                    }
                }
            } header: {
                Text("Global shortcuts")
            } footer: {
                Text("Click a shortcut and press the new keys. Esc cancels.").foregroundStyle(.secondary)
            }
            Section {
                Button("Restore Defaults") { model.app.resetShortcuts() }
            }
        }.formStyle(.grouped)
    }
}

final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

extension Notification.Name {
    static let snapModeChanged = Notification.Name("snapModeChanged")
}

// What a click on the frozen screen captures. Remembered between snips.
enum CaptureMode: Int, CaseIterable {
    case rectangle, window, fullScreen, text, markup

    var title: String {
        switch self {
        case .rectangle: return "Rectangle"
        case .window: return "Window"
        case .fullScreen: return "Full screen"
        case .text: return "Text"
        case .markup: return "Quick markup"
        }
    }
    var symbol: String {
        switch self {
        case .rectangle: return "rectangle.dashed"
        case .window: return "macwindow"
        case .fullScreen: return "display"
        case .text: return "text.viewfinder"
        case .markup: return "pencil.tip.crop.circle"
        }
    }
    // Rectangle, Text and Quick markup all let you drag a region.
    var dragsRegion: Bool { self == .rectangle || self == .text || self == .markup }
    // These two keep the selection open afterwards (resizable, with a floating bar).
    var keepsOpen: Bool { self == .text || self == .markup }
    static var current: CaptureMode {
        get { CaptureMode(rawValue: Prefs.d.integer(forKey: "captureMode")) ?? .rectangle }
        set {
            Prefs.d.set(newValue.rawValue, forKey: "captureMode")
            NotificationCenter.default.post(name: .snapModeChanged, object: nil)
        }
    }
}

final class SelectionView: NSView {
    private let image: CGImage
    private let windows: [NSRect]   // view coordinates, front to back
    private var start: NSPoint?
    private var selection = NSRect.zero
    var onDone: ((CGImage?, NSSize) -> Void)?
    var onCopiedText: ((String) -> Void)?
    private var session: RegionSession?

    init(image: CGImage, size: NSSize, windows: [NSRect]) {
        self.image = image
        self.windows = windows
        super.init(frame: NSRect(origin: .zero, size: size))
        NotificationCenter.default.addObserver(self, selector: #selector(modeChanged), name: .snapModeChanged, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { NotificationCenter.default.removeObserver(self) }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
        addCursorRect(toolbarRect, cursor: .arrow)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        modeChanged()
    }

    private var scale: CGFloat { CGFloat(image.width) / bounds.width }

    // MARK: toolbar (drawn here, so it is part of the frozen screen)

    private static let barFont = NSFont.systemFont(ofSize: 12.5, weight: .medium)

    private var segments: [(mode: CaptureMode, rect: NSRect)] {
        let height: CGFloat = 32, gap: CGFloat = 2, pad: CGFloat = 5
        let widths = CaptureMode.allCases.map { mode -> CGFloat in
            ceil((mode.title as NSString).size(withAttributes: [.font: Self.barFont]).width) + 46
        }
        let total = widths.reduce(0, +) + gap * CGFloat(widths.count - 1) + 2 * pad
        var x = (bounds.width - total) / 2 + pad
        let y = bounds.height - 56 - height
        return CaptureMode.allCases.enumerated().map { index, mode in
            defer { x += widths[index] + gap }
            return (mode, NSRect(x: x, y: y, width: widths[index], height: height))
        }
    }

    private var toolbarRect: NSRect {
        guard let first = segments.first?.rect, let last = segments.last?.rect else { return .zero }
        return first.union(last).insetBy(dx: -5, dy: -5)
    }

    private func symbolImage(_ name: String, _ tint: NSColor) -> NSImage? {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)) else { return nil }
        return NSImage(size: base.size, flipped: false) { r in
            base.draw(in: r)
            tint.set()
            r.fill(using: .sourceAtop)
            return true
        }
    }

    private func drawToolbar() {
        let bar = NSBezierPath(roundedRect: toolbarRect, xRadius: 15, yRadius: 15)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowBlurRadius = 14
        shadow.shadowOffset = NSSize(width: 0, height: -3)
        shadow.set()
        NSColor(white: 0.17, alpha: 0.97).setFill()
        bar.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor(white: 1, alpha: 0.28).setStroke()
        bar.lineWidth = 1
        bar.stroke()
        for (mode, rect) in segments {
            let active = mode == CaptureMode.current
            if active {
                NSColor.systemOrange.setFill()
                NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
            }
            let tint = NSColor(white: 1, alpha: active ? 1 : 0.78)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12.5, weight: active ? .semibold : .medium),
                .foregroundColor: tint
            ]
            let text = mode.title as NSString
            let size = text.size(withAttributes: attrs)
            let icon = symbolImage(mode.symbol, tint)
            let iconWidth = icon?.size.width ?? 0
            let content = iconWidth + 7 + size.width
            let x0 = rect.midX - content / 2
            icon?.draw(at: NSPoint(x: x0, y: rect.midY - (icon?.size.height ?? 0) / 2), from: .zero, operation: .sourceOver, fraction: 1)
            text.draw(at: NSPoint(x: x0 + iconWidth + 7, y: rect.midY - size.height / 2), withAttributes: attrs)
        }
        let hint = "Esc to cancel" as NSString
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor(white: 1, alpha: 0.7)
        ]
        let hintSize = hint.size(withAttributes: hintAttrs)
        hint.draw(at: NSPoint(x: bounds.midX - hintSize.width / 2, y: toolbarRect.minY - hintSize.height - 8), withAttributes: hintAttrs)
    }

    // MARK: drawing

    override func draw(_ dirtyRect: NSRect) {
        let frozen = NSImage(cgImage: image, size: bounds.size)
        frozen.draw(in: bounds)
        NSColor.black.withAlphaComponent(0.4).setFill()
        bounds.fill(using: .sourceOver)
        let selection = session?.selection ?? self.selection
        if !selection.isEmpty {
            frozen.draw(in: selection, from: selection, operation: .copy, fraction: 1)
            NSColor.white.setStroke()
            let outline = NSBezierPath(rect: selection)
            outline.lineWidth = CaptureMode.current.dragsRegion ? 1 : 2
            outline.stroke()
            let label = " \(Int(selection.width * scale)) x \(Int(selection.height * scale)) px "
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                .foregroundColor: NSColor.white,
                .backgroundColor: NSColor.black.withAlphaComponent(0.75)
            ]
            let y = selection.minY > 22 ? selection.minY - 20 : selection.minY + 4
            label.draw(at: NSPoint(x: selection.minX, y: y), withAttributes: attrs)
        }
        session?.draw()
        drawToolbar()
    }

    // MARK: modes

    private func target(at p: NSPoint) -> NSRect {
        switch CaptureMode.current {
        case .rectangle, .text, .markup: return .zero
        case .window: return windows.first { $0.contains(p) } ?? .zero
        case .fullScreen: return bounds
        }
    }

    private func updateHover() {
        guard !CaptureMode.current.dragsRegion, let w = window else { return }
        let p = convert(w.mouseLocationOutsideOfEventStream, from: nil)
        selection = bounds.contains(p) && !toolbarRect.contains(p) ? target(at: p) : .zero
    }

    @objc private func modeChanged() {
        session?.teardown()
        session = nil
        start = nil
        selection = .zero
        updateHover()
        needsDisplay = true
    }

    private func complete(_ rect: NSRect) {
        // CGImage has its origin top-left, the view bottom-left.
        let px = NSRect(x: rect.minX * scale,
                        y: (bounds.height - rect.maxY) * scale,
                        width: rect.width * scale,
                        height: rect.height * scale).integral
        onDone?(image.cropping(to: px), rect.size)
    }

    // MARK: mouse and keys

    override func mouseMoved(with event: NSEvent) {
        guard !CaptureMode.current.dragsRegion else { return }
        let p = convert(event.locationInWindow, from: nil)
        selection = toolbarRect.contains(p) ? .zero : target(at: p)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        let p = convert(event.locationInWindow, from: nil)
        if let hit = segments.first(where: { $0.rect.insetBy(dx: -2, dy: -6).contains(p) }) {
            CaptureMode.current = hit.mode
            return
        }
        if toolbarRect.contains(p) { return }
        if let s = session {
            if s.mouseDown(p) { return }
            s.teardown()
            session = nil
        }
        if !CaptureMode.current.dragsRegion {
            if !selection.isEmpty { complete(selection) }
            return
        }
        start = p
        selection = .zero
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if let s = session, s.isTracking {
            s.mouseDragged(convert(event.locationInWindow, from: nil))
            return
        }
        guard let s = start else { return }
        let p = convert(event.locationInWindow, from: nil)
        selection = NSRect(x: min(s.x, p.x), y: min(s.y, p.y),
                           width: abs(p.x - s.x), height: abs(p.y - s.y)).intersection(bounds)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let s = session, s.isTracking { s.mouseUp(); return }
        guard start != nil else { return }
        start = nil
        guard selection.width > 2, selection.height > 2 else { return }
        if CaptureMode.current.keepsOpen { startSession() } else { complete(selection) }
    }

    private func startSession() {
        let s = RegionSession(view: self, image: image, scale: scale, mode: CaptureMode.current, selection: selection)
        s.onFinish = { [weak self] result, size in self?.onDone?(result, size) }
        s.onCopy = { [weak self] text in self?.onCopiedText?(text) }
        session = s
        needsDisplay = true
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        if let s = session, s.keyDown(event) { return }
        switch Int(event.keyCode) {
        case kVK_Escape: onDone?(nil, .zero)
        case kVK_Return: onDone?(image, bounds.size)   // whole screen
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "r", "1": CaptureMode.current = .rectangle
            case "w", "2": CaptureMode.current = .window
            case "f", "3": CaptureMode.current = .fullScreen
            case "t", "4": CaptureMode.current = .text
            case "e", "5": CaptureMode.current = .markup
            default: break
            }
        }
    }
}

final class FirstMouseButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class PreviewCard: NSView {
    var onHover: ((Bool) -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

// Drag handle dots; clicks fall through to the card, which moves the window.
final class GripView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 1, alpha: 0.45).setFill()
        for column in 0..<4 {
            for row in 0..<2 {
                NSBezierPath(ovalIn: NSRect(x: bounds.midX - 14 + CGFloat(column) * 8, y: bounds.midY - 5 + CGFloat(row) * 6,
                                            width: 3, height: 3)).fill()
            }
        }
    }
}

// One floating preview: movable, and stays on screen when pinned.
final class PreviewController: NSObject {
    private let image: NSImage
    private let png: Data
    private let screen: NSScreen
    private let panel: NSPanel
    private let card = PreviewCard()
    private let thumb = PreviewImage()
    private let grip = GripView()
    private var closeButton = FirstMouseButton()
    private var buttons: [FirstMouseButton] = []
    private var timer: Timer?
    private(set) var pinned = false
    var onSave: ((Data) -> Void)?
    var onEdit: ((Data, NSSize) -> Void)?
    var onClose: ((PreviewController) -> Void)?
    var onPin: ((PreviewController) -> Void)?
    var onHistory: (() -> Void)?
    private var historyButton = FirstMouseButton()

    init(image: NSImage, png: Data, screen: NSScreen) {
        self.image = image
        self.png = png
        self.screen = screen
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false   // NSPanel hides itself by default when Grablin is not active
        panel.canHide = false             // stays visible after NSApp.hide in finish()
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        panel.appearance = NSAppearance(named: .darkAqua)
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(white: 0.17, alpha: 1).cgColor
        card.layer?.borderColor = NSColor(white: 1, alpha: 0.28).cgColor
        card.layer?.borderWidth = 1
        card.layer?.cornerRadius = 10
        card.layer?.masksToBounds = true
        thumb.wantsLayer = true
        thumb.layer?.backgroundColor = NSColor(white: 0.09, alpha: 1).cgColor
        thumb.layer?.cornerRadius = 6
        thumb.layer?.borderWidth = 1
        thumb.layer?.borderColor = NSColor(white: 1, alpha: 0.38).cgColor
        card.toolTip = "Drag to move."
        card.onHover = { [weak self] inside in
            if inside { self?.timer?.invalidate() } else { self?.startTimer() }
        }

        thumb.image = image
        thumb.imageScaling = .scaleProportionallyUpOrDown
        thumb.toolTip = "Drag into another app, or click to edit."
        thumb.png = png
        thumb.onClick = { [weak self] in self?.edit() }
        thumb.onDragged = { [weak self] in
            guard let self = self, !self.pinned else { return }
            self.close()
        }
        card.addSubview(thumb)
        card.addSubview(grip)

        closeButton = button("xmark", "Close", #selector(close))
        historyButton = button("clock.arrow.circlepath", "Recent Snips", #selector(openHistory))
        buttons = [button("pencil", "Edit", #selector(edit)),
                   button("doc.on.doc", "Copy", #selector(copyImage)),
                   button("square.and.arrow.down", "Save…", #selector(save)),
                   button("pin", "Pin on screen", #selector(togglePin))]
        panel.contentView = card

        let area = screen.visibleFrame
        let size = cardSize()
        layout(NSRect(x: area.maxX - size.width - 16, y: area.minY + 16, width: size.width, height: size.height))
        panel.orderFrontRegardless()
        startTimer()
    }

    private func button(_ symbol: String, _ title: String, _ action: Selector) -> FirstMouseButton {
        let b = FirstMouseButton(frame: .zero)
        b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .medium))
        b.contentTintColor = NSColor(white: 0.93, alpha: 1)
        b.imagePosition = .imageOnly
        b.isBordered = false
        b.toolTip = title
        b.target = self
        b.action = action
        card.addSubview(b)
        return b
    }

    // Small as a preview; real size (limited to most of the screen) when pinned.
    private func cardSize() -> NSSize {
        let area = screen.visibleFrame
        var w: CGFloat = 244
        var h = min(max(w * image.size.height / max(image.size.width, 1), 70), 170)
        if pinned {
            let scale = min(1, area.width * 0.8 / max(image.size.width, 1), area.height * 0.8 / max(image.size.height, 1))
            w = max(image.size.width * scale, 244)
            h = max(image.size.height * scale, 70)
        }
        return NSSize(width: w + 16, height: h + 62)
    }

    private func layout(_ frame: NSRect) {
        panel.setFrame(frame, display: false)
        let w = frame.width, h = frame.height
        card.frame = NSRect(origin: .zero, size: frame.size)
        thumb.frame = NSRect(x: 8, y: 36, width: w - 16, height: h - 62)
        grip.frame = NSRect(x: w / 2 - 30, y: h - 24, width: 60, height: 22)
        closeButton.frame = NSRect(x: 6, y: h - 24, width: 22, height: 22)
        historyButton.frame = NSRect(x: w - 28, y: h - 24, width: 22, height: 22)
        let slot = (w - 16) / CGFloat(buttons.count)
        for (index, b) in buttons.enumerated() {
            b.frame = NSRect(x: 8 + CGFloat(index) * slot, y: 6, width: slot, height: 24)
        }
        card.needsDisplay = true
        panel.display()
        panel.invalidateShadow()
    }

    private func startTimer() {
        timer?.invalidate()
        guard !pinned, panel.isVisible, Prefs.seconds > 0 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(Prefs.seconds), repeats: false) { [weak self] _ in self?.close() }
    }

    @objc private func togglePin() {
        pinned.toggle()
        timer?.invalidate()
        let pin = buttons[buttons.count - 1]
        pin.image = NSImage(systemSymbolName: pinned ? "pin.fill" : "pin", accessibilityDescription: "Pin")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .medium))
        pin.contentTintColor = pinned ? .controlAccentColor : NSColor(white: 0.93, alpha: 1)
        pin.toolTip = pinned ? "Unpin" : "Pin on screen"
        // Grow or shrink around the bottom right corner, and stay on the screen.
        let old = panel.frame
        let area = (panel.screen ?? screen).visibleFrame
        let size = cardSize()
        let x = max(area.minX, min(old.maxX - size.width, area.maxX - size.width))
        let y = max(area.minY, min(old.minY, area.maxY - size.height))
        layout(NSRect(x: x, y: y, width: size.width, height: size.height))
        onPin?(self)
        startTimer()
    }

    @objc private func openHistory() { onHistory?() }

    @objc private func edit() {
        let data = png, size = image.size
        let handler = onEdit
        if !pinned { close() }
        handler?(data, size)
    }

    @objc private func copyImage() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        if !pinned { close() }
    }

    @objc private func save() {
        let data = png
        let handler = onSave
        if !pinned { close() }
        handler?(data)
    }

    @objc func close() {
        timer?.invalidate()
        panel.orderOut(nil)
        onClose?(self)
    }
}

final class PreviewImage: NSImageView, NSDraggingSource {
    var png: Data?
    var onClick: (() -> Void)?
    var onDragged: (() -> Void)?
    private var start: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { start = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let from = start, let png = png, let image = image,
              hypot(event.locationInWindow.x - from.x, event.locationInWindow.y - from.y) > 4 else { return }
        start = nil
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(Prefs.fileName())
        do { try png.write(to: url) } catch { return }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(bounds, contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        if start != nil { onClick?() }
        start = nil
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if !operation.isEmpty { onDragged?() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var overlays: [OverlayWindow] = []
    private var hotKeys: [EventHotKeyRef] = []
    private var menuItems: [Action: NSMenuItem] = [:]
    private lazy var model = SettingsModel(app: self)
    private var settings: NSWindow?
    private var monitor: Any?
    private(set) var recording: Action?
    private var preview: PreviewController?
    private var pins: [PreviewController] = []
    private var editors: [EditorController] = []
    let history = HistoryStore()
    private var historyWindow: NSWindow?
    private var lastSize = NSSize.zero
    private var lastPNG: Data?
    private var capturing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        applyDockSetting()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = makeStatusIcon()
        let menu = NSMenu()
        menuItems[.region] = add(menu, "", #selector(startSnip))
        menuItems[.fullScreen] = add(menu, "", #selector(captureFullScreen))
        menuItems[.history] = add(menu, "", #selector(showHistory))
        add(menu, "Settings…", #selector(showSettings))
        add(menu, "Edit Last Snip…", #selector(editLast))
        add(menu, "Save Last Snip…", #selector(saveLast))
        let keep = NSMenu()
        keep.delegate = self
        for value in Prefs.durations {
            let item = add(keep, Prefs.durationTitle(value), #selector(pickDuration(_:)))
            item.tag = value
        }
        let keepItem = NSMenuItem(title: "Preview Stays", action: nil, keyEquivalent: "")
        keepItem.submenu = keep
        menu.addItem(keepItem)
        if !coffeeURL.isEmpty { add(menu, "Support Grablin ♥", #selector(coffee)) }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Grablin", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        installHotKeyHandler()
        registerHotKeys()
        updateTitles()
        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        if Prefs.bool("openSettingsOnLaunch") { showSettings() }
    }

    // Opening the app again (Finder, Dock) shows the settings window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    private func applyDockSetting() {
        NSApp.setActivationPolicy(Prefs.bool("showInDock") ? .regular : .accessory)
    }

    func dockSettingChanged() {
        applyDockSetting()
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { NSAlert(error: error).runModal() }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = Prefs.folder
        if panel.runModal() == .OK, let url = panel.url {
            Prefs.d.set(url.path, forKey: "saveFolder")
            model.refresh()
        }
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    private func installHotKeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let app = Unmanaged<AppDelegate>.fromOpaque(userData!).takeUnretainedValue()
            let action = Action(rawValue: Int(id.id))
            DispatchQueue.main.async {
                switch action {
                case .fullScreen: app.captureFullScreen()
                case .history: app.showHistory()
                default: app.startSnip()
                }
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    private func unregisterHotKeys() {
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys.removeAll()
    }

    @discardableResult
    private func registerHotKeys() -> [Action] {
        unregisterHotKeys()
        var failed: [Action] = []
        for action in Action.allCases {
            let s = action.shortcut
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x534E4150), id: UInt32(action.rawValue))
            let status = RegisterEventHotKey(s.keyCode, s.modifiers, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref = ref { hotKeys.append(ref) } else { failed.append(action) }
        }
        return failed
    }

    private func updateTitles() {
        for action in Action.allCases {
            menuItems[action]?.title = "\(action.title)  (\(action.shortcut.display))"
        }
        model.refresh()
    }

    @objc func showSettings() {
        if settings == nil {
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            addTab(tabs, "General", "gearshape", GeneralView(model: model))
            addTab(tabs, "Capture", "camera.viewfinder", CaptureView(model: model))
            addTab(tabs, "Shortcuts", "keyboard", ShortcutsView(model: model))
            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.toolbarStyle = .preference
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settings = window
        }
        model.refresh()
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    private func addTab<V: View>(_ tabs: NSTabViewController, _ title: String, _ symbol: String, _ view: V) {
        let controller = NSHostingController(rootView: view.frame(width: 520, height: 380))
        controller.title = "Grablin – \(title)"
        controller.preferredContentSize = NSSize(width: 520, height: 380)
        let item = NSTabViewItem(viewController: controller)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        tabs.addTabViewItem(item)
    }

    func record(_ action: Action) {
        stopRecording()
        recording = action
        unregisterHotKeys()
        model.refresh()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.captured(event)
            return nil
        }
    }

    private func captured(_ event: NSEvent) {
        guard let action = recording else { return }
        if Int(event.keyCode) == kVK_Escape { stopRecording(); return }
        guard let new = shortcut(from: event) else { NSSound.beep(); return }
        let taken = Action.allCases.contains {
            $0 != action && $0.shortcut.keyCode == new.keyCode && $0.shortcut.modifiers == new.modifiers
        }
        if taken { NSSound.beep(); return }
        let old = action.shortcut
        action.save(new)
        if registerHotKeys().contains(action) {
            action.save(old)
            NSSound.beep()
        }
        stopRecording()
    }

    private func stopRecording() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        recording = nil
        registerHotKeys()
        updateTitles()
    }

    @objc func resetShortcuts() {
        Action.allCases.forEach { $0.save($0.fallback) }
        stopRecording()
    }

    func windowWillClose(_ notification: Notification) { stopRecording() }

    @objc func captureFullScreen() { capture(fullScreen: true) }

    @objc func startSnip() { capture(fullScreen: false) }

    private func capture(fullScreen: Bool) {
        guard overlays.isEmpty, !capturing else { return }
        capturing = true
        closePreview()
        Task { @MainActor in
            defer { capturing = false }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                var shots: [(NSScreen, CGImage)] = []
                for screen in NSScreen.screens {
                    let key = NSDeviceDescriptionKey("NSScreenNumber")
                    guard let number = screen.deviceDescription[key] as? NSNumber,
                          let display = content.displays.first(where: { $0.displayID == number.uint32Value })
                    else { continue }
                    let filter = SCContentFilter(display: display, excludingWindows: [])
                    let config = SCStreamConfiguration()
                    config.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
                    config.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
                    config.showsCursor = Prefs.bool("showCursor")
                    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                    shots.append((screen, image))
                }
                if fullScreen {
                    let mouse = NSEvent.mouseLocation
                    if let hit = shots.first(where: { $0.0.frame.contains(mouse) }) ?? shots.first {
                        finish(hit.1, hit.0.frame.size, hit.0)
                    }
                } else {
                    let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
                    let frames = content.windows
                        .filter { $0.windowLayer == 0 && $0.isOnScreen && $0.frame.width > 40 && $0.frame.height > 40 }
                        .map { NSRect(x: $0.frame.minX, y: primaryHeight - $0.frame.maxY,
                                      width: $0.frame.width, height: $0.frame.height) }
                    showOverlays(shots, windows: frames)
                }
            } catch {
                NSApp.activate(ignoringOtherApps: true)
                let alert = NSAlert()
                alert.messageText = "Screen capture failed"
                alert.informativeText = "Allow Grablin under System Settings > Privacy & Security > Screen Recording, then restart Grablin.\n\n\(error.localizedDescription)"
                alert.runModal()
            }
        }
    }

    private func showOverlays(_ shots: [(NSScreen, CGImage)], windows: [NSRect]) {
        NSApp.activate(ignoringOtherApps: true)
        for (screen, image) in shots {
            let window = OverlayWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.setFrame(screen.frame, display: false)
            let local = windows
                .map { $0.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
                    .intersection(NSRect(origin: .zero, size: screen.frame.size)) }
                .filter { !$0.isEmpty }
            window.acceptsMouseMovedEvents = true
            let view = SelectionView(image: image, size: screen.frame.size, windows: local)
            view.onDone = { [weak self] result, size in
                DispatchQueue.main.async { self?.finish(result, size, screen) }
            }
            view.onCopiedText = { [weak self] text in
                DispatchQueue.main.async { self?.finishCopied(text, screen) }
            }
            window.contentView = view
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(view)
            overlays.append(window)
        }
    }

    // Text mode: no snip is kept, only the (possibly edited) recognised text goes to the clipboard.
    private func finishCopied(_ text: String, _ screen: NSScreen) {
        overlays.forEach { $0.orderOut(nil) }
        overlays.removeAll()
        NSApp.hide(nil)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        let words = text.split { $0.isWhitespace }.count
        Toast.show("Copied \(words) word\(words == 1 ? "" : "s")", on: screen)
    }

    private func finish(_ image: CGImage?, _ size: NSSize, _ screen: NSScreen) {
        overlays.forEach { $0.orderOut(nil) }
        overlays.removeAll()
        NSApp.hide(nil)
        guard let image = image else { return }
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = size   // keeps Retina DPI
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        lastPNG = png
        lastSize = size
        history.add(png)
        if Prefs.bool("copyToClipboard") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(png, forType: .png)
        }
        if Prefs.bool("autoSave") {
            do { try png.write(to: Prefs.folder.appendingPathComponent(Prefs.fileName())) }
            catch { NSAlert(error: error).runModal() }
        }
        if Prefs.bool("showThumbnail") { showPreview(NSImage(cgImage: image, size: size), on: screen) }
    }

    // Preview card bottom right. Pinned cards survive new snips.
    private func showPreview(_ image: NSImage, on screen: NSScreen) {
        closePreview()
        guard let png = lastPNG else { return }
        let card = PreviewController(image: image, png: png, screen: screen)
        card.onSave = { [weak self] data in self?.save(data) }
        card.onEdit = { [weak self] data, size in self?.edit(data, size) }
        card.onHistory = { [weak self] in self?.showHistory() }
        card.onPin = { [weak self] item in
            guard let self = self else { return }
            self.pins.removeAll { $0 === item }
            if item.pinned {
                self.pins.append(item)
                if self.preview === item { self.preview = nil }
            } else {
                if self.preview !== item { self.closePreview() }
                self.preview = item
            }
        }
        card.onClose = { [weak self] item in
            self?.pins.removeAll { $0 === item }
            if self?.preview === item { self?.preview = nil }
        }
        preview = card
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items.forEach { $0.state = $0.tag == Prefs.seconds ? .on : .off }
    }

    @objc func pickDuration(_ item: NSMenuItem) {
        Prefs.d.set(item.tag, forKey: "thumbnailSeconds")
        model.refresh()
    }

    @objc func showHistory() {
        if historyWindow == nil {
            let controller = NSHostingController(rootView: HistoryView(store: history, app: self).frame(minWidth: 620, minHeight: 420))
            let window = NSWindow(contentViewController: controller)
            window.title = "Grablin – Recent Snips"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.center()
            historyWindow = window
        }
        history.reload()
        NSApp.activate(ignoringOtherApps: true)
        historyWindow?.makeKeyAndOrderFront(nil)
    }

    func historyCopy(_ item: HistoryItem) {
        guard let png = try? Data(contentsOf: item.url) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
    }

    func historySave(_ item: HistoryItem) {
        guard let png = try? Data(contentsOf: item.url) else { return }
        save(png)
    }

    func historyEdit(_ item: HistoryItem) {
        guard let png = try? Data(contentsOf: item.url), let rep = NSBitmapImageRep(data: png) else { return }
        edit(png, rep.size)
    }

    @objc func editLast() {
        guard let png = lastPNG else { NSSound.beep(); return }
        closePreview()
        edit(png, lastSize)
    }

    private func edit(_ png: Data, _ size: NSSize) {
        settings?.orderOut(nil)   // activating the app would otherwise bring it back behind the editor
        guard let editor = EditorController(png: png, size: size) else { NSSound.beep(); return }
        editor.onSave = { [weak self] data in self?.save(data) }
        editor.onFinish = { [weak self] data in
            self?.lastPNG = data
            self?.history.add(data)
            if let rep = NSBitmapImageRep(data: data) { self?.lastSize = rep.size }
            if Prefs.bool("copyToClipboard") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setData(data, forType: .png)
            }
        }
        editor.onClose = { [weak self] done in
            DispatchQueue.main.async { self?.editors.removeAll { $0 === done } }
        }
        editors.append(editor)
    }

    private func closePreview() {
        preview?.close()
        preview = nil
    }

    @objc func saveLast() {
        guard let png = lastPNG else { NSSound.beep(); return }
        closePreview()
        save(png)
    }

    private func save(_ png: Data) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        panel.nameFieldStringValue = "Snip \(format.string(from: Date())).png"
        if panel.runModal() == .OK, let url = panel.url {
            do { try png.write(to: url) } catch { NSAlert(error: error).runModal() }
        }
    }

    @objc func coffee() {
        if let url = URL(string: coffeeURL) { NSWorkspace.shared.open(url) }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()


// Menu bar icon: capture corners with two eyes peeking out. A template image, so macOS tints it.
func makeStatusIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.setStroke()
        NSColor.black.setFill()
        let frame = NSBezierPath()
        frame.lineWidth = 1.7
        frame.lineCapStyle = .round
        frame.lineJoinStyle = .round
        let m: CGFloat = 1.6, l: CGFloat = 5, e: CGFloat = 18 - m
        frame.move(to: NSPoint(x: m, y: m + l)); frame.line(to: NSPoint(x: m, y: m)); frame.line(to: NSPoint(x: m + l, y: m))
        frame.move(to: NSPoint(x: e - l, y: m)); frame.line(to: NSPoint(x: e, y: m)); frame.line(to: NSPoint(x: e, y: m + l))
        frame.move(to: NSPoint(x: m, y: e - l)); frame.line(to: NSPoint(x: m, y: e)); frame.line(to: NSPoint(x: m + l, y: e))
        frame.move(to: NSPoint(x: e - l, y: e)); frame.line(to: NSPoint(x: e, y: e)); frame.line(to: NSPoint(x: e, y: e - l))
        frame.stroke()
        NSBezierPath(ovalIn: NSRect(x: 5.3, y: 6.6, width: 3.1, height: 4.8)).fill()
        NSBezierPath(ovalIn: NSRect(x: 9.6, y: 6.6, width: 3.1, height: 4.8)).fill()
        return true
    }
    image.isTemplate = true
    return image
}
