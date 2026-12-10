import AppKit

enum Tool: Int, CaseIterable {
    // Order = toolbar order. The most used tools come first.
    case pen, highlighter, arrow, underline, rectangle, ellipse, text, pixelate, crop

    var title: String {
        switch self {
        case .underline: return "Line"
        case .pen: return "Pen"
        case .highlighter: return "Highlighter"
        case .arrow: return "Arrow"
        case .rectangle: return "Rectangle"
        case .ellipse: return "Ellipse"
        case .text: return "Text"
        case .pixelate: return "Pixelate"
        case .crop: return "Crop"
        }
    }
    var symbol: String {
        switch self {
        case .underline: return "line.diagonal"
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .text: return "textformat"
        case .pixelate: return "checkerboard.rectangle"
        case .crop: return "crop"
        }
    }
}

struct Mark {
    var tool: Tool
    var points: [NSPoint]   // image coordinates, origin bottom left
    var color: NSColor
    var width: CGFloat
    var text = ""

    var rect: NSRect {
        let a = points.first ?? .zero, b = points.last ?? .zero
        return NSRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
    var font: NSFont { NSFont.systemFont(ofSize: 8 + width * 4, weight: .semibold) }

    func draw() {
        guard let first = points.first, let last = points.last else { return }
        color.set()
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        switch tool {
        case .pen, .highlighter:
            path.move(to: first)
            points.dropFirst().forEach { path.line(to: $0) }
            if tool == .highlighter {
                color.withAlphaComponent(0.38).set()
                path.lineWidth = width * 5
                path.lineCapStyle = .butt
            }
            path.stroke()
        case .underline:
            // Snaps to horizontal when the drag is nearly level.
            var end = last
            if abs(last.y - first.y) < abs(last.x - first.x) * 0.14 { end.y = first.y }
            path.move(to: first)
            path.line(to: end)
            path.stroke()
        case .arrow:
            let angle = atan2(last.y - first.y, last.x - first.x)
            let head = 8 + width * 3
            let base = NSPoint(x: last.x - cos(angle) * head * 0.8, y: last.y - sin(angle) * head * 0.8)
            path.move(to: first)
            path.line(to: base)
            path.stroke()
            let tip = NSBezierPath()
            tip.move(to: last)
            tip.line(to: NSPoint(x: last.x - cos(angle - 0.45) * head, y: last.y - sin(angle - 0.45) * head))
            tip.line(to: NSPoint(x: last.x - cos(angle + 0.45) * head, y: last.y - sin(angle + 0.45) * head))
            tip.close()
            tip.fill()
        case .rectangle:
            path.appendRect(rect)
            path.stroke()
        case .ellipse:
            path.appendOval(in: rect)
            path.stroke()
        case .text:
            (text as NSString).draw(at: first, withAttributes: [.font: font, .foregroundColor: color])
        case .pixelate, .crop:   // selection outline while dragging
            let outline = NSBezierPath(rect: rect)
            outline.lineWidth = 1.5
            outline.setLineDash([6, 4], count: 2, phase: 0)
            NSColor.white.set()
            outline.stroke()
        }
    }
}

struct EditorState {
    var base: CGImage
    var size: NSSize        // points
    var marks: [Mark]

