// Purpose: TXT chapter detection engine with 25 Legado-ported regex rules (14 enabled).
// Auto-detects the best matching rule by sampling text, then extracts TOC entries.
//
// Key decisions:
// - Rules ported verbatim from Legado's txtTocRule.json (44.8k stars, battle-tested).
// - Auto-detection samples first 512KB (UTF-16) to avoid scanning huge files.
// - Best rule = enabled rule with most matches in sample.
// - Extraction uses NSRegularExpression with .anchorsMatchLines for ^ and $ matching.
// - TOC titles are the full matched line, trimmed of whitespace.
// - UTF-16 offsets used for locator compatibility with TextKit.
//
// @coordinates-with: TXTTocRule.swift, TOCBuilder.swift, LocatorFactory.swift

import Foundation

/// Engine for detecting chapters in TXT files using configurable regex rules.
enum TXTTocRuleEngine {

    // MARK: - Constants

    /// Maximum number of UTF-16 code units to sample for auto-detection.
    static let sampleSizeUTF16 = 512 * 1024  // 512KB worth of UTF-16

    // MARK: - Default Rules (Legado Port)

    /// All 25 rules ported from Legado's txtTocRule.json.
    /// 8 are enabled by default (matching Legado's defaults).
    static let defaultRules: [TXTTocRule] = Self.buildDefaultRules()

    // MARK: - Auto-Detection

    /// Finds the best matching rule by sampling the first 512KB of text.
    /// Returns nil if no enabled rule matches at least 2 times.
    /// - Parameters:
    ///   - text: Full text content.
    ///   - rules: Rules to try (typically `defaultRules`).
    /// - Returns: The rule with the most matches, or nil.
    static func detectBestRule(
        text: String,
        rules: [TXTTocRule]
    ) -> TXTTocRule? {
        guard !text.isEmpty else { return nil }

        // Sample first 512KB of text
        let sample: String
        if text.utf16.count > sampleSizeUTF16 {
            let endIndex = String.Index(
                utf16Offset: sampleSizeUTF16, in: text
            )
            sample = String(text[text.startIndex..<endIndex])
        } else {
            sample = text
        }

        let enabledRules = rules.filter(\.enabled)
        guard !enabledRules.isEmpty else { return nil }

        var bestRule: TXTTocRule?
        var bestCount = 0

        for rule in enabledRules {
            guard let regex = try? NSRegularExpression(
                pattern: rule.rule,
                options: [.anchorsMatchLines]
            ) else { continue }

            let count = chapterMatches(in: sample, regex: regex).count

            if count > bestCount {
                bestCount = count
                bestRule = rule
            }
        }

        // Require at least 2 matches for confidence
        return bestCount >= 2 ? bestRule : nil
    }

    // MARK: - TOC Extraction

    /// Extracts TOC entries from text using a specific rule.
    /// - Parameters:
    ///   - text: Full text content.
    ///   - rule: The rule to apply.
    ///   - fingerprint: Document fingerprint for locator creation.
    /// - Returns: Array of TOCEntry in document order.
    static func extractTOC(
        text: String,
        rule: TXTTocRule,
        fingerprint: DocumentFingerprint
    ) -> [TOCEntry] {
        guard !text.isEmpty else { return [] }

        guard let regex = try? NSRegularExpression(
            pattern: rule.rule,
            options: [.anchorsMatchLines]
        ) else { return [] }

        let nsString = text as NSString
        let fullRange = NSRange(location: 0, length: nsString.length)
        let matches = chapterMatches(in: text, regex: regex)

        var entries: [TOCEntry] = []

        for (index, match) in matches.enumerated() {
            let matchRange = match.range
            guard matchRange.location != NSNotFound else { continue }

            let title = nsString.substring(with: matchRange)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }

            let utf16Offset = matchRange.location

            let locator = LocatorFactory.txtPosition(
                fingerprint: fingerprint,
                charOffsetUTF16: utf16Offset,
                sourceText: text
            )
            guard let locator else { continue }

            entries.append(TOCEntry(
                title: title,
                level: 0,
                locator: locator,
                sequenceIndex: index
            ))
        }

        return entries
    }

    /// Lines the rule matched that really are chapter headings. The
    /// reference pairs every accept pattern with two rejection patterns
    /// (`0x1009bb270` body references, `0x1009bb2e0` dates/quantities); both
    /// run on the matched line, so a body sentence that opens with a chapter
    /// shape is never split into a chapter. The reader's chapter index and
    /// the TOC both filter through here, so their offsets agree.
    static func chapterMatches(
        in text: String,
        regex: NSRegularExpression
    ) -> [NSTextCheckingResult] {
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).filter { match in
            let lineRange = (text as NSString).lineRange(for: match.range)
            let line = (text as NSString).substring(with: lineRange)
            let lineRangeNS = NSRange(line.startIndex..., in: line)
            if bodyReferenceRegex.firstMatch(in: line, range: lineRangeNS) != nil {
                return false
            }
            return quantityLineRegex.firstMatch(in: line, range: lineRangeNS) == nil
        }
    }

    /// Body-text references are not chapter titles — the reference app's
    /// own rejection pattern (`0x1009bb270`): 第3章的内容 / 第一章里 /
    /// 第十节中 / 第三章说…
    private static let bodyReferenceRegex: NSRegularExpression = {
        try! NSRegularExpression(
            pattern: #"^第\s*[0-9０-９零〇一二三四五六七八九十百千万两]+\s*[章回节](?:的|里|中|课)"#
        )
    }()

    /// Lines that open like a quantity or a date, not a title — the
    /// reference's `0x1009bb2e0`: 3年后…, 1998年…, 5个人…, 12点…
    private static let quantityLineRegex: NSRegularExpression = {
        try! NSRegularExpression(
            pattern: #"^[0-9０-９]+(?:年|月|日|个人|名|位|岁|点|分钟|秒|元|米|斤|次|遍|天)(?:\p{Han}|[0-9０-９]|$)"#
        )
    }()
}

