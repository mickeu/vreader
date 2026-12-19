# EPUB 完整实现 · 补证 31：315 未证实项攻（脚本前缀 `r323_`）

- 轮次：第 323 轮（EPUB 补证 31）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`（30460 条）
- 前序：`EPUB-完整实现-补证30.md`（315）
- 主攻（最多两件）：① `TextAnnotation` 的 `JSONEncoder` 用法（89 个跳板 → 槽 `0x100b18f18` → 宿主函数）；② 9 个泛型 completion = 5 类型的复核（`ReaderCatalogItemRow` / `SavedMarksEmptyState` 的 w2 自洽性、`0x100922524` / `0x1004f7260` 实参）
- 状态：进行中

---

## 0. 闭合清单（结论先行）

（待补）

---

## 1. 进行中

（待补）
