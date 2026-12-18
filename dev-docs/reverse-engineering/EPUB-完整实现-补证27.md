# EPUB 完整实现 · 补证 27：`ReaderSettings` 持久化 21 字段覆盖面 / `TextAnnotation` 编码侧 / 枚举描述符 28B = ABI 原样

- 轮次：第 283 轮（EPUB 补证 27）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`（30460 条）
- 前序：`EPUB-完整实现-补证26.md`（未证实 1/2/3/5）、`EPUB-完整实现-补证25.md`（未证实 4「前缀静态」、未证实 3「initStructMetadata 版本」）、`任务书-下一会话续跑.md`（关键 ABI 节）
- 主攻：
  1. `ReaderSettings` byFormat 字典读写是否覆盖全部 21 字段 + 缺键回落（补证 26 未证实 1）
  2. `TextAnnotation` 编码侧是否自定义/省略键（补证 26 未证实 2）
  3. 枚举描述符 28B 与 ABI 的差距（补证 26 未证实 3）
  4. 「前缀静态现象」+ `initStructMetadata` 版本（补证 25 未证实 4 / 3）

## 结论先行（草稿，随进展修订）

*(本节在收尾时重写为终稿；以下为开工草稿)*

1. **补证 26 未证实 3（枚举描述符 28B vs ABI）—— 本轮已闭合，且结论是「不是差距，是前一轮字段命名写错」**：Swift 6.2 ABI 的 `TargetEnumDescriptor` 在 20 字节 type 前缀之后**只有两个 u32**：`NumPayloadCasesAndPayloadSizeOffset`（+0x14）+ `NumEmptyCases`（+0x18），共 **28 字节**（`r262_Metadata62.h:4957-4962` 原文「The number of non-empty cases in the enum are in the low 24 bits; the offset of the payload size in the metadata record in words, if any, is stored in the high 8 bits.」）。因此 `ReaderBackgroundStyle` 的 `+0x14 = 0` 是「0 个带载荷 case、无 payload size offset」，`+0x18 = 12` 是 `NumEmptyCases = 12`，**恰好**等于 FD.NumFields（因为是无载荷枚举）；上一轮把它读成「+0x18 == 枚举 case 数」是巧合成立的近似（167/227），27 个例外应当全是有载荷枚举（待 §3 逐条验证）。

*(后续节在分析完成后追加)*
