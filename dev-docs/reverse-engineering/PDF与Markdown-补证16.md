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

---

# 第 4 节起（第 155 轮续查）

## 4. `DispatchQueue.main.async` 送进去的是一个 **ObjC block**，invoke 指针 = `0x1001ffa5c`

### 4.1 block 字面量在 `0x10007ac58` 里的构造（0x10007af44..0x10007af80 全文）

```
10007af44  adrp x8, 0x1000a0000
10007af48  add  x8, x8, #0xc2c           ; x8 = 0x1000a0c2c  ← 捕获的 Swift 闭包函数指针
10007af4c  stp  x8, x20, [x29, #-0x78]   ; [x29-0x78] = 闭包 fn(0x1000a0c2c)，[x29-0x70] = 闭包 ctx(x20)
10007af50  adrp x8, 0x100b19000
10007af54  ldr  x8, [x8, #0xf20]         ; GOT 0x100b19f20 → dyld bind = __NSConcreteStackBlock
10007af58  stur x8, [x29, #-0x98]        ; block->isa
10007af5c  adrp x8, 0x100979000
10007af60  ldr  d0, [x8, #0x250]         ; 常量 0x100979250 的 8 字节 = 00 00 00 42 00 00 00 00
10007af64  stur d0, [x29, #-0x90]        ; block->flags = 0x42000000, block->reserved = 0
10007af68  adrp x8, 0x1001ff000
10007af6c  add  x8, x8, #0xa5c           ; x8 = 0x1001ffa5c  ← block invoke
10007af70  adrp x9, 0x100b20000
10007af74  add  x9, x9, #0x3e0           ; x9 = 0x100b203e0  ← block descriptor
10007af78  stp  x8, x9, [x29, #-0x88]    ; block->invoke / block->descriptor
10007af7c  sub  x0, x29, #0x98           ; x0 = &block（栈上）
10007af80  bl   0x100976604              ; GOT 0x100b19f10 = __Block_copy → 栈 block 拷到堆
```

`0x10007af88` 之后 `ldur x20, [x29, #-0x70]`（取回闭包 ctx）、`0x10007af90 bl 0x100976b2c`（`_objc_retain_x8`），
`0x10007b048 ldp x26, x20, [x29, #-0xd0]`（x26 = 堆 block 指针），`0x10007b050 bl 0x100975488`
（`DispatchQueue.async(group:qos:flags:execute:)`），之后 `0x10007b05c bl 0x100976610`（`__Block_release`）释放。

### 4.2 block 结构（地址 → 值 → 依据）

| 偏移 | 值 | 依据 |
|---|---|---|
| block+0x00 isa | `__NSConcreteStackBlock` | GOT 槽 0x100b19f20，`dyldinfo.txt:1000` bind→libSystem `__NSConcreteStackBlock`；写入点 0x10007af58 |
| block+0x08 flags | `0x42000000` = `BLOCK_HAS_SIGNATURE(0x40000000) | BLOCK_HAS_COPY_DISPOSE(0x02000000)` | 常量池 0x100979250 前 4 字节（读文件偏移 0x979250 得 `00000042`，LE 即 0x42000000）；写入点 0x10007af64 |
| block+0x0c reserved | 0 | 同上后 4 字节 |
| block+0x10 invoke | **`0x1001ffa5c`** | 0x10007af68/6c 的 adrp+add 立即数；写入点 0x10007af78 |
| block+0x18 descriptor | `0x100b203e0` | 0x10007af70/74 立即数 |
| block+0x20 捕获闭包.fn | `0x1000a0c2c` | 0x10007af44/48 立即数 |
| block+0x28 捕获闭包.ctx | `x20`（Swift 闭包上下文） | 0x10007af4c 的 `stp` 第二寄存器 |

block descriptor `0x100b203e0` 的内容（读文件 + `dyldinfo.txt:3766-3770` 交叉核对）：

| 偏移 | 值 | 含义 |
|---|---|---|
| +0x00 | 0 | reserved |
| +0x08 | `0x30` (48) | block 总大小 = 0x20 头 + 0x10 捕获闭包，自洽 |
| +0x10 | `0x1000c6388` | copy helper（`dyldinfo.txt:3767` rebase→0x1000C6388） |
| +0x18 | `0x1000c6768` | dispose helper（`dyldinfo.txt:3768`） |
| +0x20 | `0x1009b3d10` | signature 字符串指针（`dyldinfo.txt:3769`；该处首字节 0x00，即**空签名串**） |
| +0x28 | `0x1000a0c88` | 第 6 字（`dyldinfo.txt:3770`）；flags 未置 BLOCK_HAS_EXTENDED_LAYOUT(0x20000000)，故该字不属于本 descriptor 的语义字段（推断为紧邻的下一条 __const 记录，**未证实**） |

### 4.3 block invoke `0x1001ffa5c` 全文（12 条，到 `b` 尾调用为止）

```
1001ffa5c  stp  x20, x19, [sp, #-0x20]!
1001ffa60  stp  x29, x30, [sp, #0x10]
1001ffa64  add  x29, sp, #0x10
1001ffa68  ldp  x19, x20, [x0, #0x20]     ; x19 = block+0x20 = 闭包 fn(0x1000a0c2c)；x20 = block+0x28 = 闭包 ctx
1001ffa6c  mov  x0, x20
1001ffa70  bl   0x100977048               ; GOT 0x100b1dbf0 = _swift_retain（retain 闭包 ctx）
1001ffa74  blr  x19                       ; ★ 调用闭包 fn(ctx)：0x1000a0c2c → 尾调用 0x10007b0c8
1001ffa78  mov  x0, x20
1001ffa7c  ldp  x29, x30, [sp, #0x10]
1001ffa80  ldp  x20, x19, [sp], #0x20
1001ffa84  b    0x100977030               ; GOT 0x100b1dbe0 = _swift_release（尾调用 release ctx）
```

**事实：block invoke 本身只有 3 个动作——`swift_retain(ctx)` → `blr` 闭包 fn → `swift_release(ctx)`；它不访问任何字段、不发任何 objc 消息、不调用进度/保存/Book 相关函数。** 全部语义都在被调用的闭包 `0x1000a0c2c` → `0x10007b0c8` 里。

（`0x1001ffa5c` 在 `full.asm` 中无任何 `bl`/`b` 直接引用，只以 block 字面量立即数形式出现在 0x10007af68-0x10007af6c；`dyldinfo.txt` 中也没有指向它的数据指针，符合"block invoke 只被 `_Block_copy` 之后由 libSystem 通过 invoke 字段调用"的形态。）

