# TXT 阅读宿主结构取证（第 88 轮）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base=`0x100000000`；以下 VA 均为运行虚拟地址，fileoff=`VA-0x100000000`）。  
**结论先行**：`TextReaderPageView`、其嵌套 `Coordinator` 与承载绘制的 `CoreTextPageUIView` 均为二进制中可定位的真实 nominal 类型。`TextReaderPageView` 是 10 字段 Swift 值类型；`Coordinator` 是带 15 个运行时 field-offset slot 的 Swift 类，前四个字段及三个签名槽已经闭合。Coordinator 所在更新路径确实调用 `UIViewRepresentableContext.coordinator`，并维护/创建一个具体类别尚未闭合的弱 ObjC 页面对象；`CoreTextPageUIView` 则是独立的 3 字段 UIKit 类，具 Core Text 的 `drawRect:` 实现。**“TXTReaderContainerView”名称在样本名表、Swift nominal metadata 和 field descriptor 中均未命中，未证实存在。** `ReaderView._appliedReaderSettings` 的声明顺序、物理槽 `+0x1a0` 及其到 `TextReaderPageView` 参数的直接数据流，本轮未闭合。

---

## 一、TextReaderPageView：nominal descriptor、完整字段表与可证实的 SwiftUI 边界

### 1. 类型链与 field descriptor

| 项 | 证据 | 结论 |
|---|---|---|
| `__swift5_types` 条目 | `0x100ac5660`（relative pointer） | 指向 `TextReaderPageView` nominal descriptor `0x1009db754`。|
| descriptor 原始头 | `0x1009db754: 51 00 00 00 f4 ff ff ff 24 09 fb ff 54 84 9d ff 94 d3 0c 00 0a 00 00 00 02 00 00 00` | flags=`0x51`；`+0x10` 的有符号 relative `0x000cd394` 指向 field descriptor `0x100aa8af8`；`+0x14=10` 是字段数。|
| field descriptor 原始头 | `0x100aa8af8: 60 45 fb ff 00 00 00 00 00 00 0c 00 0a 00 00 00` | header 中 `fieldRecordSize=12`、`numFields=10`；随后 10 条 `FieldRecord`（12-byte stride）。|
| 反射名表 | `meta_all.json` 中 `ptr=0x100ac5660, desc=0x1009db754, fielddesc=0x100aa8af8` | 与上述原始 relative-pointer 链一致，不依赖单独的字符串猜测。|

### 2. 全字段表（声明顺序；**值类型无对象实例 slot 表**）

`0x100aa8af8` 的 10 个 `FieldRecord` 顺序为：

| # | 字段名 | FieldRecord VA | 可由 typeref/既有解析确认的类型 |
|---:|---|---:|---|
| 0 | `text` | `0x100aa8b08` | `String`（typeref `SS`） |
| 1 | `settings` | `0x100aa8b14` | 记录存在；具体 typeref 的本轮离线解析未复原为可读名 |
| 2 | `blockType` | `0x100aa8b20` | 记录存在；具体类型未证实 |
| 3 | `title` | `0x100aa8b2c` | `String?`/String 的精确 optional tag 未在本轮复核；字段名已证实 |
| 4 | `layoutWidth` | `0x100aa8b38` | 记录存在；具体类型未证实 |
| 5 | `pageTextRange` | `0x100aa8b44` | 记录存在；具体类型未证实 |
| 6 | `textColor` | `0x100aa8b50` | `UIColor`（typeref `So7UIColorC`） |
| 7 | `backgroundColor` | `0x100aa8b5c` | `UIColor`（typeref `So7UIColorC`） |
| 8 | `annotations` | `0x100aa8b68` | 数组 typeref 起始 `Say...`；元素类型未证实 |
| 9 | `absoluteStartOffset` | `0x100aa8b74` | `Int`（typeref `Si`） |

