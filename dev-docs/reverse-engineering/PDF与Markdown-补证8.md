# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 8

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；VA=`0x100000000+fileoff`。本轮续审补证 1–7，使用 `r2 -e bin.relocs.apply=true`、全量反汇编和 Mach-O 原始字节。结论按“已证实／未证实”划分；未取得完整静态数据边的地方不作命名推断。

## 一、Markdown：`document.html` 的生成和 heading bridge 仍成立；WKWebView 加载及 TOC 点击未闭合

### M8-1 `document.html` 是 Markdown importer 的确定输出，但两个 WKWebView selector 没有可用 applied xref

**已证实（文件生成）。** 既有 importer `0x1000231c4` 中：

```asm
0x100023b04..b20  构造 "document.html"
0x100023b30        bl Foundation.URL.appendingPathComponent
0x100023b44        bl Foundation.Data.write(to:options:)
```

故 Markdown 渲染后的 HTML 被写到追加了 `document.html` 的 URL。

**已证实（selector 原文字节），但不能推出调用。** Mach-O `__TEXT.__objc_methname` 内：

```text
0x100ab73a6  loadFileURL:allowingReadAccessToURL:
0x100ab73cb  loadHTMLString:baseURL:
```

本轮对原始二进制作 8-byte VA 指针反查，两者的 raw pointer 出现次数均为 0；以 r2 `axt` 对两地址也未返回 applied code xref。这个现象与 dyld chained fixups / selector ref 间接绑定相容，但**不能**替代一条“`ldr x1,[selref]` → `objc_msgSend`”证据。

**结论：** “`document.html` 已落盘”已闭合；“此文件由 `WKWebView loadFileURL:allowingReadAccessToURL:` 加载”以及“使用 `loadHTMLString:baseURL:`”均为**未证实**。也因此 receiver 是否 WKWebView，在 Markdown 这一条链上未证实。

### M8-2 headings 的 JSON shape 和 native decode 已闭合；Swift 模型字段、TOC 列表与 fragment 点击跳转未闭合

**已证实。** renderer 原文（cstring `0x1009a99a0`）精确定义元素：

```javascript
headings.push({
  title: title(token.tokens), path: 'document.html',
  fragment: id, depth: token.depth - 1
});
id = 'jingye-heading-' + headingIndex++;
return '<h' + token.depth + ' id="' + id + '">...';
```

即 JSON 的 `fragment` 与输出 HTML 中 heading 的 `id` 逐字同源。

原生 importer 对返回 JSValue 取 `headings`：

```asm
0x1000238b0..8c4  物化 ASCII "headings"
0x1000238cc..8d8  receiver=renderer 返回 JSValue，objc_msgSend
0x1000238f0..900  对 headings JSValue 发消息，结果桥接为 NSData
0x100023960        bl Foundation.Data._unconditionallyBridgeFromObjectiveC
0x100023974..9a4  分配/初始化 JSONDecoder，取 decode 目标 metadata
0x1000239d8        bl Foundation.JSONDecoder.decode(...from:)
0x100023c44        str x19, [x27, 0x20]
```

故 JSON decoder 返回值（失败路径为替代静态值）进入 importer 输出聚合对象 `+0x20`。

**未证实。** `0x100023994..9a4` 传给 `JSONDecoder.decode` 的 concrete Swift nominal type 名；`x27+0x20` 的字段名；该结果被哪个 SwiftUI `ForEach/List` 消费；点击是否组装 `document.html#jingye-heading-N`；以及是否通过 JS `scrollTo`/`location.hash` 进行跳转。只有 JSON 的四键和 HTML `id` 对齐是事实，不能把它写成“TOC 已显示、已可点”。

### M8-3 Markdown scroll fraction 回传仍未取证

**未证实。** `scrollY`、`oldFraction`、`restoreFraction` 等脚本在样本中存在，但既有定位归属 `EPUBSelectableWebView`。Markdown importer `0x1000231c4` 的已还原工作仅覆盖读取文本、JSContext renderer、body/headings bridge、JSON decode、HTML 写入和 completion；未见其物化这些脚本，也未见 WebKit message-handler 建立或进度 Writer 调用。

因此 Markdown 的“滚动比例 → 原生 → 某 state 字段/Writer”尚无证据。不得把 EPUB 的 JS 公式移植认定为 Markdown 行为。

## 二、PDF：closure 安装比上一轮更具体；但 `onLocationProvider`/`onMove` 的闭包字段身份仍未由 offset 表绑定

