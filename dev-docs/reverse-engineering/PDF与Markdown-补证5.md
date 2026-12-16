# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 5

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64，未加壳；VA=`0x100000000+fileoff`。  
> 本轮复核方式：`r2 -e bin.relocs.apply=true`、Mach-O relocation 表、原始指令及 Swift nominal/field metadata。  
> 结论分为“已证实”和“未证实”；未取得连续数据流者不以推断补足。

## 一、PDF：页面变更通知、位置回调与恢复状态

### P1. `PDFViewPageChangedNotification` 已完成严格绑定

**结论：** `ReadOnlyPDFView` 安装 PDFView 时，向 `NotificationCenter.default` 注册 `PDFViewPageChangedNotification`；observer 是 coordinator，selector 是 `changed`，object 是该 PDFView。此前缺失的 notification-name 最后一跳已由 Mach-O relocation 表闭合。

**证据：**

1. `0x1000786d8..6f8`：
   ```asm
   0x1000786d8  adrp x8, reloc.WKUserScript
   0x1000786dc  ldr  x0, [x8, 8]
   0x1000786e0  bl   objc_opt_self
   0x1000786e4  adrp x8, 0x100b64000
   0x1000786e8  ldr  x1, [x8, 0x880]
   0x1000786ec  bl   objc_msgSend
   ```
   `x0` 返回 NotificationCenter；`0x100b64880` 为 selector `defaultCenter`。

2. `0x100078710..738`：
   ```asm
   0x100078710  ldr x3, [x8, 0xb98]
   0x100078718  adrp x8, reloc.ftello      ; 0x100b1a000
   0x10007871c  ldr  x8, [x8, 0x6c0]
   0x100078720  ldr  x4, [x8]
   0x100078724  ldr  x1, [x8, 0xba0]
   0x10007872c  mov  x0, x19
   0x100078730  mov  x2, x20
   0x100078734  mov  x5, x26
   0x100078738  bl   objc_msgSend
   ```
   ARM64 ObjC ABI 下：`x0=NotificationCenter`、`x1=addObserver:selector:name:object:`、`x2=observer`、`x3=selector`、`x4=name`、`x5=object`。

3. 原 selector 字符串：
   * `0x100ab5433`：`addObserver:selector:name:object:`
   * `0x100ab4e67`：`changed`

4. `x4` 的来源为槽位 `0x100b1a6c0`。原文件字为：
   ```text
   0x100b1a6c0: 5c03000000001080  ; chained-fixup 编码
   ```
   `rabin2 -R` 的 applied-relocation 条目：
   ```text
   0x100b1a6c0  0x00b1a6c0  SET_64  6  PDFViewPageChangedNotification
   ```
   因此 `0x100078720: ldr x4,[x8]` 的运行时值明确是外部符号 **`PDFViewPageChangedNotification`**，不再只是“同路径附近的强交叉证据”。

5. object：
   ```asm
   0x100078734  mov x5, x26
   ```
   同函数较早部分将创建和配置完成的 PDFView 保存于 `x26`；因此通知仅监听该 PDFView，而非全局 object=nil 监听。

**闭合调用链：**

```text
PDFViewPageChangedNotification
  → NotificationCenter addObserver(coordinator, changed:, name, pdfView)
  → Coordinator.changed:
  → 0x1000c2308
  → 0x100078a44
```

---

### P2. `changed:` 进入的 closure 不是 Writer 调用；它首先执行“可选文本选中状态检查”，然后才调用另一个保存的 Swift closure

**结论：** `0x100078a44` 接收 notification 回调后，并不直接计算页码、进度或写入磁盘。它从弱引用取 coordinator/object，检查一个字节状态等于 1，然后读取 PDFView 的 `currentSelection` 与 selection 的 `string`；当 selection 字符串为空或没有 selection 时，才加载并间接调用捕获闭包。该闭包的 final target 仍不可从静态二进制唯一归属到 `EbookReaderView.onProgressChange` 或 `ReaderProgressWriter`。

**证据：**

