// Purpose: Defines supported book formats for the reader.
// .md is importable as of WI-6B.
//
// @coordinates-with: FormatCapabilities.swift — `capabilities` convenience property

import Foundation
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

/// Supported document formats for the reader.
enum BookFormat: String, Codable, Hashable, Sendable, CaseIterable {
    case epub
    case pdf
    case txt
    case md
    case azw3

    /// Formats that can be imported.
    static var importableFormats: [BookFormat] {
        [.epub, .pdf, .txt, .md, .azw3]
    }

    /// Whether this format is importable.
    var isImportableV1: Bool {
        true
    }

    /// Feature #42 Phase 2: whether this format is a Kindle format eligible for
    /// convert-on-import to EPUB. `.azw3` is the canonical Kindle format (it
    /// subsumes azw/mobi/prc — see `fileExtensions`).
    var isKindleConvertible: Bool {
        self == .azw3
    }

    /// Common file extensions for this format.
    var fileExtensions: [String] {
        switch self {
        case .epub: return ["epub"]
        case .pdf: return ["pdf"]
        case .txt: return ["txt", "text"]
        case .md: return ["md", "markdown"]
        case .azw3: return ["azw3", "azw", "mobi", "prc"]
        }
    }

    /// Default capabilities for this format (assumes simple EPUB).
    var capabilities: FormatCapabilities {
        FormatCapabilities.capabilities(for: self)
    }

    /// Whether the given file extension belongs to any importable BookFormat.
    /// Case-insensitive. Leading dots are stripped (so both "epub" and ".epub"
    /// match). Returns false for empty input or any extension we don't handle.
    static func isSupportedExtension(_ ext: String) -> Bool {
        format(forFilenameExtension: ext) != nil
    }

    /// Resolves a format from the filename extension or its registered UTI.
    /// The UTI fallback is essential for document-provider URLs whose temporary
    /// filename has no (or a rewritten) extension when opened from Share Sheet.
    static func format(forFilenameExtension ext: String) -> BookFormat? {
        let normalized = ext.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !normalized.isEmpty else { return nil }
        return BookFormat.allCases.first { $0.fileExtensions.contains(normalized) }
    }

    #if canImport(UniformTypeIdentifiers)
    static func format(forContentType contentType: UTType) -> BookFormat? {
        if contentType.conforms(to: .epub) { return .epub }
        if contentType.conforms(to: .pdf) { return .pdf }
        if contentType.conforms(to: .plainText) { return .txt }

        if let markdown = UTType("net.daringfireball.markdown"),
           contentType == markdown || contentType.conforms(to: markdown) {
            return .md
        }
        if let azw3 = UTType("com.amazon.azw3"),
           contentType == azw3 || contentType.conforms(to: azw3) {
            return .azw3
        }
        if let mobi = UTType("com.amazon.mobi-pocket"),
           contentType == mobi || contentType.conforms(to: mobi) {
            return .azw3
        }
        return nil
    }
    #endif

    /// Extension is preferred because user-provided names are precise; document
    /// provider metadata is the fallback when that name is absent or rewritten.
    static func resolve(fileURL: URL) -> BookFormat? {
        if let byExtension = format(forFilenameExtension: fileURL.pathExtension) {
            return byExtension
        }
        #if canImport(UniformTypeIdentifiers)
        if let contentType = try? fileURL.resourceValues(forKeys: [.contentTypeKey]).contentType,
           let byContentType = format(forContentType: contentType) {
            return byContentType
        }
        #endif
        // A shared EPUB sometimes arrives with no extension and a generic
        // `public.data` type, and both checks above miss it. Ask the file
        // itself: an EPUB is a ZIP whose first entry is a stored `mimetype`
        // reading `application/epub+zip`. Only the first 128 bytes are read,
        // and only after every cheaper check has failed.
        if isEPUBContainer(at: fileURL) {
            return .epub
        }
        return nil
    }

    /// True when the bytes at `url` start like an EPUB container.
    private static func isEPUBContainer(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 128), data.count >= 30 else {
            return false
        }

        let bytes = [UInt8](data)
        func u16(_ offset: Int) -> Int {
            Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
        }

        // ZIP local file header, with the mimetype entry stored uncompressed.
        guard bytes[0] == 0x50, bytes[1] == 0x4B,
              bytes[2] == 0x03, bytes[3] == 0x04,
              u16(8) == 0 else { return false }

        let nameLength = u16(26)
        let extraLength = u16(28)
        let dataStart = 30 + nameLength + extraLength
        let epubMIME = Array("application/epub+zip".utf8)

        guard bytes.count >= dataStart + epubMIME.count,
              Array(bytes[30..<(30 + nameLength)]) == Array("mimetype".utf8),
              Array(bytes[dataStart..<(dataStart + epubMIME.count)]) == epubMIME else {
            return false
        }
        return true
    }
}
