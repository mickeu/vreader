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

### 4. 结构定性（结论）：`__swift_as_entry` + `swift_task_switch(resume)` 的**异步函数体（resume 半部）**，不是 `Task {}` 闭包描述符

| 判据 | 证据 |
|---|---|
| 是 async（swiftasync CC）函数 | 入口直接使用 `x22` 作为 async context：`0x1002b882c ldr x20,[x22,#0x60]`、`0x1002b8858 str x0,[x22,#0xa0]`、`0x1002b88d8 ldur x8,[x22,#0x8]` 等；全函数无 `sub sp` 保存 x22，说明 x22 由调用方（运行时 resume）灌入 |
| 是 resume/body 而非 entry | entry `0x1002b8738` 自行 `swift_task_alloc` 建帧并把 `0x1002b87d4` 交给 `swift_task_switch`；本函数体首条业务指令即 `Task.isCancelled` 检查，末尾用 `br x0`/`swift_task_switch` 返回，符合 resume 函数形态 |
| 不是 `Task {}` 闭包 / 不是 `swift_task_create` 的 closure entry | 全文件 rel32 与 `__text` 全体 `adrp+add` 扫描：指向 `0x1002b87d4` 的引用为 0（仅其自身 eh_frame FDE）；不存在指向它的 `swift_task_create` 描述符字段；相反，本函数体内**自己**调用了 Task 创建 helper（见 §三 G 段） |
| 上下文偏移布局（x22 为 async context） | `+0x08` 返回续体指针；`+0x10` 16-byte 结果拷贝槽；`+0x40` 可选对象槽；`+0x48` 传给 `withTaskCancellationHandler` 的 async 隔离区；`+0x60/+0x68/+0x70` 三个入参（entry 在 `0x1002b8750/54` 写入 x3/x4/x5）；`+0x78/+0x80` 入口存的 MainActor 元数据/MainActor.shared；`+0x88` 入口 0x100026200 结果；`+0x90` `unownedExecutor` 两字；`+0xa0/+0xa8/+0xb0/+0xb8/+0xc0` 本函数体写入的 5 个分配/对象槽；`+0xc8` `unownedExecutor` 两字（挂起前写入） |

## 二、`0x1002b87d4` 逐段语义（257 条指令，按控制流切 10 段）

**A. 0x1002b87d4–0x1002b87f4 序言**

```asm
1002b87d4 orr x29, x29, #0x1000000000000000   ; async 帧标记（swiftasync 栈标记）
1002b87d8 sub sp, sp, #0x80
1002b87dc..1002b87f0 stp x28,x27 / x26,x25 / x24,x23 / x21,x19 / x29,x30, str x22,[sp,#0x68]
1002b87f4 add x29, sp, #0x70
```

**B. 0x1002b87f8–0x1002b8828 取消门（唯一 `Task.isCancelled` 调用）**

```asm
1002b87f8 bl   0x1009750d4                  ; _$sScTss5NeverORszABRs_rlE11isCancelledSbvgZ  Task<Never,Never>.isCancelled
1002b87fc tbz  w0, #0x0, 0x1002b882c        ; 未取消 → 主段 0x1002b882c
1002b8800 ldr  x0, [x22, #0x80]             ; MainActor.shared（入口 0x1002b877c 写入）
1002b8804 bl   0x100977030                  ; swift_release
1002b8808 ldr  x0, [x22, #0x8]              ; async 返回续体
1002b880c..1002b8824 ldp 恢复 + and x29 + add sp
1002b8828 br   x0                           ; 尾跳返回
```

**中文解释。** 已取消时不做任何业务，只释放 `ctx+0x80`（入口保存的 `MainActor.shared`）并把返回值位交给 `[ctx+0x8]` 的续体。此处是 Swift 异步函数体的标准"取消早退"形态，与 SwiftUI `.task {}`/`Task` 闭包体上的 `Task.isCancelled` 写法同形，但**本函数自身不是闭包描述符指向的入口**（见 §一.4）。

**C. 0x1002b882c–0x1002b88d0 主体前半：取入参 + 三组 lazy conformance + 一次 witness 分派**