// MARK: - Rule Definitions (Private)

private extension TXTTocRuleEngine {

    /// The reference reader's own chapter patterns, byte for byte from its
    /// `__cstring` (`TXTChapterRecognizer.Rule` table, built at
    /// `0x10022dfe4`). The character class it interpolates everywhere is
    /// `[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+`.
    ///
    /// Every pattern is `^`-anchored (matched with `.anchorsMatchLines`) and
    /// applied to one line; the body-reference and quantity-line rejections
    /// above run on the same line after a match, the way the reference
    /// pairs its accept patterns with those two reject patterns.
    // swiftlint:disable:next function_body_length
    static func buildDefaultRules() -> [TXTTocRule] {
        [
            TXTTocRule(
                id: 1,
                enabled: true,
                name: "第N章 / Chapter N（总筛选形）",
                // 0x1009bb8a0
                rule: #"^(?:第\s*[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+\s*[章回节]|Chapter\s+[0-9IVXLCDM]+(?:\s|[:：.．]|$))"#,
                example: "第一章 标题",
                serialNumber: 1
            ),
            TXTTocRule(
                id: 2,
                enabled: true,
                name: "第N卷 / 卷N / 部 / 集",
                // 0x1009bb170
                rule: #"^(?:第\s*[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+\s*[卷部集]|[卷部集]\s*[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+)(?:\s+.+|[:：].*|$)"#,
                example: "卷一 开源盛世",
                serialNumber: 2
            ),
            TXTTocRule(
                id: 3,
                enabled: true,
                name: "Chapter N",
                // 0x1009bb490
                rule: #"^Chapter\s+([0-9０-９IVXLCDM]+)(?:\s|[:：.．]|$).*$"#,
                example: "Chapter 1 Title",
                serialNumber: 3
            ),
            TXTTocRule(
                id: 4,
                enabled: true,
                name: "数字编号标题（1. 标题）",
                // 0x1009bb5c0
                rule: #"^[,，]?([0-9０-９]{1,5})(?:[.．、,，:：]\s*.*|\s+\S.*|(?=\p{Han}).+|\s*)$"#,
                example: "1. 标题",
                serialNumber: 4
            ),
            TXTTocRule(
                id: 5,
                enabled: true,
                name: "中文数字编号标题（一、标题）",
                // 0x1009bb620
                rule: #"^[,，]?([0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+)[.．、,，:：\s]+\S.*$"#,
                example: "一、标题",
                serialNumber: 5
            ),
            TXTTocRule(
                id: 6,
                enabled: true,
                name: "独立编号行",
                // 0x1009bb6b0
                rule: #"^[,，]?([0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+)$"#,
                example: "12",
                serialNumber: 6
            ),
            TXTTocRule(
                id: 7,
                enabled: true,
                name: "星号标题",
                // 0x1009bb720
                rule: #"^[☆★]\s*[、.．:：]\s*\S.*$"#,
                example: "☆、第一个故事",
                serialNumber: 7
            ),
            TXTTocRule(
                id: 8,
                enabled: true,
                name: "序章 / 番外 / 尾声",
                // 0x1009bb750
                rule: #"^(?:番外|序章|楔子|序言|引子|前言|后记|後記|尾声|尾聲|终章|終章|大结局|序)(?:[0-9０-９一二三四五六七八九十\s:：、.．（(【].*)?$"#,
                example: "番外 一",
                serialNumber: 8
            ),
            TXTTocRule(
                id: 9,
                enabled: true,
                name: "数字 + 竖线标题",
                // 0x1009bb540
                rule: #"^([0-9０-９]{1,5})\s*[|｜]\s*\S.*$"#,
                example: "1|标题",
                serialNumber: 9
            ),
            TXTTocRule(
                id: 10,
                enabled: true,
                name: "数字区间标题",
                // 0x1009bb570
                rule: #"^[,，]?([0-9０-９]{1,5})(?:[-－—~～至][0-9０-９]{1,5})+(?:\s*.*)?$"#,
                example: "1-5 章",
                serialNumber: 10
            ),
            TXTTocRule(
                id: 11,
                enabled: true,
                name: "前缀 - 第N章",
                // 0x1009bb360
                rule: #"^.{1,60}[-－—]第\s*([0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+)\s*[章回节].*$"#,
                example: "某小说-第3章 标题",
                serialNumber: 11
            ),
            TXTTocRule(
                id: 12,
                enabled: true,
                name: "方括号卷部章",
                // 0x1009bb4f0 + 数字类 + 0x1009bb4d0 + 数字类 + 0x1009bb510：
                // the reference interpolates the same class into
                // `^[【\[（(]\s*(?:第)?(N)\s*[卷部集] | [卷部集]\s*(N) ... \s*[】\]）)].*$`
                rule: #"^[【\[（(]\s*(?:第)?(?:[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+\s*[卷部集]|[卷部集]\s*[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+)\s*(?:章|回|节)?\s*[】\]）)].*$"#,
                example: "【第一章 标题】",
                serialNumber: 12
            ),
            TXTTocRule(
                id: 13,
                enabled: true,
                name: "无「第」的数字章（123章 标题）",
                // Entry 0 of the reference table (kind 0): `^[,，]?` +
                // `\s*(` + 数字类 + `)\s*(?:个)?\s*(?:章|回|节|小节)(.*)$`
                rule: #"^[,，]?\s*([0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+)\s*(?:个)?\s*(?:章|回|节|小节)(.*)$"#,
                example: "123章 标题",
                serialNumber: 13
            ),
        ]
    }
}