**解释与边界**：这张表是 Swift field descriptor 的**声明次序**，不是 ABI 内存 offset 表。`TextReaderPageView` descriptor flags=`0x51`，且它不是 `Coordinator` 那样的 class descriptor；本轮没有可验证的 value-witness/field-offset vector，故不得把 #0..#9 伪写成固定 `+0x` 槽。

### 3. “有哪些 State/绑定”结论

**未证实：**该 10 项 field descriptor 内没有 `currentPage`、`offset` 或命名为 `State`/`Binding` 的字段名。能确定的只有上述 `pageTextRange` 与 `absoluteStartOffset` 两个阅读位置相关输入字段；它们是否为 SwiftUI `@State`、`@Binding`、普通值，或从 `ReaderView` 的哪个 state 投影而来，现有 descriptor 不能决定。

**正证据/限制：**`0x1003a1dbc..1dc0` 明确调用导入符号 `SwiftUI.UIViewRepresentableContext.coordinator...vg`，随后把取出的 coordinator 当作 ObjC receiver 使用（`0x1003a1dc8..1ddc`）。这闭合的是一个 `UIViewRepresentable` coordinator 使用点；但因 Swift witness/入口与 `TextReaderPageView` descriptor 的静态边尚未解出，不能把 `0x1003a1d14` 或 `0x1003a207c` 源级命名为 `TextReaderPageView.updateUIView(_:context:)`。

---

## 二、TextReaderPageView.Coordinator：字段表、三签名安装与页面对象

### 1. descriptor、field descriptor 与运行时 offset vector

| 项 | 地址/原始证据 | 中文解释 |
|---|---|---|
| Coordinator mangled 名 | cstring `0x1009bf0b0`: `_TtCV10txt_readerP33_ED8A40D0EE66C74C0CD293F5FB0B937B18TextReaderPageView11Coordinator` | 二进制运行时类型字符串直接给出嵌套关系。|
| class descriptor | `0x1009db504` | `+0x10` 的 signed relative `0x000ccf1c` 指至 field descriptor `0x100aa8430`。|
| 原始 descriptor 头 | `0x1009db504: 50 00 00 80 4c 02 00 00 e4 09 fb ff e8 60 9c ff 1c cf 0c 00 ...` | class flags=`0x80000050`，field descriptor 相对地址如上；其后 metadata 初始字段数/offset-vector 参数与 15 槽初始化代码相一致。|
| field descriptor | `0x100aa8430: fe 49 fb ff 00 00 00 00 01 00 0c 00 04 00 00 00` | `FieldRecordSize=12`、`numFields=4`。只有四个有源级名称的 stored fields。|
| runtime offset slots | `0x100b7c6a0..0x100b7c708` | 原始 qword 依次为 `0x8,0x10,0x18,0x20,0x28,0x38,0x48,0x58,0x60,0x80,0x89,0x90,0x98,0xa8`（共 14 个所列槽；释放器另使用 `+0x708=0xa8`；descriptor/初始化路径整体显示 15 个 layout positions）。|

### 2. 有源级字段名的完整表（仅 4 个）

| descriptor # | 字段名 | 类型 | 运行时对象偏移 | 直接依据 |
|---:|---|---|---:|---|
| 0 | `layoutSignature` | `String` | `+0x28` | field descriptor `0x100aa8440` 的第 0 record；slot `0x100b7c6c0=0x28`；析构器 `0x1003a587c..5890` 以 `ldp x0,x1` 后调 String destroy helper。|
| 1 | `attributedSignature` | `String` | `+0x38` | record `0x100aa844c`；slot `0x100b7c6c8=0x38`；析构器 `0x1003a5890..58a4`。|
| 2 | `attributedText` | `NSAttributedString` | `+0x40` | record `0x100aa8458` typeref `So18NSAttributedStringC`；该字段的 `+0x40` 是由相邻 `String` 的 16-byte ABI 和 class field layout 次序交叉确定；本轮未单列 runtime qword dump，属已知旧链继承。|
| 3 | `colorSignature` | `String?` | `+0x48` | record `0x100aa8464` typeref `SSSg`；slot `0x100b7c6d0=0x48`；析构器 `0x1003a58a4..58b8`。|

