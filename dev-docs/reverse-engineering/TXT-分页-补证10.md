# TXT 分页补证 10：LC_FUNCTION_STARTS 重解 `0x1002b87d4` 函数边界与 actor 方法清单

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`）。
**工具口径**：函数边界一律取 LC_FUNCTION_STARTS（`r168_fs.py` → `r168_fs_starts.json`，30460 个起点），不使用 `__unwind_info`（第 168 轮实证其压缩页边界表有未对齐 bug）。反汇编取 `full.asm` 与按 vaddr 直接取字节双核对。

**前提（沿用第 9 轮）**：全二进制中 `bl 0x100245ddc`（真分页 `TextPaginator` ABI，`w4=0x40`）只有两个直接 caller：`0x1002236a0`、`0x10035e508`；`ReaderPaginationJobs`（metadata `0x100ac5460`，`_TtC10txt_reader20ReaderPaginationJobs`）经 `swift_task_create` 以描述符 `0x10097d370/0x10097d378` 创建 task。第 9 轮尚未闭合 jobs→真分页，本轮用服从 LC_FUNCTION_STARTS 的边界重解 `0x1002b87d4`。

## 一、`0x1002b87d4` 的函数边界（待补：逐段语义）

（草稿占位，随后逐节补齐）