1. callback bridge：
   ```asm
   0x1000c2308  ldp x0, x1, [x20, 0x10]
   0x1000c230c  b   0x100078a44
   ```
   `x20+0x10` 的两个 machine words 被作为 `0x100078a44(x0,x1)` 的上下文/参数对。

2. 弱对象读取：
   ```asm
   0x100078a60  add x0, x0, 0x10
   0x100078a70  bl  swift_beginAccess
   0x100078a74  add x0, x19, 0x10
   0x100078a78  bl  swift_unknownObjectWeakLoadStrong
   0x100078a7c  cbz x0, 0x100078b64
   ```
   closure/context 的 `+0x10` 是一个 Swift weak object slot。

3. 条件状态读取：
   ```asm
   0x100078a84  adrp x8, 0x100b6d000
   0x100078a88  ldr  x8, [x8, 0xd50]
   0x100078a8c  ldrb w8, [x0, x8]
   0x100078a90  cmp  w8, 1
   0x100078a94  b.ne 0x100078b60
   ```
   这是运行时 field-offset global 所指字段的单字节判定；该 global 未能静态解名，不能把它称作某特定 Swift 字段。

4. PDF selection 检查：
   ```asm
   0x100078ab8  ldr x1, [x8, 0xb30]   ; currentSelection
   0x100078ac0  mov x21, x0
   0x100078ac4  bl  objc_msgSend

   0x100078adc  ldr x1, [x8, 0xb38]   ; string
   0x100078ae4  mov x0, x20
   0x100078ae8  bl  objc_msgSend
   ```
   selector 原文：
   * `0x100ab62b8`：`currentSelection`
   * `0x100ab9145`：`string`

5. 空字符串才落到 closure 分支：
   ```asm
   0x100078b1c  ubfx x8, x22, 0x38, 4
   0x100078b20  and  x9, x20, 0xffffffffffff
   0x100078b24  tst  x22, 0x2000000000000000
   0x100078b28  csel x8, x9, x8, eq
   0x100078b2c  cbnz x8, 0x100078b60
   ```
   非空 Swift String 会直接退出；无 selection 或空 selection 才继续。

6. closure pair 的读取和调用：
   ```asm
   0x100078b30  adrp x8, 0x100b6d000
   0x100078b34  ldr  x8, [x8, 0xd80]
   0x100078b38  add  x8, x19, x8
   0x100078b3c  ldr  x21, [x8]       ; function pointer
   0x100078b44  ldr  x20, [x8, 8]    ; closure context
   0x100078b48  mov  x0, x20
   0x100078b4c  bl   swift_retain
   0x100078b50  blr  x21
   ```
   此 `blr x21` 没有 direct target；`x21` 从运行时 field-offset 所定位的对象成员取得。因此仅凭这一段不能将 target 命名为 `onMove`、`onProgressChange` 或 Writer 方法。

**严格结论：**  
已证实“页面变更 notification 触发 coordinator callback，且未选中文本时会调用一个保存的 Swift closure”。  
**未证实**“该 closure 就是 `ReadOnlyPDFView.onMove`”以及“该 closure 最终写入 `ReaderProgressWriter`”。

---

### P3. `ReadOnlyPDFView` 的 `onLocationProvider` 与 `onMove` 确有不同闭包装配入口；但其 metadata field-offset 不能仅由字段序号直推实例偏移

**结论：** PDF representable 初始化期间至少装配了两个独立的 weak-capture closure wrapper，并分别生成/调用两个 closure thunk：一个最终进入 `0x1000787f0` 的位置计算路径，另一个经 `0x1000c2308 → 0x100078a44` 的 notification 路径。`ReadOnlyPDFView` metadata 明确含 `onLocationProvider` 和 `onMove`，但 field descriptor 不包含固定实例字节偏移，故不能以字段列表第 N 项直接将 `0x100b6d000+0xd50/+0xd80` 定名。

**证据：**

