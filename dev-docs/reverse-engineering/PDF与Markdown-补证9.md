# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 9

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；VA=`0x100000000 + fileoff`。本轮复读补证 1–8，并以 `r2 -e bin.relocs.apply=true`、Mach-O 原始 selref 表和 AArch64 指令核验。以下“已证实”只陈述有地址/指令支撑的事实；没有数据边的命名一律保留为未证实。

## 一、Markdown / WKWebView：两个加载 selector 的 selref slot 已闭合，但样本中没有对这两个 slot 的代码装载

### M9-1 `LC_DYLD_CHAINED_FIXUPS` 处理后的 `__objc_selrefs` 明确给出两个 slot

**已证实。** `__DATA.__objc_selrefs` 范围为 `0x100b64528..0x100b65e98`。在启用 `bin.relocs.apply=true` 后读取的 qword：

```text
0x100b64720  0x0000000100ab73a6  → "loadFileURL:allowingReadAccessToURL:"
0x100b64a28  0x0000000100ab73cb  → "loadHTMLString:baseURL:"
```

其中 selector 原文地址分别为 `0x100ab73a6` 与 `0x100ab73cb`（`__TEXT.__objc_methname`）。这比第 8 轮仅反查原始指针更严格：两个 selector 都确实有 dyld 修复后的 selref slot。

### M9-2 未找到将这两个 slot 装入 `x1` 后调用 `objc_msgSend` 的 site；因此不能声称 Markdown 用二者之一加载

**已证实（负向核验范围）。** 对 `__TEXT.__text` 的每条 `ldr x1,[xN,#imm]` 反解其前一条 `adrp`，未得到目标为 `0x100b64720` 或 `0x100b64a28` 的指令对；`r2 axt @` 两 slot 亦没有 code xref。换言之，在当前静态 text 映像中未恢复如下所需序列：

```asm
adrp x8, ...
ldr  x1, [x8, #slot]       ; slot = 0x100b64720 或 0x100b64a28
...                         ; x0 receiver, x2/x3 arguments
bl   objc_msgSend
```

**未证实。** 不能由“slot 存在”推出该 selector 被调用，更不能推出 receiver 为 `WKWebView`，或 `document.html` 经 `loadFileURL:allowingReadAccessToURL:` 载入。可能存在的间接 selector 转发/外部框架执行不属于本轮静态证据，故不作为结论。

### M9-3 已定位的 WKWebView 装配是 PDF `UIViewRepresentable` 路径，不等于 Markdown loader

**已证实。** 在 PDF representable 的 `0x1000782a8`：

```asm
0x1000782ac  adrp x8, reloc.WKUserScript
0x1000782b0  ldr  x0,[x8,#0xc0]
0x1000782b4  bl   objc_allocWithZone
0x1000782b8  adrp x8,0x100b64000
0x1000782bc  ldr  x1,[x8,#0x9c0]
0x1000782d0  bl   objc_msgSend
```

随后 `x24` 被多次作为 `objc_msgSend` receiver（例如 `0x1000782f8`、`0x100078330`、`0x100078398`），并在 `0x100078440` 作为对象写入 coordinator 的 weak slot：

```asm
0x100078434..43c  取 runtime offset
0x100078440        add x0,x20,x8
0x100078440..444  x1=x24; swift_unknownObjectWeakAssign
```

这证明此路径中有 WKUserScript 相关对象创建和一个被 coordinator 弱持有的 ObjC receiver；但本段装入的 selector slot 并非上述两个加载 slot，故**不能移作 Markdown 加载证据**。

### M9-4 Markdown importer 的返回 aggregate 写入范围扩大到 `+0x88`；`+0x20` 是 headings decode 结果字段

**已证实。** importer `0x1000231c4` 在输出地址 `x27` 依次写字段：

