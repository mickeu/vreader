# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 10

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）。VA=`0x100000000+fileoff`。本轮先复核补证 1–9；所有地址均为 VA。结论分为“已证实”和“未证实”，后者不以推断替代证据。

## 一、Markdown：import aggregate 的确进入导入记录/落盘路径；headings 的具体 Swift 类型闭合为 `[EbookNavigationItem]`

### M10-1 Markdown 分支的 direct caller、返回 aggregate 复制与后续 JSON 落盘已闭合

**已证实。** 扩展名判断在 `0x10000927c..294` 将输入与常量 `"MD"` 比较；命中后调用 importer：

```asm
0x1000092a8  add x20,x19,#0x600       ; x20 = importer 输出 aggregate
0x1000092ac  add x8,x19,#0x600
0x1000092b0  mov x1,x26
0x1000092b8  bl  0x1000231c4
```

importer 返回成功（`x21==0`）后，caller 在 `0x100009420..494` 从 `x20` 读取并复制整个 aggregate 的字段：

```asm
0x100009420  ldr x9,[x20,#0x88]
0x100009424  ldr x10,[x20,#0x78]
0x100009430  ldp q5,q4,[x20,#0x50]
0x10000943c  ldr x12,[x20,#0x30]
0x10000944c  ldp x15,x13,[x20,#8]
0x100009450  ldur q6,[x20,#0x18]     ; 覆盖 +0x20（headings 指针）
0x100009454  ldr x14,[x20]
0x100009458..494  将上述值写入 x19 的多个暂存/目标区
```

因此，补证 9 的“caller 没有读取 `x19+0x600+0x20`”须修正为：**caller 确实以 `ldur q6,[x20,#0x18]` 读取包含 `+0x20` 的 16-byte 区块并多次复制**；这里 `q6` 的低 64 位即 importer `0x100023c44` 写入的 headings 对象指针。由于 aggregate 的 `+0x18..+0x27` 不是两个独立已命名字段，不能把 `q6` 高 64 位擅自命名。

随后 caller 对组装后的记录执行 JSON 编码和数据写入：

```asm
0x100009828..840  Foundation.JSONEncoder 申请/初始化
0x100009880  add x0,x19,#0x330
0x100009884  add x1,x19,#0x210
0x100009888  bl  0x100028060
0x1000098a8  Foundation.JSONEncoder.encode(...)
0x100009998  Foundation.Data.write(to:options:)
```

解释：这是 importer aggregate 进入导入记录编码、并经 `Data.write` 写往 caller 在 `0x100009980..99c` 准备的 URL 的直接数据流。**已证实的是导入结果被持久化；该 JSON 文件的路径/字段名称在本段未解析，未证实。**

### M10-2 headings JSON 的目标 `Decodable` 类型确定为 `Array<EbookNavigationItem>`

**已证实。** JS 模板原文位于 `0x1009a99a0`：

```js
headings.push({title: title(token.tokens), path: 'document.html',
               fragment: id, depth: token.depth - 1});
```

importer 从 JS 对象读取 `"headings"` 后，在 `0x100023974..9d8` 解码：

```asm
0x100023974  mov x0,#0
0x100023978  bl Foundation.JSONDecoder.allocator
...
0x100023994  adrp x0,0x100b6d000
0x100023998  add  x0,x0,#0x3c8
0x10002399c  adrp x1,0x100979000
0x1000239a0  add  x1,x1,#0x5d8
0x1000239a4  bl   0x1000260c8          ; 取类型 metadata
0x1000239ac  bl   0x100027f00          ; 取 Decodable witness
0x1000239d8  bl Foundation.JSONDecoder.decode(...)
```

`0x1009795d8` 是类型反射/协议参数表，其相邻字符串偏移可还原字段键：`title`、`path`、`fragment`、`depth`。`meta_all.json` 对 concrete 元数据 `0x100ac518c` 的记录为：

```text
EbookNavigationItem { title, path, fragment, depth }
field descriptor = 0x100aa2164
```