1. metadata：
   ```text
   ReadOnlyPDFView metadata:   0x100ac5244
   descriptor:                 0x1009d7e34
   field descriptor:           0x100aa2d14
   fields:
   document, viewportSize, location, navigationID, searchTarget,
   onLocationProvider, background, nightMode, onToggleControls,
   onReady, onEndAttempt, onMove
   ```

2. 第一个弱引用 wrapper：
   ```asm
   0x100078610  adrp x0, 0x100b21000
   0x100078614  add  x0, x0, 0xfc8
   0x100078620  bl   swift_allocObject
   0x100078628..648
                 Coordinator getter
                 → swift_unknownObjectWeakInit
   ```

3. 第二个弱引用 wrapper：
   ```asm
   0x100078650  adrp x0, 0x100b21000
   0x100078654  add  x0, x0, 0xff0
   0x100078660  bl   swift_allocObject
   0x100078668..670
                 add x0,x0,#0x10
                 → swift_unknownObjectWeakInit
   ```

4. 二者被成对写入第三个 closure context：
   ```asm
   0x100078678  adrp x0, 0x100b22000
   0x10007867c  add  x0, x0, 0x90
   0x100078688  bl   swift_allocObject
   0x100078690  stp  x19, x20, [x0, 0x10]
   ```

5. 位置计算 thunk：
   ```asm
   0x1000c2310  mov x0, x20
   0x1000c2314  b   0x1000787f0
   ```
   `0x1000787f0` 会从 PDFView 读取 visible bounds，调用 `convertPoint:toPage:` 和 document 的 `indexForPage:`；这是前轮已闭合的“可见位置→页/点”计算。

6. notification thunk：
   ```asm
   0x1000c2308  ldp x0, x1, [x20, 0x10]
   0x1000c230c  b   0x100078a44
   ```

**边界：**  
Swift field descriptor 的 record 只提供字段名及 mangled type reference；真正 instance layout 会受 resilient layout、generic context、property wrapper 和运行时 field-offset global 影响。没有由 descriptor 直接得到 `onMove` / `onLocationProvider` 的 concrete offset，不能以“字段第 12 项”强行命名 `0xd50` 或 `0xd80` 所引用成员。

---

### P4. PDF 恢复对象：已确定三项消费语义；其分配/写入者未找到

**结论：** 传给 `0x100079f68` 的恢复状态对象中，`+0x18` 是给 `PDFDocument pageAtIndex:` 的整数页索引；`+0x48/+0x50` 是 `PDFDestination initWithPage:atPoint:` 使用的两个 Double 坐标；`+0x58 bit0` 决定走 `goToPage:` 还是坐标 destination 跳转。它们是恢复执行层字段，尚未能反查到它们的构造/写入者，更未能与 `Book.progress`、`Book.readingOffset` 或 `StoredBookModel._readingOffset` 建立赋值链。

**证据：**

1. 页索引：
   ```asm
   0x10007a020  ldr x25, [x22, 0x18]
   0x10007a024  ... selector pageAtIndex:
   0x10007a030  mov x2, x25
   0x10007a034  bl  objc_msgSend
   ```
   说明 `x22+0x18` 以 ObjC NSInteger/64-bit index 传给 `PDFDocument pageAtIndex:`。

2. 跳转标志：
   ```asm
   0x10007a0a8  ldrb w8, [x22, 0x58]
   0x10007a0ac  tbz  w8, 0, 0x10007a224
   ```
   bit0=1 的分支：
   ```asm
   0x10007a0b0..0c0
   x0=PDFView, x1=goToPage:, x2=pageAtIndex 返回的 PDFPage
   ```

3. 坐标分支：
   ```asm
   0x10007a224  ldp d9, d8, [x22, 0x48]
   0x10007a234..248
                 x2=PDFPage, d0=d9, d1=d8
                 initWithPage:atPoint:
   0x10007a250..260
                 PDFView goToDestination:
   ```

4. `Book` 与 stored model 确实拥有持久化候选字段，但尚无本函数的赋值边：
   ```text
   Book descriptor 0x1009d8f2c / fieldmd 0x100aa4f58:
   progress, ..., readingOffset, ...
   StoredBookModel descriptor 0x1009d8d1c / fieldmd 0x100aa4d1c:
   _progress, ..., _readingOffset, ...
   ```

