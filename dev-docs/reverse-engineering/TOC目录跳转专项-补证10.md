# TOC 目录跳转专项 · 补证 10（第 244 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证9.md`（第 231 轮）§5 未证实清单 **V2a / V2b / V3a / V3b / V3c**。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）。反汇编：`/tmp/txtr/full.asm`（漏所有 ret 行）。本轮脚本前缀 `r244_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 244 轮（TOC 目录跳转专项 补证 10）。
- 取证时间：2026-12-18 17:52 ~ 18:45（本地）。
- 主攻：补证 9 §5 未证实清单 **V2a / V2b / V3a / V3b / V3c**（V2a 与 V2b 因同属「高度表 + 视口对」一并处理）。

## 素材与方法

| 素材 | 用法 |
|---|---|
| `/tmp/txtr/Payload/txt-reader.app/txt-reader` | 原始二进制。`r244_cstr.py` 按 vaddr 取 C 字符串（fileoff = vaddr − 0x100000000）解 ObjC selector |
| `/tmp/txtr/full.asm` | 全量反汇编（**漏 ret**）。区间 dump 走 `r214_fast.rows`（rg 加速） |
| `/tmp/txtr/r176_fstarts.json` | 函数边界（唯一可信），`r244_dump.py <va> fn` 用它取函数尾 |
| `r244_dump.py` | 区间 dump + `r197_dump2._annot` 注解（adrp/add 折叠、GOT→bind 名、bl 标签）。**注意**：`ldr x8,[x8,#0xb68] ; [0x100b6db68] rebase->0x100000000` 这类注释里的 `rebase->` 值是 chained-fixup 的编码，**运行时值是「小偏移」**（代码里 `add x8,self,x8` 直接当偏移加），不要当绝对地址读 |
| `r244_ctx.py` | 某 vaddr 前后 N 条指令 |
| `r244_foff.py` | ObjC classlist → class_t → Swift class descriptor → 字段偏移向量（`FieldOffsetVectorOffset`） |
| `r244_fmd.py` / 内联脚本 | Swift FieldDescriptor 解码（**FieldRecord 起始 = `fd + 16`**，见 §更正 C1） |
| `r213_idx.py` | adrp+add / adrp+ldr 折叠索引（查槽的访问点） |
| `r228_typeref.py` | typeref 符号引用解码（`decode()` / `ctx_info()` / `qual()`），用于字段类型还原 |

关键思路（本轮方法论增量）：**用 Swift 反射元数据（`__swift5_fieldmd` + class descriptor 的字段偏移向量 + `__cstring` 里的 reflstr 名字）直接给「槽偏移 ↔ 字段名 ↔ 类型」三方对上号**，再回到代码里核对读写点。这一招把 V2a/V2b/V3a 三项从「靠指令猜语义」变成「字段名+类型直接读出来」。

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **V2b（闭合）** | 槽 `0x100b6db68` 那两个 Double = **WebView 的 bounds 尺寸 `(视口宽, 视口高)`**，Swift 字段名 **`size: CGSize`**（`ContinuousEPUBView.Coordinator.size`）。写入链：`EPUBContinuousScrollView.-layoutSubviews` 里 `stp d2,d3,[x19]`(缓存) + `fmov d0,d2 / fmov d1,d3 / blr x19`（把 `bounds.size.width/height` 传给闭包 `onSizeChange`）→ `0x100061c48` → `0x100061cb0` → `0x100061fb0 stp d9,d8,[x8]` 落盘。 | §1.2 ~ §1.4 |
| 2 | **V2a（闭合）** | 高度表（槽 `0x100b6db60`，Swift 字段名 **`heights: [CGFloat]`**）的**第 i 个元素 = `slots[i]` 那个槽位的高度**；`slots: [ContinuousEPUBView.Coordinator.Slot]`，每个 `Slot` 持有一个 `webView: WKWebView`。所以「元素」= **一个 WKWebView 槽位（一个 EPUB 章节/文档片段容器）**，不是行、不是页。 | §2 |
| 3 | **V2 更正（新增写点）** | 高度表有 **3 个写点**，不是补证 9 记的 2 个：`0x100065014`（init 初始全 1.0）、`0x10006216c`（**本轮新发现**：视口变化时整表重写）、`0x100066a38` 附近（`0x100066518` 内）。 | §2.3 |
| 4 | **V3a（闭合）** | `+0x28` = `EbookLocation.fragment: String?` 的第二字（`_object`）；`== 1` = Swift `Optional<String>.none`。哨兵产生者 = **`0x10006438c stp xzr, x28, [x21, #0x20]`**（`x28` 由 `0x100064354 mov w28, #0x1` 置 1，`x21 = &Coordinator.scrollUpdates`）——即「把门状态复位成 fragment=nil」。 | §3.4 |
| 5 | **V3b（部分）** | 调用点 B 的 Double 来自一个 **`Any` 存在容器**（`0x100082468 bl 0x100029b14` 32 字节存在容器拷贝 + `0x1000824a0 swift_dynamicCast(Any→Double)` + `0x1000824ac ldr d8,[x19,#0x68]`）；候选字段 `fraction` / `chapterFraction`。**未定名**。 | §4 |
| 6 | **V3c（部分）** | 4 处回调闭包的**载体/调用指令**已逐一列出（`blr x19` / witness `[+0x4c]` / `blr x19` / `blr x22`）；**闭包体函数地址未定**。 | §5 |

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

