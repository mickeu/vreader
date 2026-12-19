# TOC 目录跳转专项 · 补证 16（第 342 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证15.md`（第 334 轮）§10「未证实」U-A..U-I（9 条）。
> 函数边界：`/tmp/txtr/r176_fstarts.json`。反汇编：`/tmp/txtr/full.asm`。本轮脚本前缀 `r342_`。

## 本轮目标（任务书 7 项）

1. `0x10005e840`（onNavigate 目标）本体 —— 补证 15 U-A。
2. `0x10002d510` 本体 —— 补证 15 U-G（A 段盒的偏移语义）。
3. LPV 构造现场 7 个 `EbookPreviewView` 闭包上下文中另 4 个的去向 —— 补证 14 U-8 / 补证 15 U-I。
4. D 段 GOT 细目 —— 补证 15 §7 / U-H。
5. `0x1000c8334` 入参现场 —— 补证 15 §6。
6. `_saveTask` 任务闭包链与 `fraction` 去向 —— 补证 15 U-E / U-F。
7. `ScP` 官方全名 —— 补证 15 U-B。

（正文随取证进展追加。）