**未证实：**
* 恢复状态对象的类型名、分配地址、初始化函数；
* `+0x18/+0x48/+0x50/+0x58` 是否从 Book、journal 或别的内存会话对象读取；
* `wholePage` 标志的产品层名称；
* PDF page/point 是否被持久化到 Book/Journaling。

---

## 二、PDF：进度链闭合状态与可实现边界

### P5. PDF 可见位置采样与 PDF 页面变更回调是两条独立边；二者尚未证明由同一 closure 合流

**已证实的边：**

```text
A. 页面通知：
PDFViewPageChangedNotification
 → NotificationCenter.addObserver
 → changed:
 → 0x1000c2308
 → 0x100078a44
 → 条件性 blr x21

B. 位置采样：
位置相关 closure thunk
 → 0x1000c2314
 → 0x1000787f0
 → PDFView bounds/current page context
 → convertPoint:toPage:
 → PDFDocument indexForPage:
```

**关键证据：**

* notification bridge：`0x1000c2308..0c`
* location bridge：`0x1000c2310..14`
* 页面变更 observer 注册：`0x100078710..738`
* 可见位置→页/坐标采样：`0x1000787f0..a40`

**未证实的合流边：**

```text
0x1000787f0 结果
 → ReadOnlyPDFView.onMove
 → EbookReaderView.onProgressChange
 → ReaderProgressWriter
 → Book.progress / Book.readingOffset / Journal
```

原因是：
1. `0x1000787f0` 的 caller closure target 可见，但其上游 Swift field 没有可靠 concrete offset/name；
2. `0x100078a44` 的 `blr x21` 为 runtime-loaded indirect closure；
3. 未见 `0x1000787f0` 或 `0x100078a44` 直接 `bl 0x1001bbbe8`（`ReaderProgressWriter` metadata accessor）；
4. 未获得 Writer 实例方法/queue submission 的可辨识 call edge；
5. 没有 Book `_progress/_readingOffset` store 与该 PDF 地址簇连续相接。

### PDF 可直接实现的已证实局部逻辑

```swift
func restorePDF(pdfView: PDFView,
                restoredPageIndex: Int,
                restoredPoint: CGPoint,
                wholePage: Bool) {
    guard let page = pdfView.document?.page(at: restoredPageIndex) else { return }

    if wholePage {
        pdfView.go(to: page)
    } else {
        pdfView.go(to: PDFDestination(page: page, at: restoredPoint))
    }
}
```

对应：
* `pageAtIndex:`：`0x10007a020..40`
* `goToPage:`：`0x10007a0a8..c0`
* `initWithPage:atPoint:` / `goToDestination:`：`0x10007a224..260`

**不能宣称字节兼容的部分：** 恢复结构类型、序列化格式、来源字段、是否落盘、写入时机和节流策略。

---

## 三、Markdown：三段接合重新核验

### M1. Markdown renderer 只闭合到 JavaScriptCore `evaluateScript:`，不是 WKWebView load/evaluate bridge

**结论：** Markdown renderer 常量 `renderReadOnlyMarkdown(source)` 被实际桥接成 NSString，作为 `evaluateScript:` 的参数执行。该调用是 JavaScriptCore API，不是 `WKWebView evaluateJavaScript:completionHandler:`。

**证据：**

```asm
0x100023668..67c
  ADRP/ADD 物化 0x1009a99a0
  SUB #0x20（Swift String storage header）
  bridge 为 NSString

0x100023684  ldr x1, [x22, #0x628]  ; evaluateScript:
0x100023688  mov x0, x26
0x10002368c  mov x2, x19
0x100023690  bl  objc_msgSend
```

renderer 源常量：
```text
0x1009a99a0: renderReadOnlyMarkdown(source)
```

已知输出语义：
```javascript
{ body, headings }
```

heading 项：
```javascript
{
  title,
  path: "document.html",
  fragment: "jingye-heading-" + index,
  depth: token.depth - 1
}
```

