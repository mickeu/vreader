# TXT 阅读宿主结构补证（第 127 轮）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base=`0x100000000`）。本文所有地址为 VA，fileoff=`VA-0x100000000`；本机 r2 需 `-e bin.relocs.apply=true` 才有 Swift/ObjC 类注解与节名。

**结论先行（三条，均带指令依据）**

1. **纠错**：前几轮当作 `TextReaderPageView` / `Coordinator` 的 `0x1003a1c6c` / `0x1003a207c` / `0x1003a1f34` 代码族，实际是 **`ReaderFormattedTextView`（UIViewRepresentable）→ `ReaderSelectableTextView`（UITextView 子类）** 的装配路径；所用 field-offset 向量 `0x100b7c6a0..` 属 `ReaderSelectableTextView`（14 字段，instanceSize `0xb0`），不是任何 `Coordinator` 的槽位。前轮把三组 16-byte closure pair 读成 String（`layoutSignature` 等），本轮按偏移落到真实字段：`selectionActionHandler(+0x28)`、`tapActionHandler(+0x38)`、`selectionStateChangeHandler(+0x48)`。
2. **新闭合**：真正的 `TextReaderPageView` 是另一套代码族——`makeUIView=0x1003a16d4`（创建 `CoreTextPageUIView`，写 backgroundColor/setOpaque）、`updateUIView=0x1003a1778 → 0x10039fc98`（逐字段读点已全部定位）、`makeCoordinator=0x1003a17c8`（分配 `TextReaderPageView.Coordinator`，instanceSize `0xc8`）。字段物理偏移由 struct metadata `0x100b2de00` 逐项读出（总长 `0x128`）。
3. **新闭合**：CoreText 输入链为 `updateUIView → 0x1003a08dc(生成 NSAttributedString) → Coordinator.attributedText(+0xb0) → 0x1003a1308(写 CoreTextPageUIView+0x8/+0x10/+0x20, CTFramesetterCreateWithAttributedString, setNeedsDisplay) → drawRect: 0x1003a1be0 → 0x1003d5bb8(CTFrameDraw)`；`makeCoordinator` 初值 `+0xb0` 为 `initWithString:` 的空串对象。

---

## 已闭合（带证据）