用 **`r244_fmd.py`**（FieldRecord 自 `fd+16` 起，见 §更正 C1）解码该 FieldDescriptor，得（name/type 一一对应）：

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
| `index` | `Si` = `Int`（偏移 `0x10`） |
| `webView` | `So9WKWebViewC` = **WKWebView**（`0x18`） |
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
    Slot = { index: Int, webView: WKWebView, spinner: UIActivityIndicatorView, task,
             observation, tappedLinkLookup, navigation: WKNavigation?, domTask,
             preparing: Bool, ready: Bool }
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

### 3.1 结论

**`+0x28` 是 `EbookLocation.fragment: String?` 的第二个字（`_object`）；`== 1` 是 Swift `Optional<String>.none` 的编码 ⇒ 哨兵含义 = 「门里存的那个位置 `fragment == nil`」。产生它的是 `0x1000640c4` 里对 `Coordinator.scrollUpdates` 门状态的「复位」：**

```
0x100064354  mov   w28, #0x1
...
0x10006438c  stp   xzr, x28, [x21, #0x20]     ; state[+0x20]=0, state[+0x28]=1  → fragment = nil
0x100064390  stp   xzr, xzr, [x21, #0x30]     ; pdfPoint 负载 = (0,0)
0x100064394  strb  wzr, [x21, #0x40]          ; pdfPoint tag = 0（“有值”）
0x1000643ac..0x1000643b0  mov x8, #-0x10000000000000 / str x8,[x21,#0x48]   ; lastTime = 0xFF00000000000000
```

`0x1000609ec ldr x8,[x20,#0x28] / cmp x8,#0x1 / b.eq 0x100060a20` 因此**不是「业务哨兵位」，而是「门里存的是复位态（无 fragment）→ 无条件放行」**。

### 3.2 依据 1：`+0x28` 的字段身份来自 fieldmd

`EbookLocation` 类型描述符 `0x1009d737c`（kind=17 Struct）→ FieldDescriptor `0x100aa1f30`（`NumFields=5`，`FieldRecordSize=12`，记录自 `fd+16` 起）：

| # | 字段名 | 类型（mangled） | 布局 |
|---|---|---|---|
| 0 | `section` | `Si` = `Int` | `+0x00` |
| 1 | `fraction` | `Sd` = `Double` | `+0x08` |
| 2 | `chapterFraction` | `SdSg` = `Double?` | `+0x10`（负载）/ `+0x18`（tag） |
| 3 | **`fragment`** | **`SSSg` = `String?`** | **`+0x20`（`_countAndFlagsBits`）/ `+0x28`（`_object`）** |
| 4 | `pdfPoint` | `«__C.CGPoint»Sg` = `CGPoint?` | `+0x30`,`+0x38`（负载）/ `+0x40`（tag） |