### 4.4 闭包上下文 ctx 的布局（由 0x10007aeb8..0x10007af40 的构造码算出）

`0x10007ac58` 里闭包 ctx 由 `swift_allocObject`（0x10007af08，metadata `0x100b203c8`）分配：

```
10007af00  add x1, x27, #0x8      ; size = x27 + 8 = 0x28 + 8 = 0x30
10007af04  orr x2, x8, #0x7       ; align mask = 7
10007af08  bl  0x100976ca0        ; _swift_allocObject → x20 = ctx
10007af10  ldur x8, [x29, #-0xc0] ; x8 = self（0x10007aea8 保存）
10007af14  str x8, [x0, #0x10]    ; ctx+0x10 = self
10007af18  add x1, x0, x22        ; x22 = 0x18（值捕获区偏移）
10007af1c  mov x0, x26            ; x26 = 栈上类型 T 值
10007af30  bl  0x100029998        ; 把 T 值拷进 ctx+0x18
10007af38  str x28, [x20, x8]     ; x8 = [x29-0xd0] = 0x20 → ctx+0x20 = 页索引(pageIndex)
10007af40  str x0, [x20, x27]     ; x27 = 0x28 → ctx+0x28 = 0x10007ad8c 保存的 PDFDocument
```

于是 `0x1000a0c2c` 的转发（`ldr x0,[x20,#0x10]` / `ldr x2,[x20,x8=0x20]` / `ldr x3,[x20,x10=0x28]` / `add x1,x20,x9=0x18`）与 `0x10007b0c8` 的形参完全对上：
`0x10007b0c8(self, &T值, pageIndex, PDFDocument)`。

（类型 T 大小：由 `ldr x8,[vwt+0x40]`=8 与上面偏移链算出 = 8 字节；**T 的具体类型名本轮未证实**，见"未证实 B"。）

---

## 5. `0x10007ac58` 的**内部函数目标逐个定性**（本轮把 149 轮说的"4 个"补齐为实际的 7 个）

> 149 轮草稿第 3.2 节列了 6 个内部目标，漏了 `0x100029998`；本轮按 `bl` 全量重算，`0x10007ac58` 的**内部（本镜像 `__text` 内）直接 `bl` 目标共 7 个、9 个调用点**。逐个给前 20+ 条指令与定性。

### 5.1 `0x1000260c8`（调用点 0x10007acfc、0x10007aff4，共 2 次）= 类型元数据惰性缓存访问器

```
1000260c8  stp  x20, x19, [sp, #-0x20]!
1000260cc  stp  x29, x30, [sp, #0x10]
1000260d0  add  x29, sp, #0x10
1000260d4  mov  x19, x0                ; x19 = &缓存槽
1000260d8  ldr  x0, [x0]               ; 缓存槽当前值
1000260dc  cbnz x0, 0x100026100        ; 非 0 → 直接返回（已缓存）
1000260e0  ldr  x9, [x1]               ; x1 = 类型上下文描述符
1000260e4  asr  x8, x9, #32            ; 高 32 位 = parent
1000260e8  add  x0, x1, w9, sxtw       ; 低 32 位 = 相对偏移 → x0 = mangled name 串地址
1000260ec  mov  x1, x8                 ; parent
1000260f0  mov  x2, #0x0
1000260f4  mov  x3, #0x0
1000260f8  bl   0x100976f40            ; GOT 0x100b1db38 = _swift_getTypeByMangledNameInContext2
1000260fc  str  x0, [x19]              ; 写回缓存槽
100026100  ldp  x29, x30, [sp, #0x10]
100026104  ldp  x20, x19, [sp], #0x20
100026108  ret
```
定性：**纯元数据缓存**，不触碰任何业务对象。签名 `metadata* getType(cache_slot*, TypeContextDescriptor*)`。
（`0x100976f40` 的绑定由 `dyldinfo.txt` 确认：`_swift_getTypeByMangledNameInContext2`。）

### 5.2 `0x100026200`（调用点 0x10007afd4）= 协议见证表惰性缓存访问器

```
100026200  stp  x20, x19, [sp, #-0x20]!
100026204  stp  x29, x30, [sp, #0x10]
100026208  add  x29, sp, #0x10
10002620c  mov  x19, x0
100026210  ldr  x0, [x0]               ; 缓存槽
100026214  cbnz x0, 0x100026234
100026218  mov  x20, x2                ; x2 = conformance descriptor
10002621c  mov  w0, #0xff              ; 0xff → "请求完整见证表"
100026220  blr  x1                     ; x1 = 该协议的元数据访问器（此处 = DispatchWorkItemFlags 的 Ma）
100026224  mov  x1, x0                 ; x1 = 元数据
100026228  mov  x0, x20
10002622c  bl   0x100976f64            ; GOT 0x100b1db50 = _swift_getWitnessTable
100026230  stlr x0, [x19]
100026234  ldp  x29, x30, [sp, #0x10]
100026238  ldp  x20, x19, [sp], #0x20
10002623c  ret
```
定性：**纯见证表缓存**。调用实参（0x10007afbc-0x10007afd4）：`x0=0x100b72fa0`（缓存槽）、`x1=[0x100b1dd80]=_$s8Dispatch0A13WorkItemFlagsVMa`（`dyldinfo.txt:2996`）、`x2=[0x100b1dd90]=_$s8Dispatch0A13WorkItemFlagsVs10SetAlgebraAAMc`（`dyldinfo.txt:2998`）。→ 就是给 `DispatchQueue.async(group:qos:flags:execute:)` 的 `flags` 参数取 `SetAlgebra` 见证表。

### 5.3 `0x100029998`（调用点 0x10007af30）—— **149 轮草稿漏列的第 7 个内部目标** = 值类型 initializeWithCopy