```asm
1002b882c ldr  x20, [x22, #0x60]            ; 入参1（entry 的 x3）
1002b8830 mov  x0, #0x0
1002b8834 bl   0x1001bf3b0                  ; 内部 b 0x10002aad8(metadata 0x100b73880, witness 0x1009d8f2c)
1002b8838 mov  x24, x0                      ; 返回对象
1002b883c ldur x26, [x0, #-0x8]             ; 元数据（ValueWitnessTable 经 +0x40 取 size）
1002b8840 ldr  x8, [x26, #0x40]             ; size
1002b8850 bl   0x1009770c0                  ; swift_task_alloc
1002b8858 str  x0, [x22, #0xa0]             ; 缓冲 1
1002b885c..886c adrp/adrp/bl 0x1000260c8    ; lazy conformance: 元数据 0x100b6e650 / witness 0x10097e4f0
1002b8880 bl   0x1009770c0                  ; swift_task_alloc → x23（缓冲 2）
1002b888c bl   0x1002acb1c                  ; 跳板 x0=0 → b 0x10002aad8(0x100b77e78, 0x1009da400)
1002b8894 str  x0, [x22, #0xa8]
1002b8898 ldrsw x25, [x0, #0x44]            ; 见证/偏移槽（+0x44）
1002b889c..88ac 0x1000260c8 (0x100b7cac0 / 0x10097ed10)
1002b88b0 add  x20, x20, x25                ; 对象 + 槽偏移
1002b88b8 bl   0x1009740e4                  ; stub 解析名 _$s7SwiftUI5StateV12wrappedValuexvg（需复核，见未证实）
1002b88c0 ldr  x20, [x26, #0x30]            ; 取见证方法槽
1002b88c4 mov  x0, x23; mov w1, #0x1; mov x2, x24
1002b88d0 blr  x20                          ; witness 调用，返回 w0 标签
```

**D. 0x1002b88d4–0x1002b8944 按返回标签（w0==1?）走两条泛型搬运）

```asm
1002b88d4 cmp  w0, #0x1
1002b88d8 b.ne 0x1002b8924
1002b88dc ldr  x0, [x22, #0x60]; x1=x19; x2=0x1001bf3b0
1002b88ec bl   0x100029670
1002b88f8 blr  x20                          ; 再取一次结果
1002b8900 cmp  w0, #0x1 ; b.eq 0x1002b8938
1002b8908..890c x1=0x100b6e650; x2=0x10097e4f0; x0=x23
1002b891c bl   0x100029a38                  ; 否则走"销毁/释放"式 helper，再 b 0x1002b8938
1002b8924..8934 x2=0x1001bf3b0; x0=x23; x1=x19; bl 0x10002962c
```

**E. 0x1002b8948–0x1002b8a10 把 16-byte 结果写入 `ctx+0x10`，并做一次 existential 见证调用**

```asm
1002b8944 ldrsw x8, [x21, #0x48]            ; 第二个偏移槽（+0x48）
1002b8948 ldr  q0, [x20, x8]
1002b894c str  q0, [x22, #0x10]             ; 16 字节落到 async context +0x10
1002b896c bl   0x1000260c8 (0x100b787d8 / 0x100987c40)
1002b8970 ldr  x24, [x22, #0x40]
1002b8974 cbnz x24, 0x1002b898c
1002b897c ldrsw x9, [x21, #0x14]; ldr x24,[x8,x9]
1002b8988 bl   0x100976d18                  ; swift_bridgeObjectRetain
1002b898c ldp  x26, x9, [x22, #0x70]        ; entry 存的 x4/x5
1002b8994 stp  x8, x9, [sp, #0x8]
1002b899c..89a8 bl 0x1000260c8 (0x100b6e2f0 / 0x10097b470)
1002b89bc bl   0x1009770c0                  ; swift_task_alloc → x25
1002b89cc mov  x0, #0x0; bl 0x10097508c     ; _$sScPMa（existential metadata）
1002b89d8 ldur x8, [x0, #-0x8]; ldr x8,[x8,#0x38]
1002b89e0..89ec x0=x25; w1=0; w2=1; blr x8  ; existential 初始化见证
1002b89f4 bl   0x1009770c0                  ; swift_task_alloc → x27
1002b8a04..8a10 x0=x19; x1=x27; x2=0x1001bf3b0; bl 0x100029670
```

**F. 0x1002b8a14–0x1002b8a84 用 ValueWitnessTable flags/size 算盒子尺寸并 `swift_allocObject`**