### A. 纠错：`0x1003a1c6c` 族 = ReaderFormattedTextView → ReaderSelectableTextView

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x1009db5dc + 0xc + s32(0x1009db5e8)` = `0x1003a5904` | `ReaderSelectableTextView` 描述符的 accessFunction（类型 metadata 入口）就是 `0x1003a5904`。 |
| `0x1003a590c adrp x0,0x100b68000`; `0x1003a5910 add x0,x0,0xe18`; `bl objc_opt_self` | 该入口返回类对象 `0x100b68e18`。 |
| `0x100b68e18 +0x20 = 0x40000000b68dba` → class_ro `0x100b68db8`；`0x100b68db8+0x18 → 0x1009bf3a0` = `_TtC10txt_reader24ReaderSelectableTextView`；instanceSize `0xb0` | `0x1003a1c6c` 里 `bl 0x1003a5904; swift_getObjCClassFromMetadata; objc_allocWithZone`（`0x1003a1c90..1c98`）分配的对象是 **`ReaderSelectableTextView`**，不是 CoreText 页视图、也不是 Coordinator。 |
| `0x1003a1d9c..1da0 objc_retain_x20; mov x21,x0`；`0x1003a1dbc mov x20,x19`；`0x1003a1dc0 bl SwiftUI.UIViewRepresentableContext.coordinator...vg`；`0x1003a1dd0..1dd8 objc_msgSend(x0=x21,sel 0x100b64608,x2=coordinator)`，selref `0x100b64608`=`setDelegate:` | 新视图的 delegate 直接取 `UIViewRepresentableContext.coordinator`。 |
| `0x1003a1e00 sel 0x100b646d0=clearColor`→`0x1003a1e24 sel 0x100b646d8=setBackgroundColor:`；`0x1003a1e40 sel 0x100b65400=setEditable:(w2=0)`；`0x1003a1e54 sel 0x100b648d8=setScrollEnabled:(w2=0)`；`0x1003a1e74 sel 0x100b65410=setTextContainerInset:`(d0..d3 取 `*0x100b18c58`)；`0x1003a1eb0 sel 0x100b652c0=textContainer`→`0x1003a1ecc sel 0x100b65418=setLineFragmentPadding:(d0=0)`；`0x1003a1ecc sel 0x100b64db8=setLineBreakMode:(x2=0)`；`0x1003a1ee8..1f0c` 两个 priority（250/0 轴、1000/1 轴，sel `0x100b65488/490`） | 该对象被按 UITextView 配置：禁编辑、禁滚动、零 textContainerInset/liveFragmentPadding、clear 背景。**足以证明它是 TextView 型选择层，而非 CoreText 绘制层。** |
| 偏移向量 `0x100b7c6a0..0x100b7c708` 的 qword（u32）：`0x8,0x10,0x18,0x20,0x28,0x38,0x48,0x58,0x60,0x80,0x89,0x90,0x98,0xa8` | 与 `ReaderSelectableTextView` field descriptor `0x100aa84e8`（14 条）一一对齐，且 ≤ instanceSize `0xb0`。 |
| field descriptor 顺序（`0x100aa84e8`，14 字段）：`paintedLines, paintedSelectionLines, selectionAnnotations, selectionBaseOffset, selectionActionHandler, tapActionHandler, selectionStateChangeHandler, installedTapGesture, cachedSelectionPayload, cachedSelectionBaseOffset, isApplyingProgrammaticContent, programmaticEditMenuInteraction, programmaticEditMenuPoint, requestedReaderText` | 由此得到槽位语义：`+0x18 selectionAnnotations`、`+0x20 selectionBaseOffset`、`+0x28 selectionActionHandler`、`+0x38 tapActionHandler`、`+0x48 selectionStateChangeHandler`、`+0x58 installedTapGesture`（descriptor 类型 `So22UITapGestureRecognizerCSgXw`，即 weak）。 |
| `0x1003a1cac ldr x8,[x21,0x110]`→`0x1003a1cbc str [x20+slot(0x6b8)=0x20]`；`0x1003a1ccc ldr x0,[x21,0x118]`→`0x1003a1cdc str [x20+slot(0x6b0)=0x18]`；`0x1003a1d48..1d5c`(+0x130→0x38)；`0x1003a1d74..1d88`(+0x140→0x48) | `0x1003a1c6c` 把入参 aggregate 的 `+0x110/+0x118/+0x130/+0x140` 填入视图的 `selectionBaseOffset/selectionAnnotations/tapActionHandler/selectionStateChangeHandler`。 |
| `0x1003a1d1c..1d2c`：`add x8,x20,slot(0x6c0)=0x28`；`ldp x23,x24,[x8]`；`stp x9(0x100414058),x22,[x8]`，其中 `x22=swift_allocObject(0x160)+memcpy(+0x10, x21, 0x150)`（`0x1003a1cf4..1d10`） | `+0x28` 是 16-byte closure pair（函数指针 `0x100414058` + 装箱的 aggregate 副本），**不是 String**。 |
| `0x1003a1f34` 读 `slot(0x6c8)=0x38`（x19=tapActionHandler）与 `slot(0x6d8)=0x58` 的 `swift_unknownObjectWeakLoadStrong`；`cbz x19 → 0x1003a1f84`；`cbz x2 → 0x1003a1fc0` 分配并 `swift_unknownObjectWeakAssign` 写回 `+0x58`（`0x1003a2044..204c`） | 该函数语义 = 「tapActionHandler 非空且 installedTapGesture 为空时补装手势」；与 `UITapGestureRecognizer` weak 字段吻合。 |
| `0x1003a1c6c` 的入参 aggregate 大小 `0x150`：`0x100b309f0` = `ReaderBlockText` struct metadata（desc rel `0x9dbc6c`，field offsets 自 `0x100b30a00`：`0x0(text),0x10(blockType),0x18(settings),0xe0(width),0xe8(textColor),0xf0(isSelectable),0xf8(title),0x108(suppressFirstLineIndent),0x110(baseOffset),0x118(annotations),0x120(onSelectionAction),0x130(onTapLocation),0x140(onSelectionStateChange)`）；`0x100b31248` = `ReaderFormattedTextView` metadata，同一组偏移 | 与 `0x1003a1c6c` 读 `+0x110/+0x118/+0x120/+0x130/+0x140` 完全吻合：`baseOffset`→`selectionBaseOffset`、`annotations`→`selectionAnnotations`、`onSelectionAction`→`selectionActionHandler`、`onTapLocation`→`tapActionHandler`、`onSelectionStateChange`→`selectionStateChangeHandler`。两个 struct 布局/长度（0x150）相同，`ReaderBlockText`/`ReaderFormattedTextView` 各自 metadata 存在；谁直接调用 `0x1003a1c6c` 仍未静态绑定（见未证实）。 |
| `0x1003a2f84`：`memcpy(sp, x20, 0x150)`→`bl 0x1003a1c6c`；`0x1003a2fcc`：`memcpy(sp,x20,0x150)`→`bl 0x1003a207c`；`0x1003a301c`：`bl 0x1003a2f64`（= `ReaderFormattedTextView.Coordinator` metadata accessor，类对象 `0x100b68c98`，ro name `_TtCV10txt_readerP33_...23ReaderFormattedTextView11Coordinator`）+ `objc_allocWithZone` + `init` | 三个函数按行为分别是 `ReaderFormattedTextView` 的 `makeUIView` / `updateUIView` / `makeCoordinator`。三者被 `0x10098ea38/0x10098ea90/0x10098ea98/0x10098eaa8` 等相对表项引用（witness 区）。 |

### B. `TextReaderPageView` 的 ABI 布局（本轮新闭合）

| 项 | 证据 | 结论 |
|---|---|---|
| nominal descriptor | `0x1009db754`（name→`TextReaderPageView`），accessFunction `0x1003b3bb4`，field descriptor `0x100aa8af8` | 与前轮一致。 |
| struct metadata | `0x100b2de00: 54 b7 9d 00 00 00 06 00`（kind/desc relative）+ 0x100b2de08 起 u32 序列 `0x0,0x10,0xd2,0xd8,0xe8,0xf0,0x108,0x110,0x118,0x120` | 这 10 个 u32 是 10 个字段的字节偏移。 |
| 值尺寸 | `0x100b2ddd0 = 0x128`、`0x100b2ddd8 = 0x128`（VWT size） | 结构体总长 `0x128`，与 `0x1003a1778` 的 `mov w2,#0x128; bl memcpy` 一致。 |
| 字段/偏移 | 见下表 | 这是本轮后续全部读点的基准。 |

| # | 字段 | 偏移 | 类型（descriptor/typeref） |
|---:|---|---:|---|
| 0 | `text` | `+0x00` | `String`（`SS`） |
| 1 | `settings` | `+0x10` | 复合结构（`0x10..0xd2`，0xc2 字节；typeref `0x100a5d040`） |
| 2 | `blockType` | `+0xd2` | 1 字节读取（descriptor 类型串 `0x100a14584`） |
| 3 | `title` | `+0xd8` | `String`（0xd8..0xe8） |
| 4 | `layoutWidth` | `+0xe8` | 8 字节（`ldr d0,[x27,0xe8]`） |
| 5 | `pageTextRange` | `+0xf0` | 16 字节（`ldp x8,x19,[x27,0xf0]`）；覆盖 `0xf0..0x100`，并在 `+0x100` 有 1 字节 flag（`ldrb w8,[x27,0x100]`） |
| 6 | `textColor` | `+0x108` | `UIColor` |
| 7 | `backgroundColor` | `+0x110` | `UIColor` |
| 8 | `annotations` | `+0x118` | `Array<?>`（count 在 `[array+0x10]`） |
| 9 | `absoluteStartOffset` | `+0x120` | `Int`（8 字节） |