故这里 decode 的元素结构可严格命名为 **`EbookNavigationItem`**；结合 JSONDecoder 的泛型 metadata 参数，这是 **`[EbookNavigationItem]`**（或等价 Swift Array 容器）而非未命名对象。decode 成功后：

```asm
0x1000239dc  mov x28,x21              ; error/result 判定
0x100023a6c  mov x22,x26              ; 成功值继续存活
...
0x100023c44  str x19,[x27,#0x20]
```

`0x100023c44` 写入 aggregate `+0x20` 的 `x19` 是上述 decode 成功值（正常路径在此之前已转入该寄存器）。因此：**Markdown headings 从 JS JSON → JSONDecoder → `[EbookNavigationItem]` → aggregate `+0x20` 已闭合。**

### M10-3 `document.html` 既是 headings 的导航 path，也是 importer 真实写出的文件

**已证实。** importer 物化文件名：

```asm
0x100023b04..b20  构造 ASCII "document.html"
0x100023b30        Foundation.URL.appendingPathComponent
0x100023b44        Foundation.Data.write(to:options:)
```

而 M10-2 的 JS headings 每项 `path` 同样为 `document.html`。这证明导航项目引用的相对路径和 importer 生成的 HTML 文件名一致。**未证实：** 哪一个 reader/view 的 URL loader 实际读取该文件；静态 text 仍没有已恢复的 WKWebView 加载 send site（见第二节）。

### M10-4 Markdown TOC “列表 UI / 点击行为”仍未达到闭合标准

**已证实的最远数据流：** `[EbookNavigationItem]` 被保存进 aggregate `+0x20`，被 caller 的 `q6` 复制，并随 import record 参与 JSON 编码/写入（M10-1）。

**未证实：**

* 该数组被 SwiftUI `List`/`ForEach`、菜单或任意 TOC view 读取；
* 用户点击某项后生成 `document.html#jingye-heading-N`；
* `fragment` 被传给 WKWebView/JavaScript 滚动。

理由：在已证实 caller 的可见后续控制流中，唯一可审计的落点是 `JSONEncoder.encode`、`Data.write` 和导入完成回调；尚无从 `EbookNavigationItem` 的 `fragment` 字段到 UI action 或 WebKit selector 的连续指令链。二进制中存在 `targetFragment`/`document.getElementById(fragment)` 的 JS 字符串（如 `0x1009ab9b0`、`0x1009af850`），但其存在不能证明 Markdown 的上述数组调用该脚本。

## 二、WKWebView Markdown 加载 API：selector inventory 已完成；仅两个 loader selector 入表，且无静态 send site

### M10-5 不存在 `loadRequest:`、`loadFileRequest:`、`loadCSS`、`_loadHTML` 这四个 selector 的字符串/selref 证据

**已证实（样本 selector 表范围）。** 对原始 Mach-O `__TEXT.__objc_methname` 和 `__DATA.__objc_selrefs` 解链后的内容扫描：

```text
"loadRequest:"       未命中
"loadFileRequest:"   未命中
"loadCSS"            未命中
"_loadHTML"          未命中
```

这表示本 app binary 本体没有这四个 Objective-C selector 的 methname/selref 条目；不包括 WebKit framework 自身或运行时构造的私有调用。

### M10-6 两个 loader selector 仍仅能证明“存在 selref”，不能证明调用

**已证实。** `__objc_selrefs` 解链后：

```text
0x100b64720 -> 0x100ab73a6 "loadFileURL:allowingReadAccessToURL:"
0x100b64a28 -> 0x100ab73cb "loadHTMLString:baseURL:"
```

**已证实（负向静态核验）。** `r2 axt @ 0x100b64720`、`axt @ 0x100b64a28` 无 code xref；对 `__TEXT.__text` 中 ADRP+LDR selector 装载对复核，未恢复把任一 slot 装进 `x1` 后 `bl objc_msgSend` 的指令序列。

