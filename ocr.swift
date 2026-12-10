import AppKit
import Vision

// Reads text out of an image with Apple's Vision framework (on this Mac, no network).
enum TextReader {
    static func read(_ image: CGImage, completion: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            var text = ""
            do {
                try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                let found = (request.results ?? []).sorted {
                    // Vision's origin is bottom left: higher midY means higher on the screen.
                    abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.01
                        ? $0.boundingBox.midY > $1.boundingBox.midY
                        : $0.boundingBox.minX < $1.boundingBox.minX
                }
                text = found.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            } catch {
                text = ""
            }
            DispatchQueue.main.async { completion(text) }
        }
    }

    // Reads, puts the text on the clipboard and shows a short notice.
    static func copyText(from image: CGImage, near screen: NSScreen?) {
        read(image) { text in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                Toast.show("No text found", on: screen)
                return
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(trimmed, forType: .string)
            let words = trimmed.split { $0.isWhitespace }.count
            TextCard.show(trimmed, words: words, on: screen)
        }
    }
}

// A small, short-lived notice at the bottom of the screen.
enum Toast {
    private static var panel: NSPanel?

    static func show(_ message: String, on screen: NSScreen?) {
        panel?.orderOut(nil)
        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.sizeToFit()
        let size = NSSize(width: label.frame.width + 40, height: 38)
        let area = (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        let p = NSPanel(contentRect: NSRect(x: area.midX - size.width / 2, y: area.minY + 60, width: size.width, height: size.height),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.canHide = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let box = NSView(frame: NSRect(origin: .zero, size: size))
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor(white: 0.12, alpha: 0.95).cgColor
        box.layer?.cornerRadius = 12
        box.layer?.borderWidth = 1
        box.layer?.borderColor = NSColor(white: 1, alpha: 0.2).cgColor
        label.frame.origin = NSPoint(x: 20, y: (size.height - label.frame.height) / 2)
        box.addSubview(label)
        p.contentView = box
        p.alphaValue = 0
        p.orderFrontRegardless()
        panel = p
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; p.animator().alphaValue = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            guard panel === p else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; p.animator().alphaValue = 0 }) {
                if panel === p { p.orderOut(nil); panel = nil }
            }
        }
    }
}


final class TextPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// Shows the recognised text bottom right so you can check (and fix) it before pasting.
// The text is already on the clipboard; "Copy again" copies your edited version.
final class TextCard: NSObject {
    private static var current: TextCard?
    private let panel: TextPanel
    private let textView = NSTextView()
    private let title = NSTextField(labelWithString: "")
    private var timer: Timer?
    private let words: Int

    static func show(_ text: String, words: Int, on screen: NSScreen?) {
        current?.close()
        current = TextCard(text: text, words: words, screen: screen)
    }

    private init(text: String, words: Int, screen: NSScreen?) {
        self.words = words
        let size = NSSize(width: 380, height: 240)
        let area = (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        panel = TextPanel(contentRect: NSRect(x: area.maxX - size.width - 16, y: area.minY + 16, width: size.width, height: size.height),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.canHide = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.appearance = NSAppearance(named: .darkAqua)

        let w = size.width, h = size.height
        let card = NSView(frame: NSRect(origin: .zero, size: size))
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(white: 0.17, alpha: 1).cgColor
        card.layer?.borderColor = NSColor(white: 1, alpha: 0.28).cgColor
        card.layer?.borderWidth = 1
        card.layer?.cornerRadius = 10
        card.layer?.masksToBounds = true

        let close = FirstMouseButton(frame: NSRect(x: 6, y: h - 28, width: 22, height: 22))
        close.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .medium))
        close.contentTintColor = NSColor(white: 0.93, alpha: 1)
        close.imagePosition = .imageOnly
        close.isBordered = false
        close.toolTip = "Close"
        close.target = self
        close.action = #selector(closeAction)
        card.addSubview(close)

        title.stringValue = "Text copied (\(words) word\(words == 1 ? "" : "s"))"
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.textColor = NSColor(white: 0.93, alpha: 1)
        title.alignment = .center
        title.frame = NSRect(x: 34, y: h - 26, width: w - 68, height: 18)
        card.addSubview(title)

        let scroll = NSScrollView(frame: NSRect(x: 10, y: 46, width: w - 20, height: h - 46 - 34))
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.wantsLayer = true
        scroll.layer?.backgroundColor = NSColor(white: 0.09, alpha: 1).cgColor
        scroll.layer?.cornerRadius = 6
        scroll.layer?.borderWidth = 1
        scroll.layer?.borderColor = NSColor(white: 1, alpha: 0.38).cgColor
        scroll.layer?.masksToBounds = true
        textView.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: scroll.contentSize.height)
        textView.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.isRichText = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 13)
        textView.textColor = .white
        textView.insertionPointColor = .white
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.string = text
        scroll.documentView = textView
        card.addSubview(scroll)

        let hint = NSTextField(labelWithString: "Already on your clipboard. Edit if needed.")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = NSColor(white: 1, alpha: 0.6)
        hint.frame = NSRect(x: 12, y: 15, width: w - 140, height: 16)
        card.addSubview(hint)

        let again = NSButton(title: "Copy again", target: self, action: #selector(copyAgain))
        again.bezelStyle = .rounded
        again.frame = NSRect(x: w - 108, y: 10, width: 98, height: 26)
        card.addSubview(again)

        panel.contentView = card
        panel.orderFrontRegardless()
        startTimer()
    }

    private func startTimer() {
        timer?.invalidate()
        guard Prefs.seconds > 0 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(max(Prefs.seconds, 8)), repeats: false) { [weak self] _ in
            guard let self = self else { return }
            // Stay while the pointer is over the card or you are typing in it.
            if NSMouseInRect(NSEvent.mouseLocation, self.panel.frame, false) || self.panel.isKeyWindow {
                self.startTimer()
            } else {
                self.close()
            }
        }
    }

    @objc private func copyAgain() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(textView.string, forType: .string)
        title.stringValue = "Copied again"
    }

    @objc private func closeAction() { close() }

    func close() {
        timer?.invalidate()
        panel.orderOut(nil)
        if TextCard.current === self { TextCard.current = nil }
    }
}
