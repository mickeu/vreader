# TOC 目录跳转专项 · 补证 9（第 231 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证8.md`（第 222 轮）§6 未证实清单 **V2**、**V3**。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）。反汇编：`/tmp/txtr/full.asm`（**漏所有 ret 行**）。本轮脚本前缀 `r231_`，全部在 `/tmp/txtr/`。

## 0. 结论先行

（本节在取证过程中逐条填写，见下。）

## 1. 取证进度

- [ ] V2：geometry（槽 `0x10006dbd0`，字段 idx20）里 A/B 两个 `[Double]` 数组的物理含义
- [ ] V3：`0x100060838` 另外 4 个调用点（`0x1000705ec` / `0x100082530` / `0x100082770` / `0x10008296c`）的 `w1`（force）与 `d0`（now）
