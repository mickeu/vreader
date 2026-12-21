# EPUB 完整实现 · 补证57（第427e轮）

> 目标：静页阅读（txt-reader 1.2.10，iOS arm64）纯静态反汇编取证。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`（`vaddr = fileoff + 0x100000000`）。本轮窄化：只做 `__swift5_typeref` 中 `0x100a796cc..0x100a797da` 这条 270 B record 的 **substitution 全表 0..N**，以及 `A0_`(#27) / `A2_`(#29) 的实体判定，外加 kind=`02` 的 resolver node identity/去重行为（读 `/tmp/rt_dl/MetadataLookup.cpp`）。
>
> 证据纪律：symbolic reference 固定按 `kind(1)+rel32(4)` 解析；不以 rel32 中的 `00` 截断；地址均 vaddr。未证实者显式标注，不猜。

## 一、结论速览

（草稿，待补）

## 二、证据链

（草稿，待补）

## 三、更正

（草稿，待补）

## 四、未证实

（草稿，待补）

## 五、脚本与产物清单

（草稿，待补）