```asm
0x100023c3c  stp xzr,x8,[x27]          ; +0x00/+0x08
0x100023c40  stp xzr,x8,[x27,#0x10]    ; +0x10/+0x18
0x100023c44  str x19,[x27,#0x20]       ; JSONDecoder 成功/替代路径所得对象
0x100023c48  strh wzr,[x27,#0x28]
0x100023c5c  str x10,[x27,#0x30]
0x100023c74  str x10,[x27,#0x40]
0x100023c90  stp x23,xzr,[x27,#0x50]
0x100023c94  stp xzr,xzr,[x27,#0x60]
0x100023c98..cac  写 +0x70..+0x74
0x100023cb0  str xzr,[x27,#0x78]
0x100023cb4..cc8  写 +0x80..+0x84
0x100023ccc  str xzr,[x27,#0x88]
```

故至少可严格恢复为“一个长度至少 `0x90` 的返回 aggregate，headings decode 值位于 `+0x20`”。

调用点 `0x1000092a8..d8` 也已证实 importer 的 direct caller：

```asm
0x1000092a8  add x20,x19,#0x600       ; 输出 buffer
0x1000092b0  mov x1,x26
0x1000092b4  mov x21,x22              ; error/result 辅助寄存器
0x1000092b8  bl  0x1000231c4
0x1000092d4  ldr x24,[x19,#0x90]
0x1000092d8  str x21,[x19,#0x88]
```

这里仅能证明 importer 被扩展名分支（`0x100009280` 中物化 `"MD"`）调用，以及 caller 在返回后保存 `x21`；**未见 caller 从 `x19+0x600+0x20` 读取 headings，也未得到该 aggregate metadata 的 concrete 名字**。因此 TOC SwiftUI 消费、UI action、`document.html#fragment`、`location.hash` 或 JS 滚动仍均为**未证实**。

### M9-5 Markdown scroll 进度：无原生计算/回传证据

**未证实。** 本轮扫描 importer/caller 和 WK selector 绑定，未出现 `scrollViewDidScroll:`、`scrollY`、`evaluateJavaScript:` 或 `WKScriptMessageHandler` 至 progress state/Writer 的连续调用边。EPUB 侧已知脚本不构成 Markdown 证据；不得将其公式移植到 Markdown。

## 二、PDF：两个 closure-offset 全局是运行时零初始化槽；复制和调用闭合，字段名称仍不能闭合

### P9-1 `0x100b6dd80/0x100b6dd88` 的文件初值均为零，且本轮未找到直接初始化写入

**已证实。** 原始 Mach-O 与修复视图在：

```text
0x100b6dd80  .qword 0x0000000000000000
0x100b6dd88  .qword 0x0000000000000000
```

二者位于 `__DATA.__data`，符合 Swift resilient field-offset global 在进程初始化阶段填充的表现。对这两个地址的 `r2 axt` 没有静态 code xref；全量反汇编文本也没有直接命中常量地址。因此，**本轮没有取得“谁把 offset 写入这两个槽”的初始化指令**。

### P9-2 已闭合的事实是：Coordinator 中两个 closure pair 被替换；不是 `ReadOnlyPDFView` 本体字段的直接写入

**已证实。** 更新段：

```asm
; pair 0: source field runtime offset 位于 x25+0x30，写到 x21 + [0x100b6dd80]
0x100078e80  ldrsw x8,[x25,#0x30]
0x100078e84  add   x8,x27,x8
0x100078e88  ldp   x9,x0,[x8]
0x100078e90  ldr   x8,[0x100b6dd80]
0x100078e94  add   x8,x21,x8
0x100078e98  ldp   x19,x28,[x8]
0x100078e9c  stp   x9,x0,[x8]

; pair 1: source field runtime offset 位于 x25+0x38，写到 x21 + [0x100b6dd88]
0x100078ec4  ldrsw x8,[x25,#0x38]
0x100078ec8  add   x8,x27,x8
0x100078ecc  ldp   x9,x0,[x8]
0x100078ed4  ldr   x8,[0x100b6dd88]
0x100078ed8  add   x8,x21,x8
0x100078edc  ldp   x19,x28,[x8]
0x100078ee0  stp   x9,x0,[x8]
```