    private func context(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: base.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    func render() {
        NSImage(cgImage: base, size: size).draw(in: NSRect(origin: .zero, size: size))
        marks.forEach { $0.draw() }
    }

    func flattened() -> CGImage {
        if marks.isEmpty { return base }
        guard let ctx = context(width: base.width, height: base.height) else { return base }
        ctx.scaleBy(x: CGFloat(base.width) / size.width, y: CGFloat(base.height) / size.height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        render()
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage() ?? base
    }

    private func pixels(_ r: NSRect, in image: CGImage) -> CGRect {
        let sx = CGFloat(image.width) / size.width, sy = CGFloat(image.height) / size.height
        return CGRect(x: r.minX * sx, y: (size.height - r.maxY) * sy, width: r.width * sx, height: r.height * sy)
            .integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }

    func cropped(to r: NSRect) -> EditorState? {
        let flat = flattened()
        let area = pixels(r, in: flat)
        guard area.width >= 2, area.height >= 2, let cut = flat.cropping(to: area) else { return nil }
        let newSize = NSSize(width: area.width * size.width / CGFloat(flat.width),
                             height: area.height * size.height / CGFloat(flat.height))
        return EditorState(base: cut, size: newSize, marks: [])
    }

    // Burned into the pixels, so the original content is gone from the exported image.
    func pixelated(_ r: NSRect) -> EditorState? {
        let flat = flattened()
        let area = pixels(r, in: flat)
        guard area.width >= 2, area.height >= 2, let cut = flat.cropping(to: area) else { return nil }
        let block = 14 * CGFloat(flat.width) / size.width
        let w = max(1, Int(area.width / block)), h = max(1, Int(area.height / block))
        guard let small = context(width: w, height: h), let full = context(width: flat.width, height: flat.height) else { return nil }
        small.interpolationQuality = .high
        small.draw(cut, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let tiny = small.makeImage() else { return nil }
        full.draw(flat, in: CGRect(x: 0, y: 0, width: flat.width, height: flat.height))
        full.interpolationQuality = .none
        full.draw(tiny, in: CGRect(x: area.minX, y: CGFloat(flat.height) - area.maxY, width: area.width, height: area.height))
        guard let result = full.makeImage() else { return nil }
        return EditorState(base: result, size: size, marks: [])
    }
}

final class CanvasView: NSView, NSTextFieldDelegate {
    private var history: [EditorState]
    private var index = 0
    private var draft: Mark?
    private var field: NSTextField?
    private var textPoint = NSPoint.zero
    var tool = Tool.arrow {
        didSet {
            commitText()
            if tool == .crop { resetCrop() } else { cropRect = nil }
            updateCropUI()
            needsDisplay = true
        }
    }
    var color = NSColor.systemRed
    var lineWidth: CGFloat = 4
    var onToolChange: ((Tool) -> Void)?

    // Crop works on the whole image: a frame with handles, applied with Apply or Return.
    private enum Grab { case move, edges(left: Bool, right: Bool, top: Bool, bottom: Bool) }
    private var cropRect: NSRect?
    private var grab: Grab?
    private var grabStart = NSPoint.zero
    private var grabOrigin = NSRect.zero
    private let cropApply = NSButton()
    private let cropCancel = NSButton()
    private let bottomBar: CGFloat = 44

    var state: EditorState { history[index] }
    var modified: Bool { index > 0 }

    init(state: EditorState) {
        history = [state]
        super.init(frame: .zero)
        cropCancel.title = "Cancel"
        cropCancel.bezelStyle = .rounded
        cropCancel.target = self
        cropCancel.action = #selector(cancelCropAction)
        cropApply.title = "Apply"
        cropApply.bezelStyle = .rounded
        cropApply.keyEquivalent = "\r"
        cropApply.target = self
        cropApply.action = #selector(applyCropAction)
        addSubview(cropCancel)
        addSubview(cropApply)
        updateCropUI()
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var scale: CGFloat {
        max(0.05, min(1, (bounds.width - 24) / state.size.width, (bounds.height - 24 - bottomBar) / state.size.height))
    }
    private var origin: NSPoint {
        NSPoint(x: (bounds.width - state.size.width * scale) / 2,
                y: bottomBar + (bounds.height - bottomBar - state.size.height * scale) / 2)
    }

    override func layout() {
        super.layout()
        let w: CGFloat = 84, h: CGFloat = 28, gap: CGFloat = 10
        let x = (bounds.width - 2 * w - gap) / 2
        cropCancel.frame = NSRect(x: x, y: 8, width: w, height: h)
        cropApply.frame = NSRect(x: x + w + gap, y: 8, width: w, height: h)
    }
    private func imagePoint(_ event: NSEvent) -> NSPoint {
        let p = convert(event.locationInWindow, from: nil)
        return NSPoint(x: min(max((p.x - origin.x) / scale, 0), state.size.width),
                       y: min(max((p.y - origin.y) / scale, 0), state.size.height))
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.11, alpha: 1).setFill()
        bounds.fill()
        NSGraphicsContext.saveGraphicsState()
        let move = NSAffineTransform()
        move.translateX(by: origin.x, yBy: origin.y)
        move.scale(by: scale)
        move.concat()
        NSBezierPath(rect: NSRect(origin: .zero, size: state.size)).addClip()
        state.render()
        draft?.draw()
        NSGraphicsContext.restoreGraphicsState()
        drawCrop()
    }

    private func viewRect(_ r: NSRect) -> NSRect {
        NSRect(x: origin.x + r.minX * scale, y: origin.y + r.minY * scale, width: r.width * scale, height: r.height * scale)
    }

    private func drawCrop() {
        guard tool == .crop, let c = cropRect else { return }
        let v = viewRect(c)
        let dim = NSBezierPath(rect: viewRect(NSRect(origin: .zero, size: state.size)))
        dim.append(NSBezierPath(rect: v))
        dim.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.55).setFill()
        dim.fill()
        NSColor.white.setStroke()
        let outline = NSBezierPath(rect: v)
        outline.lineWidth = 1.5
        outline.stroke()
        let thirds = NSBezierPath()
        for i in 1...2 {
            let f = CGFloat(i) / 3
            thirds.move(to: NSPoint(x: v.minX + v.width * f, y: v.minY)); thirds.line(to: NSPoint(x: v.minX + v.width * f, y: v.maxY))
            thirds.move(to: NSPoint(x: v.minX, y: v.minY + v.height * f)); thirds.line(to: NSPoint(x: v.maxX, y: v.minY + v.height * f))
        }
        NSColor.white.withAlphaComponent(0.35).setStroke()
        thirds.lineWidth = 0.5
        thirds.stroke()
        let points = [NSPoint(x: v.minX, y: v.minY), NSPoint(x: v.midX, y: v.minY), NSPoint(x: v.maxX, y: v.minY),
                      NSPoint(x: v.minX, y: v.midY), NSPoint(x: v.maxX, y: v.midY),
                      NSPoint(x: v.minX, y: v.maxY), NSPoint(x: v.midX, y: v.maxY), NSPoint(x: v.maxX, y: v.maxY)]
        for p in points {
            let box = NSBezierPath(roundedRect: NSRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10), xRadius: 2, yRadius: 2)
            NSColor.white.setFill()
            box.fill()
            NSColor.black.withAlphaComponent(0.5).setStroke()
            box.lineWidth = 1
            box.stroke()
        }
        let k = CGFloat(state.base.width) / state.size.width
        let label = " \(Int((c.width * k).rounded())) x \(Int((c.height * k).rounded())) px " as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
            .backgroundColor: NSColor.black.withAlphaComponent(0.75)
        ]
        label.draw(at: NSPoint(x: v.minX + 8, y: v.maxY - 24), withAttributes: attrs)
    }