```
100029998  stp  x20, x19, [sp, #-0x20]!
10002999c  stp  x29, x30, [sp, #0x10]
1000299a0  add  x29, sp, #0x10
1000299a4  mov  x19, x1                ; x19 = 第 2 参（目的地址）
1000299a8  mov  x20, x0                ; x20 = 第 1 参（源地址）
1000299ac  mov  x0, x2                 ; x2 = 元数据缓存槽
1000299b0  mov  x1, x3                 ; x3 = 类型上下文描述符
1000299b4  bl   0x1000260c8            ; 取元数据
1000299b8  mov  x2, x0                 ; x2 = metadata
1000299bc  ldur x8, [x0, #-0x8]        ; x8 = 值见证表 VWT
1000299c0  ldr  x8, [x8, #0x20]        ; VWT[0x20] = initializeWithCopy
1000299c4  mov  x0, x19                ; dest
1000299c8  mov  x1, x20                ; src
1000299cc  blr  x8
1000299d0  mov  x0, x19
1000299d4  ldp  x29, x30, [sp, #0x10]
1000299d8  ldp  x20, x19, [sp], #0x20
1000299dc  ret
```
定性：**值语义拷贝**（`initializeWithCopy(dest=arg2, src=arg1, metadata)`）。`0x10007af30` 处用它把栈上的类型 T 值拷进闭包 ctx+0x18。

### 5.4 `0x100029a38`（调用点 0x10007b0a4）= 值类型 destroy

```
100029a38  stp  x20, x19, [sp, #-0x20]!
100029a3c  stp  x29, x30, [sp, #0x10]
100029a40  add  x29, sp, #0x10
100029a44  mov  x19, x0                ; x19 = 值地址
100029a48  mov  x0, x1
100029a4c  mov  x1, x2
100029a50  bl   0x1000260c8            ; 取元数据
100029a54  mov  x1, x0                 ; x1 = metadata
100029a58  ldur x8, [x0, #-0x8]
100029a5c  ldr  x8, [x8, #0x8]         ; VWT[0x08] = destroy
100029a60  mov  x0, x19
100029a64  blr  x8
100029a68  mov  x0, x19
100029a6c  ldp  x29, x30, [sp, #0x10]
100029a70  ldp  x20, x19, [sp], #0x20
100029a74  ret
```
定性：**值语义销毁**（`destroy(value, metadata)`），用于函数出口清理临时值。

### 5.5 `0x100029a78`（调用点 0x10007aea4）= ObjC 类元数据惰性缓存

```
100029a78  ldr  x0, [x1]               ; 缓存槽
100029a7c  cbz  x0, 0x100029a88
100029a80  mov  x1, #0x0
100029a84  ret                        ; 已缓存 → 返回（x1=0 表示"无附加"）
100029a88  stp  x20, x19, [sp, #-0x20]!
100029a8c  stp  x29, x30, [sp, #0x10]
100029a90  add  x29, sp, #0x10
100029a94  mov  x19, x1
100029a98  ldr  x0, [x2]               ; x2 = __objc_classrefs 里的类引用
100029a9c  bl   0x10097697c            ; _objc_opt_self
100029aa0  bl   0x100976ebc            ; _swift_getObjCClassMetadata
100029aa4  stlr x0, [x19]
100029aa8  ldp  x29, x30, [sp, #0x10]
100029aac  ldp  x20, x19, [sp], #0x20
100029ab0  mov  x1, #0x0
100029ab4  ret
```
定性：**ObjC 类元数据缓存**（不产生业务副作用）。调用实参 `x1=0x100b6e3c0`（缓存槽）、`x2=0x100b65ff8`（类引用）。返回值在本函数里未被使用（0x10007aeac 存进 x20 后于 0x10007af08 被 ctx 覆盖），属编译器生成的"惰性类元数据"取用。

### 5.6 `0x100029b60`（调用点 0x10007b014）= 见证表缓存（带元数据访问器版本）

```
100029b60  stp  x20, x19, [sp, #-0x20]!
100029b64  stp  x29, x30, [sp, #0x10]
100029b68  add  x29, sp, #0x10
100029b6c  mov  x19, x0
100029b70  ldr  x0, [x0]
100029b74  cbnz x0, 0x100029b98
100029b78  mov  x20, x3
100029b7c  mov  x0, x1
100029b80  mov  x1, x2
100029b84  bl   0x10002610c            ; 另一形态的"取元数据"包装
100029b88  mov  x1, x0
100029b8c  mov  x0, x20
100029b90  bl   0x100976f64            ; _swift_getWitnessTable
100029b94  stlr x0, [x19]
100029b98  ldp  x29, x30, [sp, #0x10]
100029b9c  ldp  x20, x19, [sp], #0x20
100029ba0  ret
```
定性：**见证表缓存**（与 5.2 同类）。`0x10007b014` 处为 `DispatchQueue.async` 的 `group`/`qos` 参数准备见证表。

### 5.7 `0x100029c5c`（调用点 0x10007ae8c、0x10007aed0，共 2 次）= 值类型 copy

```
100029c5c  stp  x20, x19, [sp, #-0x20]!
100029c60  stp  x29, x30, [sp, #0x10]
100029c64  add  x29, sp, #0x10
100029c68  mov  x19, x1                ; dest
100029c6c  mov  x20, x0                ; src
100029c70  mov  x0, x2
100029c74  mov  x1, x3
100029c78  bl   0x1000260c8
100029c7c  mov  x2, x0                 ; metadata
100029c80  ldur x8, [x0, #-0x8]
100029c84  ldr  x8, [x8, #0x10]        ; VWT[0x10] = copy / initializeBufferWithCopyOfBuffer
100029c88  mov  x0, x19
100029c8c  mov  x1, x20
100029c90  blr  x8
100029c94  mov  x0, x19
100029c98  ldp  x29, x30, [sp, #0x10]
100029c9c  ldp  x20, x19, [sp], #0x20
100029ca0  ret
```
定性：**值语义拷贝**（dest=arg2、src=arg1）。

### 5.8 小结（事实）

- 7 个内部目标**全部**是 Swift 运行时胶水：元数据缓存（5.1/5.5）、见证表缓存（5.2/5.6）、值语义拷贝/销毁（5.3/5.4/5.7）。
- **没有任何一个内部目标接触进度、SwiftData、Book 或文件 IO**；它们只接受"元数据缓存槽 + 类型描述符"或"栈缓冲区"参数，不读 `self` 的业务字段。
- 因此 149 轮"0x10007ac58 无进度写入边"的结论，在**内部目标**这一侧已完全闭合：**7/7 已定性，0 条进度边**。

### 5.9 顺带确认的 VWT 槽位（本镜像使用的值见证表布局，供后续复用）