模板常量同样被该 JSContext 路径物化：
```asm
0x100023a98..aa0  ADRP+ADD → 0x1009a9de0
```

**未证实：**
* renderer 返回对象是否/如何转换为 Swift；
* `body` 是否拼进 `0x1009a9de0` HTML 模板；
* 输出是否送到任何 WKWebView；
* Markdown 专属 Swift 宿主类型。

---

### M2. WKWebView `loadHTMLString:baseURL:` 与 `evaluateJavaScript:completionHandler:` 的 selector 仍只有存在证据，未闭合到 Markdown renderer 输出

**已证实 selector 原文：**

| selector | 原文地址 |
|---|---:|
| `loadHTMLString:baseURL:` | `0x100ab73cb` |
| `loadFileURL:allowingReadAccessToURL:` | `0x100ab73a6` |
| `evaluateJavaScript:completionHandler:` | `0x100ab66d8` |
| `userContentController:didReceiveScriptMessage:` | `0x100ab99bd` |

**已证实的 Web 脚本配置任务：**

```asm
0x10008146c..484  物化 0x1009ab9b0 并 append
0x1000814a8..4c0  物化 0x1009acbe0 并 append
0x1000818f8..91c  调用 WKWebView.WebKit... 导入包装/初始化入口
```

其中：
* `0x1009ab9b0`：fragment 定位脚本；
* `0x1009acbe0`：scroll fraction 采样脚本。

但该任务附近具有 `EPUBSelectableWebView` 相关锚点，不能以共享 Web 脚本或 WKWebView 初始化本身认定为 Markdown 路径。

**未证实：**
* `0x1009a9de0` HTML 模板作为 `loadHTMLString:baseURL:` 的 `x2` 实参；
* `renderReadOnlyMarkdown` 返回的 `body` 到该实参的数据流；
* receiver 是何种 Markdown-only WebView；
* baseURL 的实参；
* 调用 LR 和 Markdown HTML 的正文 hash。

因此不能声称“Markdown 已通过 `loadHTMLString` 加载到 WKWebView”。

---

### M3. `userContentController:didReceiveScriptMessage:` 没有静态 receiver/实现边，不能据此构成 Markdown 回传证据

**事实：**
```text
0x100ab99bd: userContentController:didReceiveScriptMessage:
```
该 Objective-C selector 在二进制中存在。

**未证实：**
* 哪个类实现此 selector；
* 哪个 `WKUserContentController` 配置了该 handler；
* message name；
* `WKScriptMessage.body` 的运行时类型或 JSON shape；
* handler 与 Markdown renderer、scroll fraction、heading TOC 的连接；
* handler 后是否调用 `ReaderProgressWriter`。

因此“scroll fraction JS → WKScriptMessage → Swift → 保存进度”尚无指令级调用链。

---

## 四、Markdown TOC/进度与后续取证计划

### M4. 可确认的算法素材，不等于 Swift UI 或持久化链

**fragment 定位脚本，常量 `0x1009ab9b0`：**
```javascript
const target = document.getElementById(targetFragment)
            || document.getElementsByName(targetFragment)[0];
if (target) {
  scrollTo(0, target.getBoundingClientRect().top + scrollY);
}
```

**scroll fraction 脚本，常量 `0x1009acbe0`：**
```javascript
const distance = Math.max(
  document.documentElement.scrollHeight - innerHeight, 0
);
return distance > 0
  ? Math.max(0, Math.min(scrollY / distance, 1))
  : 0;
```

**Markdown heading 数据，renderer `0x1009a99a0`：**
```javascript
{ title, path: "document.html", fragment, depth }
```

这些说明二进制确有：
1. 可用于 heading/fragment 的数据形态；
2. 可用于滚动位置归一化的公式；
3. 实际被 Web 脚本配置路径 append 的 fragment/fraction 脚本。

**但未证实：**
```text
headings JSON
 → Swift decode/model
 → TOC List/UI
 → 用户点击
 → fragment JS 参数 targetFragment
 → evaluateJavaScript
```