    // MARK: crop

    private func resetCrop() { cropRect = NSRect(origin: .zero, size: state.size) }
    private func updateCropUI() {
        cropApply.isHidden = tool != .crop
        cropCancel.isHidden = tool != .crop
    }
    @objc private func applyCropAction() { applyCrop() }
    @objc private func cancelCropAction() { cancelCrop() }

    func applyCrop() {
        guard let c = cropRect else { return }
        let untouched = c.width >= state.size.width - 0.5 && c.height >= state.size.height - 0.5
        if !untouched, let new = state.cropped(to: c) { push(new) }
        tool = .arrow
        onToolChange?(.arrow)
        window?.makeFirstResponder(self)
    }
    func cancelCrop() {
        tool = .arrow
        onToolChange?(.arrow)
        window?.makeFirstResponder(self)
    }

    private func grabAt(_ p: NSPoint) -> Grab? {
        guard let c = cropRect else { return nil }
        let v = viewRect(c)
        let t: CGFloat = 9
        let nearL = abs(p.x - v.minX) <= t, nearR = abs(p.x - v.maxX) <= t
        let nearB = abs(p.y - v.minY) <= t, nearT = abs(p.y - v.maxY) <= t
        let inX = p.x >= v.minX - t && p.x <= v.maxX + t
        let inY = p.y >= v.minY - t && p.y <= v.maxY + t
        let l = nearL && inY && (!nearR || abs(p.x - v.minX) <= abs(p.x - v.maxX))
        let r = nearR && inY && !l
        let b = nearB && inX && (!nearT || abs(p.y - v.minY) <= abs(p.y - v.maxY))
        let tp = nearT && inX && !b
        if l || r || b || tp { return .edges(left: l, right: r, top: tp, bottom: b) }
        if v.contains(p) { return .move }
        return nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        guard tool == .crop else { return }
        let p = convert(event.locationInWindow, from: nil)
        switch grabAt(p) {
        case .some(.move): NSCursor.openHand.set()
        case .some(.edges(let l, let r, let t, let b)):
            if (l || r) && (t || b) { NSCursor.crosshair.set() }
            else if l || r { NSCursor.resizeLeftRight.set() }
            else { NSCursor.resizeUpDown.set() }
        case .none: NSCursor.arrow.set()
        }
    }

