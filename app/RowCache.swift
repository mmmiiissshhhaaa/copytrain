import AppKit
import ImageIO
import UniformTypeIdentifiers

/// The panel redraws every time the highlight moves, and decoding a screenshot
/// takes tens of milliseconds. So titles and pictures are made once and kept.
@MainActor
final class RowCache {
    static let shared = RowCache()

    struct Row {
        let title: String
        let thumbnail: NSImage?
    }

    private var rows: [UUID: Row] = [:]
    private var previews: [UUID: NSImage] = [:]

    func row(_ clip: Clip) -> Row {
        if let row = rows[clip.id] { return row }
        let thumbnail: NSImage?
        if let file = clip.files.first {
            thumbnail = NSWorkspace.shared.icon(forFile: file.path)
        } else if clip.text == nil, let data = clip.imageData ?? clip.data(.pdf) {
            thumbnail = shrink(data, to: 256)
        } else {
            thumbnail = nil
        }
        let row = Row(title: clip.title, thumbnail: thumbnail)
        rows[clip.id] = row
        return row
    }

    /// The large picture for a copied image or image file; nil for anything else.
    func preview(_ clip: Clip) -> NSImage? {
        if let image = previews[clip.id] { return image }
        let data: Data?
        if let file = clip.files.first {
            let isImage = UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) == true
            data = isImage ? try? Data(contentsOf: file, options: .mappedIfSafe) : nil
        } else {
            data = clip.text == nil ? clip.imageData : nil
        }
        previews[clip.id] = data.flatMap { shrink($0, to: 800) }
        return previews[clip.id]
    }

    /// Forgets clips that have left the history.
    func keep(_ clips: [Clip]) {
        let ids = Set(clips.map(\.id))
        rows = rows.filter { ids.contains($0.key) }
        previews = previews.filter { ids.contains($0.key) }
    }

    /// A copy of the picture no more than `pixels` wide or tall.
    private func shrink(_ data: Data, to pixels: Int) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return NSImage(data: data) }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }
}