### P8-1 `ReadOnlyPDFView` 的 descriptor 字段顺序已恢复，但不足以把 resilient offset 命名

**已证实（descriptor）。** `meta_all.json` 对 metadata `0x100ac5244` / field descriptor `0x100aa2d14` 的记录：

```text
ReadOnlyPDFView:
 document, viewportSize, location, navigationID, searchTarget,
 onLocationProvider, background, nightMode, onToggleControls,
 onReady, onEndAttempt, onMove
```

这是字段名和声明顺序的证据。

**已证实（运行时 field offset 是独立全局）。** 回调调用点：

```asm
0x100078b30  adrp x8, 0x100b6d000
0x100078b34  ldr  x8, [x8, 0xd80]       ; [0x100b6dd80]
0x100078b38  add  x8, x19, x8
0x100078b3c  ldr  x21, [x8]             ; closure function
0x100078b44  ldr  x20, [x8, 8]          ; closure context
0x100078b48  mov  x0, x20
0x100078b50  blr  x21
```

它严格说明：当先前 NSString→Swift String 的长度检查为零时，`x19` 这个 `ReadOnlyPDFView` 值（其具体身份由外围调用链已知）上一个 optional closure pair 被读取、retain 后调用。当前没有把 `0x100b6dd80` 映射到 descriptor 第几个字段的初始化表，故这个 closure **不能命名**为 `onLocationProvider` 或 `onMove`。

### P8-2 `0x100078610` 处 WeakBox 装配没有写入 `ReadOnlyPDFView` closure 字段；它是 WKScript-message handler 的 context 装配

**已证实。** `0x100078610..690` 依次构造两只弱引用盒并组为 context：

```asm
0x100078610..620  swift_allocObject(size=0x18)
0x100078640        add x0,x19,#0x10
0x100078644..648  swift_unknownObjectWeakInit ; coordinator weak box
0x100078650..660  swift_allocObject(size=0x18)
0x100078668..670  swift_unknownObjectWeakInit ; x26 weak box
0x100078678..688  swift_allocObject(size=0x20)
0x100078690        stp x19,x20,[x0,#0x10]     ; 两个 weak box 作 capture
0x1000786a4..6b8  x2=0x1000c2308, x3=capture，调用 0x100060e38
0x1000786c0..6d0  x0=x26, x2=生成对象，objc_msgSend
```

随后明确使用 `WKUserScript` 类：

```asm
0x1000786d8..6ec  取 WKUserScript class / selector 槽，objc_msgSend
0x100078710..738  准备 x0=WKUserScript, x2=coordinator, x3/x4/x5=配置，objc_msgSend
```

因此这段是 WebKit 用户脚本/消息相关装配，不是向 `ReadOnlyPDFView` 值存入 `onMove` 或 `onLocationProvider` closure 的证据。`x21` 的 capture 只可称为“含两 WeakBox 的 context”。

### P8-3 实际 view 值的两个 closure pair 在 `update` 路径被整体替换，但字段名称仍不能从 offset 推出

**已证实。** `0x100078e70` 后从 source value `x27` 取 pair，再写进 coordinator `x21` 的 resilient offset；两个独立字段：

```asm
; 第一 pair：source offset [x25+0x30]，destination runtime offset [0x100b6dd80]
0x100078e80  ldrsw x8,[x25,#0x30]
0x100078e84  add x8,x27,x8
0x100078e88  ldp x9,x0,[x8]
0x100078e90  ldr x8,[0x100b6dd80]
0x100078e94  add x8,x21,x8
0x100078e98  ldp x19,x28,[x8]
0x100078e9c  stp x9,x0,[x8]

; 第二 pair：source offset [x25+0x38]，destination runtime offset [0x100b6dd88]
0x100078ec4  ldrsw x8,[x25,#0x38]
0x100078ec8  add x8,x27,x8
0x100078ecc  ldp x9,x0,[x8]
0x100078ed4  ldr x8,[0x100b6dd88]
0x100078ed8  add x8,x21,x8
0x100078edc  ldp x19,x28,[x8]
0x100078ee0  stp x9,x0,[x8]
```

随后旧 pair 用 `0x10009ce30` 释放。事实是“两个函数+context pair 被复制到 Coordinator 的两个 runtime-offset field”；不是“PDF view 的 onMove/onLocationProvider 被写入”。source offset `0x30/0x38` 属于另一 metadata (`x25`)，destination 是 Coordinator；没有 descriptor-index→offset 绑定时，字段名仍为**未证实**。