| 槽位 | 0x10007ac58 内的使用点 | 语义（由调用形态判定） |
|---|---|---|
| VWT+0x08 | 0x100029a38（5.4） | destroy(value, metadata) |
| VWT+0x10 | 0x100029c5c（5.7） | copy(dest, src, metadata) |
| VWT+0x20 | 0x100029998（5.3） | initializeWithCopy(dest, src, metadata) |
| VWT+0x38 | 0x10007ab98（init 0x10007ab2c 里，见第 7 节） | 值类型 take/初始化（把 UUID 字段置零） |
| VWT+0x40 | 0x10007ac8c / 0x10007ad04 / 0x1000a0c58 | **size**（被当作 alloca 大小使用） |
| VWT+0x50 | 0x10007aed4 / 0x1000a0c4c（`ldrb`） | 单字节值布局标志（本处为 0） |

（该表由 `ldur xN,[metadata,#-0x8]` 得到 VWT 指针后按偏移读出的**实际用法**反推；与经典 Swift 5 VWT 布局的槽位号存在差异，此处只记录本镜像的实测用法。）

---

## 6. 异步闭包体 `0x10007b0c8` 逐段还原（202 条指令，0x10007b0c8..0x10007b3f0）

> 149 轮草稿只写了"闭包体 0x1000a0c2c → 0x10007b0c8"；本轮把 `0x10007b0c8` 全部 202 条指令读完。它是**整条回调链唯一真正执行业务逻辑的函数**。

### 6.1 形参与入口（0x10007b0c8..0x10007b0f4）

```
10007b0c8  stp x28,x27,[sp,#-0x60]! ... (标准序言)
10007b0e8  mov x26, x3        ; x3 = PDFDocument（由 ctx+0x30 传入）
10007b0ec  mov x19, x2        ; x2 = pageIndex（ctx+0x28）
10007b0f0  mov x28, x1        ; x1 = &捕获的 UUID 值（ctx+0x18）
10007b0f4  mov x22, x0        ; x0 = self（Coordinator，ctx+0x10）
```

### 6.2 段 A：取 3 个类型的元数据 + 3 次栈上 alloca（0x10007b0f8..0x10007b1a8）

```
10007b0f8  mov x0,#0
10007b0fc  bl  0x100972824    ; GOT 0x100b19730 = _$s10Foundation4UUIDVMa（UUID 元数据访问器）
10007b104  ldur x21,[x0,#-0x8]; ldr x8,[x21,#0x40]   ; VWT(UUID).size = 16
10007b110..b118  ldr x16,[0x100b19f28]; blr x16      ; ___chkstk_darwin（探栈，非业务调用）
10007b11c..b128  x24 = alloca(16)                    ; UUID 临时缓冲
10007b130..b140  bl 0x1000260c8(0x100b75a10, 0x10097b4a0)  ; 类型 T 元数据（= UUID，见 6.7）
10007b144..b168  x25 = alloca(16)
10007b16c..b17c  bl 0x1000260c8(0x100b6e330, 0x10097d760)  ; 类型 T2 元数据
10007b180..b1a8  x23 = alloca(size(T2))              ; T2 值临时缓冲
```
（三个 `adrp x16,0x100b19000; ldr x16,[x16,#0xf28]` 全部是 `___chkstk_darwin`，`dyldinfo.txt:1001` 绑定确认。）

### 6.3 段 B：`self+0xd50` 开关（0x10007b1ac..0x10007b1bc）

```
10007b1ac  adrp x8,0x100b6d000
10007b1b0  ldr  x8,[x8,#0xd50]      ; 字段偏移
10007b1b4  ldrb w8,[x22,x8]         ; self->flag
10007b1b8  cmp  w8,#0x1
10007b1bc  b.ne 0x10007b3d4         ; != 1 → 直接 return（不调闭包）
```

### 6.4 段 C：UUID 一致性校验（0x10007b1c0..0x10007b360）

```
10007b1c0  stp x26,x19,[x29,#-0x78]        ; 暂存 document / pageIndex
10007b1c4  ldr x26,[0x100b6d000+0xd48]     ; UUID 字段偏移
10007b1cc..b1dc  bl 0x100976cf4            ; _swift_beginAccess(&self->uuid)
10007b1e0  ldrsw x19,[x27,#0x30]           ; T2 的第 1 字段偏移（=16）
10007b1fc..b20c  bl 0x100029c5c(dest=x23, src=&self->uuid)   ; 拷出旧 UUID
10007b210..b220  bl 0x100029c5c(dest=x23+x19, src=x28)       ; 拷入本次捕获的 UUID
10007b224  ldr x26,[x21,#0x30]             ; VWT(UUID)[0x30]（值见证调用）
10007b228..b234  blr x26(x23, 1, UUID元数据)      ; 判定
10007b238  cmp w0,#1
10007b23c  b.ne 0x10007b27c
10007b240..b254  同法判定 x23+16（第二个 UUID）
10007b258..b26c  0x100029a38 销毁临时值；ldp x0,x21,[x29,#-0x78]；b 0x10007b364
10007b27c..b2bc  另一分支：copy → 0x100029a38 → 若 tag 判定失败 → b 0x10007b3d4（return）
10007b2dc..b31c  ldr x8,[x21,#0x20] → VWT(UUID)[0x20](x24, x23+x19) ; 再
10007b31c  bl  0x10097490c                 ; _$sSQ2eeoiySbx_xtFZTj = Equatable.== 协议 witness thunk
10007b360  tbz w26,#0x0,0x10007b3d4        ; 不相等 → return（不调闭包）
```
**事实（段 C 的作用）**：把 `self+0xd48` 存的 **Foundation.UUID** 与本次页变时捕获的 UUID 做相等性比较（`Equatable.==` thunk 0x10097490c 直接证明是 `==` 比较）；不等就 return，**不调用宿主闭包**。这是"会话/文档身份未变才回调"的守卫。

### 6.5 段 D：页索引去重（0x10007b364..0x10007b3a8）

```
10007b364  ldr x8,[0x100b6d000+0xd68]; add x8,x10,x8    ; self+0xd68
10007b370  ldrb w9,[x8,#0x8]; tbnz w9,#0x0,0x10007b3d4  ; flag 置位 → return
10007b378  ldr x8,[x8]; cmp x8,x21; b.ne 0x10007b3d4    ; 与 pageIndex 不等 → return
10007b384  ldr x8,[0x100b6d000+0xd70]; add x8,x10,x8    ; self+0xd70
10007b390  ldrb w9,[x8,#0x8]; tbnz w9,#0x0,0x10007b3a4
10007b398  ldr x9,[x8]; cmp x9,x21; b.eq 0x10007b3d4    ; 已上报过同页 → return
10007b3a4  str x21,[x8]; strb wzr,[x8,#0x8]             ; self+0xd70 = pageIndex（记录"已上报页"）
```

