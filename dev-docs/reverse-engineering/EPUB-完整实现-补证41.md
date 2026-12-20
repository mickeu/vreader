# 静页阅读反汇编取证 · EPUB 完整实现 补证41（第 386 轮 B 支）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证40.md` §四 未证实 1 / 2 / 3 / 4 / 5 / 6
- 本轮点名（4 条，只做这 4 条）：
  1. `FUNCTION_MANGLING` 宏字面值 + `ValueWitness` 枚举顺序 + `addGenericArgument` 顺序
  2. R0 只计 kind 0 的源码依据
  3. 2 条无 completer 引用记录（0x100995f18、0x1009a3af0）的字段型来源
  4. `_epubSnapshot` 的 `<ref>y<ref>SgG` 完整解名

---

## 方法

- 每条结论给「地址 + 指令/字节原文 + 中文解释」，分入「闭合 / 强推断 / 未证实」。
- 源码：Swift 6.2.1 副本 `/tmp/irgen_dl/`（lib/IRGen）、`/tmp/rt_dl/`（stdlib + include）。缺的头文件先本地 grep，再 `curl --max-time 20` 试 GitHub raw。
- 新脚本前缀 `r386b_`，产物 `/tmp/txtr/r386b_*`。不碰 `/tmp/vr-tools`，不改 `进度.md`。

（草稿：以下各节随取证进度即时补写。）

---

## 一、结论汇总

（待写）

---

## 二、逐条证据

（待写）

---

## 三、更正

（待写）

---

## 四、未证实 / 待验证

（待写）

---

## 五、脚本清单（前缀 `r386b_`）

（待写）
