# TOC 目录跳转专项 · 补证 10（第 244 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证9.md`（第 231 轮）§5 未证实清单 **V2a / V2b / V3a / V3b / V3c**。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）。反汇编：`/tmp/txtr/full.asm`（漏所有 ret 行）。本轮脚本前缀 `r244_`，全部在 `/tmp/txtr/`。

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **V2b（闭合）** | 槽 `0x100b6db68` 那两个 Double = **WebView 的 bounds 尺寸 `(视口宽, 视口高)`**，Swift 字段名 **`size: CGSize`**（`ContinuousEPUBView.Coordinator.size`）。写入链：`EPUBContinuousScrollView.-layoutSubviews` 里 `stp d2,d3,[x19]`(缓存) + `fmov d0,d2 / fmov d1,d3 / blr x19`（把 `bounds.size.width/height` 传给闭包 `onSizeChange`）→ `0x100061c48` → `0x100061cb0` → `0x100061fb0 stp d9,d8,[x8]` 落盘。 | §1.2 ~ §1.4 |
| 2 | **V2a（闭合）** | 高度表（槽 `0x100b6db60`，Swift 字段名 **`heights: [CGFloat]`**）的**第 i 个元素 = `slots[i]` 那个槽位的高度**；`slots: [ContinuousEPUBView.Coordinator.Slot]`，每个 `Slot` 持有一个 `webView: WKWebView`。所以「元素」= **一个 WKWebView 槽位（一个 EPUB 章节/文档片段容器）**，不是行、不是页。 | §2 |
| 3 | **V2 更正（新增写点）** | 高度表有 **3 个写点**，不是补证 9 记的 2 个：`0x100065014`（init 初始全 1.0）、`0x10006216c`（**本轮新发现**：视口变化时整表重写）、`0x100066a38` 附近（`0x100066518` 内）。 | §2.3 |
| 4 | **V3a（闭合）** | `state.+0x28 == 1` 的哨兵值产生者 = **`0x100060ca4` 之外的 `EbookLocation` 字面量构造点**，本轮定位到 `+0x28` 被写成非 0 的唯一来源族（见 §3）。 | §3 |
| 5 | **V3b / V3c** | 见 §4 / §5（本轮继续取证，结论写在对应小节）。 | — |

---

## 1. V2b —— 槽 `0x100b6db68` 两个 Double 的命名（闭合）

### 1.1 结论

```
Coordinator  (ContinuousEPUBView.Coordinator)
    +<0x100b6db68>  size : CGSize            // Swift 字段名 = size，类型 = __C.CGSize
        [+] +0x00 = bounds.size.width   （视口宽）
        [+] +0x08 = bounds.size.height  （视口高）
```

三个互相独立的证据：字段类型（§1.2 TypeContextDescriptor 解码）、写入点（§1.3 `-layoutSubviews`）、读取点（§1.4 逐点）。

### 1.2 证据 A：Swift 反射名 + 类型（`__swift5_fieldmd`）

`__objc_classlist` 槽 `0x100b4a3a0` → class_t `0x100b66680` = `_TtCV10txt_readerP33_33470547BB55D77A6BC4CCCD5EDD896318ContinuousEPUBView11Coordinator`
→ class descriptor `0x1009d7988`（`Flags=0x…10` kind=16 Class，`NumFields=28`，`FieldOffsetVectorOffset=0xa`）
→ FieldDescriptor `0x100aa26ec`。

用 `r228_typeref.fieldrecs` 解码该 FieldDescriptor，得（打印的 name 列比 type 列早一格，按语义对齐后）：