    override func keyDown(with event: NSEvent) {
        if tool == .crop {
            switch event.keyCode {
            case 36, 76: applyCrop(); return
            case 53: cancelCrop(); return
            default: break
            }
        }
        super.keyDown(with: event)
    }

    private func push(_ new: EditorState) {
        history = Array(history[0...index]) + [new]
        index += 1
        needsDisplay = true
    }
    private func add(_ mark: Mark) {
        var new = state
        new.marks.append(mark)
        push(new)
    }
    func undo() { commitText(); if index > 0 { index -= 1; if tool == .crop { resetCrop() }; needsDisplay = true } }
    func redo() { commitText(); if index < history.count - 1 { index += 1; if tool == .crop { resetCrop() }; needsDisplay = true } }

    override func mouseDown(with event: NSEvent) {
        if field != nil { commitText(); return }
        if tool == .crop {
            let viewPoint = convert(event.locationInWindow, from: nil)
            if let g = grabAt(viewPoint), let c = cropRect {
                grab = g
                grabStart = imagePoint(event)
                grabOrigin = c
            }
            return
        }
        let p = imagePoint(event)
        if tool == .text { beginText(at: p); return }
        draft = Mark(tool: tool, points: [p], color: color, width: lineWidth)
    }

    override func mouseDragged(with event: NSEvent) {
        if tool == .crop, let g = grab {
            let p = imagePoint(event)
            let dx = p.x - grabStart.x, dy = p.y - grabStart.y
            let minSize: CGFloat = 12
            var n = grabOrigin
            switch g {
            case .move:
                n.origin.x = min(max(grabOrigin.minX + dx, 0), state.size.width - n.width)
                n.origin.y = min(max(grabOrigin.minY + dy, 0), state.size.height - n.height)
            case .edges(let l, let r, let t, let b):
                if l {
                    let x = min(max(grabOrigin.minX + dx, 0), grabOrigin.maxX - minSize)
                    n.origin.x = x
                    n.size.width = grabOrigin.maxX - x
                }
                if r {
                    let x = max(min(grabOrigin.maxX + dx, state.size.width), grabOrigin.minX + minSize)
                    n.size.width = x - grabOrigin.minX
                }
                if b {
                    let y = min(max(grabOrigin.minY + dy, 0), grabOrigin.maxY - minSize)
                    n.origin.y = y
                    n.size.height = grabOrigin.maxY - y
                }
                if t {
                    let y = max(min(grabOrigin.maxY + dy, state.size.height), grabOrigin.minY + minSize)
                    n.size.height = y - grabOrigin.minY
                }
            }
            cropRect = n
            needsDisplay = true
            return
        }
        guard var mark = draft else { return }
        let p = imagePoint(event)
        if mark.tool == .pen || mark.tool == .highlighter { mark.points.append(p) }
        else { mark.points = [mark.points[0], p] }
        draft = mark
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if tool == .crop { grab = nil; return }
        guard let mark = draft else { return }
        draft = nil
        needsDisplay = true
        guard mark.points.count > 1, mark.rect.width + mark.rect.height > 3 || mark.points.count > 3 else { return }
        switch mark.tool {
        case .pixelate: if let new = state.pixelated(mark.rect) { push(new) }
        default: add(mark)
        }
    }

    private func beginText(at p: NSPoint) {
        textPoint = p
        let font = Mark(tool: .text, points: [p], color: color, width: lineWidth).font
        let shown = NSFont.systemFont(ofSize: font.pointSize * scale, weight: .semibold)
        let x = origin.x + p.x * scale, y = origin.y + p.y * scale
        let input = NSTextField(frame: NSRect(x: x - 2, y: y, width: max(160, bounds.width - x - 8),
                                              height: shown.pointSize * 1.5))
        input.font = shown
        input.textColor = color
        input.isBordered = false
        input.drawsBackground = false
        input.focusRingType = .none
        input.placeholderString = "Type, then press Return"
        input.delegate = self
        addSubview(input)
        field = input
        window?.makeFirstResponder(input)
    }