每 pair 为 function/context 两个 qword；旧值随后走 release。事实是 coordinator 的两个 resilient-offset closure storage 被 source value 的两个 pair 替换。

`ReadOnlyPDFView` 的 field descriptor (`0x100aa2d14`) 确有声明序列 `... onLocationProvider ... onMove`，但本轮仍未取得 descriptor field-index 与 `0x100b6dd80/88` 的 binding，也未证明 `x21` 就是该 view 值。因此把 pair0/pair1 命名成 `onLocationProvider` 或 `onMove` 都是**未证实**。

### P9-3 PDF 页面侧调用的 optional closure 事实仍成立，且不能据此命名

**已证实。** 

```asm
0x100078b30  adrp x8,0x100b6d000
0x100078b34  ldr  x8,[x8,#0xd80]       ; [0x100b6dd80]
0x100078b38  add  x8,x19,x8
0x100078b3c  ldr  x21,[x8]             ; function
0x100078b44  ldr  x20,[x8,#8]          ; context
0x100078b48  mov  x0,x20
0x100078b50  blr  x21
```

这闭合“从对象 `x19` 的 runtime-offset field 调用一个 optional closure”。没有 offset 初始化表和 concrete object type，闭包的源码字段名仍为**未证实**。

### P9-4 PDF state：host 内嵌 metadata-aligned payload 机制成立；构造/copy/写入者未获

**已证实。** 恢复 thunk `0x1000c1e2c..50`：

```asm
0x1000c1e2c  ldur x8,[x0,#-8]          ; metadata
0x1000c1e30  ldrb w8,[x8,#0x50]        ; alignment mask/log2 信息
0x1000c1e34  add  x9,x8,#0x18
0x1000c1e38  bic  x8,x9,x8             ; 对齐后的 payload 偏移
0x1000c1e3c  ldr  x0,[x20,#0x10]
0x1000c1e40  add  x1,x20,x8            ; host 内嵌 payload
0x1000c1e44  ldr  x2,[sp,#8]
0x1000c1e50  br   x2                   ; tail-call 0x100079f68
```

`0x10007a020` 读取 `x22+0x18`，`0x10007a0a8` 读取 byte `x22+0x58`，只是该具体 payload 在被调函数中的读操作。**未证实：** `x20` concrete host metadata/accessor、host 构造/copy、payload 各字段写入，以及它是否为 Book/journal/readingOffset。不能用 `+0x58` 反搜替代 host 类型数据流。

## 三、ReaderProgressWriter 四个同步区块：捕获与同步已具体化；未发现 filesystem/encoder 尾调用，也没有 PDF/MD caller 边

### W9-1 四块均取同一 singleton 的同一 runtime-offset field，再 `dispatch_sync`

**已证实。** 四段共同模式：

```asm
0x100151f5c..6c  [0x100bd8cf8] → x20；[0x100b733d8] → x21；ldr x21,[x20,x8]
0x100151fb4..bc  dispatch_sync(x21, copiedBlock)

0x1001a5f10..28  [0x100bd8cf8] → x9；[0x100b733d8]；ldr x19,[x9,x8]
0x1001a5f78..80  dispatch_sync(x19, copiedBlock)

0x1001a678c..9c  [0x100bd8cf8] → x20；[0x100b733d8]；ldr x28,[x20,x8]
0x1001a67ec..f4  dispatch_sync(x28, copiedBlock)

0x1001b656c..7c  [0x100bd8cf8] → x24；[0x100b733d8]；ldr x19,[x24,x8]
0x1001b6628..30  dispatch_sync(x19, copiedBlock)
```

结合已有 descriptor `ReaderProgressWriter { directory, journalLock, queue }`，该 field 是 `queue` 的**高置信推断**（它被作为 `dispatch_sync` 的第 1 参数）；但因 field-offset binding 仍未取得，报告中不把它提升为已证实字段名。