```asm
1002b8a14 ldr  x8, [sp, #0x18]              ; VWT
1002b8a18 ldrb w8, [x8, #0x50]              ; flags
1002b8a1c..8a30 由 flags/size 算 x21（size 按 8 对齐）、x20（尾部 +0x17 对齐）
1002b8a3c..8a4c adrp x0,0x100b2b320; x1=x20+8; x2=flags|7; bl 0x100976ca0   ; swift_allocObject
1002b8a54 stp  xzr, xzr, [x0, #0x10]
1002b8a64 bl   0x10002962c                  ; 拷入（x0=x27, x1=obj+x23, x2=0x1001bf3b0）
1002b8a70 stp  x9, x26, [x8]                ; 盒内写入 16-byte 值
1002b8a74 str  x24, [x19, x20]
1002b8a7c bl   0x1009770d8                  ; swift_task_dealloc(x27)
1002b8a84 bl   0x100976d18                  ; swift_bridgeObjectRetain(x26)
```

**G. 0x1002b8a88–0x1002b8ae8 创建子 Task（本函数体内唯一 Task 创建点）**

```asm
1002b8a88 adrp x3, 0x100987000
1002b8a8c add  x3, x3, #0xc50               ; x3 = 0x100987c50（子 task 描述符）
1002b8a90 mov  x0, #0x0
1002b8a94 mov  x1, #0x0
1002b8a98 mov  x2, x25
1002b8a9c mov  x4, x19                      ; 盒化的捕获对象
1002b8aa0 bl   0x10020dd28                  ; Task 创建 helper
1002b8aa8 str  x0, [x22, #0xb0]             ; 子 task 句柄落 ctx+0xb0
1002b8aac..8ac0 bl 0x100029a38 (x0=x25, x1=0x100b6e2f0, x2=0x10097b470)
1002b8ac8 bl   0x1009770d8                  ; swift_task_dealloc(x25)
1002b8ad4 bl   0x100975050                  ; MainActor.shared
1002b8ad8 str  x0, [x22, #0xb8]
```

**`swift_task_create` 的实证下钻（本轮新解）：** `0x10020dd28` 内部两次 `bl 0x1009770cc`，stub 解析为 **`_swift_task_create`**：

```asm
10020dee0 sub x1, x29, #0x98
10020ded8 adrp x3, 0x100984000 ; add x3, x3, #0xf28   ; x3 = 0x100984f28
10020deec bl  0x1009770cc                             ; swift_task_create(...)
...
10020df68 adrp x3, 0x100984000 ; add x3, x3, #0xf18   ; x3 = 0x100984f18
10020df78 bl  0x1009770cc                             ; 第二分支
```

**中文解释。** 这与第 15 轮"Task 创建点 `0x1002b87d4`（描述符 0x100987c50）"的记录一致；本轮把内层 stub 从"wrapper"确认为 **`_swift_task_create`**，并取得其两条调用分支的描述符 `0x100984f18 / 0x100984f28`（两者都在 `__const`，指向 Task closure 描述，属于"子任务"而不是本函数自身）。

**H. 0x1002b8ae8–0x1002b8af0 可用性（OS 版本）探针**

```asm
1002b8adc mov  w0, #0x2
1002b8ae0 mov  w1, #0x12
1002b8ae4 mov  w2, #0x0
1002b8ae8 mov  w3, #0x0
1002b8aec bl   0x10096f8c8
1002b8af0 cbz  w0, 0x1002b8b7c              ; 未满足版本 → J 段
```

对 `0x10096f8c8` 的反汇编显示它读 `0x100bd89b8/9c0`、拼 16 位版本字后 `bl 0x100976648`→`0x100976640`（stub 解析为 **`__availability_version_check`**）。故这是编译器的 `if #available(...)` 版本门，不是业务分支。

**I. 0x1002b8af4–0x1002b8b78（版本门为真）构造 onCancel 闭包并尾调 `withTaskCancellationHandler`**