    func commitText() {
        guard let input = field else { return }
        field = nil
        let value = input.stringValue
        input.removeFromSuperview()
        window?.makeFirstResponder(self)
        if !value.isEmpty { add(Mark(tool: .text, points: [textPoint], color: color, width: lineWidth, text: value)) }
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
}

final class EditorWindow: NSWindow {
    var onKey: ((String, Bool) -> Bool)?
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), !(firstResponder is NSText),
           let key = event.charactersIgnoringModifiers?.lowercased(),
           onKey?(key, event.modifierFlags.contains(.shift)) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}

final class EditorController: NSObject, NSWindowDelegate, NSPopoverDelegate {
    private let window: EditorWindow
    private let canvas: CanvasView
    private let colors: [(String, NSColor)] = [("Red", .systemRed), ("Yellow", .systemYellow), ("Green", .systemGreen),
                                               ("Blue", .systemBlue), ("Black", .black), ("White", .white)]
    private lazy var swatches = SwatchBar(colors: colors)
    private let widthSlider = NSSlider(value: 4, minValue: 2, maxValue: 10, target: nil, action: nil)
    private let styleButton = NSButton()
    private let popover = NSPopover()
    private var toolButtons: [NSButton] = []
    var onSave: ((Data) -> Void)?
    var onFinish: ((Data) -> Void)?     // edited image, when the editor closes
    var onClose: ((EditorController) -> Void)?

    init?(png: Data, size: NSSize) {
        guard let image = NSBitmapImageRep(data: png)?.cgImage else { return nil }
        canvas = CanvasView(state: EditorState(base: image, size: size, marks: []))
        let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1200, height: 800)
        let content = NSSize(width: min(max(size.width + 40, 560), screen.width * 0.9),
                             height: min(max(size.height + 160, 460), screen.height * 0.9))
        window = EditorWindow(contentRect: NSRect(origin: .zero, size: content),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        super.init()
        window.title = "Grablin – Edit Snip"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 440, height: 380)
        window.appearance = NSAppearance(named: .darkAqua)
        window.delegate = self

        let all = Tool.allCases
        toolButtons = all.map { makeToolButton($0) }
        func group(_ range: Range<Int>) -> NSStackView {
            let stack = NSStackView(views: Array(toolButtons[range]))
            stack.spacing = 2
            return stack
        }
        func divider() -> NSBox {
            let line = NSBox()
            line.boxType = .separator
            line.translatesAutoresizingMaskIntoConstraints = false
            line.widthAnchor.constraint(equalToConstant: 1).isActive = true
            line.heightAnchor.constraint(equalToConstant: 20).isActive = true
            return line
        }

        swatches.onChange = { [weak self] color in
            self?.canvas.color = color
            self?.refreshStyleButton()
        }

        widthSlider.target = self
        widthSlider.action = #selector(pickWidth(_:))
        widthSlider.isContinuous = true
        widthSlider.toolTip = "Line width"

