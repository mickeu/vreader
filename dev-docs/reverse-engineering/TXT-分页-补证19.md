# TXT 分页补证 19：闭包盒源级名（TargetCaptureDescriptor 全解）+ `0x1002b78b0` 元数据用途

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**本轮口径**：`full.asm` + `r197_dump2.py` + `r214_fast.py` + `r201_objc.py` + `r213_idx.py` + `stubmap.json` + `fieldmd.txt` + `cstring_addr.txt` + 二进制直读；不用 r2 批量命令。
**收口目标**（补证 18 §六「未证实」6 条中指定的两条）：
- A. 闭包盒 `0x100b29098` / `0x100b29070` 的**源级名**（闭包 #N in 哪个函数）：把 `__swift5_capture` 描述符 `0x100abf8f4` / `0x100abf904` 做 `TargetCaptureDescriptor` 全解，并把 `0x10024d7f4 → 0x10024c0e4` 读掉。
- B. `0x1002b78b0` 元数据用途（补证 17 §五-8 原观察：`bl 0x100972824` = `Foundation.UUID.Ma`）。

**收口状态**：（草稿，随取证逐节追加）

- A 闭包盒源级名：进行中
- B `0x1002b78b0` 元数据用途：进行中

---

（以下各节随取证进度追加）
