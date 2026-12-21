# EPUB 完整实现 · 补证50（第 423 轮 a 支）

目标：静页阅读（txt-reader 1.2.10，arm64）纯静态反汇编取证 —— **只做点名的 4 条**（补证49 §四 未证实 1 / 2 / 3 / 4 中的前四条：14 个 `bl 0x100401edc` 宿主逐个读体、0x10040fc44 内 3+3 处 opaque 站点的 descriptor/index、0x10040fc44 与 0x10041017c 的同族关系、0x1009dbdbc 那个 opaque type descriptor 的 Parent 字段）。

素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；`/tmp/txtr/full.asm`、`r176_fstarts.json`、`r358_binds.json`、`r368_stubmap.json`、`adrp_index.txt`、`cstring_addr.txt`；源码副本 `/tmp/irgen_dl/GenMeta.cpp`、`/tmp/irgen_dl/GenReflection.cpp`、`/tmp/rt_dl/Metadata.cpp`、`/tmp/rt_dl/MetadataLookup.cpp`、`/tmp/r380/swift_Metadata.h`、`/tmp/r380/swift_MetadataValues.h`、`/tmp/txtr/r393a_mangling.rst`。本轮新脚本前缀 **`r423a_`**，全部在 `/tmp/txtr/`。

（草稿骨架，正文随取证进度逐节回填。）

## 一、结论速览

（待填）

## 二、证据链

### 2.1 条目 1：14 个 `bl 0x100401edc` 宿主

（待填）

### 2.2 条目 2：0x10040fc44 内 3× `swift_getOpaqueTypeMetadata2` / 3× `swift_getOpaqueTypeConformance2`

（待填）

### 2.3 条目 3：0x10040fc44 vs 0x10041017c 同族关系

（待填）

### 2.4 条目 4：0x1009dbdbc 的 Parent 字段

（待填）

## 三、更正

（待填；本轮若无更正，本节仅一句「无」。）

## 四、未证实

（待填）

## 五、脚本与产物清单

（待填）