### W9-2 每个 block 的可审计捕获/后续行为

**`0x100151f5c`：已证实。** Block descriptor 的 invoke 指针为 `0x100416794`，context 中保存 `d8`（`0x100151f88`）及外部 pair（`0x100151f8c..9c`）。`0x100416794` 本身只是转发：

```asm
0x1004167a0  ldp x8,x20,[x0,#0x20]
0x1004167a4  blr x8
0x1004167b0  ret
```

即该 invoke 间接调 context `+0x20` 的函数，静态上没有落到 `Data.write`/`FileManager`/POSIX write。sync 返回后 `0x100151ffc` 调 `0x1001b57e4`，错误分支可见 `SwiftData.ModelContext.rollback`（`0x10015200c`）。这是 SwiftData/事务式路径证据，不是 filesystem writer 证据。

**`0x1001a5f10`：已证实。** Block descriptor 指向 `0x100b26e18` 附近的 block literal；其 descriptor 表给出的 copy/dispose 函数为 `0x1001d68d0/0x1001d68e0`，而非文件 API。sync 后函数检查 `x20+0x10` collection（`0x1001a5fc4`），逐元素经 `0x1000295f0`，并做 metadata-aligned payload 地址计算（`0x1001a5fd8..fec`）。本轮在该可见链中未发现 encoder、`Data.write`、`FileManager` 或 POSIX 写调用；其语义最多可写为“队列保护下处理 collection/payload”。

**`0x1001a678c`：已证实。** Block descriptor 对应 `0x100b26e40` 一组表项（copy/dispose `0x1001dc720/0x1001dc948`）。sync 返回后：

```asm
0x1001a6828  bl 0x1001bf3b0
0x1001a6830..4c  取 x24 的两个 runtime-offset field 并测试其 +8
0x1001a6850..64  调 0x1001b57e4
0x1001a6874      SwiftData.ModelContext.rollback
0x1001a68b4      bl 0x1001b5990
0x1001a68c8      blr [x25,#0x10]       ; 动态函数指针
```

这是可审计的 SwiftData/动态回调控制流；未出现 filesystem/encoder 调用，故不可称作写文件。

**`0x1001b656c`：已证实。** 先分配 context `x20` 并捕获 `(writer=x24, external=x23)`：

```asm
0x1001b6590  bl swift_allocObject       ; x20
0x1001b6598  stp x24,x23,[x0,#0x10]
```

再分配 closure context `x21`，其 function/context pair 为：

```asm
0x1001b65b4..bc  x8=0x1001d6a58; stp x8,x20,[x21,#0x10]
0x1001b65c0..c8  x8=0x1000c1e54; stp x8,x21,[x22,#0xe0]
0x1001b65f8..600  _Block_copy
0x1001b6628..630  dispatch_sync(x19, copiedBlock)
```

这是本轮四块中捕获最清晰的一段：block context 包含 writer 与外部对象；被同步的闭包又以 `0x1001d6a58` 为 function、`x20` 为 context。sync 返回后明显创建 `SwiftData.ModelContext`：

```asm
0x1001b668c  SwiftData.ModelContext metadata/accessor
0x1001b6698  swift_allocObject
0x1001b66ac  SwiftData.ModelContext.init(container:)
```

同样，没有观察到 filesystem/encoder 尾调用；此块不能命名为“写 journal 文件”。

### W9-3 与 PDF/Markdown 的 caller 关系仍未闭合

**未证实。** 上述四段均未得到从 PDF `0x100078* / 0x100079*` 或 Markdown `0x100023* / 0x1000092*` 到它们的 direct `bl`、闭包 function pointer 或等价数据流。既然没有这条边，就不能声称 PDF/MD 的 location/scroll 进入 `ReaderProgressWriter`，更不能称最终持久化到文件。

## 四、闭合表、局部伪代码、待验证

### 闭合表

