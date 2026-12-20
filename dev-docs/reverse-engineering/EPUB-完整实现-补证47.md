# EPUB 完整实现 · 补证47（第 404 轮 B 支）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证，**只做点名的 4 条**：
1（主攻）`ReaderCatalogList`（desc `0x1009db9e4`，泛型 struct，flags `0xd1`）的 `Item` / `Content` **实际泛型实参** + FOV 数值 —— 逐站点解 14 个 `bl 0x100401edc` 前的 4 word key-args 数组。
2（次攻）`0xd1` 的 `0x80` 位**权威名字**（本地源码副本 `ContextDescriptorFlags` 定义里查）。
3（次攻）`row` 类型 mangled `q_xc` 的完整 demangle 复核。
4（一行判定）§四-2（Date/UUID/Optional<Date> 外部 ABI）与 §四-3（AnyHashable=40B 本地无源码）。

素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`、`/tmp/txtr/full.asm`、`r176_fstarts.json`（函数边界唯一可信源）、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`cstring_addr.txt` / `fieldmd.txt` / `js_strings.txt` / `adrp_index.txt` / `r156_chain.json` / `r393a_mangling.rst`；本地源码 `/tmp/irgen_dl`、`/tmp/rt_dl`、`/tmp/r380`。本轮脚本前缀 `r404b_`，全部在 `/tmp/txtr/`。

---

## 一、结论汇总表

（草稿，边做边填）

| # | 点名条目 | 结论（闭合度） | 节 |
|---|---|---|---|
| 1 | `Item`/`Content` 实参 + FOV | 待填 | §2.1 |
| 2 | `0x80` 位权威名 | 待填 | §2.2 |
| 3 | `q_xc` demangle | 待填 | §2.3 |
| 4 | 一行判定 | 待填 | §2.4 |

---

## 二、逐条证据

（草稿）

## 三、更正

（草稿）

## 四、未证实

（草稿）

## 五、本轮新脚本清单（前缀 `r404b_`）

（草稿）
