# 静页阅读反汇编取证 · EPUB 完整实现 补证43（第 393 轮 A 支）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证42.md` §四 未证实 1 + §三 更正 + §五 脚本；`补证41.md` §四-1；`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」
- 本轮点名（4 条，只做这 4 条）：
  1. `Array<ContentAttribute>` 复用 `_$sBbWV+0x40` 的 IRGen 源码分支（补证42 §四-1）
  2. `ImageContentElement` / `SVGContentElement` 的 `attributes` FOV 偏移复核 + `ContentAttribute` size/字段
  3. `Locator`（desc `0x1009dd650`）字段表 + 访问器 `0x1004bdc00` 的 MetadataRequest 语义
  4. 补证42 新增口径「mangled 元组 label 在类型之后」的回归验证（`Role.quote` label 字节）+ 3 个 SingletonMetadataInitialization completer 归属复核

---

## 方法

- 每条结论给「地址 + 指令/字节原文 + 中文解释」，分入「闭合 / 强推断 / 未证实」。
- 规则沿用任务书：FOV_byte = md+0x10+8×NumKeyArguments；小串最高字节 = (判别<<4)|长度；symref 0x01/0x02；常量串指针 = 字符起点−0x20；TypeLayout 24 B。
- 新脚本前缀 `r393a_`，产物 `/tmp/txtr/r393a_*`。不碰 `/tmp/vr-tools`，不改 `进度.md`。

---

（本节以下内容随取证进度即时追加）