```asm
1002b8af4 ldr  x21, [x22, #0x88]            ; entry 用 0x100026200 得到并存的 0x88
1002b8af8..8b04 adrp x8,0x100b1e000; ldr x8,[x8,#0x118]; ldr w0,[x8,#0x4]; bl 0x1009770c0  ; swift_task_alloc
1002b8b08 mov  x23, x0 ; str x0, [x22, #0xc0]
1002b8b10..8b20 bl 0x1000260c8 (0x100b76060 / 0x100984f20)   ; x7 = lazy conformance 结果
1002b8b28 adrp x8, 0x1002b8000 ; add x8, x8, #0xbd8         ; x8 = 0x1002b8bd8（onCancel 函数）
1002b8b30 stp  x22, x8, [x23]                              ; 闭包上下文 = { async ctx, onCancel }
1002b8b34..8b58 x1=0x100987c60, x3=0x1002c31bc, x0=x22+0x48, x2=x19, x4=x19, x5=x20, x6=x21
1002b8b78 b    0x100975eb4                  ; _$ss27withTaskCancellationHandler9operation8onCancel9isolation...
```

**中文解释。** 以尾调用进入标准库的 `withTaskCancellationHandler(operation:onCancel:isolation:)`；`onCancel` 是独立函数 `0x1002b8bd8`（正好等于本函数终点，即下一函数起点），其闭包上下文前两字为 `{0x...ctx x22, 0x1002b8bd8}`。这就是"取消回调"端点，其内容本轮未展开。

**J. 0x1002b8b7c–0x1002b8bd4（版本门为假）走 `unownedExecutor` + 挂起**

```asm
1002b8b7c cbz  x20, 0x1002b8ba0
1002b8b84 mov  x0, x20; bl 0x100976ec8       ; swift_getObjectType
1002b8b90 bl   0x100975008                  ; Actor.unownedExecutor
1002b8b98 mov  x2, x1; mov x8, x0
1002b8ba8 stp  x8, x2, [x22, #0xc8]
1002b8bac adrp x0, 0x1002b8000 ; add x0, x0, #0xc48   ; 续体 0x1002b8c48
1002b8bb4 mov  x1, x8
1002b8bb8..8bd0 ldp 恢复 + and x29 + add sp
1002b8bd4 b    0x100977114                  ; swift_task_switch(0x1002b8c48, ctx)
```

**中文解释。** 另一分支把 `unownedExecutor` 存到 `ctx+0xc8` 并 `b swift_task_switch` 挂起，续体是 `0x1002b8c48`（另一个函数起点，LC_FUNCTION_STARTS 内可查，本轮未展开）。

## 三、谁创建 / 调用 `0x1002b87d4`

**结论：静态唯一"投递者"是 `0x1002b8738` 这条 async entry 的 `swift_task_switch`；不存在 `bl 0x1002b87d4`，也没有任何数据/描述符字段直接指向 `0x1002b87d4`。**

| 引用类型 | 结果 |
|---|---|
| `bl 0x1002b87d4`（代码直调） | 0 处（`full.asm`） |
| 4 字节相对指针 → `0x1002b87d4` | 全文件仅 1 处：`0x100aef2c4`（属 `__TEXT,__eh_frame` 0x100ae1790..0x100b111e4，即它自己的 FDE 的 `pc_begin`）。故第 9 轮"只找到 eh_frame FDE"得到解释：不是遗漏，而是客观上无其他指针 |
| `adrp+add` 物化 `0x1002b87d4` | 全 `__text` 仅 2 个命中点，同属一条指令对：`0x1002b87b4/0x1002b87b8`（在 entry 内） |
| 绝对 64 位指针 | 0 处 |
| 指向 entry `0x1002b8738` 的引用 | 3 处：`0x100987c28`（`__TEXT,__const`，rel32）、`0x100ac7cb8`（`__TEXT,__swift_as_entry` 表项，rel32）、`0x100aef29c`（自身 FDE）；`adrp+add` 0 处、`bl 0x1002b8738` 0 处 |

**中文解释。**

