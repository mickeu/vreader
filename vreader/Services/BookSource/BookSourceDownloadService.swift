import Foundation

/// Streams a web BookSource title to a temporary TXT file. Chapters are fetched
/// serially so source sites are not overloaded and only one chapter is retained
/// in memory at a time.
actor BookSourceDownloadService {
    struct Result: Sendable {
        let fileURL: URL
        let downloadedChapterCount: Int
        let failedChapterCount: Int
    }

    private let cacheDirectory: URL

    init(cacheDirectory: URL = FileManager.default.temporaryDirectory) {
        self.cacheDirectory = cacheDirectory
    }

    func download(
        source: BookSourceSnapshot,
        title: String,
        chapters: [ChapterInfo],
        progress: @Sendable @escaping (Int, Int) -> Void
    ) async throws -> Result {
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let fileURL = cacheDirectory.appendingPathComponent("booksource-\(UUID().uuidString).txt")
        guard FileManager.default.createFile(atPath: fileURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let handle: FileHandle
        do {
            handle = try FileHandle(forWritingTo: fileURL)
        } catch {
            try? FileManager.default.removeItem(at: fileURL)
            throw error
        }
        var completed = 0
        var failures = 0
        let cache = ChapterCache(directory: Self.chapterCacheDirectory)
        let client = BookSourceHTTPClient()
        let pipeline = BookSourcePipeline(
            fetchHTML: { url, headers in try await client.fetchPage(url: url, headers: headers) },
            chapterCache: cache
        )

        do {
            try handle.write(contentsOf: Data((title + "\n\n").utf8))
            for (index, chapter) in chapters.enumerated() {
                try Task.checkCancellation()
                let heading = "第 \(index + 1) 章 \(chapter.name)\n\n"
                try handle.write(contentsOf: Data(heading.utf8))
                do {
                    let text = try await fetchOnceRetrying(pipeline: pipeline, source: source, chapterURL: chapter.url)
                    try Task.checkCancellation()
                    try handle.write(contentsOf: Data(text.utf8))
                    try handle.write(contentsOf: Data("\n\n".utf8))
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    failures += 1
                    try handle.write(contentsOf: Data("[章节下载失败]\n\n".utf8))
                }
                completed += 1
                progress(completed, chapters.count)
            }
            try handle.close()
            return Result(fileURL: fileURL, downloadedChapterCount: completed, failedChapterCount: failures)
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: fileURL)
            throw error
        }
    }

    private func fetchOnceRetrying(
        pipeline: BookSourcePipeline,
        source: BookSourceSnapshot,
        chapterURL: String
    ) async throws -> String {
        do {
            return try await pipeline.chapterContent(source: source, chapterUrl: chapterURL)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return try await pipeline.chapterContent(source: source, chapterUrl: chapterURL)
        }
    }

    private static var chapterCacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("BookSourceChapterCache", isDirectory: true)
    }
}
