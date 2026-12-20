# TOC 目录跳转专项 · 补证22（第 390 轮 A）

> 承接：`TOC目录跳转专项-补证21.md`（第 319 轮）§五 未证实（U-18-G / `EbookBookmark` size-stride / 3 个数组元素类型名 / `Environment<Value>.Content` 尺寸）。
> 本轮点名 4 条，逐条取证。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，反汇编 `/tmp/txtr/full.asm`，函数边界 `/tmp/txtr/r176_fstarts.json`。

## 一、方法与工具

- 布局引擎：`r387c_fov.py desc <hex>`（Metadata.cpp `swift_initStructMetadata` → `performBasicLayout`：`size=roundUp(size,align_i); FOV[i]=size; size+=size_i; alignMask=max(...); stride=roundUp(size,alignMask+1)`）。
- 类型名/字段表：`r385b_ty.py --fields`、`r377_tbl.py`。
- 锚点回验：`r387c_fov.py` 的 108 个 `bl 0x1000a1a40` → `ldrsw xN,[x0,#imm]` 锚点。
- stdlib 源码依据：swift-6.2.1-RELEASE `include/swift/ABI/...`（本轮拉取，见 §四）。

（本节为开工草稿，后续每节结论以 file_edit 追加。）
