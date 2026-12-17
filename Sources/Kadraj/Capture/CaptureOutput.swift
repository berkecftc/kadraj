import AppKit
import AVFoundation
import ImageIO

/// A finished capture: a screenshot or a recording (video / GIF).
@MainActor
final class CaptureItem: Identifiable {
    let id = UUID()
    /// Full screenshot, or the first frame of a recording.
    let image: CGImage
    let scale: CGFloat
    let mediaURL: URL?
    var savedURL: URL?
    var duration: Double?
    private var dragFile: URL?

    init(image: CGImage, scale: CGFloat, mediaURL: URL? = nil) {
        self.image = image
        self.scale = scale
        self.mediaURL = mediaURL
    }

    var isMedia: Bool { mediaURL != nil }
    var isGIF: Bool { mediaURL?.pathExtension.lowercased() == "gif" }

    /// File to hand out for drag & drop or Finder actions.
    func fileForSharing() -> URL? {
        if let savedURL { return savedURL }
        if let mediaURL { return mediaURL }
        if let dragFile { return dragFile }
        dragFile = FileSaver.temporaryFile(for: image, scale: scale)
        return dragFile
    }
}

/// Applies the "after capture" settings to new captures.
@MainActor
enum CaptureOutput {
    static func handle(image: CGImage, scale: CGFloat) {
        Sounds.shutter()
        let item = CaptureItem(image: image, scale: scale)
        if Settings.autoCopy {
            Clipboard.copy(image, scale: scale)
        }
        if Settings.autoSave || (!Settings.showQuickAccess && !Settings.openEditorAfterCapture) {
            item.savedURL = try? FileSaver.save(image, scale: scale)
        }
        present(item)
    }

    static func handle(media url: URL) async {
        let thumbnail = await MediaInfo.thumbnail(for: url)
        guard let thumbnail else {
            Toast.show(L("Recording failed"), symbol: "exclamationmark.triangle.fill")
            return
        }
        let item = CaptureItem(image: thumbnail, scale: NSScreen.withMouse.backingScaleFactor, mediaURL: url)
        item.duration = await MediaInfo.duration(for: url)
        if Settings.autoSave || !Settings.showQuickAccess {
            item.savedURL = try? FileSaver.saveFile(copying: url)
        }
        if Settings.autoCopy {
            Clipboard.copy(file: item.savedURL ?? url)
        }
        present(item)
    }

    private static func present(_ item: CaptureItem) {
        if Settings.openEditorAfterCapture && !item.isMedia {
            EditorWindowController.open(image: item.image, scale: item.scale)
        } else if Settings.showQuickAccess {
            QuickAccessManager.shared.show(item)
        } else if let saved = item.savedURL {
            Toast.show(L("Saved to %@", saved.deletingLastPathComponent().lastPathComponent), symbol: "checkmark.circle.fill")
        } else if Settings.autoCopy {
            Toast.show(L("Copied to clipboard"), symbol: "doc.on.clipboard.fill")
        }
    }
}

enum MediaInfo {
    static func thumbnail(for url: URL) async -> CGImage? {
        if url.pathExtension.lowercased() == "gif" {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        return try? await generator.image(at: .zero).image
    }

    static func duration(for url: URL) async -> Double? {
        if url.pathExtension.lowercased() == "gif" {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            var total = 0.0
            for i in 0..<CGImageSourceGetCount(source) {
                if let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any],
                   let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                    total += (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                        ?? (gif[kCGImagePropertyGIFDelayTime] as? Double) ?? 0
                }
            }
            return total
        }
        guard let d = try? await AVURLAsset(url: url).load(.duration) else { return nil }
        return d.seconds.isFinite ? d.seconds : nil
    }
}