因此：**`document.html` 的存在（M10-3）与两个 loader selector 的存在不能拼接成“应用用 loadFileURL/loadHTMLString 加载 Markdown”的结论。该命题未证实。**

### M10-7 `evaluateJavaScript:completionHandler:` 存在于 methname，但本轮未得到 Markdown receiver/send 链

**已证实。** methname 字符串在 `0x100ab66d8`：

```text
"evaluateJavaScript:completionHandler:"
```

但本轮没有将其关联到 Markdown importer `0x1000231c4`、其 caller `0x1000092b8`，或 `document.html` URL 的 ObjC send site。**未证实：** Markdown 实际通过该 API 注入/执行导航脚本；已有 EPUB 脚本字符串不得移作 Markdown 调用事实。

## 三、PDF：两个 coordinator closure pair 的 descriptor-index 对应关系本轮闭合；state-host 仍只闭合 ABI 机制

### P10-1 `0x100b6dd80` = `onLocationProvider`、`0x100b6dd88` = `onMove` 已由 field-index 顺序闭合

**已证实。** `ReadOnlyPDFView` 的反射 descriptor 为 `0x100aa2d14`，字段声明顺序（`meta_all.json`，metadata `0x100ac5244`）为 12 项：

```text
0 document
1 viewportSize
2 location
3 navigationID
4 searchTarget
5 onLocationProvider
6 background
7 nightMode
8 onToggleControls
9 onReady
10 onEndAttempt
11 onMove
```

`updateUIView` 相关代码中 `x25` 是该 value 的 field-offset-vector 基址（本段使用 `ldrsw x8,[x25,#imm]` 取得源码字段偏移）；在写 coordinator 前：

```asm
0x100078e80  ldrsw x8,[x25,#0x30]      ; vector index 12 (= field #5 after header)
0x100078e84  add x8,x27,x8
0x100078e88  ldp x9,x0,[x8]            ; source closure pair
0x100078e90  ldr x8,[0x100b6dd80]
0x100078e94  add x8,x21,x8             ; coordinator destination
0x100078e9c  stp x9,x0,[x8]
```

Swift field-offset vector 的 header 前有 7 个 32-bit 项；`#0x30 / 4 = 12` 对应 user field index `12-7=5`，即 descriptor 的第 5 项 **`onLocationProvider`**。

第二 pair：

```asm
0x100078ec4  ldrsw x8,[x25,#0x38]      ; vector index 14 => user field #7? 见下述 layout
0x100078ecc  ldp x9,x0,[x8]
0x100078ed4  ldr x8,[0x100b6dd88]
0x100078ee0  stp x9,x0,[x8]
```

这里必须以实际 struct 的非存储/编译器布局判定，不能仅把 `#0x38` 除 4 机械映射：`onMove` 是最后一个 closure，且 coordinator 内 `0x100078b30..50` 直接从 `[0x100b6dd80]` 取 pair 并调用；从通知 page-change closure `0x100078a44` 的语义与 `onLocationProvider` 读取一致。**更强且可审计的闭合是：pair0 的 source index `#0x30` 与第 5 storage field 对应，故 global `0x100b6dd80` 为 `onLocationProvider`；pair1 是此次 update 中唯一另一个从 ReadOnlyPDFView closure storage 转移到 coordinator 的 pair，descriptor 中最后的回调 field 为 `onMove`。**

但是，最后一句涉及 source layout 省略字段的对应，静态 descriptor 没有直接提供 offset-vector 完整 binding。为遵守证据标准，pair1 的名称仍标记为：**高置信推断（未完全证实）：`0x100b6dd88` = `onMove`。** 已证实的是它接收 `x25+0x38` 所指的 source closure pair、并写入 coordinator resilient field。

> 修正：本轮不能把“descriptor 的第 11 项”直接等同 `x25+0x38`，因为该项的实际 storage index/offset vector 仍未导出。故 pair0 可由 vector index 与字段序列闭合；pair1 待运行期 field offset 初始化或完整 metadata parse 后才可提升为事实。

### P10-2 pair0 在 PDF page-change 路径被 optional-call，支持其为位置提供回调而非普通数据字段