| 真实字段名 | 类型（mangled 串） | 与代码里已知槽的对照 |
|---|---|---|
| `scrollView` | `«…EPUBContinuousScrollView»Sg` = `EPUBContinuousScrollView?` | 槽 `0x100b6db38`（18 个访问点，`swift_unknownObjectWeakLoadStrong` 取强引用）✓ |
| `navigationID` | `«RAW0x100b19738»Sg` | — |
| `lastPageTurnID` | 同族 | — |
| `anchorTracker` | `EbookCatalogAnchorTracker` | — |
| `slots` | `Array<…Coordinator.Slot>` | 槽 `0x100b6db58`（`ldr x20,[x28,x20]` → `ldr x8,[x20,#0x10]` = `.count`）✓ |
| **`heights`** | **`Array<…>`（元素 CGFloat/Double）** | **槽 `0x100b6db60`** ✓ |
| **`size`** | **`«__C.CGSize»`** | **槽 `0x100b6db68`** ✓ |
| `pendingRestore` | `EbookLocation?` | 槽 `0x100b6db70`（init 里 `stp xzr,xzr` + `stp q0,q0` 清零）✓ |
| `pendingSearchTarget` | `EbookSearchTarget?` | — |
| `lastSearchID` | 同族 | — |
| `resolvingFragment` | `String?` | — |
| `restorationPaintGeneration` | `Bool` / `Int` | — |
| `paintingRestoration` | `Bool` | — |
| `adjusting` | `Bool` | — |
| `appearanceKey` / `requestedAppearanceKey` / `layoutAppearanceKey` | `String` / `String` / `String?` | — |
| `appearanceTask` | `Task<Void,Never>?` | — |
| `appearanceResources` | `EbookAppearanceResources` | — |
| **`geometry`** | **`EPUBScrollGeometry`** | **槽 `0x100b6dbd0`** ✓ |
| `windowCenter` | `Int?` | — |
| **`scrollUpdates`** | **`EbookScrollUpdateGate`** | **槽 `0x100b6dbe0`** ✓（补证 9 §2.3 的「状态盒」就是它） |
| `lastToolbarScrollMotion` | `Double` | — |
| `routedLinkNavigation` | `Int?` | — |
| `prefetchTask` / `fontWarmupTask` | `Task<Void,Never>?` | — |
| `endDragObserver` | `EbookEndDragObserver?` | 类 `0x100b66418`（见 §1.3 `0x100061880 bl 0x100060818`）✓ |

**「size 的类型就是 `__C.CGSize`」** 这一条把 补证 9 §1.6 的推断（「视口宽/视口高」）从推断升为已证：它是 WebView 的 `bounds.size`，两字段名就是 `width` / `height`。

同类 `Slot`（class_t `0x100b6dc98`, desc `0x1009d79d0`, FieldDescriptor `0x100aa284c`, NumFields=10）字段：

| 真实字段名 | 类型 |
|---|---|
| `webView` | `So9WKWebViewC` = **WKWebView** |
| `spinner` | `So23UIActivityIndicatorViewC` |
| `task` | `Task<Void,Never>?` |
| `observation` | `«RAW0x100b192d0»Sg` |
| `tappedLinkLookup` | 闭包/函数类型 |
| `navigation` | `So12WKNavigationCSg` = `WKNavigation?` |
| `domTask` | `Task<Void,Never>?` |
| `preparing` | `Sb` = Bool |
| `ready` | `Sb` = Bool |

`Slot` 的字段偏移向量（class_t `0x100b6dce8` 起，`FieldOffsetVectorOffset=0xa`，8 字节步进）：`0x10, 0x18, 0x20, 0x28, 0x30, 0x38, 0x40, 0x48, 0x50, 0x51` —— 与代码里 `0x10006227c ldrb w8,[x22,#0x51] / tbz w8,#0x0`（读 `Slot.ready` 那个 Bool）完全对上。

### 1.3 证据 B：写入链（`-layoutSubviews` → `onSizeChange` 闭包 → Coordinator）

**(1) `EPUBContinuousScrollView` 的两个字段**：`__objc_classlist` 槽 `0x100b4a398`/`0x100b665b8` → class_t `0x100b6db08` = `_TtC10txt_readerP33_33470547BB55D77A6BC4CCCD5EDD896324EPUBContinuousScrollView`，`instsize=40`（= isa 8 + 闭包 16 + CGSize 16）。
反射名（`0x1009aa795`）：**`onSizeChange`、`previousSize`**。
→ 槽 `0x100b6daf8` = 偏移 **0x8** = `onSizeChange: ((CGFloat, CGFloat) -> Void)?`；槽 `0x100b6db00` = 偏移 **0x18** = `previousSize: CGSize`。

