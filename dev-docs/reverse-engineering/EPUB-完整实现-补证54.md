# EPUB 完整实现 · 补证54（第 427a 轮）

> 目标：静页阅读（txt-reader 1.2.10，iOS arm64）纯静态反汇编取证；二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`；vaddr = fileoff + `0x100000000`。
> 本轮严格限定四项：`A0_`/`A2_` substitution 实体表、`0x100a7f710` 两个 `\xff\x09` 的 AST、`0x100409dec` 的动态 x1/线程入口静态边界、opaque descriptor `NumParams=3` 的 IRGen 发射规则。

## 一、结论速览

草稿已建立。待本轮逐项以字节、反汇编及本地源码收敛；凡未由静态材料封闭者明确列为「未证实」。

## 二、证据链

### 2.1 `A0_` / `A2_` substitution 表

待写入：以完整 mangled 记录为单位重建 substitution map，记录每个表槽的首次入表 token、地址与字节。

### 2.2 `0x100a7f710` 两个 `\xff\x09` 槽的 AST

待写入：定位 underlying type argument 记录边界，按 symbolic reference 的 5-byte 编码和 type grammar 追踪两个 metadata-access-function 引用。

### 2.3 `0x100409dec` 的动态 x1 与线程入口

待写入：复核函数体、所有静态调用/取址路径，并明确纯静态可得边界。

### 2.4 Opaque descriptor `NumParams=3` 的 IRGen 发射规则

待写入：从 `/tmp/irgen_dl/GenProto.cpp`、`GenMeta.cpp`、`GenOpaque.cpp` 搜索源码级构造和 generic signature 深度/索引处理。

## 三、更正

本节保留。若本轮证据推翻补证53 的任一局部表述，在此逐项列出旧说、原文、修正后的结论和依据。

## 四、未证实

1. SwiftUI swiftinterface：外部/闭源 framework 域，按点名要求单行挂起。
2. SwiftUI opaque descriptor 字节：外部 image/lldb 域，按点名要求单行挂起。
3. 闭包 ctx dump：动态 lldb 域，按点名要求单行挂起。
4. 10 个宿主视图命名：反射/运行时 SwiftUI tree 域，按点名要求单行挂起。

## 五、脚本与产物清单

### 5.1 本轮新增脚本

待列入 `/tmp/txtr/r427a_*.py`：只放临时分析脚本，不向共享目录写入脚本。

### 5.2 复用材料

`r393a_mangling.rst`、`r176_fstarts.json`、`full.asm`、`r171_fixups.pkl`、`r358_binds.json`、`r368_stubmap.json`、`r408a_fn.py`、`r426b_rd.py`、`/tmp/irgen_dl/`、`/tmp/r425f_GenericContext.h`、`/tmp/r425f_Metadata.h`。


### 2.2.1 首个硬结论：`0x100a7f710` 不是含两个槽的一条 type-ref；第二个槽在下一条独立记录

`0x100a7f710..0x100a7f71f` 的原始字节为：

```text
0x100a7f710: ff 09 32 05 99 ff 00 00  ff 09 62 0a 99 ff 00 00
                 \___________/              \___________/
                 record R1                  record R2
```

按 `r393a_mangling.rst:75-105`，`0xff` 是 padding、`0x09` 是 `metadata-access-function` symbolic reference，随后 4 字节是以**偏移字段自身**为基址的 signed rel32；每个 record 的末尾 `00 00` 是 NUL 加对齐。因此：

* R1：`0x100a7f710=ff`（padding），`0x100a7f711=09`，rel32 字段 `0x100a7f712=32 05 99 ff`，`0x100a7f712 + int32(0xff990532) = 0x10040fc44`，`0x100a7f716=00` 立即终止该 mangled type string，`0x100a7f717=00` 对齐；它是 opaque descriptor `0x1009dbe00` 的 `UnderlyingTypeArguments[1]`，因为 `0x1009dbe3c=0x000a38d4`，`0x1009dbe3c+0x000a38d4=0x100a7f710`。
* R2：`0x100a7f718=ff`，`0x100a7f719=09`，rel32 字段 `0x100a7f71a=62 0a 99 ff`，`0x100a7f71a + int32(0xff990a62)=0x10041017c`，`0x100a7f71e=00`、`0x100a7f71f=00` 终止/对齐。它**不属于** R1，不能被称为 R1 的「第二个槽」。

这直接更正补证53 §2.3.6/§4.3 中「`0x100a7f710` 内至少两个槽」的宽泛表述：在字节及 NUL 记录边界下，R1 只有一个 `\xff\x09`。R2 虽物理相邻，但 AST 必须另找其拥有者。本轮继续追 R2 的引用者。