### C. TextReaderPageView 的 makeUIView / updateUIView / makeCoordinator 实体

| 入口 | 关键指令 | 语义（按机器行为） |
|---|---|---|
| `0x1003a16d4`（makeUIView） | `0x1003a16e4 ldr x19,[x20,0x110]`；`0x1003a16e8 bl 0x1003a1c4c`（`CoreTextPageUIView` metadata accessor，`objc_opt_self(0x100b68bd0)`）→`swift_getObjCClassFromMetadata`→`objc_allocWithZone`→`0x1003a16f8 sel 0x100b64548=init`；`0x1003a1710 sel 0x100b646d8=setBackgroundColor:`(x2=x19)；`0x1003a1720 sel 0x100b64c90=CGColor`(x0=x19)→`CGColorGetAlpha`→`fcmp d8,1.0; cset w2,ge`→`0x1003a1754 sel 0x100b647e8=setOpaque:` | `x20 = self`（swiftself 约定指向 `TextReaderPageView` 值），读取 `backgroundColor(+0x110)`，new `CoreTextPageUIView`，设置其背景色与 `opaque = (alpha>=1.0)`，返回该 view。 |
| `0x1003a1778`（updateUIView） | `0x1003a1794..0x1003a17a0 memcpy(sp+8, x20, 0x128)`；`0x1003a17a4 add x20,sp,8`；`0x1003a17a8 mov x0,x21`；`0x1003a17ac mov x1,x19`；`0x1003a17b0 bl 0x10039fc98` | `x0=view, x1=context`，把 self 拷贝到栈并把 `x20` 指向副本（swiftself 寄存器），进入更新主体。 |
| `0x1003a17c8`（makeCoordinator） | `0x1003a17e0 bl 0x1003a15f8`（= `TextReaderPageView.Coordinator` metadata accessor，`objc_opt_self(0x100b7c580)`）；`0x1003a17e4..17ec swift_allocObject(size 0xc8, align 7)`；`0x1003a17f8..0x1003a1820` 清 `+0x10..+0x30`、`+0x30=1`、清 `0x38..0xa8`、`+0xa8=0`；`0x1003a1824..0x1003a1830` 取 classref `0x100b66168` → `objc_allocWithZone`；`0x1003a1844..0x1003a1854 sel 0x100b64e98=initWithString:`；`0x1003a1864 str x21,[x20,0xb0]`；`0x1003a1860 stp xzr,xzr,[x20,0xb8]`；`0x1003a1868 str x20,[x19]` | 分配并初始化 `Coordinator`：`+0xb0` = 新建的 attributed 对象（`initWithString:`，来自桥接的静态空串），`+0xb8..0xc8` = 空 `String`，其余清空；返回值经 `x8` 间接写回（`str x20,[x19]`）。 |

**Coordinator 类对象与偏移**：
- 类对象 `0x100b7c580`（`isa=0x100b7c540` 元类；`data=0x40000000b5161a`→class_ro `0x100b51618`，name `_TtCV10txt_readerP33_ED8A40D0EE66C74C0CD293F5FB0B937B18TextReaderPageView11Coordinator`，instanceSize `0xc8`）。
- `0x100b7c5c0` 起：`desc.rel 0x9db504` 后依次 `0x10, 0x38, 0xb0, 0xb8` → 字段偏移向量。

| 偏移 | 字段 | 宽度依据 |
|---:|---|---|
| `+0x10` | `layoutSignature` | 到 `0x38` 共 `0x28` 字节（含 `+0x30` 的 1 字节 flag，见 0x1003a0588 `ldrb w25,[x0,0x30]`） |
| `+0x38` | `attributedSignature` | 到 `0xb0` 共 `0x78` 字节（`0x1003a0104..0x1003a0138` 整块拷贝 `0x38..0xa8`） |
| `+0xb0` | `attributedText` | 对象指针（`0x1003a0550 ldr x20,[x19,0xb0]` / `0x1003a0554 str x0,[x19,0xb0]`） |
| `+0xb8` | `colorSignature` | `String` 16 字节（`0x1003a0524..0x1003a0528 stp x9,x8,[x0,0xb8]`） |

**Witness 相对表项**（`__TEXT.__const`，4-byte relative）：`0x10098c338 → 0x1003a16d4`（+0x110→makeUIView）、`0x10098c340 → 0x1003a1778`（updateUIView）、`0x10098c348 → 0x100415d44`、`0x10098c350 → 0x1003a17c8`（makeCoordinator）、`0x10098c358..0x10098c380` 另有 `0x10007b64c/0x100078088/0x10007b654/0x10007b658/0x1000c63b4/0x1000c63e4`。表头区 `0x10098c308 → 0x100b31a31`（协议描述）、`0x10098c30c → 0x1009db754`（TextReaderPageView 描述符）。**"makeUIView/updateUIView/makeCoordinator" 的名字是按行为/ABI 认定，非符号名**（见未证实）。

### D. `0x10039fc98`（updateUIView 主体）逐字段读点