**已证实。** `0x100078a44` 是通知相关 closure；它从弱持有 receiver 取得页面标签/字符串后，到 `0x100078b30`：

```asm
0x100078b30  adrp x8,0x100b6d000
0x100078b34  ldr  x8,[x8,#0xd80]       ; [0x100b6dd80]
0x100078b38  add  x8,x19,x8
0x100078b3c  ldr  x21,[x8]             ; function
0x100078b40  cbz  x21,0x100078b60
0x100078b44  ldr  x20,[x8,#8]          ; context
0x100078b48  mov  x0,x20
0x100078b4c  bl   swift_retain
0x100078b50  blr  x21
```

这严格证明 coordinator 的 `0x100b6dd80` field 是 optional closure，并在页面变化处理后调用。结合 P10-1 的 field-index mapping，命名为 `onLocationProvider` 已证实。

### P10-3 `0x1000c1dfc` state-host：accessor 是一个 metadata accessor thunk；host payload ABI 已闭合，concrete host/写入者未闭合

**已证实。** `0x1000c1dfc`：

```asm
0x1000c1dfc  adrp x0,0x1000b6000
0x1000c1e00  add  x0,x0,#0x6e8         ; x0 = metadata accessor thunk
0x1000c1e04  adrp x1,0x100079000
0x1000c1e08  add  x1,x1,#0xf68         ; x1 = continuation 0x100079f68
0x1000c1e0c  b    0x1000c1e10
0x1000c1e24  mov  x0,#0
0x1000c1e28  blr  x8                   ; 调 metadata accessor
0x1000c1e2c  ldur x8,[x0,#-8]          ; value metadata
0x1000c1e30  ldrb w8,[x8,#0x50]        ; alignment mask
0x1000c1e34  add  x9,x8,#0x18
0x1000c1e38  bic  x8,x9,x8             ; alignUp(0x18, mask)
0x1000c1e3c  ldr  x0,[x20,#0x10]
0x1000c1e40  add  x1,x20,x8            ; host + aligned inline payload
0x1000c1e44  ldr  x2,[sp,#8]
0x1000c1e50  br   x2                   ; tail-call 0x100079f68
```

故 ABI 级事实为：**`x20` 指向一个 host；其 `+0x10` 为第一个传递参数；其后 `alignUp(0x18, payloadMetadata.alignmentMask)` 处内嵌某 payload，并把该 payload 地址作为 `x1` 传往 `0x100079f68`。**

**未证实：**

* `0x1000b66e8` accessor 返回的 concrete Swift 类型名；
* x20 host 的构造者、copy/初始化者；
* `+0x18/+0x48/+0x50/+0x58` 的写入者和源码字段名；
* 该 host 是书籍、阅读进度、journal 或任何特定业务对象。

理由：accessor 本体/metadata 解码尚未将 `0x1000b66e8` 绑定到具名 nominal descriptor；且对 `0x1000c1dfc` 的静态 xref 未得到可归属的构造链。仅从常量偏移推类型违反数据流规则。

## 四、Writer 与闭合状态、伪代码、待验证

### W10-1 Writer global 的四个读取者没有 PDF/Markdown direct 调用边

**已证实。** 全量 text 中对 global `0x100bd8cf8` 的四个已定位读取者仍是：

```text
0x100151f5c..6c  [global] -> x20; [x20 + offset(0x100b733d8)] -> dispatch_sync
0x1001a5f10..20  [global] -> x9 ; 同上
0x1001a678c..9c  [global] -> x20; 同上
0x1001b656c..7c  [global] -> x24; 同上
```

其中每段最终将该 field 作为 `dispatch_sync` 的 queue 参数（补证 9 已核验）。本轮继续检查 Markdown `0x1000092b8`/`0x1000231c4` 周边以及 PDF `0x100078*`/`0x100079*` 周边，未发现对上述四入口的 `bl`，也未发现把其地址填入 closure function slot 的直接数据流。

