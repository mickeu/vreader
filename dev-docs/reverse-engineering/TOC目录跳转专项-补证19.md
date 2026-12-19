# 静页阅读反汇编取证 · TOC 目录跳转专项 补证 19（第 381 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证18.md`（第 361 轮）§四 未证实 U-18-A..U-18-H。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`。
> 本轮范围：仅点名 4 条（U-18-A / U-18-E / U-18-H / U-18-F+U-18-G 合并）。**只读**，未改 `进度.md` 与 `/tmp/vr-tools`。
> 脚本前缀 `r381b_`，全部在 `/tmp/txtr/`。

## 一、方法与口径

- 地址→文件偏移：`fileoff = vaddr - 0x100000000`（Python 64 位整数，避免 busybox 32 位溢出）。
- 反汇编：优先 `/tmp/txtr/full.asm`（含全部 ret，地址列冒号后带空格，上界 `0x100977344`）切片；需要原字节时直接 `open(bin,'rb')` 读。
- 名字解析：`r361_name.py`（`stubmap.json` stub VA→mangled + `r358_binds.json` GOT→导入名 + `r176_fstarts.json` 函数区间）。
- 区间调用清单：`r361_fncalls.py <lo> <hi>`。

（各条结论见下文分节，随做随写。）

## 二、结论汇总

（填写中）

## 三、逐条证据

（填写中）

## 四、更正前轮

（填写中）

## 五、未证实

（填写中）

## 六、脚本清单

（填写中）