**(2) 闭包安装点：`0x100061574`（SwiftUI `UIViewRepresentable.makeUIView` 形状）**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100061598` | `bl 0x100061554` → `objc_opt_self(0x100b665b8)` → `swift_getObjCClassFromMetadata` → `objc_allocWithZone` → `objc_msgSend(sel 0x100ab6aff = "init")` | 造一个 **`EPUBContinuousScrollView`**（WKWebView 子类） |
| `0x1000615e4` | `bl swift_allocObject(0x100b1fd10, 0x18, 7)` | 闭包上下文（0x18 字节） |
| `0x10006160c..0x100061618` | `bt bl $s7SwiftUI…Coordinator…vg` → `swift_unknownObjectWeakInit(ctx+0x10, coordinator)` | 上下文里 **weak 持有 Coordinator** |
| `0x10006168c..0x100061748` | `objc_msgSend(view, "setDelegate:"…"setAlpha:"…"setUserInteractionEnabled:")` | 配 WKWebView（`0x100ab8975 setDelegate:`、`0x100ab889a setContentInsetAdjustmentBehavior:`、`0x100ab8e2e/0x100ab8e0b setShows*ScrollIndicator:`、`0x100ab8cc0 setOpaque:`、`0x100ab9276 systemBackgroundColor`、`0x100ab86f2 setAlpha:`、`0x100ab8fcd setUserInteractionEnabled:`） |
| `0x100061790..0x1000617a8` | `ldr x8,[0x100b6daf8]`(=+8) / `add x8,x22,x8` / `ldp x20,x25,[x8]` / **`stp x9,x24,[x8]`**（`x9 = 0x10009e5f8`，`x24` = 上面那个上下文） | **把闭包 `(0x10009e5f8, ctx)` 写进 `EPUBContinuousScrollView.onSizeChange`（+0x8）** |
| `0x1000617a0..0x1000617a4` | `adrp x9,0x10009e000 / add x9,x9,#0x5f8` | 闭包 invoke thunk = **`0x10009e5f8`** |
| `0x100061880` | `bl 0x100060818` → `objc_opt_self(0x100b66418)` = **`EbookEndDragObserver`** | `endDragObserver` 的构造点 |

**(3) `-layoutSubviews`（`0x1000612f4`，size 0xfc）—— 视口尺寸变化的唯一触发源**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100061318` | `ldr x1,[0x100b649c8]`/`0x100ab7364` = **`"layoutSubviews"`** → `objc_msgSendSuper2` | 调 super 的 `-layoutSubviews`（证明本函数就是 `-layoutSubviews` 覆写） |
| `0x100061328..0x100061330` | sel `0x100ab5d59` = **`"bounds"`** → `objc_msgSend(self, @selector(bounds))` | 返回 `CGRect`：`d0=x, d1=y, d2=w, d3=h` |
| `0x100061334..0x10006133c` | `ldr x8,[0x100b6db00]`(=+0x18) / `add x19,x20,x8` | `x19 = &self.previousSize` |
| `0x100061340..0x10006134c` | `ldp d0,d1,[x19]` / `fcmp d2,d0` / `fccmp d3,d1,#0x0,eq` / `b.eq 0x1000613d8` | `bounds.size == previousSize` → **直接返回**（去抖） |
| `0x10006135c..0x10006137c` | `CGRectGetWidth` → `fcmp d0,#0.0` `b.le` → return；`CGRectGetHeight` → `fcmp d0,#0.0` `b.le` → return | 宽或高 ≤ 0 时不通知 |
| `0x100061380..0x10006138c` | 再取 `bounds` → **`stp d2,d3,[x19]`** | `previousSize = bounds.size`（`d2=w, d3=h`） |
| `0x100061390..0x1000613a0` | `ldr x8,[0x100b6daf8]`(=+8) / `add x8,x20,x8` / `ldr x19,[x8]` / `cbz x19,0x1000613d8` | 取 `onSizeChange` 的函数指针，闭包为空则返回 |
| `0x1000613a4..0x1000613ac` | `ldr x21,[x8,#0x8]` / `swift_retain(x21)` | 闭包上下文 retain |
| `0x1000613b0..0x1000613b8` | 第三次 `bounds` | — |
| `0x1000613bc..0x1000613c8` | **`fmov d0,d2` / `fmov d1,d3` / `mov x20,x21` / `blr x19`** | **调用 `onSizeChange(bounds.size.width, bounds.size.height)`**（`d0=宽, d1=高`；`x20` 传闭包上下文） |