| 字段（偏移） | 读点指令 | 后续流向 |
|---|---|---|
| `text(+0x00)` | `0x10039fd38 ldp x0,x26,[x27]`（另有 `0x10039fd5c ldp x21,x26,[x27]`） | `getter UTF16View.count`（`0x10039fd44/68/80`）→ 可视字符数夹限。 |
| `backgroundColor(+0x110)` | `0x10039fccc ldr x19,[x20,0x110]` | `0x10039fcdc objc_msgSend(sel 0x100b646d8=setBackgroundColor:, x2=x19)`；`0x10039fcec sel 0x100b64c90=CGColor`→`CGColorGetAlpha`→`fcmp d8,1.0; cset w2,ge`→`0x10039fd20 sel 0x100b647e8=setOpaque:`。 |
| `layoutWidth(+0xe8)` | `0x10039fd24 ldr d0,[x20,0xe8]` | `fcmp d0,1.0; fcsel d8,1.0,d0,ls`（若 d0≤1.0 取 1.0，否则取 d0，即 max(1.0, layoutWidth)）→ `frinta`→`0x1003a0564 fcvtzs x22,d8`（整数像素）。 |
| `pageTextRange(+0xf0)` / `+0x100` flag | `0x10039fd30 ldrb w8,[x20,0x100]`；`0x10039fd54 ldp x8,x19,[x27,0xf0]` | flag==0 时用 range（负值先夹 0，再夹 `UTF16View.count`：`0x10039fd58 bic`、`0x10039fd70 csel`）；flag!=0 时取整串 UTF16 长度。 |
| `title(+0xd8)` | `0x10039fe34 ldp x8,x28,[x27,0xd8]` | 入栈（`str x8,[sp,0x20]`）用于后续组装（标题/段落）。 |
| `settings(+0x10..)` | `0x10039fe3c ldr d10,[x27,0x10]`；`0x10039fe40 ldp x19,x20,[x27,0x18]`；`0x10039fe44 ldr d11,[x27,0x28]`；`0x10039fe48 ldrb w22,[x27,0x38]`；`0x10039fe4c ldr d9,[x27,0x40]` | 5 段值进入后续函数（`0x100029c5c`/`0x1003d6e64` 等的参数块）用于生成「签名」结构。 |
| `annotations(+0x118)` | `0x10039ff30 ldr x23,[x27,0x118]`；`0x10039ff34 ldr x19,[x23,0x10]`（数组 count） | 逐元素处理（`0x10039ff84..0x1003a00a0`）并写进待比较的 aggregate。 |
| `blockType(+0xd2)` | `0x10039fff8 ldrb w22,[x27,0xd2]` | 与 `+0xd0` 处 2 字节一起进入字符串 switch。 |
| `textColor(+0x108)` | `0x1003a00e0 ldr x0,[x27,0x108]`；`0x1003a00e4 bl 0x1003d54f4` | 返回 pair（`stp x1,x0,[sp,0x20]`），随后 `0x1003a0524..0x1003a0528 stp x9,x8,[x0,0xb8]` 写入 `Coordinator.colorSignature`。 |

**Coordinator 交互（同一函数）**：

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x1003a00d8 / 0x1003a00f8 / 0x1003a0100 / 0x1003a0518 / 0x1003a0540 / 0x1003a0578 / 0x1003a05a4 / 0x1003a05c8` | 反复 `bl SwiftUI.UIViewRepresentableContext.coordinator...vg` | 从 context（入参 x1→x25）取 Coordinator，共 10 处调用（统计见「证据索引」）。 |
| `0x1003a0104..0x1003a0128` | `ldur q0,[x19,0x38]` … `ldr x8,[x19,0xa8]` | 把 Coordinator 的 `attributedSignature`（0x38..0xa8 = 0x78B）整体拷贝到栈，用于 `0x100029c5c`（Equatable 比较）。 |
| `0x1003a04c0..0x1003a04ec` | `stp x24,x28,[x19,0x38]` … `str x8,[x19,0xa8]` | 若签名变化则把新 `attributedSignature` 写回 Coordinator `+0x38..`。 |
| `0x1003a0524..0x1003a0528` | `stp x9,x8,[x0,0xb8]` | 写 `colorSignature`。 |
| `0x1003a054c` / `0x1003a0550..0x1003a0554` | `bl 0x1003a08dc`；`ldr x20,[x19,0xb0]`；`str x0,[x19,0xb0]` | 生成新的 `NSAttributedString` 并替换旧 `attributedText`，随后 `objc_release_x20`（`0x1003a0560`）。 |
| `0x1003a0580..0x1003a0588` | `ldp x24,x23,[x0,0x10]`；`ldp x20,x19,[x0,0x20]`；`ldrb w25,[x0,0x30]` | 读取旧 `layoutSignature`（`+0x10..+0x30`）。 |
| `0x1003a0624..0x1003a0678` | 逐项 `cmp` + 与 CoreTextPageUIView 内 `+0x8/+0x10/+0x20`（经 `0x100b7c5f8/600/608` 槽）比较 | 判断是否需要刷新绘制状态（这些槽是 CoreTextPageUIView 的 `attributedText/visibleRange/cachedFramesetter`）。 |
| `0x1003a0594..0x1003a05b8` | `stp x27,x23,[x0,0x10]`；`stp x8,x22,[x0,0x20]`；`strb wzr,[x0,0x30]` | 写入新 `layoutSignature` 并清 `+0x30` flag。 |
| `0x1003a05c0..0x1003a05f4` | `ldr x8,[x19,0xb0]`→`objc_retain`→`x0=x21`；`x1=x27`；`x2=x23`；`x20=x24`（= `ldr x24,[sp,0x18]`，而 `[sp,0x18]` 在 `0x10039ff2c str x23` 由入口 x0 存下，即 view）；`bl 0x1003a1308` | 只有在判定需要时，才把 ⟮NSA ttributedString, range pair, view⟯ 交给 CoreText 状态安装函数。 |

### E. `0x1003a08dc`（attributed string 构造）的字段读点

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x1003a0990..0x1003a09c0` | `ldp q0,q1,[x20,0xb0]`；`ldrh w8,[x20,0xd0]`；`ldp q0,q1,[x20,0x70]`；`ldp q1,q0,[x20,0x90]`；`ldp q0,q1,[x20,0x30]`；`ldp q1,q0,[x20,0x50]`；`ldp q1,q0,[x20,0x10]` | 把 `settings` 区块（`+0x10..+0xd2`）整块拷入栈上局部变量（`+0xb0..+0xd0` 以 16B 对齐；`+0xd0` 用 `ldrh` 取 2 字节）。 |
| `0x1003a0aec` | `ldr x24,[x20,0x108]` | `textColor` → 构造 attribute 值。 |
| `0x1003a0f30` | `ldrb w8,[x20,0x100]` | `pageTextRange` 的 flag 分支。 |
| `0x1003a0f58` | `ldp x8,x24,[x20,0xf0]` | `pageTextRange` 本体（store 到 `[x19+0x88]`）。 |
| `0x1003a0f60` | `ldr x8,[x20,0x118]`；`0x1003a0f64 ldr x28,[x8,0x10]` | `annotations` 数组（count 判空 `cbz x28 → 0x1003a12bc`），非空则逐段附加属性。 |
| `0x1003a0f6c` | `ldr x9,[x20,0x120]`；`0x1003a0f70 str x9,[x19,0xa0]` | **`absoluteStartOffset` 唯一已定位读点**：写入 builder 对象 `+0xa0`（该 builder 后续被 `0x1003a0f8c` 起的常量表填充，并用于范围换算）。 |

