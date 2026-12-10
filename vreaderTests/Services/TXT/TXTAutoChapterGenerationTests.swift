import Testing
import Foundation
@testable import vreader

@Suite("TXT automatic chapter generation")
struct TXTAutoChapterGenerationTests {
    private func index(_ text: String, rule: TXTTocRule? = nil) -> TXTChapterIndex {
        TXTService.buildChapterIndexFromFullText(
            fullText: text as NSString,
            totalBytes: Int64(text.utf8.count),
            encodingName: "UTF-8",
            rule: rule
        )
    }

    @Test("short text receives a stable generated chapter")
    func shortText() {
        let result = index("短文本，没有原始章节。")
        #expect(result.count == 1)
        #expect(result.chapters[0].title == "第 1 章")
        #expect(result.chapters[0].globalStartUTF16 == 0)
        #expect(result.chapters[0].textLengthUTF16 == "短文本，没有原始章节。".utf16.count)
    }

    @Test("unbroken text splits without leaving gaps")
    func unbrokenLongText() {
        let text = String(repeating: "中", count: 120_100)
        let result = index(text)
        #expect(result.count >= 3)
        assertCoverage(result, total: text.utf16.count)
        #expect(result.chapters.allSatisfy { $0.title.hasPrefix("第 ") && $0.title.hasSuffix(" 章") })
    }

    @Test("Chinese paragraphs prefer paragraph or newline boundaries")
    func chineseParagraphs() {
        let paragraph = String(repeating: "这是中文段落内容。", count: 3_000)
        let text = paragraph + "\n\n" + paragraph + "\n\n" + paragraph
        let result = index(text)
        #expect(result.count >= 2)
        assertCoverage(result, total: text.utf16.count)
        for chapter in result.chapters.dropLast() {
            let end = chapter.globalStartUTF16 + chapter.textLengthUTF16
            let prefix = (text as NSString).substring(to: end)
            #expect(prefix.hasSuffix("\n"))
        }
    }

    @Test("real headings always win over generated headings")
    func realHeadingsWin() throws {
        let rule = try #require(TXTTocRuleEngine.defaultRules.first(where: { $0.id == 3 }))
        let text = "Chapter 1 Real Start\n正文\nChapter 2 Real End\n正文"
        let result = index(text, rule: rule)
        #expect(result.count == 2)
        #expect(result.chapters.map(\.title) == ["Chapter 1 Real Start", "Chapter 2 Real End"])
    }

    @Test("surrogate pair and saved global position remain valid")
    func boundaryAndPosition() {
        let text = String(repeating: "😀", count: 60_000)
        let result = index(text)
        assertCoverage(result, total: text.utf16.count)
        for chapter in result.chapters.dropLast() {
            let end = chapter.globalStartUTF16 + chapter.textLengthUTF16
            let ns = text as NSString
            #expect(!((0xD800...0xDBFF).contains(ns.character(at: end - 1)) &&
                      (0xDC00...0xDFFF).contains(ns.character(at: end))))
        }
        let restoredOffset = 75_001
        let restored = result.chapters.last(where: {
            $0.globalStartUTF16 <= restoredOffset &&
            restoredOffset < $0.globalStartUTF16 + $0.textLengthUTF16
        })
        #expect(restored != nil)
    }

    private func assertCoverage(_ index: TXTChapterIndex, total: Int) {
        #expect(index.chapters.first?.globalStartUTF16 == 0)
        #expect(index.chapters.last.map { $0.globalStartUTF16 + $0.textLengthUTF16 } == total)
        for pair in zip(index.chapters, index.chapters.dropFirst()) {
            #expect(pair.0.globalStartUTF16 + pair.0.textLengthUTF16 == pair.1.globalStartUTF16)
        }
    }
}
