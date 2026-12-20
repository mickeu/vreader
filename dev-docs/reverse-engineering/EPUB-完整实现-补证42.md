# 静页阅读反汇编取证 · EPUB 完整实现 补证42（第 389 轮 A 支）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证41.md` §四 未证实 1 / 2 / 3 / 5
- 本轮点名（4 条，只做这 4 条）：
  1. `0x1004f4c30` 的两个宿主 struct 定名（补证41 §四-1）
  2. `Role`(0x1009ddd50) 与 `ReadiumWebPubParserError`(0x1009e8ad4) 的载荷类型串（补证41 §四-3）
  3. `protocolRequiresWitnessTable` 源码（补证41 §四-2）
  4. runtime 符号参数序（补证41 §四-5）+ `EPUBCanvasSnapshot` size

---

## 方法

- 每条结论给「地址 + 指令/字节原文 + 中文解释」，分入「闭合 / 强推断 / 未证实」。
- 规则沿用任务书：FOV_byte = md+0x10+8×NumKeyArguments；小串最高字节 = (判别<<4)|长度；symref 0x01/0x02；常量串指针 = 字符起点−0x20；TypeLayout 24 B。
- 新脚本前缀 `r389a_`，产物 `/tmp/txtr/r389a_*`。不碰 `/tmp/vr-tools`，不改 `进度.md`。

（本节为开工草稿，以下各节随取证进度即时补写。）

---

## 一、结论汇总

（待填）

---

## 二、逐条证据

（待填）

---

## 三、更正

（待填）

---

## 四、未证实 / 待验证

（待填）

---

## 五、脚本清单

（待填）