> 注：`text` 本体在 `0x1003a08dc` 内未见独立读取（由 `0x10039fc98` 的 `0x10039fd38/0x10039fd5c` 消费并做长度夹限）；`0x1003a08dc` 以 `0x1001bca64` 建对象（`0x1003a0918`）后填充，末段 `0x1003a0f74..0x1003a1044` 用 `0x100b1xxxx`/`0x10098000+` 常量初始化 builder。

### F. `0x1003a1308`：CoreText 页面状态安装（draw 输入）

`CoreTextPageUIView`（desc `0x1009db540`，access `0x1003a1c4c`，class_ro name 见证据索引）字段偏移：`0x100b7c5f8=0x8`（`attributedText`）、`0x100b7c600=0x10`（`visibleRange`，16B）、`0x100b7c608=0x20`（`cachedFramesetter`）；instanceSize `0x28`。

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x1003a131c..0x1003a1324` | `mov x19,x2; mov x21,x1; mov x22,x0` | 入参：`x0`=新 `NSAttributedString`，`x1,x2`=range pair，`x20`=view。 |
| `0x1003a1330..0x1003a1338` | `ldr x24,[x20,slot(0x5f8)=0x8]`；`cmp x24,x0`；`b.eq 0x1003a135c` | 文本对象没变则跳过重建。 |
| `0x1003a1340..0x1003a1354` | `bl CTFramesetterCreateWithAttributedString`；`ldr x9,[x20,slot(0x608)=0x20]`；`str x0,[x20,0x20]`；`objc_release_x9` | 重建 `cachedFramesetter` 并释放旧的。 |
| `0x1003a135c..0x1003a1364` | `str x22,[x20,0x8]`；`objc_retain_x22`；`objc_release_x24` | 写入 `attributedText`。 |
| `0x1003a1370..0x1003a1374` | `add x8,x20,slot(0x600)=0x10`；`stp x21,x19,[x8]` | 写入 `visibleRange`。 |
| `0x1003a1378..0x1003a1394` | `ldr x1,[0x100b652b8]`（`setNeedsDisplay`）；`mov x0,x20`；`b objc_msgSend` | 触发重绘。 |

`CoreTextPageUIView.drawRect:` = `0x1003a1be0`（方法表标注 `method.txt_reader.CoreTextPageUIView.drawRect::`；`0x1003a1bfc bl 0x1003d5bb8`）；`0x1003d5bb8` 内即前轮闭合的 `CTFrameGetVisibleStringRange` / `CTFrameDraw` 序列。`layoutSubviews` = `0x1003a1b84`，结尾 `0x1003a1bc0 sel 0x100b652b8=setNeedsDisplay`。

### G. TXT 阅读宿主类表（本轮以 metadata/descriptor 复核）

| 类型 | 位置 | 字段（声明顺序） |
|---|---|---|
| `PageCurlPageController : UIViewController` | desc `0x1009dc36c`（class 1197 objc `0x100b7f910`，方法表 `0x10042b8b4..0x10042bc7c`） | `pageID, absoluteStartOffset, pageView` |
| `PageCurlContentUIView : UIView` | desc `0x1009dc3a8`（objc `0x100b7f970`） | `backgroundImageView, backgroundSettings, drawsBackdrop, backgroundSize, titleLabel, textView, selectionOverlay` |
| `PageCurlReaderView`（值类型） | desc `0x1009dc408` | 26 项：`pageMode,currentPage,previousPage,nextPage,settings,textColor,backgroundColor,annotations,onSelectionAction,onSelectionStateChange,suppressUpdateAnimation,automaticTurnRequest,visualPullOffset,bookmarkGestureEnabled,onPreviousPage,onNextPage,onPullDownOffset,onPullDownBookmark,onToggleControls,isAtEnd,isPageReady,isSceneActive,onForegroundRecoveryFailure,onManualInteraction,onMissingAdjacentPage,onCommitPreparedPage` |
| `PageCurlReaderView.Coordinator : NSObject` | desc `0x1009dc324`，objc 类 `0x100b7f8a0`，方法表 `0x1004223ac..` | 46 项（关键）：`parent, pageController, displayedPageID, displayedSortKey, styleCacheKey, isInteracting, isTapLocked, sceneIsActive, lastAutomaticTurnRequest, usesCustomBackside, queuedTapDirections, programmaticSwipe, curlTempo, speedRamp…, preparedFronts, preparedBacks, frontPreparationScheduled, pendingColdTurn, pendingLogicalDirection, pendingGestureTarget, pendingGestureOrigin, pendingGestureStyle, nativeTransitionActive, nativeCornerPreviewCancelled, panGeneration, unclaimedPanOrigin, unclaimedPanContinuesPreviousTurn, needsForegroundPagerRebuild, recoveryFailureReported, bookmarkPanOrigin, upwardOriginID, transitionID, disconnected, suspendedPagingGestures, subordinatedGestureIDs, curlDimmingView, curlDimmingActive, nightCurlDimmingAlpha, $__lazy_storage_$_pagingTapGesture, $__lazy_storage_$_upwardPanGesture, $__lazy_storage_$_bookmarkPanGesture, $__lazy_storage_$_unclaimedPanGesture` |
| `ReaderSelectableTextView : UITextView` | 见 A 节 | 14 字段（见 A 节） |
| `ReaderPagedSurfaceView`（值类型） | desc `0x1009dbc50` | 15 项：`pageMode,currentPage,settings,textColor,backgroundColor,pageTurnDirection,suppressAnimation,annotations,onSelectionAction,onSelectionStateChange,onPreviousPage,onNextPage,onPullDownOffset,onPullDownBookmark,onToggleControls` |

- `0x10042bcb8`（`PageCurlPageController` 类型 metadata 入口）被 8+ 个 `bl` 调用点引用（如 `0x1004197b8`、`0x10041a270`、…）；`0x1004197b8` 处上下文是 `Array` 遍历 + `swift_dynamicCastClass` 过滤 —— 运行期按类型从控制器数组筛出 `PageCurlPageController` 实例（`0x1004197b0..0x1004197d8`）。
- `0x10042c05c`（`PageCurlContentUIView` 入口）被 `0x100417d90 / 0x10041cc28 / 0x10042a630` 调用。

### H. 翻页缓存与页面对象（已闭合到「对象」层，未闭合到「key→对象」指令级）

- `ReaderPageRangeMemoryCache`：既有闭合（`NSCache` `countLimit=96`、`totalCostLimit=30000`；key 由 `0x10021fcd8..0x10021fce8` 的 `0x100243bec` 生成并 `NSString` 化；generation 等值门 `0x10021fcc4 cmp x19,x23; b.ne`）。该轮新增的是：**每页宿主对象就是 `PageCurlPageController`（`pageID/absoluteStartOffset/pageView`）**，其 `pageView` 即页视图（`CoreTextPageUIView` 由 `0x1003a16d4` 创建；若是选择层则由 `0x1003a1c6c` 创建的 `ReaderSelectableTextView`）。
- `PageCurlReaderView.Coordinator` 具备 `preparedFronts/preparedBacks`（前/后页预备）与 `displayedPageID/displayedSortKey/styleCacheKey`（当前页键）三个缓存族槽位；其字段名由 field descriptor `0x100aaa120` 逐项读出。

---

## 未证实

1. **witness 表到 Swift 协议要求名的一一映射**：`makeUIView/updateUIView/makeCoordinator` 是按「行为 + ABI（swiftself=x20、初始化调用序列）」认定，未解出 `__swift5_proto` 的 conformance descriptor → requirement 名。`0x100415d44`、`0x10007b64c`、`0x100078088` 等 8 个槽位业务名未证实。
2. **谁构造 `TextReaderPageView` 并传入 `0x1003a16d4`**：无 direct `bl` 到 `0x1003a16d4/0x1003a1778`（只有 `__TEXT.__const` 的相对表项 `0x10098c338/0x10098c340`）；`ReaderPagedSurfaceView` / `PageCurlContentUIView` 里哪个 SwiftUI body 产出该值未闭合。
3. **ReaderBlockText 与 ReaderFormattedTextView 的归属**：两个 struct 布局/尺寸完全相同（0x150，metadata `0x100b309f0` / `0x100b31248`），`0x1003a1c6c` 的调用方（`0x1003a2f84` 的 self 实参类型）只有 `ReaderFormattedTextView.Coordinator` 类名旁证，未静态绑定到具体一个是「传入者」。
4. **`0x1003a207c`（ReaderFormattedTextView.updateUIView 主体）逐指令未复核**：前轮把它读成「写三 String 签名」，本轮据字段偏移判定是写 `selectionActionHandler/tapActionHandler/selectionStateChangeHandler`，但该函数本身尚未逐条重读并据此改写「+0x12x 输入 aggregate 的字段来源」。
5. **annotation 元素类型与绘制语义**：`annotations` 元素 nominal type 未证实（`Array<?>`），`0x1003a08dc` 的循环体（`0x1003a0f60..0x1003a12bc`）已确认读 count 与迭代，但「每条 annotation 映射成什么 attribute / 画在下划线还是背景」未闭合。
6. **`settings` 内部字段**：`ReaderSettings` 逐字段偏移/名字未全部映射（本轮只确认 `TextReaderPageView.settings` 占 `+0x10..+0xd2`，且 `0x10039fe3c..4c` 读 `+0x10/+0x18/+0x28/+0x38/+0x40` 五段；这些值如何形成字体/行距/颜色未闭合）。
7. **`0x1003a1308` 与翻页缓存的实际时序**：`0x100245ddc` 真分页 → page 对象 → `0x1003a1778 updateUIView` 的静态边仍未找到（真分页仍只有两个 direct caller，且都不在本区域）。
8. **`PageCurlPageController` 三个字段的物理偏移**：只从 field descriptor 得到名字与顺序，未从类 metadata 读出 offset 向量；`pageView` 何时被赋 `CoreTextPageUIView` 未取证。
9. **`preparedFronts/preparedBacks` 的读写点、`displayedPageID` 的更新点**：只有字段名与类型族，未找到 store/load 指令。
10. **`CoreTextPageUIView.visibleRange` 的绘制消费方式**：`drawRect:`→`0x1003d5bb8` 已知，但 `0x1003d5bb8` 如何从 `+0x10` 取 range 并与 `CTFrameGetVisibleStringRange` 配合未逐条复核。

---

## 证据索引

**结构/元数据原始地址**
- `TextReaderPageView` desc `0x1009db754`；fielddesc `0x100aa8af8`；metadata `0x100b2de00`；access `0x1003b3bb4`；VWT size `0x100b2ddd0/0x100b2ddd8 = 0x128`。
- `TextReaderPageView.Coordinator` desc `0x1009db504`；fielddesc `0x100aa8430`；类对象 `0x100b7c580`；元类 `0x100b7c540`；class_ro `0x100b51618`；偏移向量 `0x100b7c5d0.. = 0x10/0x38/0xb0/0xb8`；access `0x1003a15f8`；instanceSize `0xc8`。
- `CoreTextPageUIView` desc `0x1009db540`；fielddesc `0x100aa8470`；类对象 `0x100b7c610`；方法表 `0x1003a1940..0x1003a1c14`（initWithFrame 0x1003a1940、initWithCoder 0x1003a1b24、didMoveToWindow 0x1003a1b48、layoutSubviews 0x1003a1b84、drawRect: 0x1003a1be0、cxx_destruct 0x1003a1c14）；偏移槽 `0x100b7c5f8=0x8 / 0x100b7c600=0x10 / 0x100b7c608=0x20`。
- `ReaderSelectableTextView` desc `0x1009db5dc`；fielddesc `0x100aa84e8`；类对象 `0x100b68e18`；class_ro `0x100b68db8`；name `0x1009bf3a0`；access `0x1003a5904`；14 槽向量 `0x100b7c6a0..0x100b7c708`；instanceSize `0xb0`。
- `ReaderBlockText` desc `0x1009dbc6c`；fielddesc `0x100aa9bd0`；metadata `0x100b309f0`；field offsets `0x100b30a00..`；`ReaderFormattedTextView` desc `0x1009db838`；fielddesc `0x100aa8a4c`；metadata `0x100b31248`。二者 13 字段 / 0x150。
- `PageCurlPageController` desc `0x1009dc36c`；`PageCurlContentUIView` desc `0x1009dc3a8`；`PageCurlReaderView` desc `0x1009dc408`；`PageCurlReaderView.Coordinator` desc `0x1009dc324` / fielddesc `0x100aaa120` / objc `0x100b7f8a0`；`ReaderPagedSurfaceView` desc `0x1009dbc50`。

**关键指令区（r2 `-e bin.relocs.apply=true -c 's <addr>; pd N'` 可复现）**
- `0x1003a16d4..0x1003a1774`（makeUIView）、`0x1003a1778..0x1003a17c4`（updateUIView 壳）、`0x1003a17c8..0x1003a1878`（makeCoordinator）。
- `0x10039fc98..0x1003a0700+`（更新主体；落盘 `/tmp/txtr2/upd.asm`、`/tmp/txtr2/upd2.asm`）。
- `0x1003a08dc..0x1003a1310`（attributed string 构造）。
- `0x1003a1308..0x1003a1394`（CoreText 状态安装）。
- `0x1003a1654`（两枚 0x80 结构比较 → `0x1003d226c`）、`0x1003a1618`（两枚 0x20 结构比较）、`0x1003a187c/0x1003a18cc`（`UIViewRepresentable` 输入 thunk，尾跳 `SwiftUI.UIViewRepresentable...Inputs...FZ`）。
- `0x1003a1c6c..0x1003a1f30`、`0x1003a1f34..0x1003a2068`、`0x1003a207c`（ReaderFormattedTextView 路径）。
- `0x1003a2f84`、`0x1003a2fcc`、`0x1003a301c`、`0x1003a3054`、`0x1003a30a8`、`0x1003a30f8`、`0x1003a3148`。

**selector/classref 解析**
- `0x100b64608=setDelegate:`、`0x100b64548=init`、`0x100b646d0=clearColor`、`0x100b646d8=setBackgroundColor:`、`0x100b65400=setEditable:`、`0x100b648d8=setScrollEnabled:`、`0x100b65410=setTextContainerInset:`、`0x100b652c0=textContainer`、`0x100b65418=setLineFragmentPadding:`、`0x100b64db8=setLineBreakMode:`、`0x100b64c90=CGColor`、`0x100b647e8=setOpaque:`、`0x100b64e98=initWithString:`、`0x100b652b8=setNeedsDisplay`。
- 相对表项扫描（32-bit relative，全文件）：`0x10098c338→0x1003a16d4`、`0x10098c340→0x1003a1778`、`0x10098c350→0x1003a17c8`、`0x10098c3a8→0x1003a1654`、`0x10098ea38→0x1003a30a8`、`0x10098ea40→0x1003a30f8`、`0x10098ea50→0x1003a3148`、`0x10098ea90→0x1003a2f84`、`0x10098ea98→0x1003a2f8c/2fcc`、`0x10098eaa8→0x1003a301c`、`0x10098eab8→0x1003a3054`、`0x100978490→0x1003a2e6c`、`0x1009784a8→0x1003a2f28`。
- `/tmp/txtr2/res.py`（本轮自建：chained-fixup 解码、cstring、rel32 交叉引用扫描、字段偏移打印）。
- 备份：`/tmp/txtr2/upd.asm`（前 421 行）、`/tmp/txtr2/upd2.asm`（前 903 行）、`/tmp/txtr2/region.txt`（0x10039–0x1003c 全量行）。

**调用统计（0x10039fc98 内 `bl` 目标，`pd 900` 统计）**：`SwiftUI.UIViewRepresentableContext.coordinator...vg` ×10、`swift_bridgeObjectRelease` ×11、`swift_release` ×10、`sym.func.100029a38` ×6、`swift_bridgeObjectRetain` ×5、`objc_msgSend` ×5、`sym.func.1000260c8` ×5、`sym.func.1003d6e64` ×4、`sym.func.1001bca64` ×3、`getter UTF16View.count` ×3、`sym.func.1003a1308` ×1、`sym.func.1003a08dc` ×1、`sym.func.1003d54f4` ×1、`CGColorGetAlpha` ×1、`CGRectGetHeight` ×1、`Foundation.UUID...VMa` ×1。

---

## 可直接实现的部分

以下伪代码只表达已被指令证明的行为；标注（推断）的命名按上文「未证实」项理解。

```c
// 1) TextReaderPageView 的 ABI（偏移已证实，字段类型字符串见 §B）
struct TextReaderPageView {            // size 0x128
    /* +0x00 */ SwiftString text;          // 16
    /* +0x10 */ ReaderSettings settings;   // 0xc2 bytes (opaque here)
    /* +0xd2 */ uint8_t blockType;         // ldrb
    /* +0xd8 */ SwiftString title;         // 16
    /* +0xe8 */ double layoutWidth;
    /* +0xf0 */ struct { int64_t a, b; } pageTextRange;  // 16
    /* +0x100*/ uint8_t rangeFlag;         // ldrb (inside pageTextRange tail)
    /* +0x108*/ UIColor *textColor;
    /* +0x110*/ UIColor *backgroundColor;
    /* +0x118*/ SwiftArray annotations;
    /* +0x120*/ int64_t absoluteStartOffset;
};

