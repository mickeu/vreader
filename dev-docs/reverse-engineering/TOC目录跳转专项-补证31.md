# TOC 目录跳转专项 · 补证31（第 424 轮 e 支）

> 承接 `TOC目录跳转专项-补证30.md` §四 未证实项 **U-30-A / U-30-B / U-30-C / U-30-D**。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`（系统性漏 `ret` 0xd65f03c0，函数体一律以原始字节复核）；函数边界只用 `/tmp/txtr/r176_fstarts.json`（30460 条起点，升序）。
> 索引：`r171_fixups.pkl`（`fix` / `rev`，键为 int）、`r358_binds.json`、`r368_stubmap.json`、`cstring_addr.txt`、`adrp_index.txt`。
> Swift 源码：`/tmp/rt_dl`（runtime）、`/tmp/irgen_dl`（IRGen）、`/tmp/r380`（`Metadata.h` 等）；mangling 文档 `/tmp/txtr/r393a_mangling.rst`。
> 纪律：共享目录只用 `file_write` / `file_edit`；扫描全程 `rg`；新脚本前缀 `r424e_`，全放 `/tmp/txtr/`。

---

## 一、结论速览

（草稿：分析进行中，结论逐条回填。）

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | U-30-C `0x10019c810` | 待填 | — |
| 2 | U-30-B `openIdentifier`/`deleteIdentifier` 写入点 | 待填 | — |
| 3 | U-30-D `0x100988d98` 的 `A/b/C/E` 占位符 | 待填 | — |
| 4 | U-30-A 常量 vs 常量判定 | 待填 | — |

---

## 二、证据链

（待填）

---

## 三、更正

（待填）

---

## 四、未证实

（待填）

---

## 五、脚本与产物清单

（待填）
