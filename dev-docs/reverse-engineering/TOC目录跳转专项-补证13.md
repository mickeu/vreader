# TOC 目录跳转专项 · 补证 13（第 322 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证12.md`（第 311 轮）§7「未证实」；回看 补证 11 §5、补证 10 §7。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（列序：地址\t助记符\t操作数，漏所有 ret）。
> 本轮脚本前缀 `r322_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 322 轮（TOC 目录跳转专项 补证 13）。
- 取证时间：2026-12-19 13:04 起（本地）。
- 主攻（最多两件）：
  1. **U-A**：`LocalPublicationView.onScroll` / `ContinuousEPUBView.onMove` 两闭包字段的**赋值方**与**闭包体函数地址**。
  2. **U-B / U-D**：`Coordinator.Slot` class 描述符 + md 访问器（补证 10 §7 U2 `Slot.index` 读点）；`flags 0x00010051` 位定义。

## 0. 结论先行

（草稿：待填）

## 1. 闭合

（待填）

## 2. 更正

（待填）

## 3. 未证实 / 下一步

（待填）

## 4. 脚本

（待填）