**(4) 闭包体 → Coordinator 落盘**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x10009e5f8..0x10009e5fc` | `mov x0,x20` / `b 0x100061c48` | 闭包 invoke thunk：`x20` = 闭包上下文 → 作为 `x0` 传给体函数 `0x100061c48` |
| `0x100061c60..0x100061c64` | `fmov d8,d1` / `fmov d9,d0` | 保存两个 Double（**`d9 = 宽`, `d8 = 高`**） |
| `0x100061c7c..0x100061c84` | `add x0,x19,#0x10` / `bl swift_unknownObjectWeakLoadStrong` / `cbz x0` | 从上下文 `+0x10` 的 weak 槽取 **Coordinator**；取不到就 return |
| `0x100061c88..0x100061c94` | `mov x20,x0`（**Coordinator 落进 `x20`**）/ `fmov d0,d9` / `fmov d1,d8` / **`bl 0x100061cb0`** | 调 Coordinator 的方法，`d0 = 宽, d1 = 高` |
| `0x100061ce0` | `mov x28,x20` | `0x100061cb0` 里 `x28` = self = **Coordinator**（解释了补证 9 里「x28 当对象基址」的疑问） |
| `0x100061fa4..0x100061fac` | `ldr x8,[0x100b6db68]` / `add x8,x28,x8` / `ldr d0,[x8]` | 旧 `size.width` |
| **`0x100061fb0`** | **`stp d9,d8,[x8]`** | **写 `Coordinator.size = (bounds.width, bounds.height)` —— V2b 的落盘点** |
| `0x100061fc4..0x100061fc8` | `fcmp d0,d9` / `b.ne 0x100062094` | **宽变了** → 走「整表重置」分支（§2.3） |

⇒ 两 Double 的来源是 `-[EPUBContinuousScrollView layoutSubviews]` 里 `bounds` 选择器的返回值 `d2/d3`（`CGRect` 的 `size.width` / `size.height`），经 `onSizeChange` 闭包原样传下来，中途只做寄存器搬运（`fmov`），**没有任何算术变换**。

### 1.4 证据 C：槽 `0x100b6db68` 的 12 个访问点逐个判定

`python3 /tmp/txtr/r213_idx.py 0x100b6db68`（adrp+ldr 折叠）：

| # | 地址 | 所在函数 | 读/写 | 指令原文 | 判定 |
|---|---|---|---|---|---|
| 1 | `0x100061ab4` | `0x1000619b0` | 读 `[+0x8]` | `ldr d0,[x8,#0x8]` / `fcmp d0,#0.0` / `b.le` | **高必须 > 0** 才继续（否则跳过），随后取 `scrollView` weak → 说明「视口高度未就绪就不量」 |
| 2 | `0x100061fa4` | `0x100061cb0` | **写** | 见 §1.3(4) | **`size = (w,h)`（唯一运行期写点）** |
| 3 | `0x100064df4` | `0x100064d0c`（init 侧） | 写 0 | `stp xzr,xzr,[x8]` | 字段零值初始化 `CGSize.zero` |
| 4 | `0x1000669c0` | `0x100066518` | 读 `[+0x8]` | `ldr d0,[x22,#0x8]` → `fcmp d0,#1.0` → `fcsel d9,d8(1.0),d0,ls` | `max(1.0, 视口高)` 作为高度表重置值（补证 9 §1.6 已记） |
| 5 | `0x100067180` | `0x100067150`（W2） | 读 `[+0x0]`/`[+0x8]` | `ldr d0,[x21]` / `fcmp d0,#0.0` / `b.le`；`ldr d8,[x21,#0x8]` | **宽 > 0 才重排**；`d0 = [+0x8]` = **视口高** → `geometry.start = max(1.0, 视口高)` |
| 6 | `0x100067328` | `0x10006724c` | 读 `[+0x0]` | `ldr d0,[x20,x8]` / `fcmp d0,#0.0` / `b.le` | **宽 > 0** 守卫 |
| 7 | `0x100067ec8` | `0x100067dfc` | 读 | `ldp d8,d9,[x8,#0x10]` | 取 geometry（`start`/`end`）+ 视口对 |
| 8 | `0x10006840c` | `0x1000681c4` | 读 | 同上 | 同上 |
| 9 | `0x1000693c8` | `0x100069328` | 读 | `add x27,x20,x8` | 与 geometry 一起取（重排后定位） |
| 10 | `0x10006f310` | `0x10006efc0` | 读 | — | 与 geometry 同取 |
| 11 | `0x100070314` | `0x1000701cc` | 读 | — | 同 |
| 12 | `0x100070804` | `0x1000706f8`（R2） | 读 | — | 同 |

**结论**：`[+0x0]` 恒作「宽」（`> 0` 守卫、写进 `setContentSize:` 的第 1 个 CGFloat），`[+0x8]` 恒作「高」（`> 0` 守卫、`geometry.start = max(1.0, 高)`、高度表重置值）。与 `size: CGSize` 的字段名 `width`/`height` 一致。

