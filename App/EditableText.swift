import Foundation
import UniformTypeIdentifiers

struct EditableText {
    static let maximumBytes = 2 * 1024 * 1024
    static func supports(name: String, type: String, size: Int64?) -> Bool {
        guard size.map({ $0 >= 0 && $0 <= Int64(maximumBytes) }) ?? true else { return false }
        let mime = type.lowercased().split(separator: ";", maxSplits: 1).first.map(String.init) ?? ""
        let ext = (name as NSString).pathExtension.lowercased()
        if ["rtf", "rtfd"].contains(ext) || ["text/rtf", "text/richtext", "application/rtf"].contains(mime) { return false }
        if mime.hasPrefix("text/") { return true }
        if ["application/json", "application/xml", "application/javascript", "application/x-javascript",
            "application/yaml", "application/x-yaml", "application/toml", "application/sql"].contains(mime) { return true }
        // A known binary MIME type takes precedence over a misleading extension.
        guard mime.isEmpty || mime == "application/octet-stream" else { return false }
        if ["readme", "license", "licence", "copying", "makefile", "dockerfile", ".gitignore", ".gitattributes", ".env", ".editorconfig"].contains(name.lowercased()) { return true }
        if ["md", "markdown", "yaml", "yml", "toml", "ini", "conf", "cfg", "log", "env"].contains(ext) { return true }
        guard let fileType = UTType(filenameExtension: ext) else { return false }
        return fileType.conforms(to: .plainText) || fileType.conforms(to: .sourceCode)
            || fileType.conforms(to: .json) || fileType.conforms(to: .xml)
    }
    let text: String
    private let encoding: String.Encoding
    private let marker: Data

    init(data: Data) throws {
        guard data.count <= Self.maximumBytes else { throw CocoaError(.fileReadTooLarge) }
        // Check UTF-32 first: its little-endian marker starts with UTF-16's.
        let formats: [(Data, String.Encoding)] = [
            (Data([0xff, 0xfe, 0x00, 0x00]), .utf32LittleEndian),
            (Data([0x00, 0x00, 0xfe, 0xff]), .utf32BigEndian),
            (Data([0xff, 0xfe]), .utf16LittleEndian),
            (Data([0xfe, 0xff]), .utf16BigEndian),
            (Data([0xef, 0xbb, 0xbf]), .utf8)
        ]
        let format = formats.first { data.starts(with: $0.0) }
        marker = format?.0 ?? Data()
        encoding = format?.1 ?? .utf8
        let body = Data(data.dropFirst(marker.count))
        guard let value = String(data: body, encoding: encoding),
              value.data(using: encoding) == body, Self.isText(value) else {
            throw Self.invalidText
        }
        text = value
    }

    func data(for value: String) throws -> Data {
        guard Self.isText(value), let body = value.data(using: encoding, allowLossyConversion: false) else { throw Self.invalidText }
        var result = marker
        result.append(body)
        guard result.count <= Self.maximumBytes else {
            throw NSError(domain: "fileBeans.Text", code: 2, userInfo: [NSLocalizedDescriptionKey: "Text exceeds the 2 MB editing limit."])
        }
        return result
    }

    static func filename(_ entered: String) -> String {
        let name = entered.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.hasPrefix(".") || !(name as NSString).pathExtension.isEmpty ? name : name + ".txt"
    }

    private static func isText(_ value: String) -> Bool {
        !value.unicodeScalars.contains {
            ($0.value < 32 && !(9...13).contains($0.value)) || (127...159).contains($0.value) && $0.value != 133
        }
    }

    private static var invalidText: NSError {
        NSError(domain: "fileBeans.Text", code: 1, userInfo: [NSLocalizedDescriptionKey: "This file is not supported plain text."])
    }
}
