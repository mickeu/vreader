# TOC 目录跳转专项 · 补证 7（第 205 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff，基址 0x100000000）。
承接：`TOC目录跳转专项-补证6.md`（180b）§6.1 三处 ENI 读点、§9 未证实 1/2/3。
函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信来源）。dump 器：`r197_dump2.py`。

本轮两件事：
1. **R1 `0x10001ee8c`** 所在函数 `0x10001edd8`（size 0x3a4）的 fragment 变换规则 —— 逐条指令还原（§2）。
2. **R2 `0x100070b14`** 所在函数 `0x1000706f8`（Coordinator 方法，size 0x730）的完整语义 —— 「按 path 匹配」的后半段（§3）。

（草稿建立于开工，以下各节随取证追加）

## 1. 前提复核（沿用补证 6，本轮不改）

| 项 | 值 |
|---|---|
| ENI 布局 | title@0x00 / path@0x10 / fragment@0x20 / depth@0x30，sizeof 0x38；fragment 类型串 `SSSg` = `String?` |
| 三处读点 | R1 `0x10001ee8c`（函数 `0x10001edd8`）/ R2 `0x100070b14`（函数 `0x1000706f8`）/ R3 `0x10009829c`（函数 `0x1000980b8`） |
| 约定 | 本系列报告里的 `0x100b1xxxx` 类地址 = adrp 结果再 add 之后的真实 VA（9 位十六进制），例如 `adrp x2,0x100b1e000; add x2,x2,#0xdc8` → `0x100b1edc8` |

（以下 §2/§3 随取证追加）
