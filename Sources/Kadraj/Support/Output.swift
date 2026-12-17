import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ImageEncoding {
    static func data(_ image: CGImage, format: ImageFormat, scale: CGFloat) -> Data? {
        let data = NSMutableData()
        let type = (format == .png ? UTType.png : UTType.jpeg).identifier as CFString
        guard let dest = CGImageDestinationCreateWithData(data, type, 1, nil) else { return nil }
        var props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: 72 * scale,
            kCGImagePropertyDPIHeight: 72 * scale,
        ]
        if format == .jpg {
            props[kCGImageDestinationLossyCompressionQuality] = Settings.jpegQuality
        }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}

enum FileSaver {
    static func timestampName(prefix: String = Settings.fileNamePrefix) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "\(prefix) \(f.string(from: Date()))"
    }

    static func uniqueURL(directory: URL, name: String, ext: String) -> URL {
        var url = directory.appendingPathComponent(name).appendingPathExtension(ext)
        var i = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(name) (\(i))").appendingPathExtension(ext)
            i += 1
        }
        return url
    }

    static var tempDirectory: URL {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Kadraj", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func tempURL(name: String, ext: String) -> URL {
        uniqueURL(directory: tempDirectory, name: name, ext: ext)
    }

    static func clearTemporaryFiles() {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: tempDirectory, includingPropertiesForKeys: nil) else { return }
        for item in items { try? fm.removeItem(at: item) }
    }

    @discardableResult
    static func save(_ image: CGImage, scale: CGFloat, to url: URL? = nil) throws -> URL {
        let format: ImageFormat
        if let url { format = url.pathExtension.lowercased().hasPrefix("jp") ? .jpg : .png } else { format = Settings.imageFormat }
        guard let data = ImageEncoding.data(image, format: format, scale: scale) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let target: URL
        if let url {
            target = url
        } else {
            let dir = Settings.saveDirectory
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            target = uniqueURL(directory: dir, name: timestampName(), ext: format.rawValue)
        }
        try data.write(to: target)
        return target
    }

    /// Writes an image to a temporary file (used for drag & drop).
    static func temporaryFile(for image: CGImage, scale: CGFloat) -> URL? {
        let url = tempURL(name: timestampName(), ext: "png")
        guard let data = ImageEncoding.data(image, format: .png, scale: scale) else { return nil }
        return (try? data.write(to: url)) != nil ? url : nil
    }

    static func saveFile(copying source: URL) throws -> URL {
        let dir = Settings.saveDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = uniqueURL(directory: dir, name: source.deletingPathExtension().lastPathComponent, ext: source.pathExtension)
        try FileManager.default.copyItem(at: source, to: url)
        return url
    }

    static var saveDirectoryDisplayName: String {
        FileManager.default.displayName(atPath: Settings.saveDirectory.path)
    }
}

enum Clipboard {
    static func copy(_ image: CGImage, scale: CGFloat) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let item = NSPasteboardItem()
        if let png = ImageEncoding.data(image, format: .png, scale: scale) {
            item.setData(png, forType: .png)
        }
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        if let tiff = rep.tiffRepresentation {
            item.setData(tiff, forType: .tiff)
        }
        pb.writeObjects([item])
    }

    static func copy(file url: URL) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([url as NSURL])
    }

    static func copy(text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }
}

@MainActor
enum Sounds {
    private static var shutterSound: NSSound? = {
        let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif"
        return NSSound(contentsOfFile: path, byReference: true) ?? NSSound(named: "Tink")
    }()

    static func shutter() {
        guard Settings.playSound, let s = shutterSound else { return }
        s.stop()
        s.play()
    }
}