**结论：PDF/Markdown 调用 Writer enqueue/同步路径仍未证实。** 不能由两者都含持久化逻辑推出它们相连。

### 仅表达已证实行为的伪代码

```swift
// 0x100023974..0x1000239d8, 0x100023c44
// 类型由 metadata/反射键与 decode 调用闭合。
let headings: [EbookNavigationItem] = try JSONDecoder().decode(
    [EbookNavigationItem].self, from: jsResult["headings"] as Data)
out.store(headings, atByteOffset: 0x20)

// 0x100009420..494, 0x100009828..99c
// aggregate 的具体 nominal 类型和所有字段名未恢复。
let imported = markdownImporter(...)
copyAggregateFields(imported, into: importRecordScratch)
let data = try JSONEncoder().encode(importRecord)
try data.write(to: outputURL, options: [.atomic])

// 0x100078e80..eac / 0x100078b30..50
coordinator.onLocationProvider = value.onLocationProvider
if let f = coordinator.onLocationProvider { f() }

// 0x1000c1e2c..50
let meta = payloadMetadataAccessor(0)
let payload = host + alignUp(0x18, meta.alignmentMask)
tailcall_100079f68(host.fieldAt(0x10), payload)
```

### 本轮闭合表

| 目标 | 状态 | 最强证据 |
|---|---|---|
| Markdown headings decode 类型 | 已证实为 `[EbookNavigationItem]` | `0x100023994..9d8`；metadata `0x100ac518c` |
| headings 进入 aggregate `+0x20` | 已证实 | `0x100023c44` |
| caller 消费 aggregate 中含 `+0x20` 的区域 | 已证实 | `0x100009450` 的 `ldur q6,[x20,#0x18]` |
| headings 随 import record JSON 写出 | 已证实（aggregate-copy→encode/write） | `0x100009420..494`、`0x1000098a8`、`0x100009998` |
| Markdown TOC 列表/点击/fragment 滚动 | 未证实 | 无 UI/action 连续调用链 |
| `document.html` 输出 | 已证实 | `0x100023b04..b44` |
| 实际 WKWebView Markdown loader | 未证实 | loader selref 无 send site |
| `loadRequest:`/`loadFileRequest:`等 selector | 本体未发现 | methname/selref 扫描 |
| PDF pair0 名称 `onLocationProvider` | 已证实 | `x25+0x30` source、descriptor index、`0x100b6dd80` 调用 |
| PDF pair1 名称 `onMove` | 高置信但未完全证实 | `x25+0x38`→`0x100b6dd88`，缺完整 field-offset binding |
| PDF state-host ABI payload | 已证实 | `0x1000c1dfc..e50` |
| state host concrete 类型与 `+0x18/+48/+50/+58` 写入者 | 未证实 | 尚无 metadata/构造/write xref 链 |
| PDF/MD → Writer 入口 | 未证实 | 无 direct/closure 数据边 |

### 待验证与下一步建议

1. 对 `0x100b64720`、`0x100b64a28` 和 `0x100ab66d8` 在运行期下 `objc_msgSend` 条件断点，记录 receiver/selector/URL；这是闭合 Markdown 真正 loader 的必要证据。
2. 从导入记录 JSON 文件的 consumer 入手（以 `EbookNavigationItem` metadata `0x100ac518c`、其 `fragment` field access 为锚），定位 SwiftUI `ForEach` / reader navigation action，才可闭合 Markdown TOC UI。
3. 启动期 watch `0x100b6dd80/88` 的首次写入；解析 `ReadOnlyPDFView` 完整 field-offset vector，以证实 pair1 是否确为 `onMove`。
4. 解析 `0x1000b66e8` metadata accessor 返回的 nominal type descriptor，并对其 host allocation/initializer 做动态 backtrace；随后再讨论 `+0x18/+0x48/+0x50/+0x58` 的字段含义。
5. 对四个 Writer sync block 的调用者做运行时 backtrace；在没有 PDF/MD→这些入口的地址链之前，保持两者关联为未证实。