// 2) Coordinator（0xc8 bytes，类对象 0x100b7c580）
struct Coordinator {
    uint8_t  pad0[0x10];
    uint8_t  layoutSignature[0x28];    // +0x10..+0x38（+0x30 是 1B flag）
    uint8_t  attributedSignature[0x78];// +0x38..+0xb0
    id       attributedText;           // +0xb0  NSAttributedString（initWithString: 空串起步）
    SwiftString colorSignature;        // +0xb8..+0xc8
};

// 3) makeCoordinator（0x1003a17c8）
Coordinator *makeCoordinator_TPV(void) {
    Coordinator *c = swift_allocObject(metadata_TPVCoord, 0xc8, 7);
    memset(c->layoutSignature, 0, 0x28);
    c->layoutSignature[0x20] = 1;                    // +0x30
    memset(c->attributedSignature, 0, 0x78);
    c->attributedText = [[NSAttributedString alloc] initWithString:@""]; // classref 0x100b66168
    c->colorSignature = emptyString();
    return c;
}

// 4) makeUIView（0x1003a16d4）
UIView *makeUIView_TPV(TextReaderPageView *self /*x20*/, Context ctx) {
    CoreTextPageUIView *v = [[CoreTextPageUIView alloc] init];
    [v setBackgroundColor:self->backgroundColor];         // +0x110
    CGFloat a = CGColorGetAlpha(self->backgroundColor.CGColor);
    [v setOpaque:(a >= 1.0)];
    return v;
}

