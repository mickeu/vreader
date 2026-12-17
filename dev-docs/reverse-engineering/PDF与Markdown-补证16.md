# PDF 与 Markdown 补证 16：ReadOnlyPDFView.Coordinator 页变回调 → 是否落到进度写入（第 149 轮，窄查）

> 轮次：149（重派 146b，窄化）。素材：`/tmp/txtr/full.asm`（全量反汇编）、`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，VA = 0x100000000 + fileoff）、`llvm-objdump --macho --indirect-symbols` + `--dyld-info`（符号/绑定表）。
> 规则：每个结论给地址+指令原文；未经指令链证实的写「未证实」。本轮只做一件事：从 `ReadOnlyPDFView.Coordinator` 的页变回调出发，追它的每个直接目标，回答「有没有任何一条边进入 `0x100030164`（按格式分派进度）/ `ReaderProgressWriter` 写入入口 / Book 写入」。文末列「本轮闭合」「本轮未证实及已查范围」。

## 0. 结论速览（先写，后续节逐条给证据）

1. **`changed` (`0x10007b3f4`) 的全部函数体就是 `objc_retain(self)` → `bl 0x10007ac58(self)` → `objc_release(self)`**，即页变回调的实际逻辑全在 `0x10007ac58`（证据：0x10007b404 `bl 0x100976a3c`=_objc_retain；0x10007b410 `bl 0x10007ac58`；0x10007b424 `b 0x100976988`=_objc_release）。
2. **`0x10007ac58` 的直接 `bl` 目标共 8 个外部符号 + 4 个本镜像内部函数**，其中 `0x100030164`、`ReaderProgressWriter` 相关、SwiftData `save`/Book 字段写入均**未出现**（完整目标表见第 2 节）。
3. `0x10007ac58` 只做三件事：读 `PDFView.document/currentPage/indexForPage:/pageCount` 求页索引 → 与 `self+0xd68` 的缓存值比较去重后写入 → 通过 `DispatchQueue.main.async` 调度一个 Swift 闭包（闭包体 `0x1000a0c2c` / `0x1000a0c84` → `0x10007b0c8`）。**是否最终写进度取决于 `0x10007b0c8` 及其间接调用目标**，见第 4 节。

（本轮为流式落盘：第 1~3 节先写已完成的反汇编事实，第 4 节起以 file_edit 追加。）

---

## 1. 本轮建立的 stub → 符号对照（基础事实，全部来自工具输出）

方法：`llvm-objdump --macho --indirect-symbols` 得 stub 地址→符号索引；`llvm-objdump --macho --dyld-info` 得 GOT 槽（`__DATA_CONST,__got`）→ 绑定符号；stub 的两条指令 `adrp x16,page; ldr x16,[x16,#off]` 算出 GOT 槽地址。脚本 `/tmp/txtr/mapstub.py`。

| stub 地址 | GOT 槽 | 绑定符号（原名） | 含义 |
|---|---|---|---|
| 0x100976a3c | 0x100b19e40 | `_objc_retain` | ObjC retain |
| 0x100976988 | 0x100b19dc8 | `_objc_release` | ObjC release |
| 0x100976964 | 0x100b19db0 | `_objc_msgSend` | ObjC 消息发送 |
| 0x100976970 | 0x100b19db8 | `_objc_msgSendSuper2` | super 消息发送 |
| 0x100976a54 | 0x100b19e50 | `_objc_retainAutoreleasedReturnValue` | retain 返回值 |
| 0x1009769f4 | 0x100b19e10 | `_objc_release_x25` | release x25 |
| 0x100976a24 | 0x100b19e30 | `_objc_release_x8` | release x8 |
| 0x100976a18 | 0x100b19e28 | `_objc_release_x28` | release x28 |
| 0x1009769b8 | 0x100b19de8 | `_objc_release_x20` | release x20 |
| 0x100976b2c | 0x100b19ee0 | `_objc_retain_x8` | retain x8 |
| 0x100976cf4 | 0x100b1d9e8 | `_swift_beginAccess` | Swift 独占访问开始 |
| 0x100977030 | 0x100b1dbe0 | `_swift_release` | Swift release |
| 0x100977180 | 0x100b1dc78 | `_swift_unknownObjectWeakDestroy` | 弱引用销毁 |
| 0x100977198 | 0x100b1dc88 | `_swift_unknownObjectWeakLoadStrong` | 弱引用取强引用 |
| 0x1009771e0 | 0x100b1dcb8 | `_swift_updateClassMetadata2` | 类元数据更新 |
| 0x100976ca0 | 0x100b1d9b0 | `_swift_allocObject` | 闭包上下文分配 |
| 0x100976604 | 0x100b19f10 | `__Block_copy` | 栈 block/闭包拷到堆 |
| 0x100976610 | 0x100b19f18 | `__Block_release` | block 释放 |
| 0x100976688 | 0x100b1d990 | `__swift_stdlib_reportUnimplementedInitializer` | 未实现初始化器（trap 用） |
| 0x100975464 | 0x100b1de48 | `_$sSo17OS_dispatch_queueC8DispatchE4mainABvgZ` | `DispatchQueue.main` getter |
| 0x100975488 | 0x100b1de60 | `_$sSo17OS_dispatch_queueC8DispatchE5async5group3qos5flags7executeySo0a1_b1_F0CSg_AC0D3QoSVAC0D13WorkItemFlagsVyyXBtF` | `DispatchQueue.async(group:qos:flags:execute:)` |
| 0x10097445c | 0x100b1dd80 | `_$s8Dispatch0A13WorkItemFlagsVMa` | `DispatchWorkItemFlags` 元数据访问器 |
| 0x100974498 | 0x100b1ddc0 | `_$s8Dispatch0A3QoSVMa` | `DispatchQoS` 元数据访问器 |
| 0x100974474 | 0x100b1dda8 | `_$s8Dispatch0A3QoSV11unspecifiedACvgZ` | `DispatchQoS.unspecified` |
| 0x10097490c | 0x100b1c730 | `_$sSQ2eeoiySbx_xtFZTj` | `Equatable.==` 的协议 witness thunk |
| 0x100975788 | 0x100b1cfd8 | `_$ss10SetAlgebraPyxqd__ncSTRd__7ElementQyd__ACRtzlufCTj` | SetAlgebra 相关 thunk（在 `0x10007ac58` 的 block 构造中调用；具体作用见第 2 节注） |

（注：`0x100975788` 的符号名与上下文不直观，按工具绑定输出照录，不臆测其语义。）

## 2. selref 还原（读取二进制 + chained fixup 解码）

方法：在文件偏移 `va-0x100000000` 处读 8 字节得 chained-fixup 编码指针（形如 `0x10000000ab643b`），目标 = `0x100000000 | (低 36 位)`，再在该地址读 NUL 结尾串。

| selref 槽 | 目标地址 | 选择器 |
|---|---|---|
| 0x100b649a8 | 0x100ab643b | `document` |
| 0x100b649b0 | 0x100ab62ac | `currentPage` |
| 0x100b649b8 | 0x100ab6ae2 | `indexForPage:` |
| 0x100b64598 | 0x100ab76c0 | `pageCount` |
| 0x100b64770 | 0x100ab540d | `addGestureRecognizer:` |

（与上一轮留下的线索一致：`document 0x100b649a8 / currentPage 0x100b649b0 / indexForPage: 0x100b649b8 / pageCount 0x100b64598 / addGestureRecognizer: 0x100b64770`。）

## 3. `changed` `0x10007b3f4` 与 `0x10007ac58` 的逐条事实

### 3.1 `changed` `0x10007b3f4..0x10007b424` 全文

```
10007b404  bl  0x100976a3c        ; _objc_retain(x0=self)
10007b408  str x0, [sp, #0x8]
10007b40c  mov x20, x0
10007b410  bl  0x10007ac58        ; 唯一的业务调用，x0=self
10007b414  ldr x0, [sp, #0x8]
10007b424  b   0x100976988        ; _objc_release(self)（尾调用）
```
中文：`changed` 没有自己的字段访问，`0x10007ac58(self)` 即其全部行为。

### 3.2 `0x10007ac58` 结构与直接 `bl` 目标表

（完整指令 0x10007ac58..0x10007b0c4，共 ~290 条；下表列每一个外部 `bl` 目标及首次出现位置。）

| # | 调用点 | 目标 | 符号 | 这一步做什么（事实） |
|---|---|---|---|---|
| 1 | 0x10007ac7c | 0x10097445c | DispatchWorkItemFlags 元数据访问器 | 取 flags 值类型元数据，算栈上存储大小（`[meta+0x40]` = size，0x10007ac8c `ldr x8,[x8,#0x40]`） |
| 2 | 0x10007acb8 | 0x100974498 | DispatchQoS 元数据访问器 | 取 qos 值类型元数据，算栈上存储大小 |
| 3 | 0x10007acfc | 0x1000260c8 | 本镜像内部 helper（取类型元数据，见注） | 解析被捕获值的类型元数据（`0x100b750a10` + `0x10097b04a0`） |
| 4 | 0x10007ad68 | 0x100977198 | `_swift_unknownObjectWeakLoadStrong` | 从 `self + [0x100b6d000+0xd40]` 的弱引用取强引用对象（PDFView 侧） |
| 5 | 0x10007ad80 | 0x100976964 | `_objc_msgSend` | 选择器 `document`（x1=[0x100b649a8]）→ 取 `document` |
| 6 | 0x10007ada0 | 0x100977198 | `_swift_unknownObjectWeakLoadStrong` | 再次取同一弱引用（`currentPage` 用） |
| 7 | 0x10007adb4 | 0x100976964 | `_objc_msgSend` | 选择器 `currentPage`（x1=[0x100b649b0]）→ 取当前页 |
| 8 | 0x10007addc | 0x100976964 | `_objc_msgSend` | `[document indexForPage:currentPage]`（x1=[0x100b649b8]，x2=x25=当前页）→ 页索引 x0 |
| 9 | 0x10007adf4 | 0x100976964 | `_objc_msgSend` | `[document pageCount]`（x1=[0x100b64598]）→ 页数 |
| 10 | 0x10007ae6c | 0x100976cf4 | `_swift_beginAccess` | 对 `self + [0x100b6d000+0xd48]` 的字段开始独占访问 |
| 11 | 0x10007ae8c | 0x100029c5c | 本镜像内部 Swift 值赋值/拷贝 helper | 写入 `self+0xd48` 处字段（参数 x1=x24） |
| 12 | 0x10007aea4 | 0x100029a78 | 本镜像内部 helper | 结束/释放该访问（上下文见第 3.3 节） |
| 13 | 0x10007aeb0 | 0x100975464 | `DispatchQueue.main` | 取主队列 |
| 14 | 0x10007aef8-0x10007af40 | 0x100976ca0 | `_swift_allocObject` | 分配异步闭包上下文：`[ctx+0x10]=self`、`[ctx+x8]=页索引 x28`、`[ctx+x27]=x0` |
| 15 | 0x10007af44 | — | — | `stp 0x1000a0c2c, ctx, [x29,#-0x78]`：闭包函数指针 0x1000a0c2c + 上下文 = 闭包 |
| 16 | 0x10007af80 | 0x100976604 | `__Block_copy` | 把栈上的闭包/block 拷到堆（x0=&[x29-0x98]） |
| 17 | 0x10007afa8 | 0x100974474 | `DispatchQoS.unspecified` | 取默认 QoS |
| 18 | 0x10007afd4 | 0x100026200 | 本镜像内部 helper（泛型特化） | 生成 async 方法的特化函数指针 |
| 19 | 0x10007aff4 | 0x1000260c8 | 同 #3 | 再取一次类型元数据 |
| 20 | 0x10007b014 | 0x100029b60 | 本镜像内部 helper | 组装 async 调用参数（group/qos/flags 元数据） |
| 21 | 0x10007b038 | 0x100975788 | SetAlgebra thunk（工具绑定名） | block 构造链中的一次调用（按绑定原样记录） |
| 22 | 0x10007b050 | 0x100975488 | `DispatchQueue.async(group:qos:flags:execute:)` | **唯一的外部“动作”**：把闭包投递到主队列 |
| 23 | 0x10007b054.. | 0x1009769f4 / 0x100976610 / 0x100976a24 / 0x1009769b8 | release 系列 + `__Block_release` | 清理 |
| 24 | 0x10007b06c | `blr x8`（[meta+8]） | 值类型 witness destroy | 释放栈上 flags 存储（x21） |
| 25 | 0x10007b080 | `blr x8`（[x19+8]） | 值类型 witness destroy | 释放栈上 qos 存储（x23） |
| 26 | 0x10007b0a4 | 0x100029a38 | 内部 destroy helper | 释放临时值 |

**结论（事实）：`0x10007ac58` 的函数体内不存在 `bl 0x100030164`、不存在任何 `ReaderProgressWriter` 相关调用、不存在 SwiftData save/Book 属性写入的调用点；它在 `self` 上只读写以下字段（偏移来自 `0x100b6d000` 页字段偏移全局）：**
- `self + [0xd50]`：1 字节 flag，必须 == 1 才继续（0x10007ad48-0x10007ad58）
- `self + [0xd40]`：弱引用对象（两处 weakLoadStrong）
- `self + [0xd68]`：16 字节值 + 第 8 字节 flag（0x10007ae00-0x10007ae4c；去重：旧值与新页索引相同则提前返回）
- `self + [0xd48]`：Swift 值字段（0x10007ae50-0x10007ae8c）；**其具体类型/语义未证实**（见未证实 A）
- `self + [0xd78]`：一个两字（fn, ctx）的闭包对（在 0x10007b0c8 末尾被 `ldp x19,x20,[x8]` 读出，见第 4 节）

### 3.3 分支条件（页索引合法性 + 去重）

```
10007ade0  tbnz x0, #0x3f, 0x10007ae20   ; indexForPage: 返回负数（NSNotFound）→ 提前退出
10007adf8  cmp  x28, x0                  ; index vs pageCount
10007adfc  b.ge 0x10007ae20              ; index >= pageCount → 提前退出
10007ae0c  ldrb w9, [x8, #0x8]           ; self+0xd68 的 flag
10007ae10  tbnz w9, #0x0, 0x10007ae48    ; flag 置位 → 视为“不同”
10007ae14  ldr  x9, [x8]
10007ae18  cmp  x28, x9
10007ae1c  b.ne 0x10007ae48
（0x10007ae20 → release 后 return）
10007ae48  str  x28, [x8]                ; 缓存新页索引
10007ae4c  strb wzr, [x8, #0x8]
```
事实：这是一条「弱引用对象 → PDF 文档 → 当前页 → 页索引/页数」的合法性与变化判定；只有页索引变化时才继续到 async 闭包投递。

### 3.4 异步闭包的两个 thunk `0x1000a0c2c` / `0x1000a0c84`

`0x1000a0c2c`（约 25 条指令，全部在 0x1000a0c2c..0x1000a0c84）：
```
1000a0c34..c44  取类型元数据（0x1000260c8，0x100b750a10 + 0x10097b04a0）
1000a0c4c  ldrb w9, [meta, #0x50]      ; 值布局 flags
1000a0c50..c6c  按 Swift 值布局规则算捕获区偏移 x9 / x8 / x10
1000a0c70  ldr  x0, [x20, #0x10]       ; 捕获的 self 或对象
1000a0c74  ldr  x2, [x20, x8]
1000a0c78  ldr  x3, [x20, x10]
1000a0c7c  add  x1, x20, x9
1000a0c84  b    0x10007b0c8            ; 尾调用 0x10007b0c8
```
`0x1000a0c84`：`b 0x10007b0c8`（无参数搬运，直接转发）。

事实：`0x1000a0c2c` 和 `0x1000a0c84` 都只是转发到 `0x10007b0c8`；`0x10007b0c8` 是本回调链唯一真正执行的异步函数体。`bl 0x1000a0c2c`、`bl 0x10007ac58`、`bl 0x10007b3f4` 在整个 `full.asm` 中均**没有其它 direct caller**（检索 `bl\s+0x10007ac58` 仅 0x10007b410 一处；`bl 0x10007b3f4` 0 处；`bl 0x1000a0c2c` 0 处，它只作为函数指针被存入闭包上下文 0x10007af44）。`0x10007b0c8` 的 direct caller 只有 `0x1000a0c84`（`b`）与 `0x1000a0c2c`（`b`）。

（第 4 节起：`0x10007b0c8` 逐条分析与其间接调用目标，file_edit 追加。）