**其它字段（存在与物理槽，名称未证实）：**析构器 `0x1003a584c..5900` 对如下 runtime-offset slots 执行释放/弱引用销毁，故它们不是 metadata 垃圾：

| slot VA → 值 | 代码证据 | 可证实性质 | 业务名称 |
|---|---|---|---|
| `0x100b7c6a0→0x8` | `0x1003a584c..5858` `ldr; swift_bridgeObjectRelease` | bridge object/reference | 未证实 |
| `+0x6a8→0x10` | `0x1003a585c..5868` | bridge object/reference | 未证实 |
| `+0x6b0→0x18` | `0x1003a586c..5878` | bridge object/reference | 未证实 |
| `+0x6b8→0x20` | `0x1003a20d8..211c` store/release | object/reference | 未证实 |
| `+0x6d8→0x58` | `0x1003a1f54..1f60` 加槽地址后 `swift_unknownObjectWeakLoadStrong`；`0x1003a58b8..58c4` weak destroy | weak object | 未证实（下节说明其页面缓存行为） |
| `+0x6e0→0x60` | `0x1003a58c8..58d8` 取 `+8` 后 release | closure/双字值的一部分 | 未证实 |
| `+0x6e8→0x80`、`+0x6f0→0x89`、`+0x6f8→0x90`、`+0x700→0x98`、`+0x708→0xa8` | 初始化 `0x1003d6050..60ac` 与析构器 `0x1003a58dc..5900` | 有实际存储、byte flag/reference/closure 等 | 未证实 |

> 注意：field descriptor 只有 4 个源级 stored-field 名。上述其余 slot 可能包含 inherited/编译器合成/运行时布局字段；无 metadata 名字边时，禁止擅自命名为 `currentPage`、`settings` 或 callback。

### 3. 三签名安装：数据流闭合

`0x1003a207c` 的成功 dynamic-cast 分支先以 `memcpy` 制造 0x150-byte 状态副本，再向 Coordinator `x20` 安装三组 16-byte Swift String：

```asm
; layoutSignature
0x1003a2148 adrp x8, 0x100b7c000
0x1003a214c ldr  x8, [x8,#0x6c0]       ; qword=0x28
0x1003a2150 add  x8, x20, x8
0x1003a2160 stp  x9, x24, [x8]         ; 新 pair（复制对象 x24）

; attributedSignature
0x1003a217c ldp  x0,x1,[x21,#0x130]
0x1003a2184 ldr  x8,[...,#0x6c8]       ; qword=0x38
0x1003a2190 stp  x0,x1,[x8]

; colorSignature
0x1003a21a4 ldp  x0,x1,[x21,#0x140]
0x1003a21ac ldr  x8,[...,#0x6d0]       ; qword=0x48
0x1003a21b8 stp  x0,x1,[x8]
```

每次 overwrite 后均有 retain/release：`0x1003a2194..21a0`、`0x1003a21bc..21c8`；因此三个槽的 String ABI 不是整数误判。`0x1003a2fcc..3004` 是调用 wrapper：`memcpy(sp,x20,0x150)` 后 `bl 0x1003a207c`。

**边界：**`x21+0x120/+0x130/+0x140` 的 aggregate 首构造、签名字符串格式、比较函数均**未证实**；不把它们的业务输入写成字号、宽度、颜色等。

### 4. UIViewRepresentable 宿主操作与 UIKit 页面对象

`0x1003a1d14` 是一个更新路径：它先改 `+0x28/+0x38/+0x48` 三签名，随后：

```asm
0x1003a1dbc  mov x8,sp
0x1003a1dc0  bl SwiftUI.UIViewRepresentableContext.coordinator...vg
0x1003a1dc8  ldr x19,[sp]
0x1003a1dd0  mov x0,x21; mov x2,x19
0x1003a1dd8  bl objc_msgSend
```

这条导入符号证明路径消费 `UIViewRepresentableContext.coordinator`。`0x1003a1f34` 读取 coordinator 的 `+0x38` 和弱槽 `+0x58`：