1. 创建/进入路径只有一条：`0x1002b8738`（entry，156 字节）→ `swift_task_alloc` 建帧并写入 x3/x4/x5 到 `ctx+0x60/0x68/0x70` → `MainActor.shared`/`Actor.unownedExecutor` 写入 `ctx+0x78..0x98` → `0x1002b87b4/78` 取 `0x1002b87d4` → `0x1002b87d0 b 0x100977114`（`swift_task_switch`）。即运行时按 Swift 并发 ABI 调用 entry，entry 再把 resume 地址交给 `swift_task_switch`；二进制中不存在手写对 `0x1002b87d4` 的调用。
2. entry 的对外登记只有两处静态载体：`__swift_as_entry` 表项 `0x100ac7cb8`（表内相邻项指向 `0x1002b8ff4 / 0x1002b9054 / 0x1002b9168 / 0x1002b9c34 …`，说明 `0x1002b8xxx` 这一段是成批的 async 函数 entry）与 `__const` 的 `0x100987c28` 记录字段。
3. **重要更正（对 `0x100987c28` 的用途）**：`0x100987c28` 往前 0x24 字节处的 `0x100987bf8` 被 12 处 `adrp+add` 引用，这些引用点均把该地址交给 `0x100976e98`（stub 解析为 **`swift_getKeyPath`**），随后 `0x100972b48`（`Observation.ObservationRegistrar.access(_:_:keyPath:)`）。即 `0x100987bf8` 一带是 **Swift key path pattern / Observation 的 `@Observable` 属性访问数据**，不是"方法描述符表"。因此 `0x100987c28` 命中的 `rel32→0x1002b8738` 本轮只能确认字面命中、**不能确认它被代码读取**（该 struct 字段语义未证实，列入未证实项）。`0x100ac7cb8` 的 `__swift_as_entry` 命中则是确定的（整表均为指向 async entry 的 rel32）。

## 四、`ReaderPaginationJobs`（actor，type descriptor 0x100ac5460）：实现地址、方法与槽

### 1. 本轮复核到的原始字节（class descriptor `0x1009d9990`，由 `__swift5_types` `0x100ac5460` rel32 指向）

```text
0x1009d9990 81800050          flags（kind 字段 0x10；补证4 已记 actor/并发标志）
0x1009d9994 ffffd8d0  rel->0x1009d7264   parent context
0x1009d9998 fffaaa68  rel->0x100984400   name（mangled）
0x1009d999c ff857ac8  rel->0x100231464   access function
0x1009d99a0 000ccacc  rel->0x100aa646c   field descriptor（$defaultActor, jobs）
0x1009d99e4 00000010                     槽标志（紧邻槽 A）
0x1009d99e8 ff8570d0  rel->0x100230ab8   ★ actor 主实现（槽 +0x58）
0x1009d99ec 00000010                     槽标志（紧邻槽 B）
0x1009d99f0 ff8577d8  rel->0x1002311c8   ★ 第二实现（槽 +0x60）
0x1009d9a10 ff857e40  rel->0x100231850   metadata accessor（槽 +0x80）
0x1009d9a28 ff857e3c  rel->0x100231864   辅助入口（槽 +0x98）
```

**中文解释。** 全文件相对指针扫描：`0x100230ab8` 只被 `0x1009d99e8` 引用，`0x1002311c8` 只被 `0x1009d99f0`，`0x100231850` 只被 `0x1009d9a10`，`0x100231864` 只被 `0x1009d9a28`。故槽位与实现一一对应。

### 2. 方法/槽清单（含 witness 槽）

| 槽（数据位置） | 实现地址 | 机器码依据 / 语义 |
|---|---|---|
| descriptor +0x58 → `0x1009d99e8` | `0x100230ab8` | **actor 主方法**。唯一 direct caller 是 async 恢复包装 `0x100230aa0 bl 0x100230ab8`（`w4=#1`）。主体：`0x100230c48 bl 0x100976cf4 swift_beginAccess`（`+0x70` jobs 字段）→ `0x100230d30 bl Foundation.UUID.==` → 命中回调 `0x100230d98 blr x25`（实参 x28,w1=0,w2=1,x3=x19）→ 取消分支 `0x100230fc8` 调 Swift `cancel` → 新任务 `0x100230ed8 bl swift_allocObject`、`0x100230f30 bl 0x1000c8334`（沿用补证5 已闭合项，本轮复核地址） |
| descriptor +0x60 → `0x1009d99f0` | `0x1002311c8` | 第二实现槽：`stp x28,x27,[sp,#-0x60]!` … `x22=x0; x19=x1; x26=x2; x21=x20`(self 在 x20) → `bl 0x1000260c8(0x100b6e480, 0x100984560)` lazy conformance → `ldur x8,[x0,#-8]; ldr x8,[x8,#0x40]` 取 VWT size。类方法形如 `(x0,x1,x2)+self(x20)`；与 enqueue/cancel/回调的对应**未证实** |
| descriptor +0x80 → `0x1009d9a10` | `0x100231850` | metadata accessor thunk：`adrp x1,0x100b758f0; adrp x2,0x1009d9a04; b 0x10002aad8` |
| descriptor +0x98 → `0x1009d9a28` | `0x100231864` | 通用桥接/缓存入口（`mov w0,#0x13f; bl 0x100972824; cmp x1,#0x3f …`，与 `0x1002acb1c` 同模板），语义未证实 |
| 独立 async 包装（非槽） | `0x100230a7c..0x100230ab4` | `orr x29,…; ldp x2,x3,[x22,#0x28]; ldp x0,x1,[x22,#0x18]; ldr x20,[x22,#0x10]; mov w4,#0x1; bl 0x100230ab8; ldr x0,[x22,#0x8]; … br x0`：从 async context 取 4 参数 + self 调主方法，再 `br` 回续体 |
| jobs 字段描述符 | `0x100aa646c` | 字段名 `$defaultActor, jobs`（既有结论，沿用） |