⇒ `+0x28` = `fragment` 的 `_object` 字。（补证 8/9 把它笼统叫「name」字段，本轮定名为 `fragment`，类型 `String?`。）

### 3.3 依据 2：`cmp #0x1` 就是 `Optional<String>.none` 的通用判空写法（三处同款）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x1000609ec..0x1000609f4` | `ldr x8,[x20,#0x28]` / `cmp x8,#0x1` / `b.eq 0x100060a20` | 门的 `state.fragment == nil` → 直接提交（**V3a 的问句**） |
| `0x1000478bc..0x1000478c4` | `ldr x8,[x23,#0x28]` / `cmp x8,#0x1` / `b.ne 0x1000478f8` | 同一判空写法（`0x100046d18` 内，对同一个 8 字节槽 `+0x28`） |
| `0x1000cb4ac..0x1000cb4b8` | `ldr x8,[x23,#0x28]` / `cmp x8,#0x1` / `b.ne 0x1000cb520` | 同一判空写法（`0x1000cb1a8` 内） |
| `0x100060ca4` 尾 | `stp q0,q0,[x8,#0x20]`（`+0x20..+0x3f` 全 0） | 对照：**空串**编码是 `(0,0)`，`0x10001b9c4 ==` 里 `cbz x8 → 视作空串`；所以 `(0,1)` 只能表示 **nil**（Swift `Optional<String>` 的额外栖息值） |
| `0x10001ba0c..0x10001ba20` | `ldr x8,[x0,#0x28]` / `ldr x3,[x1,#0x28]` / `cbz x8,0x10001ba74` / `cbz x3,0x10001ba90` / `ldr x9,[x0,#0x20]` / `ldr x2,[x1,#0x20]` / `cmp` / `_stringCompareWithSmolCheck` | 证明 `(+0x20,+0x28)` 成对构成一个 `String`（两寄存器传参与 String 的 ABI 一致：`_countAndFlagsBits`,`_object`） |

### 3.4 依据 3：复位点的上下文（`0x1000640c4` 内）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x10006434c..0x100064350` | `ldr x8,[0x100b6dbe0]` / `add x21,x26,x8` | `x21 = &self.scrollUpdates`（字段名见 §1.2 表：`scrollUpdates: EbookScrollUpdateGate`） |
| `0x100064354` | `mov w28, #0x1` | **哨兵值 1** |
| `0x100064368` | `bl swift_beginAccess` | 独占访问 |
| `0x10006436c..0x100064380` | `ldp q0,q1,[x21,#0x20]` / `stp q0,q1,[x29,#-0xe0]` / `ldr q0,[x21,#0x40]` / `ldp q1,q0,[x21]` / `stp q1,q0,[x29,#-0x100]` | 先把旧 state（`0x50` 字节）暂存到栈（供稍后 `0x1000643b8 bl 0x10009cb74` 处理） |
| `0x100064388` | `stp q0,q0,[x21]`（`v0` = `movi.16b #0`） | `state[0x00..0x1f] = 0` → `section=0, fraction=0, chapterFraction=nil` |
| **`0x10006438c`** | **`stp xzr, x28, [x21, #0x20]`** | **`state[+0x20]=0, state[+0x28]=1` ⇒ `fragment = nil`（哨兵产生点）** |
| `0x100064390..0x100064394` | `stp xzr,xzr,[x21,#0x30]` / `strb wzr,[x21,#0x40]` | `pdfPoint = (0,0)`，tag=0 |
| `0x100064398..0x1000643a8` | `add x9,x19,#0x179` / `ldur w8,[x9,#0x3]` / `str w8,[x21,#0x44]` / `ldr w8,[x9]` / `stur w8,[x21,#0x41]` | 门里 `+0x41..+0x48` 的 8 字节小旗标从入参对象 `x19+0x179` 拷（与 `+0x28` 无关） |
| `0x1000643ac..0x1000643b0` | `mov x8, #-0x10000000000000`（= `0xFF00000000000000`）/ `str x8,[x21,#0x48]` | `lastTime` 置为极端负值（Double ≈ −8.5e303）⇒ **复位后第一次 `0.1 s` 判定必然通过** |

