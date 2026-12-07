import AppKit
import ImageIO
import SwiftUI

struct HistoryItem: Identifiable {
    let id: String          // file name
    let url: URL
    let date: Date
    let thumb: NSImage
}

// Recent snips, kept as PNG files in Application Support. The limit is set in Settings.
final class HistoryStore: ObservableObject {
    @Published private(set) var items: [HistoryItem] = []

    static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Grablin/History", isDirectory: true)
        // Carry over history from when the app was still called Snap.
        let old = base.appendingPathComponent("Snap/History", isDirectory: true)
        if FileManager.default.fileExists(atPath: old.path), !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.moveItem(at: old, to: dir)
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() { reload() }

    private static func thumbnail(_ url: URL) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 480]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    func reload() {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: keys)) ?? []
        items = files.filter { $0.pathExtension == "png" }
            .compactMap { url -> HistoryItem? in
                guard let thumb = Self.thumbnail(url) else { return nil }
                let date = (try? url.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? Date()
                return HistoryItem(id: url.lastPathComponent, url: url, date: date, thumb: thumb)
            }
            .sorted { $0.date > $1.date }
    }

    func add(_ png: Data) {
        let limit = Prefs.historyLimit
        guard limit > 0 else { return }
        let format = DateFormatter()
        format.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let url = Self.folder.appendingPathComponent(format.string(from: Date()) + ".png")
        do { try png.write(to: url, options: .atomic) } catch { return }
        reload()
        trim()
    }

    // Applies the limit; 0 removes everything.
    func trim() {
        let limit = Prefs.historyLimit
        let extra = limit > 0 ? Array(items.dropFirst(limit)) : items
        extra.forEach { try? FileManager.default.removeItem(at: $0.url) }
        if !extra.isEmpty { reload() }
    }

    func delete(_ item: HistoryItem) {
        try? FileManager.default.removeItem(at: item.url)
        reload()
    }

    func clear() {
        items.forEach { try? FileManager.default.removeItem(at: $0.url) }
        reload()
    }
}

struct HistoryView: View {
    @ObservedObject var store: HistoryStore
    unowned let app: AppDelegate

    private static let format: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .medium
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            content
            if !coffeeURL.isEmpty {
                Divider()
                HStack {
                    Spacer()
                    Button("Buy Me a Coffee") { app.coffee() }.buttonStyle(.link).font(.caption)
                }.padding(.horizontal, 12).padding(.vertical, 6)
            }
        }
    }

    private var content: some View {
        Group {
            if store.items.isEmpty {
                VStack(spacing: 6) {
                    Text("No recent snips").font(.headline)
                    Text(Prefs.historyLimit == 0 ? "History is turned off in Settings > Capture." : "New snips appear here.")
                        .foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 14)], spacing: 14) {
                        ForEach(store.items) { item in card(item) }
                    }.padding(16)
                }
            }
        }
    }

    private func card(_ item: HistoryItem) -> some View {
        VStack(spacing: 8) {
            Image(nsImage: item.thumb)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, minHeight: 90, maxHeight: 120)
                .background(Color.black.opacity(0.25))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onTapGesture { app.historyCopy(item) }
                .help("Click to copy")
            Text(Self.format.string(from: item.date)).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 14) {
                Button { app.historyCopy(item) } label: { Image(systemName: "doc.on.doc") }.help("Copy")
                Button { app.historyEdit(item) } label: { Image(systemName: "pencil") }.help("Edit")
                Button { app.historySave(item) } label: { Image(systemName: "square.and.arrow.down") }.help("Save…")
                Button { store.delete(item) } label: { Image(systemName: "trash") }.help("Delete")
            }.buttonStyle(.borderless)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)))
    }
}