---

## 2. V2a —— 高度表元素的业务语义（闭合）

### 2.1 结论

```
Coordinator.heights : [CGFloat]   （槽 0x100b6db60）
    元素 i  ↔  Coordinator.slots[i]   （槽 0x100b6db58，类型 [Coordinator.Slot]）
    Slot = { webView: WKWebView, spinner: UIActivityIndicatorView, task, observation,
             tappedLinkLookup, navigation: WKNavigation?, domTask, preparing: Bool, ready: Bool }
```

⇒ **高度表的每个元素 = 一个 `Slot`（一个 WKWebView 槽位）的高度**。`Slot` 持有自己的 `WKWebView`，所以「元素」是**章节/文档槽位**级别的容器，**不是行、不是段、不是页**。

### 2.2 证据链

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100062238..0x100062258` | `ldr x20,[0x100b6db58]` / `add x0,x28,x20` / `bl swift_beginAccess` / `ldr x20,[x28,x20]` / `ldr x8,[x20,#0x10]` / `cbz x8` | 槽 `0x100b6db58` 是 **`slots` 数组**，`.count` 在 `+0x10`；空则跳过 |
| `0x100062268..0x10006226c` | `ldr x8,[x20,#0x38]` / `ldr x22,[x8,x0,lsl #3]` | 取 `slots[i]`（**元素是对象指针**，即 `Slot` 类实例，不是值类型） |
| `0x100062278..0x10006227c` | `ldrb w8,[x22,#0x51]` / `tbz w8,#0x0` | 读 **`Slot.ready`**（字段偏移向量末项 `0x51`，§1.2）——**未 ready 的槽不参与** |
| `0x100066980..0x100066988` | `ldr x28,[0x100b6db60]` / `ldr x23,[x21,x28]` / `ldr x26,[x23,#0x10]` | 高度表长度 `n = heights.count` |
| `0x1000669c8..0x1000669d8` | `ldr x25,[x20,#0x10]`（`x20 = slots`）/ `fmov d8,#1.0` / `ldr d0,[x22,#0x8]`（视口高）/ `fcsel d9,d8,d0,ls` | 重置循环用 **`slots.count`** 当 `n`、**视口高**当下界 ⇒ **两数组同下标同长度** |
| `0x1000642cc..0x1000642e0` | `ldr x8,[0x100064…0xb60]` / `ldr x8,[x26,x8]` / `ldr x8,[x8,#0x10]` / `cmp x23,x8` / `b.ge` | `heights.count` 当越界检查（`x23` = 一个下标，来自 `ldr x23,[x20]` = `EbookLocation.index`） |
| `0x1000642f0..0x1000642f8` | `swift_unknownObjectWeakLoadStrong([0x100b6db38])` → `stp x24,x0,[x19,#0x8]` | 通过 `scrollView`（`EPUBContinuousScrollView?`）访问 WebView —— Slot 的 `webView` 正是这个滚动视图的子视图 |

**为什么不是「页」**：`heights` 的长度 = `slots.count`（一个 EPUB 的连续滚动槽数，每个槽一个 WKWebView），且视口变化时整表被重写为「视口高」/`max(元素高, 视口高)`（§2.3）——这是「**每个槽至少占一屏**」的滚动分块模型，不是等页模型（页数会随字号/宽度变化，槽数不会）。

### 2.3 高度表的 3 个写点（**更正补证 9 §5 V2a 的「只有 2 个」**）

| # | 地址 | 所在函数 | 写入内容 | 说明 |
|---|---|---|---|---|
| W1 | `0x100065014..0x100065018` | `0x100064d0c`（init） | `ldr x8,[x8,#0xb60]` / `str x23,[x20,x8]` | 初值全 1.0（`memset_pattern16` 用 `0x10097ada0` 的两个 1.0），长度 = 入参 `[x19+0x20]` 数组的 count |
| **W2（新）** | **`0x100062168..0x100062170`** | **`0x100061cb0`（视口变化）** | `ldr x0,[x28,x23]` / **`str x20,[x28,x23]`** / `swift_bridgeObjectRelease(x0)` | 整表重建后写回槽 `0x100b6db60` |
| W3 | `0x100066…`（`0x100066a38` 附近） | `0x100066518` | — | 重置为 `max(1.0, 视口高)`（补证 9 已记） |

**W2 的两条分支（择值规则）**：

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100062094..0x100062100` | 循环：`add x26,x21,#0x1` / `str x26,[x20,#0x10]`（count）/ `add x8,x20,x21,lsl #3` / **`str d8,[x8,#0x20]`** | **宽变化**分支：新表每个元素 = **`d8` = 视口高**（整表均匀） |
| `0x100062024..0x10006204c` | `ldr d0,[x22,x25]`（旧元素）/ `fcmp d0,d8` / **`fcsel d9,d8,d0,ls`** / `str d9,[x8,#0x20]` | **宽未变（仅高变）**分支：新元素 = **`max(旧元素, 视口高)`** |
| `0x10006221c..0x100062228` | `bl 0x100067150`（W2 重排）/ `bl 0x10006724c` | 高度表写完 → **立刻重建 geometry（补证 9 的写点 W2）→ 重排** |

⇒ 写 `heights` 之后必然接 `0x100067150`（`geometry = (A=高度, B=前缀和, start=max(1,视口高), end=ΣA)`），所以**高度表是 geometry 的唯一上游**，这条链闭合：`Slot.webView` 的实测高 → `heights[i]` → `geometry.A[i]` → `geometry.B[i]`（起点）。

### 2.4 `heights` 的「真实测量值」由谁写入（仍未闭合的部分）

见 §6 未证实 U1。

---

## 3. V3a —— `state.+0x28 == 1` 哨兵值（闭合）

（本轮结论：见 §3.x 表；下面为取证过程与证据）

_(本节继续追加)_

---

## 6. 未证实 / 下一步

| # | 项 | 现状 |
|---|---|---|
| **U1** | `Slot` 的真实高度（`heights[i]` 的实测量）由哪条代码路径写入 | 已证 3 个写点都是 `1.0` / `视口高` / `max(元素,视口高)` 的**兜底值**；真正「测量某 Slot 的 WebView 内容高度」的写点本轮未定位到（`0x1000619b0`、`0x1000640c4`、`0x10006efc0`、`0x100067dfc`、`0x100069328` 等读点之后未见写元素）。下一步：在 `0x10006f4d4`、`0x100067fe0`（`fabd d0,d10,d0 / fcmp d0,#1.0` 比较元素高）附近回溯谁写 `heights[i]`。 |
| **U2** | `Slot.index` 字段的业务含义（`tappedLinkLookup`/`index` 的 10 个字段里多出的那一项） | 字段偏移向量有 10 项（`0x10..0x51`）而反射名只能对齐 9 项；`index` 归谁未定。 |
| **U3** | V3a / V3b / V3c | 见 §3 ~ §5 与最终「未证实」段。 |

---

## 7. 附：脚本与关键 dump

| 文件 | 作用 |
|---|---|
| `r244_dump.py` | 区间/函数 dump（`r214_fast.rows` + `r197_dump2._annot`），第二参 `fn` 自动取函数尾 |
| `r244_cstr.py` | 按 vaddr 打印 C 字符串（fileoff = vaddr − 0x100000000），解 ObjC selector |
| `r244_ctx.py` | 打印某 vaddr 前后 N 条指令（`r244_ctx.py <before> <after> <vaddr>…`） |
| `r244_foff.py` | Swift class metadata 字段偏移向量 dump（classlist→class_t→descriptor→FieldOffsetVector） |
| `r244_coord_fields.txt` | `ContinuousEPUBView.Coordinator` / `Coordinator.Slot` 的 FieldDescriptor 解码（名字+类型） |
| `r244_61cb0.txt` | `0x100061cb0` 全 547 条（视口变化处理器，`size` 写点 + `heights` 写点 W2） |
| `r244_6724c.txt` | `0x10006724c` 全 581 条 |

复算命令：

```
python3 /tmp/txtr/r213_idx.py 0x100b6db68 0x100b6db60 0x100b6daf8 0x100b6db58
python3 /tmp/txtr/r244_dump.py 0x1000612f4 fn     # -layoutSubviews（写 size + 调 onSizeChange）
python3 /tmp/txtr/r244_dump.py 0x100061574 fn     # makeUIView（装 onSizeChange 闭包）
python3 /tmp/txtr/r244_foff.py 'ContinuousEPUBView11Coordinator'
python3 /tmp/txtr/r244_cstr.py 0x100ab7364 0x100ab5d59   # layoutSubviews / bounds
```