### 6.6 段 E：调用宿主闭包（0x10007b3ac..0x10007b3d0）——**本函数唯一的外部动作**

```
10007b3ac  adrp x8,0x100b6d000
10007b3b0  ldr  x8,[x8,#0xd78]        ; 闭包字段偏移
10007b3b4  add  x8,x10,x8             ; x10 = self
10007b3b8  ldp  x19,x20,[x8]          ; x19 = 闭包 fn，x20 = 闭包 ctx
10007b3bc  adrp x8,0x100b64000
10007b3c0  ldr  x1,[x8,#0x598]        ; selref 0x100b64598 = "pageCount"（见草稿第 2 节 selref 表）
10007b3c4  bl   0x100976964           ; _objc_msgSend(x0=PDFDocument, pageCount)
10007b3c8  mov  x1,x0                 ; x1 = pageCount
10007b3cc  mov  x0,x21                ; x0 = pageIndex
10007b3d0  blr  x19                   ; ★ onMove(pageIndex, pageCount)，闭包 ctx 走 x20（Swift 闭包约定）
10007b3d4  sub sp,x29,#0x50 ... ret
```

**`0x10007b0c8` 全函数的外部调用清单（穷举）**：
| 目标 | 次数 | 性质 |
|---|---|---|
| 0x100972824 (UUID 元数据访问器) | 1 | 运行时 |
| ___chkstk_darwin（GOT 0x100b19f28） | 3 | 探栈 |
| 0x1000260c8（元数据缓存） | 3 | 运行时 |
| 0x100029c5c / 0x100029a38（值拷贝/销毁） | 3 / 2 | 运行时 |
| 0x100976cf4（swift_beginAccess） | 1 | 运行时 |
| 0x10097490c（Equatable.== thunk） | 1 | 运行时比较 |
| 0x100976964（objc_msgSend） | **1** | **仅 `pageCount`** |
| VWT 间接调用（[vwt+0x20]/[vwt+0x08]/[vwt+0x30]/[vwt+0x40] 等） | 若干 | 值语义 |
| `blr x19`（self+0xd78 闭包） | **1** | **唯一业务出口** |

**结论：`0x10007b0c8` 内 0 次进度写入、0 次 SwiftData save、0 次 Book 字段写、0 次文件 IO；它只做「UUID 校验 + 页号去重 + 调宿主闭包」。**

### 6.7 段 A 的类型确认：T = Foundation.UUID

`0x10007b0fc bl 0x100972824` 的绑定由 `dyldinfo.txt` 确认是 `_$s10Foundation4UUIDVMa`（UUID 元数据访问器）。由此：
- `self+0xd48` 的字段类型 = **Foundation.UUID**（16 字节），与 0x10007ab80-0x10007ab98（init 里用 `VWT(UUID)[0x38]` 把它置零）、0x10007b478-0x10007b490（deinit 里销毁它）完全一致。
- 闭包 ctx 布局（第 4.4 节）需按 size=16 修正：`ctx+0x10 = self`、`ctx+0x18..0x27 = UUID(16B)`、`ctx+0x28 = pageIndex`、`ctx+0x30 = PDFDocument`，`swift_allocObject(size = 0x38)`。
  （4.4 节里写的"T 大小 = 8、pageIndex@0x20、document@0x28"是笔误：`0x10007af00 add x1,x27,#0x8` 里 x27 = 0x30 → size = 0x38；`0x10007aee0..0x10007aeec` 的 `[x29-0xd0]` = align8(16+0x18) = **0x28**。第 5.9 节的 VWT 槽位表不受影响。）

---

## 7. `self+0xd78` 闭包的来源（谁把 `onMove` 交给 Coordinator）

### 7.1 唯一写入点：Coordinator 的 init `0x10007ab2c`

```
10007ab2c  sub sp,sp,#0x50 ... 序言
10007ab44  mov x19, x1                ; x1 = 闭包 ctx
10007ab48  mov x21, x0                ; x0 = 闭包 fn
10007ab4c  mov x0, x20                ; x20 = self（本函数由 0x10007b630 以 x20 传入）
10007ab50  bl  0x100976ec8            ; _swift_getObjectType(self)
...
10007ab58..ab68  ldr x8,[0x100b6d000+0xd40]; add x0,x20,x8; mov x1,#0; bl 0x10097718c
                 ; _swift_unknownObjectWeakInit(&self->weakView, nil)
10007ab6c..ab98  取 UUID 元数据 → VWT(UUID)[0x38](&self->uuid, 1, 1, meta)   ; 把 0xd48 置零
10007aba0..aba4  strb wzr,[x20 + 0xd50]      ; flag = false
10007abac..abb0  str xzr,[x20 + 0xd58]       ; 对象字段 = nil
10007abb4..abc4  self+0xd60 = (0, flag=1)
10007abc8..abd8  self+0xd68 = (0, flag=1)
10007abdc..abec  self+0xd70 = (0, flag=1)
10007abf0..abfc  self+0xd80 = (0,0)
10007ac00..ac0c  self+0xd88 = (0,0)
10007ac10..ac18  self+0xd90 = 0
10007ac1c  ldr x8,[0x100b6d000+0xd78]
10007ac24  add x8,x20,x8
10007ac28  stp x21,x19,[x8]                  ; ★ self+0xd78 = (fn=x21, ctx=x19)
10007ac2c  stp x20,x22,[sp]
10007ac34  ldr x1,[0x100b64000+0x548]        ; selref 0x100b64548
10007ac3c  bl  0x100976970                   ; _objc_msgSendSuper2(self, sel, ...) → super.init()
```
`0x10007ab2c` 在整个 `full.asm` 里**只有一个调用点**：`0x10007b634`。

### 7.2 唯一调用者：`0x10007b5f0`（一个 Swift 闭包，创建 Coordinator）

```
10007b5f0  stp x22,x21,[sp,#-0x30]! ...
10007b600  mov x19, x8                  ; x8 = sret（返回的 Coordinator）
10007b604  ldrsw x8,[x0,#0x3c]          ; 从捕获描述符读相对偏移
10007b608  add x8,x20,x8                ; x20 = Swift 闭包上下文
10007b60c  ldp x20,x21,[x8]             ; x20 = 捕获的 fn，x21 = 捕获的 ctx  ← 就是 onMove
10007b610  mov x0,#0
10007b614  bl  0x10007b500              ; Coordinator 类元数据访问器（→ 0x10002aad8，descriptor 0x100b6ddc0 / 0x1009d7a0c）
10007b618  bl  0x10097691c              ; 分配对象（objc_alloc 族）
10007b61c  mov x22,x0
10007b620  mov x0,x21
10007b624  bl  0x100977048              ; _swift_retain(闭包 ctx)
10007b628  mov x0,x20                   ; fn
10007b62c  mov x1,x21                   ; ctx
10007b630  mov x20,x22                  ; self
10007b634  bl  0x10007ab2c              ; Coordinator.init(fn, ctx)
10007b638  str x0,[x19]
```