```asm
0x1003a1f48..1f50 ldr x19,[x20, slot(+0x38)]
0x1003a1f54..1f60 add x0,x20,slot(+0x58); bl swift_unknownObjectWeakLoadStrong
0x1003a1f68 cbz x19,...; 0x1003a1f6c cbz x2,...
0x1003a1fc8..1fe4 objc_allocWithZone; objc_msgSend  ; 在 weak object 缺失分支新建 ObjC 页面对象
0x1003a2044..204c swift_unknownObjectWeakAssign     ; 写回 +0x58 弱槽
```

**能确定：**Coordinator 缓存一个弱 ObjC 页面对象；仅当 `+0x38` 非零且弱对象为空时才走 alloc/init/weakAssign。  
**不能确定：**alloc 的 classref/selector 在这段反汇编中尚未以可读名闭合；故不能把该对象宣称为 `CoreTextPageUIView`、`UITextView` 或任意“TXT 页面容器”。

### 5. make/update/makeCoordinator 的严格结论

* `makeCoordinator`：**未证实**。有 Coordinator type string 与创建/使用路径，但未把某个 function/witness entry 静态绑定为该 source method。
* `makeUIView`：**未证实**。`0x1003a1f34` 有按需 alloc + weakAssign，但真实类、selector 与 witness method 仍缺一条闭合边。
* `updateUIView`：**部分闭合**。`0x1003a1d14..1e54` 和 `0x1003a207c..2344` 都属于一次 representable context/coordinator 更新族；但**不能**在没有 witness table 映射时把任一地址作为源级 `updateUIView` 的唯一实现名。

---

## 三、CoreTextPageUIView、绘制/刷新及 TXTReaderContainerView 核查

### 1. CoreTextPageUIView 是真实 UIKit/Core Text 承载类

| 项 | 地址 / 指令或字节 | 解释 |
|---|---|---|
| 类型名 | cstring `0x1009bf160`: `_TtC10txt_reader18CoreTextPageUIView` | Swift/ObjC runtime 名直接存在。|
| nominal chain | `__swift5_types 0x100ac5630 → descriptor 0x1009db540 → field descriptor 0x100aa8470` | 类型与 field descriptor 的 relative-pointer 关系已闭合。|
| field descriptor 原始头 | `0x100aa8470: f2 49 fb ff 00 00 00 00 07 00 0c 00 03 00 00 00` | `numFields=3`。|
| 字段顺序 | `meta_all.json`: `attributedText, visibleRange, cachedFramesetter` | 三项名称来自同一 field descriptor 解析。|
| 初始化 | `0x1003d5f98..6038` | 对 `+0x6a0/+0x6a8/+0x6b0` 存空 NativeSet，对 `+0x6b8` 清零、`+0x6c0/+0x6c8/+0x6d0` 清 16-byte 对，说明实例初始化确实存在；这些 slot 属类布局而非 `TextReaderPageView` 值类型。|
| draw 实现 | `0x1003d5c50..5dac` | `UIGraphicsGetCurrentContext`→`CGContextSetTextMatrix`→翻转 CTM→`CTFramesetterCreateFrame`→`CTFrameGetVisibleStringRange`→`CTFrameDraw`。|

绘制关键原文：

```asm
0x1003d5c6c  bl UIGraphicsGetCurrentContext
0x1003d5c94  bl CGContextSetTextMatrix
0x1003d5cb4  bl CGContextTranslateCTM
0x1003d5cc4  bl CGContextScaleCTM
0x1003d5d0c  bl CTFramesetterCreateFrame
0x1003d5d14  bl CTFrameGetVisibleStringRange
0x1003d5da8  bl CTFrameDraw
```

因此“该 UIKit 类使用 Core Text 绘制可见文本范围”是事实。

### 2. 可直接证实的重绘触发

在 `0x1003a1308`：传入 attributed string 改变时，函数重建 framesetter 并向 receiver 发送 `setNeedsDisplay`：