        // One round button shows colour and thickness; it opens the colours and the slider.
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 190, height: 82))
        swatches.translatesAutoresizingMaskIntoConstraints = true
        swatches.frame = NSRect(x: (190 - swatches.intrinsicContentSize.width) / 2, y: 46, width: swatches.intrinsicContentSize.width, height: 26)
        widthSlider.frame = NSRect(x: 20, y: 14, width: 150, height: 20)
        box.addSubview(swatches)
        box.addSubview(widthSlider)
        let boxController = NSViewController()
        boxController.view = box
        popover.contentViewController = boxController
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.delegate = self
        styleButton.bezelStyle = .texturedRounded
        styleButton.imagePosition = .imageOnly
        styleButton.target = self
        styleButton.action = #selector(toggleStyle(_:))
        styleButton.toolTip = "Colour and line width"
        styleButton.translatesAutoresizingMaskIntoConstraints = false
        styleButton.widthAnchor.constraint(equalToConstant: 42).isActive = true
        refreshStyleButton()

        let undo = NSButton(image: symbol("arrow.uturn.backward", "Undo"), target: self, action: #selector(undoEdit))
        undo.toolTip = "Undo (⌘Z)"
        let redo = NSButton(image: symbol("arrow.uturn.forward", "Redo"), target: self, action: #selector(redoEdit))
        redo.toolTip = "Redo (⇧⌘Z)"
        let copy = NSButton(title: "Copy", image: symbol("doc.on.doc", "Copy"), target: self, action: #selector(copyImage))
        copy.imagePosition = .imageLeading
        copy.toolTip = "Copy to clipboard (⌘C)"
        let textButton = NSButton(image: symbol("text.viewfinder", "Copy text"), target: self, action: #selector(copyText))
        textButton.toolTip = "Copy the text in this image"
        let save = NSButton(title: "Save…", image: symbol("square.and.arrow.down", "Save"), target: self, action: #selector(saveImage))
        save.imagePosition = .imageLeading
        save.toolTip = "Save as file (⌘S)"

        // Top row: history on the left, output on the right. Below it a row that wraps when the window gets narrow.
        let actions = ActionsBar()
        actions.set(left: [undo, redo], right: [textButton, copy, save])

        let drawing = NSStackView(views: [group(0..<2), divider(), group(2..<6), divider(), group(6..<9)])
        drawing.spacing = 10
        let flow = FlowBar()
        flow.set([drawing, styleButton])

        let root = EditorRoot(frame: NSRect(origin: .zero, size: content))
        root.actions = actions
        root.flow = flow
        root.canvas = canvas
        canvas.onToolChange = { [weak self] tool in self?.selectButtons(tool) }
        root.addSubview(canvas)
        root.addSubview(flow)
        root.addSubview(actions)
        window.contentView = root

        window.onKey = { [weak self] key, shift in
            guard let self = self else { return false }
            switch key {
            case "z": if shift { self.canvas.redo() } else { self.canvas.undo() }
            case "c": self.copyImage()
            case "s": self.saveImage()
            case "w": self.window.performClose(nil)
            default: return false
            }
            return true
        }
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(canvas)
    }

    private func symbol(_ name: String, _ title: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: title)
            ?? NSImage(systemSymbolName: "square", accessibilityDescription: title)!
    }

    private func export() -> Data? {
        canvas.commitText()
        let rep = NSBitmapImageRep(cgImage: canvas.state.flattened())
        rep.size = canvas.state.size
        return rep.representation(using: .png, properties: [:])
    }

    private func makeToolButton(_ tool: Tool) -> NSButton {
        let button = NSButton(image: symbol(tool.symbol, tool.title), target: self, action: #selector(pickTool(_:)))
        button.setButtonType(.pushOnPushOff)
        button.bezelStyle = .texturedRounded
        button.tag = tool.rawValue
        button.toolTip = tool.title
        button.state = tool == canvas.tool ? .on : .off
        style(button)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 32).isActive = true
        return button
    }
    // The active tool gets an accent-coloured button, the others stay plain.
    private func style(_ button: NSButton) {
        let on = button.state == .on
        button.bezelColor = on ? .controlAccentColor : nil
        button.contentTintColor = on ? .white : .labelColor
    }
    private func selectButtons(_ tool: Tool) {
        toolButtons.forEach {
            $0.state = $0.tag == tool.rawValue ? .on : .off
            style($0)
        }
    }
    @objc private func pickTool(_ sender: NSButton) {
        guard let tool = Tool(rawValue: sender.tag) else { return }
        selectButtons(tool)
        canvas.tool = tool
        window.makeFirstResponder(canvas)
    }
    @objc private func pickWidth(_ sender: NSSlider) {
        canvas.lineWidth = CGFloat(sender.doubleValue)
        refreshStyleButton()
    }
    @objc private func toggleStyle(_ sender: NSButton) {
        if popover.isShown { popover.performClose(nil) }
        else { popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .maxY) }
    }
    func popoverDidClose(_ notification: Notification) { window.makeFirstResponder(canvas) }

    // A dot in the chosen colour; its size follows the line width.
    private func refreshStyleButton() {
        let diameter = 7 + CGFloat(widthSlider.doubleValue) * 1.3
        let color = canvas.color
        styleButton.image = NSImage(size: NSSize(width: 24, height: 24), flipped: false) { rect in
            let dot = NSRect(x: rect.midX - diameter / 2, y: rect.midY - diameter / 2, width: diameter, height: diameter)
            let path = NSBezierPath(ovalIn: dot)
            color.setFill()
            path.fill()
            NSColor.white.withAlphaComponent(0.35).setStroke()
            path.lineWidth = 1
            path.stroke()
            return true
        }
    }
    @objc private func undoEdit() { canvas.undo() }
    @objc private func redoEdit() { canvas.redo() }

    @objc private func copyImage() {
        guard let data = export() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(data, forType: .png)
    }
    @objc private func copyText() {
        canvas.commitText()
        TextReader.copyText(from: canvas.state.flattened(), near: window.screen)
    }
    @objc private func saveImage() {
        if let data = export() { onSave?(data) }
    }

    func windowWillClose(_ notification: Notification) {
        if let data = export(), canvas.modified { onFinish?(data) }
        onClose?(self)
    }
}

// Row of colour dots; the chosen one gets a ring.
final class SwatchBar: NSView {
    private let colors: [(String, NSColor)]
    private let dot: CGFloat = 18, gap: CGFloat = 7
    var selected = 0 { didSet { needsDisplay = true } }
    var onChange: ((NSColor) -> Void)?

    init(colors: [(String, NSColor)]) {
        self.colors = colors
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        toolTip = "Colour"
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override var intrinsicContentSize: NSSize {
        NSSize(width: CGFloat(colors.count) * (dot + gap) - gap + 8, height: 26)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func rect(_ i: Int) -> NSRect {
        NSRect(x: 4 + CGFloat(i) * (dot + gap), y: (bounds.height - dot) / 2, width: dot, height: dot)
    }

    override func draw(_ dirtyRect: NSRect) {
        for (i, item) in colors.enumerated() {
            let r = rect(i)
            item.1.setFill()
            let circle = NSBezierPath(ovalIn: r)
            circle.fill()
            NSColor.white.withAlphaComponent(0.25).setStroke()
            circle.lineWidth = 1
            circle.stroke()
            if i == selected {
                NSColor.white.setStroke()
                let ring = NSBezierPath(ovalIn: r.insetBy(dx: -3, dy: -3))
                ring.lineWidth = 1.5
                ring.stroke()
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        for i in colors.indices where rect(i).insetBy(dx: -3, dy: -4).contains(p) {
            selected = i
            onChange?(colors[i].1)
            return
        }
    }
}

// Lays out wrapped rows of controls left to right; goes to a new row when the width runs out.
final class FlowBar: NSView {
    private var items: [NSView] = []
    private let pad: CGFloat = 12, hGap: CGFloat = 16, vGap: CGFloat = 4, rowHeight: CGFloat = 30
    override var isFlipped: Bool { true }

    func set(_ views: [NSView]) {
        items.forEach { $0.removeFromSuperview() }
        items = views
        views.forEach { addSubview($0) }
    }

    private func place(width: CGFloat, apply: Bool) -> CGFloat {
        var x = pad, row = 0
        for view in items {
            let size = view.fittingSize
            if x > pad, x + size.width + pad > width { row += 1; x = pad }
            if apply {
                let y = vGap + CGFloat(row) * (rowHeight + vGap) + (rowHeight - size.height) / 2
                view.frame = NSRect(x: x, y: y, width: size.width, height: size.height)
            }
            x += size.width + hGap
        }
        return vGap + CGFloat(row + 1) * (rowHeight + vGap)
    }

    func height(forWidth width: CGFloat) -> CGFloat { place(width: width, apply: false) }
    func relayout() { _ = place(width: bounds.width, apply: true) }
}

final class EditorRoot: NSView {
    var actions: ActionsBar?
    var flow: FlowBar?
    var canvas: NSView?

    override func layout() {
        super.layout()
        guard let actions = actions, let flow = flow, let canvas = canvas else { return }
        let w = bounds.width, top: CGFloat = 40
        let flowHeight = flow.height(forWidth: w)
        actions.frame = NSRect(x: 0, y: bounds.height - top, width: w, height: top)
        actions.relayout()
        flow.frame = NSRect(x: 0, y: bounds.height - top - flowHeight, width: w, height: flowHeight)
        flow.relayout()
        canvas.frame = NSRect(x: 0, y: 0, width: w, height: max(0, bounds.height - top - flowHeight))
    }
}

// Top row of the editor: items on the left and on the right, nothing in between.
final class ActionsBar: NSView {
    private var left: [NSView] = []
    private var right: [NSView] = []

    func set(left: [NSView], right: [NSView]) {
        (self.left + self.right).forEach { $0.removeFromSuperview() }
        self.left = left
        self.right = right
        (left + right).forEach { addSubview($0) }
    }

    func relayout() {
        let gap: CGFloat = 8
        var x: CGFloat = 12
        for view in left {
            let size = view.fittingSize
            view.frame = NSRect(x: x, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
            x += size.width + gap
        }
        x = bounds.width - 12
        for view in right.reversed() {
            let size = view.fittingSize
            x -= size.width
            view.frame = NSRect(x: x, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
            x -= gap
        }
    }
}
