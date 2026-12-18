# EPUB 完整实现 · 补证 21：`__swift5_typeref` 符号化记录解码 + `PageCurlReaderView` 闭包字段类型回填

- 轮次：第 228 轮（补证 21）
- 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 依据文件：`/tmp/txtr/full.asm`（addr<TAB>mnemonic<TAB>operands，**漏所有 ret 行**）、`/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS，30460 条，唯一可信函数边界）、`/tmp/txtr/cstring_addr.txt`、`/tmp/txtr/fieldmd.txt`、`/tmp/txtr/stubmap.json`
- 前序：`EPUB-完整实现-补证20.md` §3（未证实项）/§4（下一步建议）第 1 条
- 脚本前缀：`r228_`（全部放 `/tmp/txtr/`）

> 本文件在开工 10 分钟内已落盘草稿，随后按节增量补写（每解出一个地址即追加）。

## 0. 本轮任务范围

补证 20 §4 第 1 条（单一主攻，两件事）：

1. 解码 `__swift5_typeref` 符号化记录（形状 `[kind 0x01/0x02][4B 相对指针][后缀串]`）：先用 3 个已知答案标定（`0x1009ead3a → ySbc` = `(Bool)->()`；`0x1009ea59c → Si`；`0x100a8af12 → #1 currentPage` 168 B 结构体），把 `0x02` 型语义定下来。
2. 用定下的编码回填 `PageCurlReaderView` FieldRecord 的闭包字段类型（`#0/#6/#7/#11/#15/#24/#25` 与 `+0x2f0 onSelectionStateChange` / `+0x360 onToggleControls`），逐条给地址 + 字节 + 解释。

（以下各节在解出后逐节写入。）

## 1. 待写

## 2. 待写

## 3. 未证实（残余）

## 4. 下一步建议