// 5) updateUIView（0x1003a1778 → 0x10039fc98）
void updateUIView_TPV(CoreTextPageUIView *view, Context ctx, TextReaderPageView *self) {
    double w = self->layoutWidth;                          // +0xe8
    if (w <= 1.0) w = 1.0;                                 // fcsel d8,1.0,d0,ls → max(1.0, layoutWidth)
    NSInteger widthPx = (NSInteger)rint(w);
    [view setBackgroundColor:self->backgroundColor];       // +0x110
    [view setOpaque:(CGColorGetAlpha(self->backgroundColor.CGColor) >= 1.0)];
    NSInteger start = max(0, self->pageTextRange.a);        // +0xf0
    NSInteger limit = self->rangeFlag /*+0x100*/ ? 0 : self->pageTextRange.b;
    NSInteger total = self->text.utf16Count;
    NSInteger visible = min(total, max(start, limit));
    Coordinator *c = ctx.coordinator;                      // SwiftUI getter
    // 新旧 attributedSignature / layoutSignature 比较（Equatable 0x100029c5c）
    if (!signatureEqual(c->attributedSignature, buildAttrSignature(self))) {
        NSAttributedString *attr = buildAttributedString(self); // 0x1003a08dc
        id old = c->attributedText;
        c->attributedText = attr;
        c->attributedSignature = buildAttrSignature(self);
        c->colorSignature = colorSignatureOf(self->textColor);   // 0x1003d54f4
        addRelease(old);
    }
    if (!layoutSignatureEqual(c->layoutSignature, buildLayoutSignature(self))) {
        c->layoutSignature = buildLayoutSignature(self);
        c->layoutSignature.flag0x30 = 0;
        // 安装到 CoreText 页面状态（x0=attr, x1/x2=range, x20=view）
        coreTextInstall(view, c->attributedText, visibleRangePair(self));
    }
}

