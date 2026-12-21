// Purpose: 静页阅读 1.2.10 TXT 章节正则全套（清单项 22/23）。
//
// 依据：规格 §5.1（cstring 0x1009bb170..0x1009bb8a0 原文逐条转写）：
//   0123 等为 `^(?:第\s*N\s*[卷部]|[卷部]\s*N)...` 系列；
//   §5.2 附加规则：整行 `^…$` 锚定、前缀 1..60 字、数字 1..5 位、合法分隔符。
// `N` = [0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟萬亿兆]。
// 方括号/圆括号卷部正则（0x1009bb460 等）原文被编译器拆段，未拼接，暂不加入。

import Foundation

enum JingyeChapterRules {
    /// 规格里的字符类 N。
    static let nClass = "[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟萬亿兆]"

    /// 规格 §5.1 完整落在单个 C-string 的 12 条模式（按 0x1009bb170 起顺序）。
    static let patterns: [String] = [
        // 0x1009bb170
        "^(?:第\\s*\(nClass)\\s*[卷部]|[卷部]\\s*\(nClass))(?:\\s+.+|[：:].*|$)",
        // 0x1009bb270
        "^第\\s*[0-9０-９零〇一二三四五六七八九十百千万两]\\s*[章节](?:的|里|中|说)",
        // 0x1009bb2e0
        "^[0-9０-９]+(?:年|月|日|个人|名|位|届|点|分钟|秒|元|米|篇|天)(?:\\p{Han}|[0-9０-９]|$)",
        // 0x1009bb360
        "^.{1,60}[-－—]第\\s*(\(nClass))\\s*[章节].*$",
        // 0x1009bb490
        "^Chapter\\s+([0-9０-９IVXLCDM]+)(?:\\s|[:：.．]|$).*$",
        // 0x1009bb540
        "^([0-9０-９]{1,5})\\s*[|｜]\\s*\\S.*$",
        // 0x1009bb570
        "^[,，]?([0-9０-９]{1,5})(?:[-－—~～至][0-9０-９]{1,5})+(?:\\s*.*)?$",
        // 0x1009bb620
        "^[,，]?([0-9０-９]{1,5})(?:[.．、,，:：]\\s*.*|\\s+\\S.*|(?=\\p{Han}).+|\\s*)$",
        // 0x1009bb6b0
        "^[,，]?(\(nClass))[.．、,，:\\s]+\\S.*$",
        // 0x1009bb720
        "^[☆★]\\s*[、.．:：]\\s*\\S.*$",
        // 0x1009bb750
        "^(?:番外|序章|楔子|序言|引子|前言|后记|尾声|尾章|终章|終章|大结局|序)(?:[0-9０-９一二三四五六七八九十\\s:：、.．（(【].*)?$",
        // 0x1009bb8a0（目录/候选总筛选）
        "^(?:第\\s*[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟萬亿兆]+\\s*[章节]|Chapter\\s+[0-9IVXLCDM]+(?:\\s|[:：.．]|$))"
    ]

    nonisolated(unsafe) private static let compiled: [NSRegularExpression] = patterns.compactMap {
        try? NSRegularExpression(pattern: $0, options: [.anchorsMatchLines])
    }

    /// 单行是否命中任一参考章节模式（整行锚定）。
    static func isChapterLine(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let range = NSRange(location: 0, length: (trimmed as NSString).length)
        return compiled.contains { $0.firstMatch(in: trimmed, options: [], range: range) != nil }
    }

    /// 清单项 24：章序连续性判定（next 应为 current + 1；间距阈值默认 8 行）。
    /// 依据：清单项 24 的早轮记录（next = current+1，间距阈值 8 / 0x12c）。
    static func isSequential(previous: Int, next: Int, lineGap: Int, maxGap: Int = 8) -> Bool {
        next == previous + 1 && lineGap >= 0 && lineGap <= maxGap
    }
}
