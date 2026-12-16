# 静页阅读（txt-reader 1.2.10）反汇编取证 · 共享线索

素材（已在本机，可直接用）：
- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（13.4 MB，arm64，未加壳；vaddr = 0x100000000 + 文件偏移，除另有说明）
- 全量反汇编：`/tmp/txtr/full.asm`（101 MB，r2 线性输出，pc 为 vaddr）
- C 字符串表：`/tmp/txtr/cstring_addr.txt`（`地址  字符串` 每行一条，格式 `00000001009b...  文本`）
- JS 字符串：`/tmp/txtr/js_strings.txt`，另有 `feature_hits.txt`、`keywords.txt`、`modelhits.txt`、`strings_vaddr.txt`、`fieldmd.txt`
- 工具：`r2`（`r2 -q -e scr.color=false -c 's <addr>; pd 80' <bin>`）、`python3`、`swiftc`（Linux Foundation 可跑 NSRegularExpression）

Mach-O 段表（实测）：`__TEXT 0x100000000/0xb18000/0x0`、`__DATA_CONST 0x100b18000/0x34000/0xb18000`、`__DATA 0x100b4c000/0x90000/0xb4c000`、`__LINKEDIT 0x100bdc000/0x11c000/0xbb0000`
Swift 元数据段（实测 vaddr / fileoff）：`__swift5_typeref 0x1009A2AA0?/10396640`、`__swift5_reflstr 4306053168/11085872`、`__swift5_fieldmd 4306115764/11148468 (78160 B)`、`__swift5_types 4306260248/11292952`
符号表只有 `func.<addr>` 这类名字（函数名被 strip），本地类型名在元数据里。

## 已确证（本轮已拿到、可当事实引用）

1. **`TXTChapterRecognizer.Rule` 表**
   - 表构建函数 `0x10022dfe4`（0x1a0 字节 = 12 条，每条 0x20）；另一表构建 `0x10022e4f4`（书信息/书名一类，见 cstring `0x1009bae10` `^[0-9０-９]{1,5}、\s*\p{Han}`、`0x1009bae50`、`0x1009baec0`、`0x1009baf40`、`0x1009bafd0`、`0x1009bb020 耽美/言情`、`0x1009bb060 章节编号`、`0x1009bb090 作品...内容`）。
   - Rule 结构（实测字节布局）：`kind: UInt8 @+0`、`NSRegularExpression @+8`、`flagA: UInt8/Int @+0x10`、`flagB: UInt8 @+0x18`（entry 步长 0x20）。
   - 12 条 entry 的 kind 值按构建顺序：`0, 1, 2, 5, 5, 7, 3, 1, 1, 1, 2, 2`；flagB 值：前 10 条为 1（但两个 `stp x0,xzr` 用 0 → 即顺序里第 11/12 条 star `0x1009bb720` 与 番外 `0x1009bb750`）→ 实际值以指令 `stp x0, x22/xzr` 为准，见函数反汇编。
   - 真实正则字符串（`__cstring` 逐字节）：
     - `0x1009bb170` 卷部集
     - `0x1009bb270` body-reference 形状（(?:的|里|中|课)，字符类到「两」止）
     - `0x1009bb2e0` 数量/日期行（含 `岁|斤|次|遍`）
     - `0x1009bb360` 前缀-第N章
     - `0x1009bb3f0` 数字类 `[0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+`
     - `0x1009bb460` `)\s*(?:个)?\s*(?:章|回|节|小节)(.*)$`
     - `0x1009bb490` Chapter
     - `0x1009bb4d0` `)\s*[卷部集]|[卷部集]\s*(`
     - `0x1009bb4f0` `^[【\[（(]\s*(?:第)?(`
     - `0x1009bb510` `)\s*(?:章|回|节)?\s*[】\]）)].*$`
     - `0x1009bb540` 数字|竖线
     - `0x1009bb570` 数字区间
     - `0x1009bb5c0` 数字编号
     - `0x1009bb620` 中文数字编号
     - `0x1009bb6b0` 独立编号行
     - `0x1009bb720` 星号
     - `0x1009bb750` 番外/序章…
     - `0x1009bb800` 首字字符集 `第卷部集Cc【[（(☆★,，番序楔引前后後尾终終大零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟`
     - `0x1009bb8a0` 总筛选形（`第N[章回节]` | `Chapter N`）
     - `0x1009bb8a0` 附近：`0x1009bb0d0` `；;！？!?：:`、`0x1009bb0f0` `[-－—]\s*(?:第\s*)?(数字)`、`0x1009bbc10` `\n。！？!?；;`
     - `0x1009bbb40` `v41-txt-chapter-sequences-`
   - **消费端循环**（在 `0x10022c288` 起的大函数内，`0x10022c2f0`）：`ldrb w27,[x8]`（kind）、`ldp x9,x23,[x8,8]`（regex）、`ldrb w25,[x8,0x18]`（flagB）、`cmp w22,2` / `cmp w22,3` 分支；末尾 `bl 0x100240474`（返回 bool，true 则 `b 0x10022c8c8` 跳过）——这个函数的完整语义、返回值、调用者**尚未解完**。
   - 其它引用点：`0x10023faf0`(bb8a0)、`0x1002406c4`(bb270)、`0x100240914`(bb170)、`0x100240af4`(bb0d0)、`0x100241fd0`、`0x100247520`(bbc10)，`0x100241fd0` 附近未解。
   - `TXTChapterRecognizer` / `Kind` / `Heading` 字符串在 `0x100984850/0x100984865/0x10098486a`（元数据区）。

2. **模型字段 `continuesParagraph`**
   - `__swift5_fieldmd` 描述符 `0x100aa5114`：字段依次 `id, bookId, title, startOffset, endOffset, index, type, chapterStartOffset, continuesParagraph`（`chapterStartOffset`, `continuesParagraph` 为 Optional）。另 `0x100aa57cc` 是同名字段的另一描述符（kind 2 = class?）。
   - `layoutSignature / attributedSignature / attributedText / colorSignature` 在 `0x100aa8430`。
   - **未解**：`continuesParagraph` 的赋值点与判定逻辑；该模型属于 Core Data / SwiftData 还是普通 struct。

3. **EPUB 分页 JS（spec 已有，字符串实测存在）**：`0x1009b5630`（viewport 等待 + CSS）、`0x1009b4020`（页内首标题/章节标题）、`0x1009b...` 其余见 `/var/minis/shared/vreader-handoff/静页阅读-反汇编规格.md`。

## 规格文档
`/var/minis/shared/vreader-handoff/静页阅读-反汇编规格.md`（**注意：其中若干正则与地址已证实写错**，以本文件 §1 的实测字节为准；其它结论需按本次反汇编复核）。

## 输出要求（子代理）
- 每条结论必须给：地址 / 指令或字节原文 / 中文解释。拿不到的标「未证实」，禁止推测当事实。
- 报告写到 `/var/minis/shared/vreader-re/<主题>.md`（中文）。