## 三、PDF state 与 Writer：全局槽读取、queue 同步以及 state payload 机制得到补强；PDF/MD→Writer 仍未闭合

### P8-4 恢复 state 仍由泛型 payload thunk 间接尾调；`Book`/journal 来源未证实

补证 7 的机制复核成立：

```asm
0x1000c1e08  add x1,x1,#0xf68        ; x1=0x100079f68（函数地址）
0x1000c1e2c  ldur x8,[x0,#-8]
0x1000c1e30  ldrb w8,[x8,#0x50]
0x1000c1e34  add x9,x8,#0x18
0x1000c1e38  bic x8,x9,x8            ; metadata alignment
0x1000c1e3c  ldr x0,[x20,#0x10]
0x1000c1e40  add x1,x20,x8           ; x1=host 内嵌 payload
0x1000c1e44  ldr x2,[sp,#8]
0x1000c1e50  br x2                   ; tail-call 0x100079f68
```

被调函数读取：

```asm
0x10007a020  ldr x25,[x22,#0x18]     ; page index
0x10007a0a8  ldrb w8,[x22,#0x58]     ; flag bit
```

故 `x1` 是 `x20` 内 metadata 对齐的内嵌 value payload，而非固定 offset heap state。`x20` 的 concrete type、`+0x18/+0x48/+0x50/+0x58` 写入点、以及与 `Book.readingOffset` / progress / journal 的数据边，均**未证实**。

### W8-1 `ReaderProgressWriter` 全局槽的真实读取点已定位；读取后取 `queue` 并执行 `dispatch_sync`

**已证实（布局、初始化）。** metadata `0x100ac5354`、descriptor `0x1009d8da8`：

```text
ReaderProgressWriter { directory, journalLock, queue }
```

初始化：

```asm
0x1001b99dc  bl 0x1001bbbe8           ; metadata accessor
0x1001b99e8  bl swift_allocObject
0x1001b99f4  bl 0x1001ba2fc            ; init
0x1001b99f8..9fc  str x20,[0x100bd8cf8]
```

**已证实（global consumer + queue）。** 多处读取全局槽，随后通过 metadata-resilient offset `0x100b733d8` 取对象内成员并同步执行 block：

```asm
0x100151f5c  adrp x8,0x100bd8000
0x100151f60  ldr  x20,[x8,#0xcf8]     ; ReaderProgressWriter singleton
0x100151f64..6c  取 [0x100b733d8] runtime field offset
0x100151f6c  ldr x21,[x20,x8]
0x100151fb4  mov x0,x21
0x100151fb8  mov x1,x25
0x100151fbc  bl  dispatch_sync
```

同构证据还在：

```asm
0x1001a5f10..28  读 [0x100bd8cf8] → [writer+offset] 到 x19
0x1001a5f78..80  dispatch_sync(x19, block)
0x1001a678c..9c  读 [0x100bd8cf8] → [writer+offset] 到 x28
0x1001a67ec..f4  dispatch_sync(x28, block)
0x1001b656c..7c  读 [0x100bd8cf8] → [writer+offset] 到 x19
0x1001b6628..30  dispatch_sync(x19, block)
```

结合 writer 的 field descriptor，`[writer + 0x100b733d8]` 是其 `queue` 的强候选；但**字段-offset binding 尚未直接恢复**，严格命名为 queue 仍应标成“由 descriptor 顺序与 dispatch_sync 行为支持的推断”，不是绝对事实。

### W8-2 这些 consumer 确实在 queue 临界区处理状态/数据，但尚不能命名为 enqueue/write，也未接到 PDF/Markdown

`0x1001a5f10` 路径的 block 后续处理泛型 collection/value payload（例：`0x1001a5fc4: ldr x24,[x20,#0x10]`、`0x1001a6004..28` 循环调用 hash/equality 风格函数）；`0x1001b656c` 路径还捕获 writer、外部对象并在 queue 内工作：

```asm
0x1001b6598  stp x24,x23,[x0,#0x10]    ; capture writer + payload
0x1001b65bc  stp x8,x20,[x0,#0x10]     ; closure function/context
0x1001b6628..30  dispatch_sync(x19, block)
```

这闭合了“Writer 单例有实际同步队列消费者”，但尚未能从函数边界恢复出一个签名明确的 `enqueue(progress:)` 或文件写入 syscall/`Data.write`，也没有从 PDF `0x100078* / 0x100079*` 或 Markdown `0x100023*` 到这些 consumer 的可审计 BL/closure 边。

**结论：**

