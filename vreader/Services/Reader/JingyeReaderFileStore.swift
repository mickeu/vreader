// Purpose: 静页阅读 1.2.10 的落盘存储（清单项 27–29）：
//   pendingTXTEdits/<uuid>.json、editHistory/bookmarks/annotations JSON、
//   pageRanges/<uuid>、textBlocks/<uuid>-v12.json、Caches/Books/<uuid>/pagination。
//
// 依据：A 栏〈设置应用链·补证45/64/65/66/67〉——
//   TXTEditJournal 10 字段（contentPath: String, contentVersion: Int,
//   encoding: UInt, fileSizeMB: Double, readingOffset: UInt64, progress: Double,
//   history: [TextEditHistoryItem], bookmarks: [Bookmark], annotations: [TextAnnotation],
//   filesCommitted: Bool）；saveJournal 建父目录 + JSONEncoder + atomic write；
//   清理 pageRanges/<uuid>、textBlocks/<uuid>-v12.json、Caches/Books/<uuid>/pagination。
//
// 说明：本工程的 SwiftData 实体（Bookmark / Highlight）不是 JSON 值类型，
// 这里用 JingyeJSONValue 保持参考的「数组 JSON」形状；元素内部模型差异记入
// dev-docs/移植待决.md。

import Foundation

/// 任意 JSON 值，用来承载参考里三个数组分片的元素（元素模型未在本工程复用）。
enum JingyeJSONValue: Codable, Sendable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JingyeJSONValue])
    case object([String: JingyeJSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JingyeJSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JingyeJSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "unsupported JSON value"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

/// 参考的 `TXTEditJournal`（10 字段，0x51 字节）。依据：A 栏〈设置应用链·补证65〉2.5.2。
struct JingyeTXTEditJournal: Codable, Sendable, Equatable {
    var contentPath: String = ""
    var contentVersion: Int = 0
    var encoding: UInt = 0
    var fileSizeMB: Double = 0
    var readingOffset: UInt64 = 0
    var progress: Double = 0
    var history: [JingyeJSONValue] = []
    var bookmarks: [JingyeJSONValue] = []
    var annotations: [JingyeJSONValue] = []
    var filesCommitted: Bool = false
}

/// 参考的落盘路径与三个 JSON 分片保存器。
struct JingyeReaderFileStore: Sendable {
    let documents: URL
    let caches: URL

    init(
        documents: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
        caches: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    ) {
        self.documents = documents
        self.caches = caches
    }

    /// `<Documents>/UserData`。依据：补证64 §2.1 / 补证66 §2.1.2。
    var userDataURL: URL { documents.appendingPathComponent("UserData", isDirectory: true) }

    func sectionURL(_ section: String, bookId: UUID) -> URL {
        userDataURL
            .appendingPathComponent(section, isDirectory: true)
            .appendingPathComponent("\(bookId.uuidString).json")
    }

    /// 参考的旧式每书目录 annotations.json（补证46：`<root>/<uuid>/annotations.json`）。
    func perBookAnnotationsURL(bookId: UUID) -> URL {
        documents
            .appendingPathComponent(bookId.uuidString, isDirectory: true)
            .appendingPathComponent("annotations.json")
    }

    /// `pageRanges/<uuid>`（目录）。依据：补证66 §2.1.2。
    func pageRangesURL(bookId: UUID) -> URL {
        userDataURL
            .appendingPathComponent("pageRanges", isDirectory: true)
            .appendingPathComponent(bookId.uuidString, isDirectory: true)
    }

    /// `textBlocks/<uuid>-v12.json`。依据：补证65 §2.4 / 补证66 §2.1.2。
    func textBlocksURL(bookId: UUID) -> URL {
        userDataURL
            .appendingPathComponent("textBlocks", isDirectory: true)
            .appendingPathComponent("\(bookId.uuidString)-v12.json")
    }

    /// `Caches/Books/<uuid>/pagination`。依据：补证66 §2.1.2。
    func paginationCacheURL(bookId: UUID) -> URL {
        caches
            .appendingPathComponent("Books", isDirectory: true)
            .appendingPathComponent(bookId.uuidString, isDirectory: true)
            .appendingPathComponent("pagination", isDirectory: true)
    }

    // MARK: - pendingTXTEdits / TXTEditJournal

    /// 读 `pendingTXTEdits/<uuid>.json`；文件不存在时返回零值 journal。
    /// 依据：A 栏〈设置应用链·补证64〉2.1（只吞 fileReadNoSuchFile）。
    func readJournal(bookId: UUID) throws -> JingyeTXTEditJournal {
        let url = sectionURL("pendingTXTEdits", bookId: bookId)
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(JingyeTXTEditJournal.self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return JingyeTXTEditJournal()
        }
    }

    /// `saveJournal(_:to:)`：建父目录 + JSONEncoder + atomic write。
    /// 依据：A 栏〈设置应用链·补证65〉2.2.2（0x1002272e8）。
    func saveJournal(_ journal: JingyeTXTEditJournal, bookId: UUID) throws {
        let url = sectionURL("pendingTXTEdits", bookId: bookId)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(journal)
        try data.write(to: url, options: .atomic)
    }

    // MARK: - 三个数组分片

    /// 写 `editHistory|bookmarks|annotations/<uuid>.json`；内容为参考的数组 JSON。
    /// 依据：A 栏〈设置应用链·补证45〉二.1.3 / 补证65 §2.2.1。
    func saveSection(_ values: [JingyeJSONValue], section: String, bookId: UUID) throws {
        let url = sectionURL(section, bookId: bookId)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(values)
        try data.write(to: url, options: .atomic)
    }

    func loadSection(section: String, bookId: UUID) throws -> [JingyeJSONValue] {
        let url = sectionURL(section, bookId: bookId)
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode([JingyeJSONValue].self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    // MARK: - 派生缓存清理

    /// 按书清理派生存物：`pageRanges/<uuid>`、`textBlocks/<uuid>-v12.json`、
    /// `Caches/Books/<uuid>/pagination`。依据：A 栏〈设置应用链·补证65/66〉。
    func purgeDerivedCaches(bookId: UUID) {
        let fm = FileManager.default
        for url in [
            pageRangesURL(bookId: bookId),
            textBlocksURL(bookId: bookId),
            paginationCacheURL(bookId: bookId)
        ] {
            if fm.fileExists(atPath: url.path) {
                try? fm.removeItem(at: url)
            }
        }
    }
}