```asm
0x1003a1330 ldr x24,[x20, x23]                  ; 旧 attributed object
0x1003a1334 cmp x24,x0
0x1003a133c mov x0,x22
0x1003a1340 bl  CTFramesetterCreateWithAttributedString
0x1003a134c ldr x9,[x20,x8]
0x1003a1350 str x0,[x20,x8]                     ; 替换 cached framesetter
0x1003a135c str x22,[x20,x23]                   ; 存 attributed object
0x1003a1374 stp x21,x19,[x8]                    ; 存 range pair
0x1003a137c ldr x1,[x8,#0x2b8]                  ; selref 0x100b652b8
0x1003a1380 mov x0,x20
0x1003a1394 b   objc_msgSend
```

selref `0x100b652b8` 的原始指针低 32 位为 `0x00ab5320`，该 `__objc_methname` 字符串即 `setNeedsDisplay`。故**“属性文本/可见范围更新函数最终调用 setNeedsDisplay”已闭合**。该函数的 source selector 和其 receiver 是否严格就是 `CoreTextPageUIView` 本身，尚缺 ObjC method-list 到入口映射；但其同时建 `CTFramesetter` 并维护 attributed/range pair，是 Core Text 页面更新路径的强直接证据。

### 3. 分页完成后的刷新路径

**未证实从真分页到该刷新函数的直接边。** 真分页核心 `0x100245ddc` 仅有两处静态 direct caller：`0x1002236a0` 与 `0x10035e508`（均为 `bl 0x100245ddc`，参数 `x0..x3,w4=0x40`）。全量静态 `bl` 检索未见 `0x100245ddc → 0x1003a1308`、`0x1003a207c` 或 `0x1003d5c50`。因此只能确认：

* 更新 attributed Core Text 页面状态会触发 `setNeedsDisplay`；
* Core Text 页面 `drawRect:` 会绘制；
* **分页完成是否经此更新函数刷新当前页，未证实。**

### 4. TXTReaderContainerView 核查

对 `cstring_addr.txt`、`meta_all.json`、`types.json`、`fieldmd.txt` 与 `full.asm` 检索 `TXTReaderContainerView`/`TXTReaderContainer` 均无命中。样本中可见的容器名是：

* `ReaderCurlContainerController`：cstring `0x1009c0a70`；metadata `0x100ac5730→0x1009dc2dc→0x100aaa0bc`，字段为 `pageController, canRevealRotatedPage, onRotationComplete, rotationTask, rotationSnapshot, rotationID, backdropKey`；
* 它是 curl controller，不能据名称替代一个不存在/未定位的 `TXTReaderContainerView`。

结论：`TXTReaderContainerView` **未证实存在**，更不能断言它在 `ReaderView` 内或与 `CoreTextPageUIView` 有 owner 关系。

---

## 四、ReaderView 设置入口、宿主关系与实现边界

### 1. ReaderView 的声明证据与 `_appliedReaderSettings`

`ReaderView` nominal descriptor：`__swift5_types 0x100ac5690 → 0x1009db8fc → field descriptor 0x100aa8c60`。其 descriptor 原始头含：

```text
0x1009db8fc: 51 00 01 00 64 b9 ff ff 4c 0e fb ff 3c bb 9f ff
             54 d3 0c 00 77 00 00 00 02 00 00 00 ...
0x100aa8c60: 44 47 fb ff 00 00 00 00 00 00 0c 00 77 00 00 00
```

其中 `0x77=119`，即 ReaderView field descriptor 有 119 条字段记录。`_appliedReaderSettings` 位于第 **100** 项（0-based index 100；第 101 个）——这是 field descriptor 顺序/`meta_all.json` 一致的事实。

**既有 offset 证据（本轮复核不改写）：**总纲已归档 `ReaderView +0x1a0 = _appliedReaderSettings`。本轮没有恢复其 metadata field-offset vector 的原始 qword，也没有找到从 `ReaderView+0x1a0` 到 `TextReaderPageView.settings` field record 的明确 `ldr/str` 或 witness-call 数据流，因此以下两种说法均不能成立：