也未证实：
```text
scroll fraction JS result
 → Swift callback / WKScriptMessage.body
 → EbookReaderView.onProgressChange
 → ReaderProgressWriter
 → Book.progress / Book.readingOffset
```

### 已确认宿主边界

`EbookReaderView` 是可从 metadata 确认的阅读主视图，而非 Markdown 专属类型：

```text
metadata:  0x100ac5230
descriptor:0x1009d7d74
fieldmd:   0x100aa3018
```

其中字段名明确包括：

```text
book, onProgressChange, ...,
_pageCount, _pdfDocument, _saveTask, ...,
_pdfLocationProvider, ...,
_continuousWebSession, ...
```

这只能说明同一主阅读视图容纳 PDF、Web/EPUB 连续 session 和进度回调相关状态。  
`types.json` / `meta_all.json` / `fieldmd.txt` 未发现 `MarkdownReaderView` nominal type；不得虚构 Markdown 专属宿主名。

---

## 本轮闭合清单

| 项目 | 结论 | 关键证据 |
|---|---|---|
| PDF notification name | **已闭合**为 `PDFViewPageChangedNotification` | relocation `0x100b1a6c0 SET_64 PDFViewPageChangedNotification`；使用点 `0x100078718..738` |
| PDF observer/selector/object | **已闭合** | `addObserver:selector:name:object:`；`changed`；`x5=x26` |
| notification→callback | **已闭合** | `0x1000c2308..0c → 0x100078a44` |
| callback 的 selection gating | **已闭合** | `currentSelection` / `string`，`0x100078ab8..b2c` |
| callback 内 indirect closure | **已闭合为存在**，目标未解 | `0x100078b30..b50` |
| `onMove`/`onLocationProvider` | **字段存在、双 closure wrapper 存在**；具体 offset 未闭合 | metadata `0x100aa2d14`；`0x100078610..690` |
| PDF 恢复页/点/whole-page 标志 | **消费语义已闭合** | `+0x18`、`+0x48/+0x50`、`+0x58 bit0` |
| 恢复状态对象来源与写入者 | **未证实** | 未找到 allocation/store/xref |
| PDF→Writer | **未证实** | 无 direct/indirect target 归属或 Book store |
| Markdown renderer→JSCore | **已闭合** | `0x100023668..690`，`evaluateScript:` |
| Markdown renderer→WK load | **未证实** | 无 `loadHTMLString` receiver/实参连续数据流 |
| Markdown message handler | **selector 存在，receiver/实现未证实** | `0x100ab99bd` |
| Markdown heading→TOC→fragment | **未证实** | 无 JSON decode/UI/click/eval 调用链 |
| Markdown fraction→写入 | **未证实** | 无 callback/message/body/writer 调用链 |

## 待验证项与下一步建议

1. **动态闭合 PDF 进度链：**对 `0x100078b50` 设 `blr` breakpoint，记录 `x21` 实际 target、`x20` context；同时 hook `ReaderProgressWriter` 分配与 queue/journal 写入口。静态二进制下该间接 target 不能可靠还原。
2. **恢复对象来源：**对 `0x100079f68` 的 `x1` 入参设 watchpoint/调用断点，反向记录其 allocation 和 `+0x18/+0x48/+0x50/+0x58` 首次写入点；这是区分页索引、坐标和持久化来源的最短路径。
3. **Markdown WebView 装载：**hook `-[WKWebView loadHTMLString:baseURL:]` 和 `-[WKWebView evaluateJavaScript:completionHandler:]`，记录 LR、HTML hash、script hash、receiver class；只有捕获 `0x1009a9de0` 相关 HTML 才能归属 Markdown。
4. **Markdown message/TOC：**hook `-[WKUserContentController addScriptMessageHandler:contentWorld:name:]`（或对应旧 API）及 `userContentController:didReceiveScriptMessage:`，记录 handler、name、`body` 类型/JSON、调用 LR；再与 heading / fraction 常量及 Writer 调用点关联。
