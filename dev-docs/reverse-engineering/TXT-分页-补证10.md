# TXT 分页补证 10：LC_FUNCTION_STARTS 重解 `0x1002b87d4` 函数边界与 actor 方法清单

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`）。
**工具口径**：函数边界一律取 LC_FUNCTION_STARTS（`r168_fs.py` → `r168_fs_starts.json`，30460 个起点），不使用 `__unwind_info`（第 168 轮实证其压缩页边界表有未对齐 bug）。反汇编取 `full.asm` 与按 vaddr 直接取字节双核对。

**前提（沿用第 9 轮）**：全二进制中 `bl 0x100245ddc`（真分页 `TextPaginator` ABI，`w4=0x40`）只有两个直接 caller：`0x1002236a0`、`0x10035e508`；`ReaderPaginationJobs`（metadata `0x100ac5460`，`_TtC10txt_reader20ReaderPaginationJobs`）经 `swift_task_create` 以描述符 `0x10097d370/0x10097d378` 创建 task。第 9 轮尚未闭合 jobs→真分页，本轮用服从 LC_FUNCTION_STARTS 的边界重解 `0x1002b87d4`。

## 一、`0x1002b87d4` 的函数边界与身份：**它是 async 函数的 resume 半部，不是 Task 闭包入口**

### 1. LC_FUNCTION_STARTS 边界（唯一的边界口径）

| 项 | 值 |
|---|---|
| 函数起点 | `0x1002b87d4`（`r168_fs_starts.json` 第 N 项，前一项 `0x1002b8738`） |
| 函数终点（下一函数起点） | `0x1002b8bd8` |
| 长度 | `0x404` = 1028 字节，共 257 条指令（`r170_fn_2b87d4.asm`） |
| 交叉核对 | 其 `__eh_frame` FDE 的 `pc_range` 字段同为 `0x404`（见 §四），说明 LC_FUNCTION_STARTS 与 FDE 在此函数上一致 |

**中文解释。** 上一轮（第 9 轮/补证 8）只能在 `__eh_frame` 里见到 `0x1002b87d4` 的 FDE，是因为**该地址在整个二进制里没有任何代码/数据直接引用**（本轮全文件 4 字节相对指针扫描 + `__text` 全量 ADRP 扫描：仅有一处命中，即它自身的 FDE）。函数真正被引用的地址是它的 **entry 半部 `0x1002b8738`**。

### 2. 前驱函数 `0x1002b8738..0x1002b87d4`（156 字节）是 async 入口：把 `0x1002b87d4` 交给 `swift_task_switch`

```asm
1002b8738  orr  x29, x29, #0x1000000000000000    ; async 帧标记
1002b873c  sub  sp, sp, #0x30
...
1002b8750  stp  x4, x5, [x22, #0x68]             ; 形参 2/3 存入 async context
1002b8754  str  x3, [x22, #0x60]                 ; 形参 1 存入 async context
1002b8758  mov  x0, #0x0
1002b875c  bl   0x10097505c                      ; MainActor 类型元数据访问器 _$sScMMa
1002b8760  mov  x19, x0
1002b8764  adrp x21, 0x100b1d000
1002b8768  ldr  x21, [x21, #0xfd8]               ; GOT: MainActor.shared 所属协议/类型
1002b876c  str  x0, [x22, #0x78]
1002b8774  bl   0x100975050                      ; _$sScM6sharedScMvgZ  MainActor.shared
1002b8778  mov  x20, x0
1002b877c  str  x0, [x22, #0x80]                 ; async context + 0x80 = MainActor.shared 引用
1002b8780  adrp x0, 0x100b70000 ; add x0,#0xe00  ; 某类型元数据
1002b8788  adrp x2, 0x100b1d000 ; ldr  x2,[x2,#0xfe0]
1002b8790  mov  x1, x21
1002b8794  bl   0x100026200                      ; 元数据/协议转换 helper
1002b8798  mov  x1, x0
1002b879c  str  x0, [x22, #0x88]
1002b87a0  mov  x0, x19
1002b87a4  bl   0x100975008                      ; _$sScA15unownedExecutorScevgTj  Actor.unownedExecutor
1002b87a8  mov  x8, x0
1002b87ac  mov  x2, x1
1002b87b0  stp  x0, x1, [x22, #0x90]             ; 存 unownedExecutor (2 字)
1002b87b4  adrp x0, 0x1002b8000
1002b87b8  add  x0, x0, #0x7d4                   ; x0 = 0x1002b87d4  ← resume 函数地址
1002b87bc  mov  x1, x8                           ; x1 = 当前 async context(执行器侧)
1002b87c0  ldp  x29, x30, [sp, #0x20]
1002b87c4  ldp  x21, x19, [sp, #0x8]
1002b87c8  and  x29, x29, #0xefffffffffffffff
1002b87cc  add  sp, sp, #0x30
1002b87d0  b    0x100977114                      ; = swift_task_switch(resume=0x1002b87d4, ctx=x8)
```

**中文解释（结论）。** `0x1002b87d4` 正是被 `0x1002b8738` 用 `adrp+add` 物化后作为 `swift_task_switch` 的第一个参数（resume 函数指针）交出的**async resume/body 半部**。因此：

* 它是 **Swift async 函数的 resume 函数**（接收 x22 = async context，属于 `swiftasync` 调用约定），**不是**独立 Task 闭包入口，也没有 `swift_task_create` 的 closure-descriptor 引用；
* 它的入口契约是"上下文已在 `x22`"，与 Swift async ABI 一致；函数体首条业务指令即读 `[x22,#0x60]` 等入口函数存下的形参，两边 offset（0x60/0x68/0x70/0x78/0x80/0x88/0x90、0xa0/0xa8/0xb0/0xb8/0xc0/0xc8）严格吻合；
* `swift_task_switch` 的调用点 `0x1002b87d0` 是**唯一**把 `0x1002b87d4` 装进寄存器的指令（`r170_adrp.py` 全 `__text` 扫描：命中 2 处，均属同一条 adrp+add，位于 `0x1002b87b4/0x1002b87b8`）。

### 3. 入口 `0x1002b8738` 的 ABI 侧证据：`__swift_as_entry` 与 `__const` 记录

```text
0x100ac7cb8  ff7f0a80  rel32 -> 0x1002b8738   ; __TEXT,__swift_as_entry 表项（async entry 表）
0x100987c28  ff930b10  rel32 -> 0x1002b8738   ; __TEXT,__const 记录内指向 entry
```

**中文解释。** `__swift_as_entry`（`0x100ac7a90..0x100ac86a0`）是一张纯 32 位相对指针表，`0x100ac7cb8` 这一项正好指向 `0x1002b8738`；紧随其后的表项指向 `0x1002b8ff4 / 0x1002b9054 / 0x1002b9168 / 0x1002b9c34 …`，即同一代码区（`0x1002b8xxx`）是**一批相邻 async 函数的 entry**。第一个直接 caller 的定位由此转化为"谁引用 `0x1002b8738` 或其 `__const` 描述记录"。

**待补（下一节）：** `__const` 描述记录起始 `0x100987bf8` 被 12 处 `adrp+add` 引用（`0x10029ed68 / 0x10029ee00 / 0x10029eedc / 0x1002ad8a0 / 0x1002af5b8 / 0x1002b125c / 0x1002b3fa0 / 0x1002b6750 / 0x1002b6ba8 / 0x1002b6e1c / 0x1002b8554 / 0x1002ba648`），需要判定它是"async function pointer 记录"还是"方法描述符"，以及各调用点是否直接 `bl`（async 调用）。