### 3. 与 `swift_task_create` / 真分页的关系边界（本轮不改判）

* `_swift_task_create` 的确认来自本函数体 `0x1002b8aa0 bl 0x10020dd28` → `0x10020deec / 0x10020df78 bl 0x1009770cc`（stub 解析 `_swift_task_create`），描述符 `0x100984f28 / 0x100984f18`。这是 `0x1002b87d4` 自己派生子 Task，**不是** `ReaderPaginationJobs` 的调用。
* `0x100230ab8`/`0x100230a7c` 内没有 `bl 0x100245ddc`、`bl 0x1002b8738`、`bl 0x1002b87d4`。故 `ReaderPaginationJobs → 0x1002b87d4` 与 `ReaderPaginationJobs → 0x100245ddc` 仍**未证实**；本轮闭合的是 `0x1002b87d4` 的性质及其 entry / as_entry / 子 Task 创建关系。

## 五、未证实

1. `0x100987c28` 所在结构的类型与字段语义：仅知 `0x100987bf8` 是 `swift_getKeyPath` 参数（12 处 `adrp+add` 均喂给 `swift_getKeyPath`）；`0x100987c28` 的 `rel32→0x1002b8738` 是否被任何代码当函数指针读取**未证实**，不能作为 entry 的指针记录证据。
2. `__swift_as_entry` 表项 `0x100ac7cb8` 的消费者：未找到对该表项或表段内地址的 `adrp+add/ldr` 引用；`0x1002b8738` 的静态 caller 未定位（无 `bl`、无 `adrp+add`）。
3. `0x1009740e4`（stub 解析 `SwiftUI.State.wrappedValue` getter）在本函数 C 段的参数用法（x8=x23）与语义不符常规，**未证实**该解析正确，需独立复核该 stub 的 GOT bind。
4. `0x100029670 / 0x10002962c / 0x100029a38 / 0x10002aad8` 等通用搬运/桥接 helper 的精确语义（拷贝构造/销毁/装箱）未逐条还原。
5. `0x1002b8bd8`（onCancel 闭包）与 `0x1002b8c48`（挂起续体）两个函数体、以及 `0x1002b8b78` 尾调 `withTaskCancellationHandler` 的 operation 闭包实际落点，未展开。
6. `ReaderPaginationJobs`：槽 `+0x60`→`0x1002311c8` 与 enqueue/结果回调的对应关系、`Actor` 协议 witness 表（`unownedExecutor` 等）位置、并发数、UUID 去重语义均未证实。
7. `0x1002b8738` 的 3 个入参（x3/x4/x5）业务语义（哪个是 jobs/self、哪些是 key/回调）未证实。

## 六、脚本与产物（/tmp/txtr/r170_*）

| 文件 | 作用 |
|---|---|
| `/tmp/txtr/r170_refs.py` | 全文件扫 4 字节相对指针（目标=字段地址+值）与 8 字节绝对指针，回答"谁引用某地址" |
| `/tmp/txtr/r170_adrp.py` | 扫 `__text` 全量 ADRP（解码 immhi/immlo）并按页做 `adrp+add` 配对，回答"代码是否物化某地址" |
| `/tmp/txtr/r170_fn_2b87d4.asm` | `0x1002b87d4..0x1002b8bd8` 的 257 条反汇编（取自 `full.asm`） |
| 复用 | `r168_fs.py` / `r168_fs_starts.json`（LC_FUNCTION_STARTS 30460 起点）、`r168_stub.py`（stub→GOT bind 名解析）、`r165/r166/r168` 既有脚本、`full.asm` |