### 7.3 `0x10007b5f0` 在 `UIViewRepresentable` 见证表里的位置

`__TEXT,__const` 0x10097c9d8 起是一张 **(impl 相对指针, 协议需求描述符相对指针) 成对** 的表（每个需求描述符指针都带 Swift 的 "indirect" 低位标记，落到 `__DATA_CONST,__const` 0x100b22380 起的 bind 槽）：

| 表项 | impl | 需求（`dyldinfo.txt` 解析出的 SwiftUI 符号） |
|---|---|---|
| 0x10097c9d8 | 0x1009eac73（数据/间接） | `UIViewRepresentable.makeUIView(context:)` |
| 0x10097c9e0 | 0x10007b5e0 → `b 0x1000781c4` | `updateUIView(_:context:)` |
| 0x10097c9e8 | 0x10007b5e4 → `b 0x100078b78` | `dismantleUIView(_:coordinator:)` |
| 0x10097c9f0 | 0x10007b5e8 → `ldr x0,[x1]; b 0x10009abf8` | `makeCoordinator()` |
| **0x10097c9f8** | **0x10007b5f0（建 Coordinator 的那个）** | `_identifiedViewTree(in:)` |
| 0x10097ca00 | 0x1000c63dc | `sizeThatFits(_:uiView:context:)` |
| 0x10097ca08 | 0x1000c63a8 | `_overrideSizeThatFits(_:in:uiView:)` |

**事实**：`0x10007b5f0` 是这张 `UIViewRepresentable` 见证表里的一项（表项地址 0x10097c9f8），它做的事就是「取捕获的 onMove 闭包 → 建 Coordinator → 传 onMove」。**未证实点**：按表项字面配对，0x10007b5f0 对应需求 `_identifiedViewTree(in:)`，而 `makeCoordinator()` 对应 0x10007b5e8；两者语义与表项位置存在矛盾（0x10007b5e8 尾调的 0x10009abf8 用的是 Coordinator 字段偏移 0xd48/0xd50/0xd90，像是 Coordinator 的方法而非"建 Coordinator"）。故**"0x10007b5f0 就是 makeCoordinator 的实现"只是推断**，本轮的硬事实仅是：它是该 `UIViewRepresentable` 见证表的一项、且会创建 Coordinator 并传入 onMove。

### 7.4 闭包类型 = `ReadOnlyPDFView.onMove: (Int, Int) -> Void`

- 结构体类型：`ReadOnlyPDFView`（Swift 类型上下文描述符 **0x1009d7e34**，kind=17(struct)；名字串在 0x10097b1d1 = `ReadOnlyPDFView`；field descriptor 指向 0x100aa2d14）。
- 字段表（12 项，`__swift5_fieldmd` 0x100aa2d28 起，每项 12 字节）：

| # | 字段名 | 类型（mangled） |
|---|---|---|
| 0 | document | `So11PDFDocumentC` |
| 1 | viewportSize | （符号引用） |
| 2 | location | （符号引用） |
| 3 | navigationID | （符号引用） |
| 4 | searchTarget | （符号引用） |
| 5 | onLocationProvider | 闭包 |
| 6 | background | `So7UIColorC` |
| 7 | nightMode | `Sb` |
| 8 | onToggleControls | `yyc` = `() -> ()` |
| 9 | onReady | `yyc` |
| 10 | onEndAttempt | `yyc` |
| 11 | **onMove** | **`ySi_Sitc` = `(Int, Int) -> Void`**（mangled 串唯一出现于 0x1009eac9e） |

**事实**：`ReadOnlyPDFView` 的字段 `onMove` 是全镜像**唯一**一个 `(Int, Int) -> Void` 类型的存储属性；而 `0x10007b0c8` 末尾正是以 `(x0=pageIndex, x1=pageCount)` 调用 `self+0xd78` 的闭包。两者类型/元数完全吻合 ⇒ **`self+0xd78` 就是 `ReadOnlyPDFView.onMove`**（推断，依据=类型唯一性 + 见证表项 + 调用元数；未拿到闭包 fn 指针本身，见"未证实 C"）。

---

## 8. 「PDF 页变 → 进度写入」最终判定

### 8.1 判定表

| 段 | 地址 | 是否含进度/保存/Book 写 | 依据 |
|---|---|---|---|
| PDFView 页变通知 → `changed` | 0x10007b3f4 | 无（只有 retain → bl → release） | 第 3.1 节 |
| `changed` → `0x10007ac58` | 0x10007ac58（284 条） | **无**（8 外部 + 7 内部目标全部定性，见第 3.2 / 第 5 节） | 第 5.8 节 |
| `0x10007ac58` → 主队列 block | 0x1001ffa5c（12 条） | **无**（retain → blr → release） | 第 4.3 节 |
| block → Swift 闭包转发 | 0x1000a0c2c（25 条） | **无**（只算偏移 + 取捕获值 + 尾调） | 草稿 3.4 节 + 4.4 节 |
| Swift 闭包 → 异步函数体 | 0x10007b0c8（202 条） | **无**（UUID 校验 + 页号去重 + 唯一 objc_msgSend=pageCount） | 第 6.6 节 |
| 异步函数体 → 宿主闭包 | `blr x19` @0x10007b3d0 | **未知（唯一未闭合的一跳）**：`onMove(pageIndex, pageCount)`，fn 来自 `ReadOnlyPDFView.onMove` | 第 6.6 / 7.4 节 |

### 8.2 判定

1. **已证实：从 `PDFView` 页变回调到 `onMove(pageIndex, pageCount)` 这一整条链（7 个函数、约 470 条指令）内部没有任何进度写入、SwiftData save 或 Book 字段写。** 该链**不构成**「PDF 页变 → 进度写入」的边。
2. **`0x10007ac58` 链的终点是"把 (pageIndex, pageCount) 交给宿主视图的 `onMove` 闭包"**——即它只是**把页号变化事件向上转发**（并把 UUID + 页号做了去重/失效校验），本身不落盘。
3. **「PDF 页变 → 进度写入」是否成立，完全取决于 `ReadOnlyPDFView.onMove` 的闭包体**（由构造 `ReadOnlyPDFView` 的父视图写入）。本轮**未定位到该闭包体**，故：
   - **已证部分：无边（本回调链内 0 条进度边）**；
   - **未证部分：1 跳（onMove 闭包体 → 是否写进度）**。
