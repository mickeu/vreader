# TXT 分页 补证 21（草稿，进行中）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次/时间**：第 256 轮，2025-12-18 20:35 LCL 起。

本轮主攻（补证 20 §五「未证实」取项）：
1. `0x100987c28`（AsyncFunctionPointer 记录）的调用者 —— 谁物化这个地址并发起 async 调用。
2. `0x100223398` 的 arg3 类型 + `0x10019c810` 语义。
3. `0x1002b87d4` 两处 `lazyGetMeta` 的目标类型（typeref `0x10097e4f0` / `0x10097ed10`）。
4. 补证 19 未证实 5/6/7（lazyWitnessTable 语义、4 捕获 vs 读 5 字、……）。

（结论陆续追加。）

## 进行中的原始观察

- 已知 async 调用形状（用邻接记录 `0x100987c30` 校准，`0x1002b5f78..0x1002b5f90`）：
  ```asm
  1002b5f78  adrp x3, 0x100987000
  1002b5f7c  add  x3, x3, #0xc30      ; x3 = AsyncFunctionPointer 记录地址
  1002b5f80  mov  x0, #0x0            ; initTask = false
  1002b5f84  mov  x1, #0x0            ; taskName = nil
  1002b5f88  mov  x2, x23             ; paramSize?
  1002b5f8c  mov  x4, x24
  1002b5f90  bl   0x1000c8334         ; swift_task_create 包装
  ```
- 对 `0x100987c28` 的 adrp+add 物化扫描（`r256_adrpadd.py`）：**0 命中**。