### 3.5 附带发现：第二个门也有同形复位

`0x100081ebc`（调用点 B 所在函数）内 `0x10008234c..0x100082394` 有**完全同形的复位**：

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100082348..0x10008234c` | `ldr x8,[0x100b6df08]` / `add x20,x25,x8` | 第二个门（补证 9 §2.3） |
| `0x100082380` | `stp q0,q0,[x20]` | `state[0x00..0x1f] = 0` |
| `0x100082384` | `stp xzr, x21, [x20,#0x20]` | `+0x20 = 0`，`+0x28 = x21` |
| `0x100082390..0x100082394` | `mov x8,#-0x10000000000000` / `str x8,[x20,#0x48]` | `lastTime` 同款极端负值 |

**但 `x21` 在此处不是常量 1**：`0x100082240 ldp x23,x21,[x8]`（`x8 = x20 + [0x100082fe4()+0x54]`）→ `0x100082254 swift_retain(x21)`，是一个**被 retain 的对象指针**。所以这一处 `+0x28` 的语义与 `EbookLocation.fragment` 不同（门结构体可能不同 / 该字段被别的布局复用）。**标为待验证 U3**（见 §6）。

---

## 4. V3b —— 调用点 B 的 Double 业务名

本轮进展（未闭合，但已收窄到 2 个候选字段）：

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x10008241c..0x100082420` | `cmp w24,#0x1` / `b.eq 0x100082574` | 前置的某个「成功/有值」判定，失败直接走 0x100082574（不提交） |
| `0x100082424..0x10008243c` | `x2 = 0x100b6e360`（EbookLocation? 元数据）/ `x3 = 0x10097b4e0`（VWT）/ `x1 = x29-0xb8` / `x0 = [x19+0x20]` / `bl 0x100029c5c` | 把 `[x19+0x20]` 拷成 `EbookLocation?` 临时（与补证 9 §2.4 一致） |
| `0x100082440..0x100082448` | `ldurb w8,[x29,#-0x98]` / `cmp w8,#0x1` / `b.ne 0x100082468` | `Optional` 的 tag（`+0x20` 处）== 1 → 「有值」继续，否则析构返回 |
| `0x100082468..0x10008247c` | `bl 0x100029b14`（**32 字节整块拷贝** `ldp q0,q1,[x0] / stp q0,q1,[x1]`）/ `bl 0x100029598`（`ldr x2,[x0,#0x18]; str x2,[x19,#0x18]; ldur x8,[x2,#-0x8]; ldr x8,[x8]; blr x8` = **存在容器(Any)的 initWithCopy**） | ⇒ `x19+0x90` 是一个 **32 字节存在容器（24B 内联缓冲 + 8B 元数据）**，不是 `EbookLocation` 本体 |
| `0x100082480..0x1000824a0` | `x2 = Any 元数据+8`（`0x100b1d950 _$sypN`）/ `x3 = Sd` 元数据（`0x100b1cbd0 _$sSdN`）/ `x0 = &dst(x19+0x68)` / `x1 = &src(x19+0x70)` / `w4 = 6`（DynamicCastUnknown）/ `bl swift_dynamicCast` | 从存在容器里 **动态投影出 `Double`** |
| `0x1000824a4..0x1000824ac` | `tbz w0,#0x0, 0x10008256c` / **`ldr d8,[x19,#0x68]`** | 投影失败就放弃；成功则 `d8` = 这个 Double（后面写进 `new.ratio0`） |

⇒ 该 Double 来自一个 **`Any` 类型的存储属性**（在 `[x19+0x20]`），运行时才知道是 `Double`。**业务名未定**：候选是 `EbookLocation.fraction` 或 `EbookLocation.chapterFraction`（两者都是 Double / Double?）；要定名还需把 `[x19+0x20]` 那个 `Any` 的写入点（谁把 Double 装进 `Any`）找出来。**未闭合，见 §6 U4**。

---

## 5. V3c —— 4 处回调闭包体

本轮只完成了调用侧的定位（逐一列出闭包载体与调用指令），闭包体函数地址需要数据流/运行时确认，**未闭合**，见 §6 U5。

| 调用点 | 提交后取闭包的位置 | 指令原文 | 闭包形态 |
|---|---|---|---|
| A `0x1000705ec`（fn `0x1000701cc`） | `0x100070600..0x100070664` | `bl 0x10006efc0` → `swift_beginAccess(槽 0x100b6db30)` → `bl 0x100077fd0` → `ldp x19,x20,[x8]` → `blr x19`（`x0=[x29-0xc0]`） | `(EbookLocation) -> Void` |
| B `0x100082530`（fn `0x100081ebc`） | `0x10008253c..0x100082544` | `ldrsw x8,[x27,#0x4c]` / `add x8,x26,x8` / `ldp x21,x20,[x8]` / `blr` | witness 表 `[+0x4c]` 槽 |
| C `0x100082770`（fn `0x100082648`） | `0x100082780` / `0x1000827c0` | `tbz w20,#0x0,0x1000827d0` / `fmov d0,d8` / `blr x19` | `(Double) -> Void`（传 progress） |
| D `0x10008296c`（fn `0x10008283c`） | `0x10008297c` / `0x1000829a4` | `tbz` → `bl 0x100082fe4` → `ldrsw x8,[x0,#0x4c]` → `blr x22` | `(Double) -> Void`；另在 `0x1000829cc..0x100082aa8` 装 WKWebView 脚本消息处理器（`swift_dynamicCastObjCClass(WKWebView)` + `swift_unknownObjectWeakInit` + `bl 0x10005bd4c`，`x2 = 0x1000c67bc`） |

## 6. 更正

**C1（工具 bug，非结论错误）**：`/tmp/txtr/r228_typeref.py` 的 `fieldrecs()` 把 FieldRecord 起始算成 `fd + 24`，**正确是 `fd + 16`**。
依据：`FieldDescriptor` 头 = `MangledTypeName`(rel,4) + `Superclass`(rel,4) + `Kind`(u16,2) + `FieldRecordSize`(u16,2) + `NumFields`(u32,4) = 16 字节；原始字节 `0x100aa26ec: c6 84 f4 ff | 7e 7e f4 ff | 07 00 | 0c 00 | 1c 00 00 00 | 02 00 00 00 b8 84 f4 ff 45 05 ff ff …`（`0x100aa26fc` 起才是第 0 条记录，flags=2）。
后果：用 `fd+24` 解码会「名字列整体早一格、类型列错位」。本轮改用 `r244_fmd.py`（`fd+16`）重解，得 §1.2 / §3.2 两张正确表。**补证 8/9 若曾用 `r228_typeref` 解字段名，需按同样方式复核**。

**C2（补证 9 §5 V2a）**：高度表写点 **2 → 3**。新增 `0x10006216c`（`0x100061cb0` 内），见 §2.3。

**C3（补证 9 §1.6 / §5 V2b）**：「视口宽 / 视口高」从**推断**升为**已证**：字段名 `size: CGSize`，写入源是 `-[EPUBContinuousScrollView layoutSubviews]` 里 `-bounds` 的 `size.width/size.height`（§1.3），非其他来源。

**C4（补证 8/9 的字段名）**：`EbookLocation` 的 `+0x20/+0x28` 不是笼统的「name」，**是 `fragment: String?`**（类型 `SSSg`）；同结构体的 `+0x00` 字段叫 `section`、`+0x08` 叫 `fraction`、`+0x10` 叫 `chapterFraction: Double?`、`+0x30/+0x38` 叫 `pdfPoint: CGPoint?`（§3.2）。

**C5（补证 9 §3 更正 4 的口径）**：补证 9 说「`state.+0x28 == 1` 捷径不可达」——**结论对（5 个调用点构造的 new 全是 0）**，但**语义要说清**：`+0x28 == 1` 是 `fragment == nil`（门的复位态），复位点 `0x10006438c` 会把 state 写成 1，所以该捷径**在「门被复位后、第一次提交」时必然命中**（同时还伴随 `lastTime = 0xFF00000000000000` 使 `0.1 s` 判定也必然通过）。

**C6（本轮自查，§1.2 的表述）**：§1.2 表里写「打印的 name 列比 type 列早一格，按语义对齐后」——那是 `r228_typeref.fieldrecs` 的 `fd+24` bug 造成的（见 C1），不是二进制本身如此。用 `r244_fmd.py` 重解后 **name/type 一一对应，无错位**；§1.2 表里列出的「真实字段名 ↔ 类型」是对的。

---

## 7. 未证实 / 下一步

| # | 项 | 现状与下一步 |
|---|---|---|
| **U1** | `Slot` 的真实高度（`heights[i]` 的实测量）由哪条代码路径写入 | 已证 3 个写点（`0x100065018` 全 1.0；`0x10006216c` 视口变化整表重写 = 视口高 / `max(元素,视口高)`；`0x100066a38` 附近重置）都只写**兜底值**。真正「量某个 Slot 的 WKWebView 内容高」的写点本轮未定位（`0x1000619b0`、`0x1000640c4`、`0x10006efc0`、`0x100067dfc`、`0x100069328` 等读点之后未见 `str d,[数组+0x20+8i]`）。下一步：从 `0x100067fe0`（`fabd d0,d10,d0` / `fcmp d0,#1.0`，拿元素高与差值比大小）和 `0x10006f4d4`（按 `EbookLocation.index` 越界检查后读 heights）反向回溯元素写入者；另一路查 `0x100061cb0` 的**上游**（`0x1000612f4` 之外的尺寸来源，如 `scrollView.contentSize`）。 |
| **U2** | `Slot.index` 字段的业务含义 | 反射表 10 项：`index: Int`、`webView`、`spinner`、`task`、`observation`、`tappedLinkLookup`、`navigation`、`domTask`、`preparing: Bool`、`ready: Bool`；字段偏移向量 `0x100b6dce8` 起 10 项 = `0x10,0x18,0x20,0x28,0x30,0x38,0x40,0x48,0x50,0x51`。**`index` 是首个字段、偏移应为 `0x10`**（`0x10` 之后 8 字节步进 -> 末两项 `0x50`/`0x51` 正好是 `preparing`/`ready` 两个 Bool）。本轮未在代码里取到读 `Slot.index` 的指令（`0x10006227c ldrb w8,[x22,#0x51]` 读的是 `ready`）。下一步：在 `0x1000619b0`/`0x100067dfc` 附近找 `ldr w?,[slot,#0x10]`。 |
| **U3** | 第二个门（槽 `0x100b6df08`）复位点的 `+0x28 = x21` 是什么 | 同形复现代码 `0x100082380..0x100082394`，但 `x21` 来自 `0x100082240 ldp x23,x21,[x8]`（`x8 = x20 + [0x100082fe4()+0x54]`）随后 `swift_retain(x21)` ⇒ **是一个对象指针，不是常量 1**。⇒ 该门结构体的 `+0x28` 与 `EbookLocation.fragment` 语义不同（或该槽被另一布局复用）。下一步：解 `0x100082fe4` 的 `+0x54` 偏移对应哪个协议 witness 槽。 |
| **U4（V3b）** | 调用点 B 那个 Double 的业务名 | 已证它来自一个 `Any` 存在容器（§4：`0x100082468 bl 0x100029b14` 32B 容器拷贝 → `0x10008247c bl 0x100029598` 存在容器 initWithCopy → `swift_dynamicCast(Any→Double, w4=6)`）。候选 = `EbookLocation.fraction` / `chapterFraction`。下一步：找 `[x19+0x20]` 那个 `Any` 属性的写入点（谁把 Double 装箱进 `Any`）—— 在 `0x100081ebc` 的调用方里找 `swift_dynamicCast(Double → Any)` 或 `Any` 存储属性的赋值。 |
| **U5（V3c）** | 4 处回调闭包体的函数地址与业务名 | 载体已列（§5）。静态上闭包是「（函数指针, 上下文）」二元组，运行时从字段/witness 槽取；本轮没做数据流回溯。下一步：① A 的 `0x100070600 bl 0x10006efc0` → `0x100077fd0` 取 `+0x4c` witness 槽 → 反查该 witness 表所属协议的闭包字段初始化点；② B/C/D 的 `0x100082fe4` 返回类型/表（`+0x4c`、`+0x54` 槽）；③ 在 `0x100082648`/`0x10008283c` 的构造方（SwiftUI View）里找闭包赋值。 |

---

## 8. 附：脚本与关键 dump

| 文件 | 作用 |
|---|---|
| `r244_dump.py` | 区间/函数 dump（`r214_fast.rows` + `r197_dump2._annot`），第二参 `fn` 自动取函数尾 |
| `r244_cstr.py` | 按 vaddr 打印 C 字符串（fileoff = vaddr − 0x100000000），解 ObjC selector |
| `r244_ctx.py` | 打印某 vaddr 前后 N 条指令（`r244_ctx.py <before> <after> <vaddr>…`） |
| `r244_foff.py` | Swift class metadata 字段偏移向量 dump（classlist→class_t→descriptor→FieldOffsetVector） |
| `r244_fmd.py` | Swift FieldDescriptor 解码（**FieldRecord 起始 `fd+16`**，修正 `r228_typeref.fieldrecs` 的 `fd+24`） |
| `r244_sentinel.py` | 全量扫「store 1 到 `+0x28`」模式（找哨兵写点） |
| `r244_coord_fields.txt` | `ContinuousEPUBView.Coordinator` / `Coordinator.Slot` 字段解码 |
| `r244_61cb0.txt` | `0x100061cb0` 全 547 条（视口变化处理器：`size` 写点 + `heights` 写点 W2 + 两条择值分支） |
| `r244_6724c.txt` | `0x10006724c` 全 581 条 |
| `r244_640c4.txt` | `0x1000640c4` 全 602 条（**哨兵产生点 `0x10006438c`**） |
| `r244_60838.txt` | `0x100060838` 全 209 条（提交门，`+0x28 == 1` 判定） |
| `r244_60ca4.txt` | `0x100060ca4` 全 100 条（`EbookLocation` 构造者） |
| `r244_81ebc.txt` | `0x100081ebc` 全 482 条（调用点 B 所在函数） |
| `r244_802f4.txt` | `0x1000802f4` 全 129 条（第二个门的小函数，无哨兵写入） |

复算命令：

```
python3 /tmp/txtr/r213_idx.py 0x100b6db68 0x100b6db60 0x100b6daf8 0x100b6db58
python3 /tmp/txtr/r244_dump.py 0x1000612f4 fn     # -layoutSubviews（写 size + 调 onSizeChange）
python3 /tmp/txtr/r244_dump.py 0x100061574 fn     # makeUIView（装 onSizeChange 闭包）
python3 /tmp/txtr/r244_foff.py 'ContinuousEPUBView11Coordinator'
python3 /tmp/txtr/r244_cstr.py 0x100ab7364 0x100ab5d59 0x100ab7364   # layoutSubviews / bounds
python3 /tmp/txtr/r244_dump.py 0x1000640c4 fn     # 哨兵产生点（0x10006438c）
python3 /tmp/txtr/r244_fmd.py 0x1009d737c 0x1009d7988 0x1009d79d0   # EbookLocation / Coordinator / Slot 字段
```