| 目标 | 结论 | 最强证据 |
|---|---|---|
| 两个 WK 加载 selector 的 selref slot | 已证实 | `0x100b64720`、`0x100b64a28` |
| 两 selector 的 `objc_msgSend` site / receiver | 未证实（本轮 text 扫描无命中） | 无 `ldr x1` 指向两 slot |
| MD `document.html` 落盘 | 已证实（沿用） | `0x100023b04..b44` |
| headings decode 值进入 aggregate `+0x20` | 已证实 | `0x100023c44` |
| MD TOC UI/点击/fragment/JS 注入 | 未证实 | 无 aggregate consumer/action 边 |
| MD scroll 原生回传/保存 | 未证实 | 无连续调用边 |
| PDF 两 closure runtime offset 槽初值 | 已证实为零 | `0x100b6dd80/88` |
| 两 closure pair 复制/调用 | 已证实 | `0x100078e80..ee0`、`0x100078b30..50` |
| pair 的 `onLocationProvider` / `onMove` 名称 | 未证实 | 无 offset↔descriptor index binding |
| PDF state 为 host 内嵌对齐 payload | 已证实 | `0x1000c1e2c..50` |
| state 写入者/Book/journal 归属 | 未证实 | 无 host 构造/写入数据流 |
| Writer 四处同步访问 | 已证实 | 四个 `dispatch_sync` site |
| Writer 区块完成 filesystem/encoder 写 | 未证实（可见尾部为 SwiftData/动态回调） | §三 |
| PDF/MD 汇入 Writer | 未证实 | 无 caller/closure 边 |

### 仅表达已证实行为的伪代码

```swift
// 0x100023c3c..0x100023ccc：字段类型/名称未知。
func finishMarkdownImport(out: UnsafeMutableRawPointer, headingsObject: AnyObject) {
    initializeUnknownFields(out, through: 0x88)
    out.storeBytes(of: headingsObject, toByteOffset: 0x20, as: AnyObject.self)
}

// 0x100078e80..0x100078ee0：不把 pair 命名成具体源码属性。
func updatePDFCoordinator(_ c: UnsafeMutableRawPointer,
                          _ source: UnsafeRawPointer,
                          sourceMetadata: UnsafeRawPointer) {
    replaceClosurePair(c + runtimeOffset(global: 0x100b6dd80),
                       source + runtimeOffset(from: sourceMetadata, displacement: 0x30))
    replaceClosurePair(c + runtimeOffset(global: 0x100b6dd88),
                       source + runtimeOffset(from: sourceMetadata, displacement: 0x38))
}

// 四个 writer site 的共同必要行为。
func synchronizeWithWriterField(_ block: @convention(block) () -> Void) {
    let writer = loadGlobal(0x100bd8cf8)
    let synchronizationObject = loadField(writer, runtimeOffsetGlobal: 0x100b733d8)
    dispatch_sync(synchronizationObject, block)
}
```

### 待验证与下一步建议

1. 用 dyld chained-fixups 完整 bind/import 导出交叉核对 `__objc_selrefs`；若要找两个 selector 的真实调用，应扩大到运行时 trace（ObjC message breakpoint），因为静态 text 中对两 slot 没有装载 site。
2. 从 `0x1000092b8` caller 的输出 buffer（`x19+0x600`）继续找之后的 `+0x20` 消费；只有取得 consumer 的 concrete metadata 或 SwiftUI action 才可给 TOC 命名。
3. 对 `0x100b6dd80/88` 在 app 启动期下断点，记录首次非零写入的 PC；静态零初始化和无 xref 表明它们需要运行期 field-offset 初始化来闭合。
4. 以 `0x1000c1dfc` 的 `x20` 入参调用者为中心做动态对象/metadata 追踪，先确认 host concrete type，再找 payload copy/write，禁止按 `+0x58` 作类型猜测。
5. 对四个 `dispatch_sync` block 在运行期记录 invoke chain 与 SwiftData save/commit；静态可见段只到 SwiftData rollback/ModelContext 和动态 `blr`，尚无文件/编码器证据。