// 6) coreTextInstall（0x1003a1308）
void coreTextInstall(CoreTextPageUIView *view /*x20*/, NSAttributedString *attr, Range r1, Range r2) {
    if (view->attributedText != attr) {                 // +0x8
        CTFramesetterRef fs = CTFramesetterCreateWithAttributedString(attr);
        release(view->cachedFramesetter);               // +0x20
        view->cachedFramesetter = fs;
    }
    view->attributedText = attr;
    view->visibleRange = (r1, r2);                      // +0x10 (16B)
    [view setNeedsDisplay];
}

// 7) attributed string 构造（0x1003a08dc）读点
NSAttributedString *buildAttributedString(TextReaderPageView *self) {
    // settings +0x10..+0xd2 → 局部副本；textColor +0x108
    // rangeFlag +0x100 / pageTextRange +0xf0 → 取子串
    // annotations +0x118：count=[array+0x10]，非空则逐条追加 attribute
    // absoluteStartOffset +0x120 → builder+0xa0（范围换算基址）
    return built;
}
```

**建议下一步（按性价比排序）**
1. 解 `0x10098c304..0x10098c390` 区（conformance + witness）的 `__swift5_proto` 关联，把 `0x1003a16d4/0x1003a1778/0x1003a17c8` 的要求名坐实。
2. 逐条重读 `0x1003a207c`（把「三 String 签名」改为三 handler 闭包写点）并接到 `0x1003a2fcc`。
3. 从 `0x1003a1308` 反向交叉引用找 `0x10039fc98` 之外是否有别的调用方（当前只知本处）。
4. 读取 `PageCurlPageController` 的类 metadata（`0x100b7f910` 附近）拿 `pageID/absoluteStartOffset/pageView` 的 offset，再搜 store 点以闭合「缓存 key → page 对象 → pageView」。
5. `preparedFronts/preparedBacks`（`PageCurlReaderView.Coordinator`）搜读写点，验证是否就是 `ReaderPageRangeMemoryCache` 的消费者。
