import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A bounded inline preview. Markdown continues to use the original image URL.
struct ImagePreview: Codable {
    let src: String
    let width: Int
    let height: Int

    init(file: URL) throws {
        guard file.isFileURL, file.host.map({ $0.isEmpty || $0 == "localhost" }) ?? true,
              try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
              let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { throw CocoaError(.fileReadCorruptFile) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 960
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileReadCorruptFile) }
        src = "data:image/png;base64," + (bytes as Data).base64EncodedString()
        width = image.width
        height = image.height
    }

    static func legacyPreviews(in document: String?) -> [String: ImagePreview]? {
        guard let document, document.contains("file:"),
              let root = try? JSONSerialization.jsonObject(with: Data(document.utf8)) as? [String: Any] else { return nil }
        var previews: [String: ImagePreview] = [:]
        func visit(_ node: [String: Any]) {
            if node["type"] as? String == "image", let attrs = node["attrs"] as? [String: Any],
               !(attrs["preview"] is [String: Any]), let src = attrs["src"] as? String, previews[src] == nil,
               let url = URL(string: src), url.isFileURL {
                previews[src] = try? ImagePreview(file: url)
            }
            for child in node["content"] as? [[String: Any]] ?? [] { visit(child) }
        }
        visit(root)
        return previews.isEmpty ? nil : previews
    }
}