4. 与 149 轮结论一致且更窄：149 轮说的"无边"在本轮被**向下证实了一层**（连 async block、block invoke、闭包体、宿主闭包调用点都已逐指令排除），只剩 onMove 闭包体这一跳未查。

### 8.3 否定闭包范围（明确列出）

以下 7 个函数内**已穷举**，均无进度/保存/Book 写入：
- `0x10007b3f4`（changed，13 条）
- `0x10007ac58`（284 条）
- `0x1001ffa5c`（block invoke，12 条）
- `0x1000a0c2c`（闭包转发，25 条）
- `0x10007b0c8`（异步函数体，202 条）
- `0x10007ab2c`（Coordinator init，46 条）
- `0x10007b5f0`（建 Coordinator 的闭包，18 条）
合计约 600 条指令，外部调用清单见 6.6 节 + 第 5 节 + 第 4.3 节；其中唯一的 `objc_msgSend` 是 `pageCount`，唯一的业务出口是 `blr x19`。

（补充 6.7 的证据链：`0x10007b224 ldr x26,[x21,#0x30]` 里 `x21` 来自 0x10007b104 = `[UUID元数据-8]` 即 VWT(UUID)，而这条 witness 被作用在 `x23`（T 类型缓冲区）与其 `+0x10` 上，说明编译器**把 T 当 UUID 处理**；同时 `0x10007ab98` 在 init 里对 `self+0xd48` 也用的是 VWT(UUID)[0x38]。⇒ `self+0xd48` 与闭包捕获值都是 **Foundation.UUID**；T2 = 由两个 UUID 组成的匿名结构（字段偏移 0 / 0x10，来自 0x10007b1e0 `ldrsw x19,[T2元数据,#0x30]`）。）

---

## 9. 本轮闭合（第 155 轮新增的事实）

1. **`DispatchQueue.main.async` 送进去的是 ObjC block，invoke = `0x1001ffa5c`**（不是裸 Swift 闭包）。block 字面量在 0x10007af44..0x10007af80 构造，isa=`__NSConcreteStackBlock`（GOT 0x100b19f20）、flags=`0x42000000`、descriptor=`0x100b203e0`（size 0x30 / copy 0x1000c6388 / dispose 0x1000c6768 / 空签名串 0x1009b3d10）。block invoke 全文 12 条，只做 `swift_retain(ctx) → blr 闭包 → swift_release(ctx)`。
2. **`0x10007ac58` 的内部函数目标实际是 7 个（不是 4 个，也不是草稿列的 6 个）**：0x1000260c8、0x100026200、0x100029998（149 轮漏列）、0x100029a38、0x100029a78、0x100029b60、0x100029c5c，全部是 Swift 运行时胶水（元数据缓存 / 见证表缓存 / 值语义拷贝销毁），已逐个给出前 20+ 条指令与定性。
3. **异步闭包体 `0x10007b0c8` 已读完（202 条指令）**：段 A 取元数据 + 3 次 `___chkstk_darwin` 探栈；段 B `self+0xd50 == 1` 开关；段 C `self+0xd48` 的 **UUID** 与捕获 UUID 做 `==` 比较（Equatable thunk 0x10097490c）不等即 return；段 D `self+0xd68/0xd70` 页号去重；段 E 从 `self+0xd78` 取闭包 → `objc_msgSend(document,"pageCount")` → `blr` 闭包(pageIndex, pageCount)。**全函数唯一的外部 objc 消息是 `pageCount`；无任何进度/保存/Book 写。**
4. **`self+0xd78` 的唯一写入点是 Coordinator 的 init `0x10007ab2c`（0x10007ac28 `stp x21,x19,[x8]`），该 init 的唯一调用点是 `0x10007b634`，位于 `0x10007b5f0` 内**；`0x10007b5f0` 是 `UIViewRepresentable` 见证表（`__TEXT,__const` 0x97c9d8 起）里的一项（表项 0x10097c9f8），其入参闭包来自 Swift 闭包上下文捕获。
5. **`0x10007b0c8` 调用的闭包就是 `ReadOnlyPDFView.onMove: (Int, Int) -> Void`**：类型 `ReadOnlyPDFView`（描述符 0x1009d7e34，名字串 0x10097b1d1）12 个字段里唯一一个 `(Int,Int)->Void` 字段就是 `onMove`（fieldmd 0x100aa2d28+11*12；mangled `ySi_Sitc` 唯一出现于 0x1009e9e... 0x1009eac9e）。
6. **判定**：`PDFView 页变 → changed → 0x10007ac58 → block → 0x1000a0c2c → 0x10007b0c8 → onMove(pageIndex,pageCount)` 这条链**内部无边**（7 个函数约 600 条指令穷举）；**唯一未闭合的一跳是 `onMove` 闭包体**。
7. 附带修正 149 轮/本轮早先的两处表述：(a) 闭包 ctx 大小是 **0x38**（self@0x10 / UUID@0x18..0x27 / pageIndex@0x28 / document@0x30），不是 0x30；(b) 149 轮说"闭包体 0x1000a0c2c/0x1000a0c84" 应理解为"block 里捕获的 Swift 闭包转发器"，真正的 block invoke 是 0x1001ffa5c。

## 10. 本轮未证实及已查范围

**未证实 A：`0x10007b5f0` 到底实现的是 `UIViewRepresentable` 的哪个需求。**
- 已查：见证表 0x10097c9d8..0x10097ca28 全表 8 字节成对解码；需求指针（带 Swift indirect 低位）落到 `__DATA_CONST,__const` 0x100b22380 起的 bind 槽，用 `dyldinfo.txt` 解析出符号；impl 侧 0x10007b5e0/5e4/5e8/5f0 四条 thunk 全部反汇编。
- 矛盾点：字面配对给出 `0x10007b5f0 ↔ _identifiedViewTree(in:)`、`0x10007b5e8 ↔ makeCoordinator()`；但 0x10007b5f0 的函数体明明在**创建 Coordinator**（调 0x10007b500 类元数据访问器 + 0x10097691c 分配 + 0x10007ab2c init），而 0x10007b5e8 尾调的 0x10009abf8 用的是 Coordinator 字段偏移（0xd48/0xd50/0xd90），像是 Coordinator 的方法。
- 结论：**"0x10007b5f0 = makeCoordinator" 属推断**，硬事实只是"它是该 UIViewRepresentable 见证表的一项，且会建 Coordinator 并传入 onMove"。

