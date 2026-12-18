# TXT 分页补证 18：四个无名地址定名 + 闭包盒 0x100b29098/0x100b29070 与 0x1002b78b0 元数据用途

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**本轮口径**：`full.asm` + `r197_dump2.py`（adrp/GOT/x29 折叠注释）+ `r213_idx.py`/`r214_fast.py` + `stubmap.json` + `fieldmd.txt` + `cstring_addr.txt` + 二进制直读；不用 r2 批量命令。
**收口目标**（补证 17 §五 未证实 1–8 中指定两项）：
- A. 四个无 stubmap 名地址 `0x10096f8c8` / `0x1000c8334` / `0x1002acb1c` / `0x1001bf3b0` 逐个展开定名（GOT 槽？metadata accessor？函数？），给调用点与证据。
- B. 闭包盒 `0x100b29098` / `0x100b29070` 的源级名 + `0x1002b78b0` 元数据用途（fieldmd / typeref / mangled 串还原）。

**收口状态**：（草稿，逐节追加中）

## 结论先行

（待填）
