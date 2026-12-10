import AppKit
import Carbon.HIToolbox

// A text box that copies on Return (Shift+Return = new line) and cancels on Esc.
final class TextEntryView: NSTextView {
    var onReturn: (() -> Void)?
    var onEscape: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Return && !event.modifierFlags.contains(.shift) { onReturn?(); return }
        if Int(event.keyCode) == kVK_Escape { onEscape?(); return }
        super.keyDown(with: event)
    }
}

// What happens after you drag a region in Text or Quick markup mode: the selection stays open on the
// frozen screen, can be resized or (Text) moved, and a floating bar under it does the work.
// All coordinates are view coordinates (origin bottom left).
final class RegionSession: NSObject, NSTextFieldDelegate {
    enum Item: Equatable { case tool(Tool), colour, width, undo, capture, copyText, lineBreaks }
    private enum Grab { case move, resize(l: Bool, r: Bool, t: Bool, b: Bool) }
    private struct Layout { var buttons: [(Item, NSRect)]; var bar: NSRect; var extra: NSRect }

    static let tools: [Tool] = [.pen, .highlighter, .arrow, .underline, .rectangle, .ellipse, .text]
    static let palette: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .white, .black]
    static let widths: [CGFloat] = [2, 4, 7]
    static let emptyNote = "No text found in this area"

    private unowned let view: NSView
    private let image: CGImage
    private let scale: CGFloat
    let mode: CaptureMode
    var selection: NSRect
    var onFinish: ((CGImage?, NSSize) -> Void)?   // nil image = cancelled
    var onCopy: ((String) -> Void)?

    private var marks: [Mark] = []
    private var undone: [Mark] = []
    private var draft: Mark?
    private var tool = Tool.arrow
    private var color = NSColor.systemRed
    private var widthIndex = 1
    private var showColours = false
    private var grab: Grab?
    private var grabStart = NSPoint.zero
    private var grabOrigin = NSRect.zero
    private var field: NSTextField?
    private var textPoint = NSPoint.zero

    private var scroll: NSScrollView?
    private var textView: TextEntryView?
    private var rawText = ""
    private var keepBreaks = true
    private var reading = false
    private var generation = 0

    init(view: NSView, image: CGImage, scale: CGFloat, mode: CaptureMode, selection: NSRect) {
        self.view = view
        self.image = image
        self.scale = scale
        self.mode = mode
        self.selection = selection
        super.init()
        if mode == .text {
            buildTextPanel()
            runOCR()
        }
        placeSubviews()
    }

    var isTracking: Bool { grab != nil || draft != nil }

    func teardown() {
        field?.removeFromSuperview()
        scroll?.removeFromSuperview()
        field = nil
        scroll = nil
        textView = nil
        generation += 1
    }

    // MARK: text panel (Text mode)

    private func buildTextPanel() {
        let tv = TextEntryView(frame: NSRect(x: 0, y: 0, width: 380, height: 120))
        tv.isRichText = false
        tv.font = .systemFont(ofSize: 13)
        tv.textColor = .white
        tv.drawsBackground = true
        tv.backgroundColor = NSColor(white: 0.1, alpha: 1)
        tv.insertionPointColor = .white
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainerInset = NSSize(width: 6, height: 6)
        tv.onReturn = { [weak self] in self?.copyText() }
        tv.onEscape = { [weak self] in self?.cancel() }
        let sv = NSScrollView(frame: NSRect(x: 0, y: 0, width: 380, height: 120))
        sv.documentView = tv
        sv.hasVerticalScroller = true
        sv.drawsBackground = true
        sv.backgroundColor = NSColor(white: 0.1, alpha: 1)
        sv.wantsLayer = true
        sv.layer?.cornerRadius = 10
        sv.layer?.masksToBounds = true
        sv.layer?.borderWidth = 1
        sv.layer?.borderColor = NSColor(white: 1, alpha: 0.3).cgColor
        view.addSubview(sv)
        scroll = sv
        textView = tv
    }

    private func pixelRect() -> NSRect {
        NSRect(x: selection.minX * scale, y: (view.bounds.height - selection.maxY) * scale,
               width: selection.width * scale, height: selection.height * scale).integral
    }

    private func runOCR() {
        guard mode == .text, let crop = image.cropping(to: pixelRect()) else { return }
        generation += 1
        let gen = generation
        reading = true
        textView?.string = "Reading text…"
        TextReader.read(crop) { [weak self] text in
            guard let self = self, gen == self.generation else { return }
            self.reading = false
            self.rawText = text.trimmingCharacters(in: .whitespacesAndNewlines)
            self.applyText()
        }
    }

    private func applyText() {
        guard let tv = textView, !reading else { return }
        if rawText.isEmpty { tv.string = Self.emptyNote; return }
        tv.string = keepBreaks ? rawText : rawText.replacingOccurrences(of: "\n", with: " ")
    }

    private func copyText() {
        guard !reading, let tv = textView else { return }
        let text = tv.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != Self.emptyNote else { return }
        onCopy?(text)
    }

    // MARK: layout of the floating bar

    private func layout() -> Layout {
        let h: CGFloat = 44
        let b = view.bounds
        var specs: [(Item, CGFloat)]
        if mode == .markup {
            specs = Self.tools.map { (Item.tool($0), CGFloat(34)) }
            specs += [(.colour, 34), (.width, 34), (.undo, 34), (.capture, 96)]
        } else {
            specs = [(.copyText, 126), (.lineBreaks, 122)]
        }
        var total: CGFloat = 12
        for (i, s) in specs.enumerated() {
            total += s.1 + (i > 0 ? 2 : 0)
            if s.0 == .colour || s.0 == .capture { total += 6 }
        }
        var extraSize = NSSize.zero
        if mode == .text { extraSize = NSSize(width: 380, height: 120) }
        else if showColours { extraSize = NSSize(width: CGFloat(Self.palette.count) * 28 + 16, height: 36) }
        let needed = h + (extraSize.height > 0 ? 8 + extraSize.height : 0)

        enum Place { case below, above, inside }
        var place = Place.inside
        if selection.minY - 8 - needed >= 4 { place = .below }
        else if b.height - selection.maxY - 8 - needed >= 4 { place = .above }

        var barY: CGFloat
        switch place {
        case .below: barY = selection.minY - 8 - h
        case .above: barY = selection.maxY + 8
        case .inside: barY = max(4, selection.minY + 8)
        }
        let barX = min(max(4, selection.midX - total / 2), max(4, b.width - total - 4))
        let bar = NSRect(x: barX, y: barY, width: total, height: h)
        var extra = NSRect.zero
        if extraSize.height > 0 {
            let ex = min(max(4, selection.midX - extraSize.width / 2), max(4, b.width - extraSize.width - 4))
            let ey = place == .below ? bar.minY - 8 - extraSize.height : bar.maxY + 8
            extra = NSRect(x: ex, y: ey, width: extraSize.width, height: extraSize.height)
        }
        var x = bar.minX + 6
        var buttons: [(Item, NSRect)] = []
        for (i, s) in specs.enumerated() {
            if i > 0 { x += 2 }
            if s.0 == .colour || s.0 == .capture { x += 6 }
            buttons.append((s.0, NSRect(x: x, y: bar.minY + 6, width: s.1, height: h - 12)))
            x += s.1
        }
        return Layout(buttons: buttons, bar: bar, extra: extra)
    }

    private func placeSubviews() {
        if let sv = scroll { sv.frame = layout().extra }
    }

    // MARK: drawing

    private func symbol(_ name: String, _ tint: NSColor) -> NSImage? {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)) else { return nil }
        return NSImage(size: base.size, flipped: false) { r in
            base.draw(in: r)
            tint.set()
            r.fill(using: .sourceAtop)
            return true
        }
    }

    func draw() {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: selection).addClip()
        marks.forEach { $0.draw() }
        draft?.draw()
        NSGraphicsContext.restoreGraphicsState()

        // handles
        let s = selection
        let pts = [NSPoint(x: s.minX, y: s.minY), NSPoint(x: s.midX, y: s.minY), NSPoint(x: s.maxX, y: s.minY),
                   NSPoint(x: s.minX, y: s.midY), NSPoint(x: s.maxX, y: s.midY),
                   NSPoint(x: s.minX, y: s.maxY), NSPoint(x: s.midX, y: s.maxY), NSPoint(x: s.maxX, y: s.maxY)]
        for p in pts {
            let r = NSRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)
            NSColor.white.setFill()
            NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2).fill()
            NSColor(white: 0, alpha: 0.5).setStroke()
            NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2).stroke()
        }

        let l = layout()
        func pill(_ r: NSRect) {
            let path = NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
            shadow.shadowBlurRadius = 14
            shadow.shadowOffset = NSSize(width: 0, height: -3)
            shadow.set()
            NSColor(white: 0.17, alpha: 0.97).setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSColor(white: 1, alpha: 0.28).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        pill(l.bar)
        for (item, r) in l.buttons {
            var active = false
            if case .tool(let t) = item { active = t == tool }
            if item == .lineBreaks { active = keepBreaks }
            if active {
                (item == .lineBreaks ? NSColor(white: 1, alpha: 0.22) : NSColor.systemOrange).setFill()
                NSBezierPath(roundedRect: r, xRadius: 9, yRadius: 9).fill()
            }
            switch item {
            case .tool(let t):
                symbol(t.symbol, .white)?.draw(at: centred(r, symbol(t.symbol, .white)), from: .zero, operation: .sourceOver, fraction: 1)
            case .colour:
                let dot = NSRect(x: r.midX - 9, y: r.midY - 9, width: 18, height: 18)
                color.setFill()
                NSBezierPath(ovalIn: dot).fill()
                NSColor.white.setStroke()
                NSBezierPath(ovalIn: dot.insetBy(dx: -2, dy: -2)).stroke()
            case .width:
                let d = Self.widths[widthIndex] * 1.6 + 3
                NSColor.white.setFill()
                NSBezierPath(ovalIn: NSRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d)).fill()
            case .undo:
                let tint = NSColor(white: 1, alpha: marks.isEmpty ? 0.3 : 1)
                if let img = symbol("arrow.uturn.backward", tint) { img.draw(at: centred(r, img), from: .zero, operation: .sourceOver, fraction: 1) }
            case .capture, .copyText, .lineBreaks:
                let title: String
                switch item {
                case .capture: title = "Capture  ↩"
                case .copyText: title = "Copy all text"
                default: title = keepBreaks ? "Line breaks: on" : "Line breaks: off"
                }
                if item != .lineBreaks {
                    NSColor.systemOrange.setFill()
                    NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8).fill()
                }
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
                    .foregroundColor: NSColor.white
                ]
                let sz = (title as NSString).size(withAttributes: attrs)
                (title as NSString).draw(at: NSPoint(x: r.midX - sz.width / 2, y: r.midY - sz.height / 2), withAttributes: attrs)
            }
        }
        if showColours, !l.extra.isEmpty {
            pill(l.extra)
            for (i, c) in Self.palette.enumerated() {
                let dot = NSRect(x: l.extra.minX + 8 + CGFloat(i) * 28 + 4, y: l.extra.midY - 9, width: 18, height: 18)
                c.setFill()
                NSBezierPath(ovalIn: dot).fill()
                NSColor(white: 1, alpha: c == color ? 1 : 0.3).setStroke()
                NSBezierPath(ovalIn: dot.insetBy(dx: c == color ? -3 : 0, dy: c == color ? -3 : 0)).stroke()
            }
        }
        // hint
        let hint = (mode == .text ? "Return copies · Esc cancels" : "Return captures · Esc cancels") as NSString
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor(white: 1, alpha: 0.7)]
        let hs = hint.size(withAttributes: attrs)
        let hy = l.bar.minY - hs.height - 3
        if mode == .markup, l.extra.isEmpty, hy > 2, l.bar.maxY < selection.minY + 1 {
            hint.draw(at: NSPoint(x: l.bar.midX - hs.width / 2, y: hy), withAttributes: attrs)
        }
    }

    private func centred(_ r: NSRect, _ img: NSImage?) -> NSPoint {
        let s = img?.size ?? .zero
        return NSPoint(x: r.midX - s.width / 2, y: r.midY - s.height / 2)
    }

    // MARK: actions

    private func perform(_ item: Item) {
        switch item {
        case .tool(let t): commitText(); tool = t; showColours = false
        case .colour: showColours.toggle()
        case .width: widthIndex = (widthIndex + 1) % Self.widths.count
        case .undo: undo()
        case .capture: capture()
        case .copyText: copyText()
        case .lineBreaks:
            // Preserve edits; keep the original line breaks only while the displayed text is unchanged.
            if !reading, let tv = textView {
                let displayed = rawText.isEmpty ? Self.emptyNote
                    : keepBreaks ? rawText : rawText.replacingOccurrences(of: "\n", with: " ")
                if tv.string != displayed { rawText = tv.string }
            }
            keepBreaks.toggle()
            applyText()
        }
        placeSubviews()
        view.needsDisplay = true
    }

    private func undo() {
        commitText()
        if let m = marks.popLast() { undone.append(m) }
        view.needsDisplay = true
    }
    private func redo() {
        commitText()
        if let m = undone.popLast() { marks.append(m) }
        view.needsDisplay = true
    }

    private func cancel() { onFinish?(nil, .zero) }

    private func capture() {
        commitText()
        guard let cropped = image.cropping(to: pixelRect()) else { return }
        let size = selection.size
        guard !marks.isEmpty,
              let ctx = CGContext(data: nil, width: cropped.width, height: cropped.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: cropped.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            onFinish?(cropped, size)
            return
        }
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: cropped.width, height: cropped.height))
        ctx.scaleBy(x: CGFloat(cropped.width) / selection.width, y: CGFloat(cropped.height) / selection.height)
        ctx.translateBy(x: -selection.minX, y: -selection.minY)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        marks.forEach { $0.draw() }
        NSGraphicsContext.restoreGraphicsState()
        onFinish?(ctx.makeImage() ?? cropped, size)
    }

    // MARK: text marks

    private func beginText(at p: NSPoint) {
        textPoint = p
        let font = Mark(tool: .text, points: [p], color: color, width: Self.widths[widthIndex]).font
        let width = max(160, min(420, view.bounds.width - p.x - 8))
        let input = NSTextField(frame: NSRect(x: p.x - 2, y: p.y, width: width, height: font.pointSize * 1.5))
        input.font = font
        input.textColor = color
        input.isBordered = false
        input.drawsBackground = false
        input.focusRingType = .none
        input.placeholderString = "Type, then press Return"
        input.delegate = self
        view.addSubview(input)
        field = input
        view.window?.makeFirstResponder(input)
    }

    private func commitText() {
        guard let input = field else { return }
        field = nil
        let value = input.stringValue
        input.removeFromSuperview()
        view.window?.makeFirstResponder(view)
        if !value.isEmpty {
            marks.append(Mark(tool: .text, points: [textPoint], color: color, width: Self.widths[widthIndex], text: value))
            undone.removeAll()
        }
        view.needsDisplay = true
    }

    func controlTextDidEndEditing(_ notification: Notification) { commitText() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            field?.stringValue = ""
            commitText()
            return true
        }
        return false
    }

    // MARK: mouse and keys (called by SelectionView)

    private func handle(at p: NSPoint) -> Grab? {
        let d: CGFloat = 7
        let s = selection
        guard s.insetBy(dx: -d, dy: -d).contains(p) else { return nil }
        let l = abs(p.x - s.minX) <= d, r = abs(p.x - s.maxX) <= d
        let b = abs(p.y - s.minY) <= d, t = abs(p.y - s.maxY) <= d
        if l || r || b || t { return .resize(l: l && !r, r: r, t: t, b: b && !t) }
        return nil
    }

    func mouseDown(_ p: NSPoint) -> Bool {
        commitText()
        let l = layout()
        if let hit = l.buttons.first(where: { $0.1.insetBy(dx: -1, dy: -3).contains(p) }) {
            perform(hit.0)
            return true
        }
        if showColours, l.extra.contains(p) {
            let i = min(max(Int((p.x - l.extra.minX - 8) / 28), 0), Self.palette.count - 1)
            color = Self.palette[i]
            showColours = false
            placeSubviews()
            view.needsDisplay = true
            return true
        }
        if l.bar.contains(p) { return true }
        if let g = handle(at: p) {
            grab = g
            grabStart = p
            grabOrigin = selection
            return true
        }
        if selection.contains(p) {
            showColours = false
            if mode == .text {
                grab = .move
                grabStart = p
                grabOrigin = selection
            } else if tool == .text {
                beginText(at: p)
            } else {
                draft = Mark(tool: tool, points: [p], color: color, width: Self.widths[widthIndex])
            }
            view.needsDisplay = true
            return true
        }
        return false
    }

    func mouseDragged(_ raw: NSPoint) {
        let b = view.bounds
        let p = NSPoint(x: min(max(raw.x, 0), b.width), y: min(max(raw.y, 0), b.height))
        if let g = grab {
            let dx = p.x - grabStart.x, dy = p.y - grabStart.y
            let minSize: CGFloat = 16
            var n = grabOrigin
            switch g {
            case .move:
                n.origin.x = min(max(grabOrigin.minX + dx, 0), b.width - n.width)
                n.origin.y = min(max(grabOrigin.minY + dy, 0), b.height - n.height)
            case .resize(let l, let r, let t, let bt):
                if l {
                    let x = min(max(grabOrigin.minX + dx, 0), grabOrigin.maxX - minSize)
                    n.origin.x = x
                    n.size.width = grabOrigin.maxX - x
                }
                if r {
                    let x = max(min(grabOrigin.maxX + dx, b.width), grabOrigin.minX + minSize)
                    n.size.width = x - grabOrigin.minX
                }
                if bt {
                    let y = min(max(grabOrigin.minY + dy, 0), grabOrigin.maxY - minSize)
                    n.origin.y = y
                    n.size.height = grabOrigin.maxY - y
                }
                if t {
                    let y = max(min(grabOrigin.maxY + dy, b.height), grabOrigin.minY + minSize)
                    n.size.height = y - grabOrigin.minY
                }
            }
            selection = n
            placeSubviews()
            view.needsDisplay = true
            return
        }
        guard var m = draft else { return }
        if m.tool == .pen || m.tool == .highlighter { m.points.append(p) } else { m.points = [m.points[0], p] }
        draft = m
        view.needsDisplay = true
    }

    func mouseUp() {
        if grab != nil {
            grab = nil
            runOCR()
            return
        }
        guard let m = draft else { return }
        draft = nil
        view.needsDisplay = true
        guard m.points.count > 1, m.rect.width + m.rect.height > 3 || m.points.count > 3 else { return }
        marks.append(m)
        undone.removeAll()
    }

    func keyDown(_ event: NSEvent) -> Bool {
        switch Int(event.keyCode) {
        case kVK_Return:
            if mode == .text { copyText() } else { capture() }
            return true
        case kVK_Escape:
            cancel()
            return true
        default: break
        }
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "z" {
            if event.modifierFlags.contains(.shift) { redo() } else { undo() }
            return true
        }
        return false
    }
}
