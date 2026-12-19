# 静页阅读反汇编取证 · EPUB 完整实现 补证40（第 384 轮 B 支）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（覆盖上界 0x100977344，ret 已由 r308_raw.py 回补）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证39b.md` §四 未证实 1/2/4/5
- 本轮点名（4 条，只做这 4 条）：
  1. `yyc` 的精确 mangling 与 `_$syycWV` 的 VWT 槽
  2. 载荷 `<?0x1009d7bcc>` / `<?0x1009d7bb0>` 描述符名与字段列表
  3. `ReaderCatalogList` FOVOff=6 vs NumParams=2
  4. 66 条 `flags&0x00200000 && xi==0x7ffffffe` 记录的全量映射统计

---

## 方法（先落盘，结论随做随补）

本报告严格按「地址 + 指令/字节原文 + 中文解释」记录。每条结论分入「闭合 / 强推断 / 未证实」三节。
新脚本前缀 `r384b_`，产物落在 `/tmp/txtr/r384b_*`。不触碰 `/tmp/vr-tools`，不改 `进度.md`。

（以下各节随取证进度以 file_edit 追加。）