```text
ReaderProgressWriter alloc/init/store global                         已证实
读取 [0x100bd8cf8] → 取内部同步对象 → dispatch_sync                 已证实
该同步对象就是 descriptor 名为 queue 的字段                         推断（高，待 offset binding）
PDF/Markdown 回调 → ReaderProgressWriter consumer/write              未证实
```

## 四、证据闭合表、伪代码与待验证

### 闭合表

| 目标 | 状态 | 最强证据 |
|---|---|---|
| MD 输出 `document.html` | 已证实 | `0x100023b04..b44` |
| MD 用 `loadFileURL` 或 `loadHTMLString` | 未证实 | selector 仅为 `0x100ab73a6/0x100ab73cb` 原文，无 applied xref |
| headings JSON → native decode/output | 已证实 | `0x1000238b0..0x100023c44` |
| TOC UI、点击、fragment 滚动 | 未证实 | 无 output consumer/action 边 |
| MD scroll fraction / message handler /保存 | 未证实 | fraction 脚本归 EPUB，MD import 无链 |
| PDF optional closure 的运行时调用 | 已证实 | `0x100078b30..50` |
| `0x100078610` 是 PDF closure 写入 | 否；已排除 | 两 WeakBox→WKUserScript/objc 消息装配 |
| PDF coordinator 两 closure pair 被更新 | 已证实 | `0x100078e80..ee0` |
| pair 是 `onMove` 或 `onLocationProvider` | 未证实 | 无 resilient offset ↔ descriptor index binding |
| PDF恢复 state 为内嵌 metadata-aligned payload | 已证实 | `0x1000c1e2c..50` |
| state 源于 Book/progress/journal | 未证实 | 无写入者/host type 数据边 |
| Writer singleton 读取并同步队列访问 | 已证实 | `0x100151f5c..fbc` 等 |
| PDF/MD 汇入 Writer write/enqueue | 未证实 | 尚无完整调用链 |

### 可实现的、仅表达已证实行为的局部伪代码

```swift
// 未给 fields 命名；仅反映 0x100078e80..0x100078ee0。
func updateCoordinator(_ coordinator: inout UnknownCoordinator,
                       from source: UnknownViewValue) {
    let pair0 = source.fieldAtRuntimeOffset(metadataOffsetAt: 0x30)
    replaceClosurePair(&coordinator.fieldAtRuntimeOffset(global: 0x100b6dd80), pair0)

    let pair1 = source.fieldAtRuntimeOffset(metadataOffsetAt: 0x38)
    replaceClosurePair(&coordinator.fieldAtRuntimeOffset(global: 0x100b6dd88), pair1)
}

// 0x100151f5c..0x100151fbc 的必要行为：具体 block 语义未知。
func withProgressWriterSynchronization(_ block: () -> Void) {
    let writer = globalAt(0x100bd8cf8)
    let syncObject = writer.fieldAtRuntimeOffset(global: 0x100b733d8)
    dispatch_sync(syncObject, block)
}
```

上例刻意不把 `pair0/pair1` 写成 `onMove/onLocationProvider`，也不将 block 写成文件写入；这些均超出当前证据。

### 待验证与下一步建议

1. **WK selector applied xref：** 解析 `LC_DYLD_CHAINED_FIXUPS` 的 `__objc_selrefs` binds，恢复 `0x100ab73a6/0x100ab73cb` 对应 selref slot，再搜索装入 `x1` 的 objc_msgSend site；同时记录 receiver 的来源，才可确认 WKWebView。
2. **Markdown TOC：** 反向追 `0x100023c44` 的返回值调用者，恢复返回 aggregate metadata 与 `+0x20` 后续读取；只在获得 UI action/URL 或 JS 注入证据后写“点击跳转”。
3. **PDF closure 名称：** 找 `0x100b6dd80/0x100b6dd88` 初始化写入处，和 `ReadOnlyPDFView` descriptor `0x100aa2d14` 的 field index 对齐；当前 pair 复制已实证，名称未实证。
4. **PDF state：** 用 `0x1000c1dfc` 的 `x20` host metadata/accessor 为锚点，追其构造、copy 和 payload 写入；禁止再以 `+0x58` 盲搜固定结构。
5. **Writer：** 对 `0x100151f5c`、`0x1001a5f10`、`0x1001a678c`、`0x1001b656c` 各 block 的捕获对象和结尾 filesystem/encoder 调用作完整还原；再将其 caller 回溯到 PDF/MD 回调，才能宣称 enqueue/write 汇入。