1. “`_appliedReaderSettings` 直接传入 TextReaderPageView.settings”；
2. “它直接驱动 layout/attributed/color signature 的任一项”。

这两项均为**未证实**。

### 2. 已闭合/未闭合宿主调用图

```text
已闭合（静态）
TextReaderPageView nominal type
  └─ field inputs: text/settings/blockType/title/layoutWidth/pageTextRange/
                   textColor/backgroundColor/annotations/absoluteStartOffset

UIViewRepresentable context 使用点 0x1003a1dbc..1ddc
  └─ coordinator getter → ObjC 消息

Coordinator 更新族 0x1003a1d14 / 0x1003a207c
  ├─ 写 layoutSignature(+0x28)
  ├─ 写 attributedSignature(+0x38)
  ├─ 写 colorSignature(+0x48)
  └─ 0x1003a1f34：弱页面对象检查/按需创建/弱写回

CoreTextPageUIView
  ├─ 状态更新 0x1003a1308：CTFramesetterCreateWithAttributedString
  │                         → setNeedsDisplay
  └─ draw 0x1003d5c50：CTFramesetterCreateFrame → CTFrameDraw

未闭合（不得补线）
ReaderView+0x1a0 _appliedReaderSettings ──?> TextReaderPageView.settings
TextReaderPageView makeUIView/updateUIView/makeCoordinator witness ──?> 上述函数
0x100245ddc 分页完成 ──?> CoreText page state update / setNeedsDisplay
Coordinator weak page object ──?> CoreTextPageUIView 的严格类身份
TXTReaderContainerView ──?> 任意节点（类型本身未证实）
```

### 3. 可实现伪代码（仅忠实表达已证实机器动作）

```c
// 仅三 signature 的写入/生命周期是确定的；state aggregate 字段语义未知。
void install_signature_pairs(Coordinator *c, Aggregate150 *s) {
    c->layoutSignature     = copied_string_pair_or_object(s); // 0x1003a2148..2178; c+0x28
    c->attributedSignature = s->pair_at_0x130;                // 0x1003a217c..21a0; c+0x38
    c->colorSignature      = s->pair_at_0x140;                // 0x1003a21a4..21c8; c+0x48
    ensure_weak_page_object(c);                               // bl 0x1003a1f34 @0x1003a21cc
}

// Core Text 更新路径：真实 receiver/type selector 仍待 method-list 绑定。
void update_coretext_page_state(Object *page, NSAttributedString *text,
                                RangePair range) {
    if (text != page->lastAttributedText) {
        page->cachedFramesetter = CTFramesetterCreateWithAttributedString(text);
    }
    page->lastAttributedText = text;
    page->visibleRange = range;
    [page setNeedsDisplay]; // 0x1003a137c..1394
}
```

### 待验证项与下一步建议

1. **SwiftUI witness 表反解**：从 `TextReaderPageView` 的 protocol conformance / `__swift5_proto` 找到 `UIViewRepresentable` witness，绑定 `makeUIView`、`updateUIView`、`makeCoordinator` 的确切入口与 receiver ABI。
2. **Objective-C method list 解码**：对 `CoreTextPageUIView` class/metaclass 的 method list 建 selector→IMP 表，确认 `0x1003d5c50` 是否为 `drawRect:`、`0x1003a1308` 的准确 selector及类归属。
3. **ReaderView metadata offset vector + xref**：先原始导出 `_appliedReaderSettings=+0x1a0` 的 offset slot，再以该实际位移追 `ldr/str` 到 `TextReaderPageView.settings` 的 aggregate construction。
4. **分页返回值消费者**：继续解 `0x1002236a0`、`0x10035e508` 返回三寄存器后的闭包/间接调用，查找是否最终调用 `0x1003a1308` 或 UIKit invalidation。
5. **弱页面对象 classref/selref**：解 `0x1003a1fc8..204c` 所载 classref 与 init selector；只有该步完成才可命名 Coordinator 承载的具体 UIKit 视图。