**未证实 B：`0x10007b0c8` 段 C 里 `VWT(UUID)[0x30]` 三参调用（`(x23, 1, UUID元数据)`，返回值与 1 比较）的精确语义。**
- 已查：0x10007b224..0x10007b360 全部指令；确定 0x10007b31c 是 `Equatable.==` 协议 witness thunk（0x10097490c → `_$sSQ2eeoiySbx_xtFZTj`，`dyldinfo.txt` 绑定）；确定整体语义是"旧 UUID vs 新 UUID 不相等就 return"。
- 未证实：该 VWT 槽位在本镜像 ABI 下的准确名字（本镜像 VWT 布局与经典 Swift 5 不同，见 5.9 表），故不写死槽位语义。

**未证实 C：`onMove` 闭包的 fn 指针本体，以及它的函数体是否写进度（这是唯一剩余的跳）。**
- 已查范围（全部为负结果）：
  1. `ReadOnlyPDFView` 元数据访问器 `0x1000b66e8` 的**全部 12 个调用点**：0x100034bac、0x10005e50c、0x100078270、0x100078788、0x100078c34、0x100079808、0x10007a050、0x10007a428、0x1000c1ca4、0x1000c1eac、0x1000c2084、0x1000c2110、0x1000c2280（后 8 个位于 ReadOnlyPDFView 自身方法区 0x100078000-0x10007b000 与 0x1000c1c84..0x1000c2280 的 thunk 区，前 2 个在 func.100034a64 / func.10005e498）。
  2. 在 func.100034a64 / func.10005e498 的 ±200 行窗口内扫描 `adrp+add` 形成的 `__text` 立即数，得到候选闭包 fn：0x10019ec38、0x10019e908、0x100026be8、0x1000c2eb0、0x1000a1a40、0x1000b7a60；逐个看前 14 条指令：0x10019ec38=常量/字符串 thunk、0x10019e908=分配 0x18 字节上下文、0x100026be8=`ret`/tiny getter、0x1000c2eb0=单参 partial apply、0x1000a1a40 与 0x1000b7a60 是这两个 body 自己直接 `bl` 的辅助函数 —— **都不是 `(Int,Int)->Void` 的 onMove 闭包体**。
  3. 按字段偏移找 onMove 写入点：全 asm 搜 `ldrsw xN,[xM,#0x48]`（fieldmd 第 11 项对应的 metadata 字段偏移）与 `bl 0x1000b66e8` 同函数共现 —— **0 命中**（编译器可能用别的偏移来源或已内联常量偏移）。
  4. 这两个 body 函数的 `bl` 目标清单已列出（18 / 15 个，全部是元数据缓存、swift_allocObject、值拷贝/销毁、序列化等胶水），**未见 0x100030164 / ReaderProgressWriter / SwiftData save 的直接调用**。
- 未做：`ReaderView`（70 字段结构，fieldmd 0x100aa301c）`body` 的完整反汇编（体量极大，且需要先定位其 `body` 实现地址）。

**未证实 D：`0x10007ac58` 里 `(0x100b75a10, 0x10097b4a0)` 与 `(0x100b6e330, 0x10097d760)` 两个类型缓存槽对应的 mangled 类型名。**
- 已查：两槽在文件里都是 0（惰性缓存槽）；对应上下文描述符 0x10097b4a0（首字 0x0006f728 / parent 7）、0x10097d760（首字 0x0006d6f8 / parent 11）；mangled 串地址 0x1009eabc8 与 0x1009eae58 读出的不是可读 ASCII（落进 `__swift5_typeref` 的符号引用区，非纯字符串）。
- 间接结论：靠 `VWT(UUID)` 被作用于 T 值这一点判定 T=UUID（见 6.7 补充），但 **T2 的类型名未证实**。

**下一步建议**
1. 定位 `ReadOnlyPDFView(...)` 的构造点：从 `ReaderView.body` 的 `View` 见证表取 `body` 实现地址（`ReadOnlyPDFView` 的 `UIViewRepresentable` 见证表已定位到 0x97c9d8，`ReaderView` 的同表可用同样方法找），在 `body` 里搜 `swift_allocObject` + `adrp/add` 到 `(Int,Int)->Void` 闭包的立即数，即可拿到 onMove 的 fn 指针。
2. 或反向：对 `0x100030164` / `ReaderProgressWriter` 各入口做 `axt`（直接调用者枚举），确认它们的调用者里有没有 `(Int,Int)->Void` 闭包；若无，则「PDF 页变 → 进度写入」为**无边**（彻底闭合）。
3. 顺带核对 `0x10009abf8` 的归属（是 Coordinator 的方法还是 makeCoordinator 本体），可解未证实 A。

---

## 11. 反向核验（本轮末追加，负结果）

对 149 轮用的进度分派入口 `0x100030164` 做直接调用者枚举（`bl 0x100030164` 全文匹配）：**共 9 个调用点、分布在 7 个函数**：

| 调用点 | 所在函数 |
|---|---|
| 0x10002f5d0 | func.10002f2b4 |
| 0x100036ed8 | func.100036d50 |
| 0x100040278 / 0x100040410 / 0x100040644 | func.10003fde0（3 次） |
| 0x1000428ec | func.10004264c |
| 0x100049070 | func.100048ff0 |
| 0x100049d94 | func.100049a6c |
| 0x10005a938 | func.100059e30 |

**负结果**：
- 这 7 个函数**都不在** PDF 页变回调链上（0x10007b3f4 / 0x10007ac58 / 0x1001ffa5c / 0x1000a0c2c / 0x10007b0c8 / 0x10007ab2c / 0x10007b5f0）。
- 也**都不是**本轮定位到的两个 `ReadOnlyPDFView` 候选构造点（func.100034a64、func.10005e498）—— 即"构造 PDF 视图的那两个 body 函数"自身都不直接调 0x100030164。
- 因此：`0x100030164` 的 9 条入边与本轮追的 PDF 页变链**没有任何直接交点**；若 `onMove` 闭包体最终写进度，也必须是经其它间接路径（例如 view model / @Observable 状态 / 异步任务），而不是直接调 0x100030164。这一条进一步压窄了未证实 C 的搜索面。
