# TXT 阅读宿主结构 · 补证 10（第 329 轮）：`TextReaderPageView` 本体（10 字段 / VWT / 两条一致性 / UIViewRepresentable 挂载）+ `0x100984f28` 分页异步链调用面

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13414976 字节，vaddr = `0x100000000 + fileoff`）。
函数边界唯一来源：`/tmp/txtr/r176_fstarts.json`（30460 条）。本轮脚本前缀 `r329_`，全部放 `/tmp/txtr/`。

> 状态：**已完稿**（第 329 轮）

## 结论先行

1. **`TextReaderPageView` 是 `txt_reader` 模块里的一个 10 字段 Swift struct，`size = stride = 0x128`（296 B），字段里没有属性包装器（无 `_xxx` 存储名，10 个 FieldRecord 名就是 `text/settings/blockType/title/layoutWidth/pageTextRange/textColor/backgroundColor/annotations/absoluteStartOffset`）**。类型上下文描述符 `0x1009db754`（`flags=0x51` = Struct + kind17；`NumFields=10`；`FieldOffsetVectorOffset=2`），FieldDescriptor `0x100aa8af8`；访问器 `0x1003b3bb4`（`adrp+add 0x100b2ddf8`，size 0x10 的纯 thunk）返回元数据对象 **`0x100b2ddf8`**（`word0 = 0x200` MetadataKind::Struct、`word1` fixup → `0x1009db754`、`md[-8]` fixup → VWT **`0x100b2dd90`**）。⇒ 任务书里「属性包装存储」这一前提**不成立**，见「更正 1」（§二）。

2. **VWT `0x100b2dd90` = 标准 8 个值见证指针 + `size 0x128` / `stride 0x128` / `flags 0x7fffffff02030007` / `extraInhabitants 0`**（+0x00..+0x38 八个 fixup → `0x10002b868 / 0x1003b35bc / 0x1003b361c / 0x1003b3760 / 0x1003b396c / 0x1003b3974 / 0x1003b3ae0 / 0x1003b3b28`）。`size 0x128` 被机器码二次证实：`0x1003a1778`（`updateUIView`）里 `mov w2, #0x128 ; bl memcpy` 整块拷走 `swiftself`（§二 2.3）。

3. **FOV 向量（`md+0x10`，10×u32）逐字 = `[0, 0x10, 0xd2, 0xd8, 0xe8, 0xf0, 0x108, 0x110, 0x118, 0x120]`**，最后一个字段 `0x120 + 8 = 0x128 = stride` 自洽；字段类型用 typeref 解出：`String / ReaderSettings / BlockType(enum) / String / Double(推测) / _NSRange / UIColor / UIColor / [..] / Int`（§二 2.2）。

4. **两条一致性，都由「16 B 相对一致性描述符 + `u32 计数` + `计数×8 B` 相对见证记录」组成（非 `0x30000` 时无尾随数据）**：
   - **`0x10098c2b8` = `TextReaderPageView : SwiftUI.View`**（Protocol 字段 `0x001a5741` → `0x100b319f9` bit0=1 → 槽 `0x100b319f8` = bind `_$s7SwiftUI4ViewMp`）；`flags(+0xc) = 0x00030000`；计数 `6`，随后 6 条 `{rel32 需求槽, rel32 实现}`：`Body: View` 关联一致性、`Body` 关联类型、`makeView`→`0x1003a187c`、`makeViewList`→`0x1003a18cc`、`_viewListCount`→`0x1000c63b0`、`body` getter→`0x1003a191c`。
   - **`0x10098c308` = `TextReaderPageView : SwiftUI.UIViewRepresentable`**（Protocol → 槽 `0x100b31a30` = bind `_$s7SwiftUI19UIViewRepresentableMp`）；`flags = 0x00030000`；计数 `13`，13 条记录里 4 条指向本镜像自己发出的函数：**`makeUIView(context:)`→`0x1003a16d4`、`updateUIView(_:context:)`→`0x1003a1778`、`dismantleUIView(_:coordinator:)`→`0x100415d44`（4 B thunk，两跳后落回 SwiftUI 扩展默认实现，§4.1 末表）、`makeCoordinator()`→`0x1003a17c8`**，其余 9 条全是 SwiftUI 的默认实现/转发（§三）。

5. **挂载点闭合：`TextReaderPageView` 的 View 树入口全部走 `UIViewRepresentable` 的协议扩展默认实现，本镜像只提供「UIKit 视图创建 / 更新 / 协调器」三件套**。`makeView`/`makeViewList`/`body` 三个 View 见证都是「先 `bl 0x1003d6ec4` 拿 UIViewRepresentable 见证表，再 `b` 到 `UIViewRepresentable` 扩展的 `_makeView`/`_makeViewList`/`body`（stub `0x100973604`/`0x1009735b0`/`0x1009735f8`）」，`body` 见证后面直接 `brk #0x1`（不可达）。`makeUIView` = `objc_allocWithZone(UIViewType)` + `objc_msgSend 'init'` + `setBackgroundColor:`（取自字段 `+0x110 backgroundColor`）+ `CGColorGetAlpha >= 1.0 → setOpaque:`；`updateUIView` = `memcpy` 0x128 B 整结构到栈后 `bl 0x10039fc98`（swiftself = 拷贝体）；`makeCoordinator` = `swift_allocObject(0xc8)` 出嵌套类 **`TextReaderPageView.Coordinator`**（名字在 `0x1009bf0e7` 处的 mangled 串 `…18TextReaderPageView11Coord…`），内部 `+0xb0` 存一个空 `NSAttributedString`（§四）。

6. **主线 2 逐条落地（并给出一条更正）**：`0x100984f28` 的 AFP 记录（`rel32 = 0xff8c81a8`，帧 `0x20`）目标是 **`0x10024d0d0`**，**不是** `0x1002b8ff4`；全镜像只有 **1 条** `adrp+add` 引用它（`0x10020dedc`，所在的 fn `0x10020dd28`），该点正在 `bl swift_task_create` 的参数准备里（`x3 = 0x100984f28`）。`0x10024d0d0` 是 `swift_task_create` 派生的**异步闭包入口**：`x20 = 闭包上下文盒`，`ldp x21, x20, [x20, #0x10]` 取出两个捕获值，`ldr w0, [0x100984f10 + 4] = 0x30` 分配二级帧，`br x3` 尾跳到 `0x100168cc4`。而 `0x100168cc4` 是**把 AFP 当实参的动态转发器**（`ldp w8, w0, [x1] ; add x1, x8, x1 ; … ; br x1`）⇒ **真正的被调 async 函数由调用方第 4 实参 `x3` 决定，静态不可钉死**（§五）。`0x1002b8ff4` 自己的 AFP 记录是 `0x100987c48`（帧 `0x40`），全镜像 **0 条 adrp+add、0 条 adrp+ldr 引用**（`r329_xref.py` 全量流扫），只能运行期取；它的体 `0x1002b9014` 把 `(x0,x1,x2,x3,x4=0xc8)` 转给 `0x100223398`（§五 5.4）。

## 一、素材与方法

| 项 | 内容 |
|---|---|
| 主二进制 | `/tmp/txtr/Payload/txt-reader.app/txt-reader`（13414976 B，arm64） |
| 函数边界 | `/tmp/txtr/r176_fstarts.json`（唯一可信） |
| chained fixup | `/tmp/txtr/r156_chain.json`（35312 条：`[kind, target/ord, sym]`） |
| stubmap | `/tmp/txtr/stubmap.json`（1860 条：stub 地址 → 符号名，C 运行期用真名、Swift 用 mangled `$s…`） |
| adrp+add 索引 | `/tmp/txtr/adrp_index.txt`（`add 地址 / page / imm / 助记符 / 目标`） |
| 反汇编 | 本轮新写 **`r329_ann.py`**（按 4 KB 页生成 6 位前缀 rg 过滤 + adrp/add 寄存器值跟踪 + fixup/cstr/符号注释 + 函数起点自动清寄存器状态），**未整读 full.asm** |
| 全量流扫 | `r315_xref.py`（adrp+add / adrp+ldr / bl / b 四类，流式，101MB）→ `r329_xref.txt` |
| 未依赖 | 无需 dyld shared cache |

本轮新增脚本/产物（`/tmp/txtr/`）：

| 文件 | 说明 |
|---|---|
| `r329_ann.py` | 带注释区间反汇编（本轮主力工具，7857 B） |
| `r329_xref.txt` | `r315_xref.py 100987c48 100984f28 100984f10 0x100b2dd90` 结果（2 行 ADD，0 行 LDR/BL） |

## 二、`TextReaderPageView` 类型本体（主线 1A）

### 2.1 描述符 / 元数据 / VWT 三元组（逐字读）

| 地址 | 字节/指令原文 | 解释 |
|---|---|---|
| `0x100b2ddf8` | `00 02 00 00 00 00 00 00` | 元数据对象 `word0 = 0x200` = `MetadataKind::Struct`（Swift 元数据 kind 常量） |
| `0x100b2de00` | `54 b7 9d 00 00 00 60 00`（u64 `0x00600000009db754`） | chained fixup（rebase，next=12）→ **上下文描述符 `0x1009db754`** |
| `0x100b2ddf0` | `90 dd b2 00 00 00 00 20`（u64 `0x20000000b2dd90`） | `md[-8]` → **VWT `0x100b2dd90`**（update=4） |
| `0x100b2de08` | `00 00 00 00 10 00 00 00 d2 00 00 00 d8 00 00 00` | FOV 起（`md + fov*8 = md+0x10`），值 `[0, 0x10, 0xd2, 0xd8, …]` |
| `0x1009db754` | `flags = 0x51`（kind `0x11` = 17 Struct） | 描述符头 |
| `0x1009db754+0x0c` | `0xff9d8454`（rel32，基准 = 该字段自身 `0x1009db760`） | → **元数据访问器 `0x1003b3bb4`** |
| `0x1009db760+0x4` | `0xcd394` → `0x1009db764 + 0xcd394 = 0x100aa8af8` | → **FieldDescriptor `0x100aa8af8`** |
| `0x1009db754+0x14` | `0x0000000a` | `NumFields = 10` |
| `0x1009db754+0x18` | `0x00000002` | `FieldOffsetVectorOffset = 2`（单位=指针字 ⇒ FOV@`md+0x10`） |
| `0x1009db75c` | `rel32 = -0x4f4dc` → `0x10098c080` | 类型名 cstr `"TextReaderPageView"` |

- **元数据访问器 `0x1003b3bb4`（size 0x10，`r329_ann.py` 全文）**：

```
1003b3bb4  adrp  x0, 0x100b2d000
1003b3bb8  add   x0, x0, #0xdf8      ; => 0x100b2ddf8 （元数据对象）
1003b3bbc  mov   x1, #0x0
1003b3bc0  ret                          （第 4 条为 ret，见下方校验）
```
  即「无惰性单例」的 `Ma` 访问器：直接返回 `0x100b2ddf8`、`x1 = 0`。（第 4 条不在 `full.asm` 里 —— 该文件漏 `ret` 行；原始字 `u32(0x1003b3bc0) = 0xd65f03c0` 直证为 `ret`。）**全镜像 `bl 0x1003b3bb4` = 0 条**（`rg -F -c $'\tbl\t0x1003b3bb4'` → 0），且 `adrp+add → 0x100b2ddf8` 只有 3 处（`0x1003b3bb8` 访问器自身、`0x1003b3e90`、`0x1003d6ee8` 两条一致性见证表访问器，见 §三）⇒ **本类型元数据只被「两条一致性」和它自己的访问器用到**，即它的实例化路径不经过任何显式 `Ma` 调用（值构造是静态偏移拷贝），这一点对挂载点判定很关键（§四 4.4）。

### 2.2 10 个字段全表（FieldDescriptor `0x100aa8af8` 直读 + FOV + typeref 解码）

FieldDescriptor 头：`mangleRel = -309920`（类型自身 mangled 名）、`supRel = 0`、`kind = 0`、`recSize = 12`、`num = 10`；FieldRecord 自 `fd+16` 每条 12 B `[flags u32][type rel32][name rel32]`。

| # | 字段名 | rec flags | FOV 偏移 | 类型（typeref 原文 → 解码） | 推断字段宽度 |
|---|---|---|---|---|---|
| 0 | `text` | 0 | `0x000` | `53 53 00` = `"SS"` → `Swift.String`（15 字节小串 + 0 结束） | 0x10 |
| 1 | `settings` | 0 | `0x010` | `02` + rel → GOT `0x100b180c8` → fixup `0x1009d8e38` = **`ReaderSettings`**（struct，flags 0x51） | 0xc2（`0x10→0xd2`） |
| 2 | `blockType` | 0 | `0x0d2` | `01` + rel → `0x1009d90fc`（flags 0x52 = kind 18 **Enum**，name `"BlockType"`） | 0x06（`0xd2→0xd8`，含 payload） |
| 3 | `title` | 0 | `0x0d8` | `"SS"` → `Swift.String` | 0x10 |
| 4 | `layoutWidth` | 0 | `0x0e8` | `02` + rel → GOT `0x100b1dcf0`（bind `0xa22`，未见符号名） | 0x08 |
| 5 | `pageTextRange` | 0 | `0x0f0` | `02` + rel → GOT `0x100b1e430` → fixup `0x1009d72e0` = **`_NSRange`**（flags `0x20011`= Struct+hasObjCResilience?） | 0x18（`0xf0→0x108`）⇒ 实际存储比裸 `_NSRange`(16 B) 多 8 B（推断：`_NSRange?` 或带 tag） |
| 6 | `textColor` | 0 | `0x108` | `"So7UIColorC"` → ObjC 类 `UIColor` | 0x08 |
| 7 | `backgroundColor` | 0 | `0x110` | `"So7UIColorC"` → `UIColor` | 0x08 |
| 8 | `annotations` | **0x2**（isVar） | `0x118` | `53 61 79 02 …` → 串 `"Say"`（`Sa`=Swift.Array 前缀；后随 0x02/rel32，typeref 复合形式） | 0x08 |
| 9 | `absoluteStartOffset` | **0x2**（isVar） | `0x120` | `"Si"` → `Swift.Int` | 0x08 |

- 自洽校验：`0x120 + 8 = 0x128` = VWT `size/stride` ✓；`0x10 + 0xc2 = 0xd2`（`ReaderSettings` 194 B）✓；`0x0d8 + 0x10 = 0x0e8`（String 16 B）✓。
- **无属性包装器**：10 个 FieldRecord 名全部是裸业务名（没有 `_text` / `_settings` 这种 `@State`/`@Binding` 存储名），flags 只有两个字段带 `0x2`（isVar）⇒ 该 struct 里 **8 个 `let` + 2 个 `var`**，**不存在属性包装器存储**。

### 2.3 VWT `0x100b2dd90` 逐字（8 见证 + size/stride/flags）

| 偏移 | 值（chained fixup 原文） | 解释 |
|---|---|---|
| `+0x00` | `0x001000000002b868` | → `0x10002b868`（destroy） |
| `+0x08` | `0x00100000003b35bc` | → `0x1003b35bc`（initializeBufferWithCopyOfBuffer） |
| `+0x10` | `0x00100000003b361c` | → `0x1003b361c`（copy） |
| `+0x18` | `0x00100000003b3760` | → `0x1003b3760`（initializeWithCopy） |
| `+0x20` | `0x00100000003b396c` | → `0x1003b396c`（assignWithCopy） |
| `+0x28` | `0x00100000003b3974` | → `0x1003b3974`（initializeWithTake） |
| `+0x30` | `0x00100000003b3ae0` | → `0x1003b3ae0`（assignWithTake） |
| `+0x38` | `0x00500000003b3b28` | → `0x1003b3b28`（storeEnumTagSinglePayload / getEnumTag，next=10） |
| `+0x40` | `0x0000000000000128` | **Size = 0x128** |
| `+0x48` | `0x0000000000000128` | **Stride = 0x128** |
| `+0x50` | `0x7fffffff02030007` | **Flags**（低 8 位 `0x07` ⇒ align = 8；`0x02030007` 与补证9 §3.1 `WaysOfReading` 同值） |
| `+0x58` | `0` | ExtraInhabitantCount = 0 |

- 与"resilient chain-fixup"疑点核对：`+0x40/+0x48/+0x50` **不是 fixup 槽**（值分别是 `0x128`、`0x128`、`0x7fffffff02030007`，都是裸数据；`r156_chain.json` 未把它们登记为 rebase/bind），故 size/stride/flags **静态可读、非运行期填**。

### 2.4 与二进制其它位置的交叉验证

```
1003a1778  sub sp, sp, #0x160            ; updateUIView 见证
1003a1794  add x0, sp, #0x8
1003a1798  mov x1, x20                   ; x20 = swiftself（TextReaderPageView 值）
1003a179c  mov w2, #0x128                ; ← VWT size 0x128 的机器码直证
1003a17a0  bl  0x1009768d4               ; memcpy
```
- `0x1003a16d4`（`makeUIView`）里 `ldr x19, [x20, #0x110]` 取的正是字段 #7 `backgroundColor`（§四 4.2），与 FOV `0x110` 对齐 ⇒ 字段偏移表在代码里被直接使用，FOV 解读无误。

## 三、两条一致性：`View`（0x10098c2b8）与 `UIViewRepresentable`（0x10098c308）

### 3.1 描述符 16 B 头（更正后的字段序）

实证形状（用 补证9 §3.4 已知样本 `0x10099bfc0` 对照）：

| 偏移 | 含义 | `0x10098c2b8` 的值 | `0x10098c308` 的值 | `0x10099bfc0`（对照） |
|---|---|---|---|---|
| `+0x00` | `Protocol`（RelativeIndirectablePointer） | `0x001a5741` → `0x100b319f9`（bit0=1，间接槽 `0x100b319f8`） | `0x001a5729` → `0x100b31a31`（间接槽 `0x100b31a30`） | `0x001a1b99` → `0x100b3db59` |
| `+0x04` | `NominalType`（rel32） | `0x0004f498` → **`0x1009db754`** | `0x0004f448` → **`0x1009db754`** | `0x00044ca8` → `0x1009e0c6c` |
| `+0x08` | `WitnessTablePattern`（rel32） | `0x00000000` → `0x10098c2c0`（表内 +8，实为 0 值，静态表不存在） | `0x00000000` → `0x10098c310` | `0x001a1b38` → `0x100b3db00`（真静态 2 字表） |
| `+0x0c` | `Flags` | **`0x00030000`** | **`0x00030000`** | `0x00000000` |

间接槽的绑定（`r156_chain.json` 直读）：

| 槽 | 绑定符号 | 中文 |
|---|---|---|
| `0x100b319f8` | `_$s7SwiftUI4ViewMp` | **`SwiftUI.View` 协议描述符** |
| `0x100b31a30` | `_$s7SwiftUI19UIViewRepresentableMp` | **`SwiftUI.UIViewRepresentable` 协议描述符** |

⇒ 两条一致性分别是 `TextReaderPageView : View`、`TextReaderPageView : UIViewRepresentable`；两者 `flags = 0x30000`（bit16+bit17，与 `URLConvertible` 那种 `flags = 0` 的静态表样本不同），且 `WitnessTablePattern` 解出 `+8`（描述符体内、无静态 witness 数组）⇒ **见证表是运行期由 `swift_getWitnessTable` 组装的「resilient witness」形态**，其内容紧接着写成 `u32 计数 + 计数×{rel32, rel32}`（§3.2/§3.3）。

### 3.2 见证表访问器（2 个，各 0x40 B）

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x1003b3e6c` | `ldr x0, [x8, #0x918]`（`0x100b7c918`，`__DATA.__data` 缓存槽）→ `cbz` → `adrp/add x0, 0x10098c2b8`；`adrp/add x1, 0x100b2ddf8`；`bl 0x100976f64`；`stlr x0, [x8]` | **`View` 见证表访问器**（惰性缓存：`swift_getWitnessTable(0x10098c2b8, metadata 0x100b2ddf8)`，结果写回 `0x100b7c918`） |
| `0x1003d6ec4` | `ldr x0, [x8, #0x990]`（`0x100b7c990`）→ … `adrp/add x0, 0x10098c308`；`x1 = 0x100b2ddf8`；`bl 0x100976f64`；`stlr x0, [x8]` | **`UIViewRepresentable` 见证表访问器**（缓存槽 `0x100b7c990`） |

- `bl 0x1003b3e6c` = **0 条**，`bl 0x1003d6ec4` = **3 条**（`rg -F -c`）：`0x1003a18a0`（makeView 见证）、`0x1003a18f0`（makeViewList 见证）、`0x1003a192c`（body 见证）；另有 `0x1003b3e6c` 的原始串出现 2 次（含 `0x1003b3e6c` 自身/表内引用）。
- ⇒ View 见证表访问器（`0x1003b3e6c`）本镜像**无直接 `bl` 调用者**；它的消费者是 SwiftUI 侧通过 witness table 里的「关联一致性」条目间接取用（需运行期，见「未证实 3」）。

### 3.3 `View` 一致性的 6 条相对见证（`0x10098c2c8` 计数 = 6；记录自 `0x10098c2cc`，每条 8 B）

| # | 需求槽（rel32 → 间接槽 → bind 符号） | 实现 rel32 → 目标 | 中文 |
|---|---|---|---|
| 1 | `0x100b31a00` = `_$s7SwiftUI4ViewP4BodyAC_AaBTn` | `0x000d0dab` → `0x100a5d07b`（`__TEXT` typeref 区） | 关联一致性 `Body : View` |
| 2 | `0x100b31a08` = `_$s4Body7SwiftUI4ViewPTl` | `0x0005eaf3` → `0x1009eadcb` | 关联类型 `Body` 描述符 |
| 3 | `0x100b31a10` = `_$s7SwiftUI4ViewP05_makeC04view6inputs…Tq` | `0xffa1559c` → **`0x1003a187c`** | `makeView(view:inputs:)` |
| 4 | `0x100b31a18` = `_$s7SwiftUI4ViewP05_makeC4List4view6inputs…Tq` | `0xffa155e4` → **`0x1003a18cc`** | `makeViewList(view:inputs:)` |
| 5 | `0x100b31a20` = `_$s7SwiftUI4ViewP14_viewListCount6inputs…Tq` | `0xff73a0c0` → **`0x1000c63b0`**（4 B thunk） | `_viewListCount(inputs:)` |
| 6 | `0x100b31a28` = `_$s7SwiftUI4ViewP4body4BodyQzvgTq` | `0xffa15624` → **`0x1003a191c`** | `body` getter |

- 6 条里前 2 条是「关联类型/关联一致性」（实现位指向 `__TEXT` 的 typeref/描述符，不是函数），后 4 条才是代码见证 —— 这正是 resilient witness 表的形态。

### 3.4 `UIViewRepresentable` 一致性的 13 条相对见证（`0x10098c318` 计数 = 13；记录自 `0x10098c31c`）

| # | 需求符号（bind 名后缀） | 实现 → 目标 | 归属 |
|---|---|---|---|
| 1 | `UIViewRepresentablePAA4ViewTb` | `0x100a5d09b` | 继承一致性 `Self : View`（数据位） |
| 2 | `10UIViewType…PTl` | `0x100a5ce63` | 关联类型 `UIViewType` |
| 3 | `11Coordinator…PTl` | `0x100a5ce2f` | 关联类型 `Coordinator` |
| 4 | `…04makeC07context…Tq` | **`0x1003a16d4`** | **`makeUIView(context:)`（本类型实现）** |
| 5 | `…06updateC0_7context…Tq` | **`0x1003a1778`** | **`updateUIView(_:context:)`（本类型实现）** |
| 6 | `…09dismantleC0_11coordinator…Tq` | **`0x100415d44`**（4 B thunk） | `dismantleUIView(_:coordinator:)`（静态，转发） |
| 7 | `…15makeCoordinator0F0QzyFTq` | **`0x1003a17c8`** | **`makeCoordinator()`（本类型实现）** |
| 8 | `…19_identifiedViewTree2in…Tq` | `0x10007b64c` | SwiftUI 默认实现 |
| 9 | `…12sizeThatFits_6uiView7context…Tq` | `0x100078088` | 默认实现 |
| 10 | `…21_overrideSizeThatFits_2in6uiView…Tq` | `0x10007b654` | 默认实现 |
| 11 | `…21_overrideLayoutTraits_3for…Tq` | `0x10007b658` | 默认实现 |
| 12 | `…24_modifyBridgedViewInputs…Tq` | `0x1000c63b4`（thunk） | 默认实现 |
| 13 | `…14_layoutOptions…Tq` | `0x1000c63e4`（thunk） | 默认实现 |

（第 13 条之后 `0x10098c384` 已是下一个对象的起始，本表在 `0x10098c31c + 13*8 = 0x10098c384` 处自然结束，与计数 13 完全对齐。）

## 四、挂载点：TXT 阅读宿主里的 `TextReaderPageView`（主线 1B）

### 4.1 View 树入口三条见证（全部转手给 `UIViewRepresentable` 扩展默认实现）

| 地址 | 指令原文（关键 5 条） | 解释 |
|---|---|---|
| `0x1003a187c`（size 0x50） | `bl 0x1003d6ec4` → `mov x3, x0` → `b 0x100973604` | `makeView(view:inputs:)` 见证：先取 `UIViewRepresentable` 见证表放 `x3`，再尾跳 stub `$s7SwiftUI19UIViewRepresentablePAAE9_makeView4view6inputs…FZ` |
| `0x1003a18cc`（size 0x50） | `bl 0x1003d6ec4` → `mov x3, x0` → `b 0x1009735b0` | `makeViewList(view:inputs:)` 见证 → `UIViewRepresentable._makeViewList` |
| `0x1003a191c`（size 0x24） | `bl 0x1003d6ec4` → `bl 0x1009735f8` → `brk #0x1` | `body` getter 见证 → `UIViewRepresentable.body`（返回 `Never`），随后 `brk #0x1`（不可达陷阱） |

⇒ **挂载点结论（事实层）**：`TextReaderPageView` 的 `View` 一致性没有任何自定义视图构建逻辑，全部委托 `UIViewRepresentable` 的默认实现；它出现在 SwiftUI View 树里的路径必然是 `_makeView`/`_makeViewList` → `UIViewRepresentable` 扩展 → **`makeUIView`/`updateUIView`**。

**回收（dismantle）也已闭合（两跳 thunk → SwiftUI 默认实现）**：

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100415d44` | `b 0x10039ceec`（size 0x4） | `dismantleUIView(_:coordinator:)` 见证本体 = 一跳 thunk |
| `0x10039ceec` | `b 0x100973598`（size 0x4） | 第二跳 → stub `$s7SwiftUI19UIViewRepresentablePAAE09dismantleC0_11coordinatory0C4TypeQz_11CoordinatorQztFZ` = **`UIViewRepresentable` 扩展的 `dismantleUIView` 默认实现** ⇒ 本类型**没有自定义回收逻辑** |

（`0x10039cef0` 起是另一个函数：`bl 0x100415bf8` 后尾跳，与本表无关。）

### 4.2 `makeUIView(context:)` = `0x1003a16d4`（size 0xa4）逐条

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x1003a16e4` | `ldr x19, [x20, #0x110]` | 取 `swiftself+0x110` = 字段 #7 **`backgroundColor`**（FOV 印证） |
| `0x1003a16e8` | `bl 0x1003a1c4c` | 被封装的 UIKit 视图类型元数据访问器（`objc_opt_self(0x100b68bd0 → fixup 0x100b7c610 → bind _OBJC_METACLASS_$_NSObject)`，类名未定，见「未证实 2」） |
| `0x1003a16ec` | `bl swift_getObjCClassFromMetadata` | 元数据 → ObjC Class |
| `0x1003a16f0` | `bl objc_allocWithZone` | 分配视图实例 |
| `0x1003a16f8` | `ldr x1, [0x100b64548]` → methname `0x100ab6aff` = `"init"` | `objc_msgSend(view, @selector(init))` |
| `0x1003a1710` | `ldr x1, [0x100b646d8]` → `0x100ab876e` = `"setBackgroundColor:"`，`x2 = x19` | **把 `backgroundColor` 字段搬到 UIKit 视图** |
| `0x1003a1720` | `ldr x1, [0x100b64c90]` → `0x100ab4e04` = `"CGColor"`（`x0 = x19`） | 取 `UIColor.CGColor` |
| `0x1003a1738` | `bl CGColorGetAlpha` → `fmov d8, d0`；`fmov d0, #1.0`；`fcmp d8, d0`；`cset w2, ge` | `alpha >= 1.0` → bool |
| `0x1003a1754` | `ldr x1, [0x100b647e8]` → `0x100ab8cc0` = `"setOpaque:"`，`x2 = bool` | **不透明度由背景色 alpha 推导** |
| `0x1003a1764` | `mov x0, x20`（`x20` = 该视图） | 返回 UIKit 视图 |

### 4.3 `updateUIView(_:context:)` = `0x1003a1778`（size 0x50）

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x1003a178c/1790` | `mov x19, x1` / `mov x21, x0` | `x0` = UIKit 视图，`x1` = `UIViewRepresentableContext`；`x20` = swiftself（struct 值） |
| `0x1003a1794..0x1003a17a0` | `add x0, sp, #0x8` / `mov x1, x20` / `mov w2, #0x128` / `bl memcpy` | **整结构 0x128 B 拷到栈**（= VWT size，二次印证） |
| `0x1003a17a4` | `add x20, sp, #0x8` | 之后 `x20` = 栈上拷贝（新的 swiftself） |
| `0x1003a17b0` | `bl 0x10039fc98`（`x0 = 视图`，`x1 = context`，`x20 = 结构拷贝`） | **真正的「把这一页画上去」的入口**（`0x10039fc98` fstart，size `0xa40`，未展开，见「未证实 4」） |

### 4.4 `makeCoordinator()` = `0x1003a17c8`（size 0xb4）

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x1003a17d8` | `mov x19, x8` | 间接返回缓冲（resilient 关联类型 `Coordinator` 走 `x8`） |
| `0x1003a17e0` | `bl 0x1003a15f8` | 嵌套类 **`TextReaderPageView.Coordinator`** 的元数据访问器（名字在 `0x1009bf0e7`：`…18TextReaderPageView11Coord…`） |
| `0x1003a17e4..0x1003a17ec` | `mov w1, #0xc8` / `mov w2, #0x7` / `bl swift_allocObject` | **Coordinator 实例 0xc8 B** |
| `0x1003a17f4..0x1003a1820` | `stp q0,q0,[x0,#0x10]`；`strb w8(=1), [x0,#0x30]`；`stur q0 ×7 @0x38/0x48/0x58/0x68/0x78/0x88/0x98`；`str xzr,[x0,#0xa8]` | 字段零填；**`+0x30` 置 1（布尔标志）** |
| `0x1003a1824..0x1003a1854` | `objc_allocWithZone(NSAttributedString)`（classref bind `_OBJC_CLASS_$_NSAttributedString`）+ `$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF(x0=0, x1=0xE000000000000000)`（空小串）+ `objc_msgSend 'initWithString:'` | 造一个**空 `NSAttributedString`** |
| `0x1003a1860..0x1003a1868` | `str x21, [x20, #0xb0]`；`stp xzr,xzr,[x20,#0xb8]`；`str x20, [x19]` | **Coordinator `+0xb0` = 该 `NSAttributedString`**，`+0xb8/+0xc0` 清零，结果写回 |
| `0x1003a1940` 起 | 同段代码再次出现 `NSAttributedString` + `initWithString:`（`0x1003a1988..0x1003a19b4`） | 另一个函数（`0x1003a1940`，`swift_getObjectType` 起手）也在造空 `NSAttributedString` —— 与 `+0xb0` 的更新路径同源 |

- **语义推断（标明推断）**：Coordinator 持有一枚可变的 `NSAttributedString`（`+0xb0`）+ 若干布局缓存（`0x10..0xa8` 零填区），配合 `+0x30 = 1` 的「首次/脏」标志位 ⇒ 该 View 的页面绘制是「把 `text` 等字段拼成 `NSAttributedString` 交给 UIKit 视图」的路线（`pageTextRange` / `layoutWidth` / `absoluteStartOffset` 字段名也指向按页切片）。**未在代码里找到 TextKit 类引用**（`NSLayoutManager`/`NSTextStorage` 未见）⇒ 断言级别到「NSAttributedString + UIColor + 某 NSObject 子类视图」为止。

### 4.5 元数据引用面（为什么说「无显式构造者」）

| 引用点 | 类型 | 说明 |
|---|---|---|
| `0x1003b3bb8` | `adrp+add → 0x100b2ddf8` | 元数据访问器自身 |
| `0x1003b3e90` | 同上 | `View` 见证表访问器 |
| `0x1003d6ee8` | 同上 | `UIViewRepresentable` 见证表访问器 |
| `bl 0x1003b3bb4` | **0 条** | 没有调用者 |
| rel32 → 描述符 `0x1009db754` | 18 处 | 2 条一致性描述符（`0x10098c2bc`/`0x10098c30c`）+ 其余 16 处在 `0x1009db508…`/`0x100a6aa08…`/`0x100ac5660` 等 typeref/元数据区（非代码引用） |

⇒ **结论（事实层）**：本镜像里 `TextReaderPageView` 的「构造」是**纯静态字段偏移的按值组装**（Swift 值类型不需要 `Ma`），因此没有独立的 init 符号可抓；能静态抓到的「挂载」全在 §3/§4 的两张见证表和三个实现函数上。**这是「没有构造者」的证据结构，不是没找到**。

## 五、`0x100984f28` 分页异步链：调用面与实参（主线 2）

### 5.1 AFP 记录三方对账（`__TEXT.__const`，8 B = `{rel32, u32 frameSize}`；`rel` 基准 = 字段自身地址）

| 记录地址 | `rel32` | 目标函数 | `+4` 帧大小 | `adrp+add` 引用点 |
|---|---|---|---|---|
| **`0x100984f28`** | `0xff8c81a8` | **`0x10024d0d0`**（fstart ✓，size 0x70） | `0x20` | **仅 1 处：`0x10020dedc`**（fn `0x10020dd28`） |
| `0x100984f10` | `0xff7e3db4` | **`0x100168cc4`**（fstart ✓，size 0x60） | `0x30` | 仅 1 处：`0x10024d0f4`（fn `0x10024d0d0` 内） |
| `0x100987c48` | `0xff9313ac` | **`0x1002b8ff4`**（fstart ✓，size 0x20） | `0x40` | **0 处**（全量流扫：无 adrp+add、无 adrp+ldr） |

> **更正 2**：任务书「`0x100984f28` AsyncFunctionPointer → `0x2b8ff4`」不成立 —— `0x100984f28` 的目标是 `0x10024d0d0`；`0x1002b8ff4` 的记录在 `0x100987c48`（相距 `0x2d20`）。两条记录都在 `__TEXT.__const`，且都是「带 frameSize 的 8 B 记录」形态，难怪被并到一起。

同段 `__TEXT.__const` 旁的其它记录（同形态，交叉印证不是孤立数据）：`0x100987c30 → 0x1002c2e38 (frame 0x20)`、`0x100987c50 → 0x1002c30a8 (0x20)`、`0x100987c58 → 0x1002b9054 (0x30)`、`0x100987c60 → 0x1002c3168 (0x20)`；夹在中间的 `0x100987c38/0x100987c40` 是「串字面量记录」`{rel32 → 0x100a298d0/0x100a298e2, u32 长度 0x10/0x12}`（内容为 typeref 字节，非可打印日志串）。

### 5.2 唯一调用点 `0x10020dedc`（fn `0x10020dd28`，size 0x270）：`swift_task_create` 的参数现场

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x10020dd48` | `mov x22, x3` | **入口第 4 实参 `x3` 被保存到 `x22`**（后面进闭包盒） |
| `0x10020dd4c` | `mov x21, x2` | 第 3 实参 → `x21`（后面被 flags 覆盖，见下） |
| `0x10020dd9c..0x10020ddfc` | `bl 0x100029c5c` / `bl 0x100029a38`（`x25 = 0x100b6e2f0`、`x26 = 0x10097b470` 一对元数据/typeref） | 建中间闭包（`x20` = 动态栈帧基址，`mov sp, x20`） |
| `0x10020ddb4` | `bl 0x10097508c`（非 fstart 的 stub） | 运行期函数，返回值 → `x21` |
| `0x10020de08` | `bl $sScP8rawValues5UInt8Vvg` → `x25` | 取优先级/rawValue 的 UInt8 |
| `0x10020de24` | `bfxil x21, x25, #0, #8` | **`x21` 低 8 位 = rawValue ⇒ `x21` 就是 `swift_task_create` 的 `flags`** |
| `0x10020de28` | `ldp x26, x25, [x19, #0x10]` | 从某对象取 `(actor?, executor?)` |
| `0x10020de3c..0x10020de60` | `bl $sScA15unownedExecutorScevgTj`（`Actor.unownedExecutor`）、`swift_unknownObjectRetain/Release` | 取执行器（写进闭包上下文/flag） |
| `0x10020de70..0x10020de78` | `bl $sSS11utf8CStrings…` → `add x26, x0, #0x20` | 取一个 C 串（+0x20 偏移 ⇒ 取自 `String.utf8CString` 缓冲）放进闭包上下文 |
| `0x10020de7c..0x10020de80` | `adrp x0, 0x100b29000` / `add x0, x0, #0x98` | 闭包上下文元数据（`0x100b29098`） |
| `0x10020de84..0x10020de8c` | `mov w1, #0x20` / `mov w2, #0x7` / `bl swift_allocObject` | **闭包盒 0x20 B，align 8**，`x24 = x0` |
| **`0x10020de94`** | `stp x22, x19, [x0, #0x10]` | **盒 `+0x10` = `x22`（入口 `x3`）、`+0x18` = `x19`（一个被 retain 的对象）** |
| `0x10020dec0..0x10020ded4` | `stp xzr,xzr,[x29,#-0x80]`；`sub x8, x29, #0x80`；`stp x20, x25, [x29, #-0x70]`；`mov w9, #0x7`；`stp x9, x8, [x29, #-0x98]`；`stur x26, [x29, #-0x88]` | 在栈上拼一个 0x20 B 的**闭包上下文**（`{0x7, &x29-0x80}` + `x26`），`x1 = x29-0x98` |
| `0x10020deb0` | `bl 0x1000260c8`（`x0 = 0x100b76060`、`x1 = 0x100984f20`） | 取「Task 结果/错误类型元数据」（`x2`） |
| **`0x10020ded8/0x10020dedc`** | `adrp x3, 0x100984000` / `add x3, x3, #0xf28` | **`x3 = 0x100984f28` = AFP 记录**（本题主地址） |
| `0x10020dee0` | `sub x1, x29, #0x98` | `x1` = 栈闭包上下文 |
| `0x10020dee4` | `mov x0, x21` | `x0` = flags |
| `0x10020dee8` | `mov x4, x24` | `x4` = 堆闭包盒（0x20 B） |
| **`0x10020deec`** | **`bl 0x1009770cc` → `swift_task_create`** | **`swift_task_create(flags=x0, x1=&ctx, x2=meta, x3=AFP 0x100984f28, x4=box)`** |
| `0x10020def0..0x10020df08` | `mov x20, x0`；`swift_release` ×2；`b 0x10020df7c` | 收尾（释放捕获对象，`b` 到函数尾） |

**`swift_task_create` 现场（x0..x7）**：

| 寄存器 | 值/来源 | 说明 |
|---|---|---|
| `x0` | `x21` | `flags`（低 8 位 = `Actor.rawValue` 一类优先级字节，`bfxil` 得来） |
| `x1` | `x29-0x98` | 指向栈上 0x20 B 闭包上下文（`{7, &(x29-0x80)}` + `x26` 串） |
| `x2` | `0x1000260c8(0x10076060, 0x100984f20)` 返回值 | 结果类型元数据/泛型上下文 |
| `x3` | **`0x100984f28`** | **AsyncFunctionPointer 记录 → `0x10024d0d0`，帧 0x20** |
| `x4` | `x24`（`swift_allocObject`，0x20 B） | 堆闭包盒：`+0x10 = x22`（本函数入口 `x3`）、`+0x18 = x19` |
| `x5..x7` | **未置位** | 该调用面只用 5 个实参 |

### 5.3 `0x10024d0d0`（frame 0x20，size 0x70）= 异步闭包入口，把捕获的 AFP 转给动态转发器

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x10024d0d0` | `orr x29, x29, #0x1000000000000000` | async 帧标记 |
| `0x10024d0e8` | `mov x19, x0` | 保存入口 `x0` |
| `0x10024d0ec` | **`ldp x21, x20, [x20, #0x10]`** | `x20 = swiftself = 闭包盒`；取出 `+0x10 → x21`（= 调用方 `x3` = `x22`）、`+0x18 → x20`（= 调用方 `x19`） |
| `0x10024d0f0..0x10024d0f8` | `adrp/add x23, 0x100984f10`；`ldr w0, [x23, #0x4]` | 读 AFP 帧大小 = **0x30** |
| `0x10024d0fc` | `bl swift_task_alloc` | 分配二级 async 帧 |
| `0x10024d104..0x10024d110` | `str x0, [x22, #0x10]`；`add x9, 0x1000c63ac`；`stp x22, x9, [x0]` | 新帧头 `{父上下文 x22, 恢复函数 0x1000c63ac}`（`0x1000c63ac` 是 4 B 的 resume thunk） |
| `0x10024d114..0x10024d118` | `ldrsw x9, [x23]`；`add x3, x9, x23` | `x3 = 0x100984f10 + rel32 = 0x100168cc4` |
| `0x10024d11c..0x10024d128` | `mov x0, x19`；`mov x22, x8`；`mov x1, x21`；`mov x2, x20` | **实参：`x0 = 入口 x0`、`x1 = 盒+0x10`、`x2 = 盒+0x18`** |
| `0x10024d13c` | **`br x3`** | 尾跳（非 `bl`）→ `0x100168cc4` |

### 5.4 `0x100168cc4`（frame 0x30）= 「AFP 当作实参」的动态转发器 ⇒ 真被调函数静态不可钉死

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100168cd8` | `mov x20, x2` | 收 `x2`（= 调用方对象） |
| `0x100168cdc` | `str x0, [x22, #0x18]` | 把 `x0` 存进当前 async 上下文 |
| **`0x100168ce0`** | **`ldp w8, w0, [x1]`** | **`x1` 是一个 `AsyncFunctionPointer` 记录指针**：`w8 = rel32`、`w0 = frameSize` |
| `0x100168ce4..0x100168cec` | `sxtw x8, w8`；`add x1, x8, x1`；`str x1, [sp]` | **`x1 = 记录地址 + rel32 = 目标 async 函数地址`**（动态算出） |
| `0x100168cf0` | `bl swift_task_alloc(w0)` | 按该记录的 frameSize 分配帧 |
| `0x100168cfc..0x100168d04` | `x9 = 0x100168d24`；`stp x22, x9, [x0]` | 帧头 `{父, 恢复函数}` |
| `0x100168d08..0x100168d20` | `add x0, x22, #0x10`；`mov x22, x8`；`ldr x1, [sp]`；`br x1` | **尾跳进「由实参决定」的 async 函数** |

⇒ **主线 2 的实质结论**：`0x100984f28 → 0x10024d0d0 → 0x100168cc4 → br x1`，被调函数由 `0x10020dd28` 的**第 4 实参 `x3`** 经闭包盒 `+0x10` → `x1` 一路传下来，**是一个运行期值（`AsyncFunctionPointer*`）**。全量流扫里 `0x100987c48`（`0x1002b8ff4` 的记录）**零静态引用**，正好与「只能从运行期闭包上下文里拿」一致 —— 所以「`0x1002b8ff4` 就是这条链的真分页函数」在静态层面**只能标未证实（§七 未证实 1）**，能证实的是「它是一枚被当作一等值传递的 async 函数」。

### 5.5 另一条支线：`0x1002b8ff4`（AFP `0x100987c48`，frame 0x40）本体

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x1002b8ff4` | `stp x5, x6, [x22, #0x28]` | 保存第 6/7 实参到 async 上下文 |
| `0x1002b8ff8` | `stp x3, x4, [x22, #0x18]` | 保存第 4/5 实参 |
| `0x1002b8ffc` | `str x0, [x22, #0x10]` | 保存第 1 实参（`x1/x2` 未保存 ⇒ 本函数签名最多用到 `x0,x3,x4,x5,x6`） |
| `0x1002b9000..0x1002b900c` | `adrp/add x0, 0x1002b9014`；`mov x1, #0`；`mov x2, #0` | 恢复函数 = `0x1002b9014`（同时是 fstart） |
| `0x1002b9010` | **`b 0x100977114` → `swift_task_switch`** | 切到续体（prologue 20 B） |
| `0x1002b9028..0x1002b9030` | `ldp x2, x3, [x22, #0x28]`；`ldp x0, x1, [x22, #0x18]`；`ldr x20, [x22, #0x10]` | 续体还原实参 |
| `0x1002b9034` | `mov w4, #0xc8` | **第 5 实参 = 0xc8**（`200`） |
| `0x1002b9038` | `bl 0x100223398` | **真正干活：`f(x0,x1,x2,x3, 0xc8)`** |
| `0x1002b903c` | `str x0, [x20]` | 结果写回 `*x0`（入参 1 是出参指针） |
| `0x1002b9040..0x1002b9050` | `ldr x0, [x22, #0x8]`；`br x0` | 返回：跳回 async 返回续体 |

- `0x100223398`（fstart，size 0x568）的调用面采样（`r329_ann.py` 前 0x568 B 的 stub 名）：`Foundation.UUID.Ma`、`Foundation.Locale.Ma/current/_bridgeToObjectiveC`、`Foundation.CharacterSet.Ma/whitespacesAndNewlines`、`String.trimmingCharacters(in:)`、`NSString` bridge、`NSNotFound`、`Task.isCancelled`、`bl 0x10021b5dc`、`bl 0x1002230b8`、`bl 0x100245ddc`。⇒ **它是一个带取消检查的 Foundation 文本处理/扫描函数**，「分页」的定性只能到此为止（未看到 CoreText/TextKit 调用；`0xc8` 这个常量与 `Coordinator` 的 0xc8 B 同值只是巧合，无引用关系）。

## 六、更正（对既有报告/任务书）

| 编号 | 旧口径（出处） | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1** | 任务书主线 1：「`TextReaderPageView` … 属性包装存储」 | **无属性包装器**：10 个 FieldRecord 名全是裸业务名（无 `_xxx`），flags 只有 #8/#9 带 `0x2`（isVar）⇒ 8 `let` + 2 `var`，没有 `@State/@Binding` 等包装存储。该 struct 的 `size/stride = 0x128` 都在静态数据里（非惰性） | §2.1/§2.2 表 + VWT `0x100b2dd90 +0x40/+0x48` |
| **更正 2** | 任务书主线 2：「`0x100984f28` AsyncFunctionPointer → `0x2b8ff4` 真分页」 | `0x100984f28` 的 `rel32 = 0xff8c81a8` 目标是 **`0x10024d0d0`**（帧 0x20）；`0x1002b8ff4` 的记录是 **`0x100987c48`**（帧 0x40，全镜像 0 条静态引用） | §5.1 三方对账表 + `r329_xref.txt` |
| **更正 3** | 补证 9 §3.5 把一致性描述符字段序记为「`+0 flags`」类口径（并被本轮任务书沿用「View 一致性 0x10098c2b8」） | **16 B 一致性描述符字段序是 `+0 Protocol / +4 NominalType / +8 WitnessTablePattern / +0xc Flags`**（`0x10099bfc0` 样本与本轮两条样本同形；本轮两条 `Flags = 0x00030000`，且 `WitnessTablePattern = +8` 自指 ⇒ 无静态见证数组） | §3.1 对照表 |
| **更正 4** | 判据惯性：Swift struct 的字段类型「只能看 mangled 串」 | `TextReaderPageView` 的 10 个字段里有 3 个是 **typeref 间接（`0x02` + rel32 → GOT 槽 → fixup → 描述符）**：`settings → ReaderSettings`、`pageTextRange → _NSRange`、`layoutWidth → GOT 0x100b1dcf0（未解出）`；`blockType` 是 `0x01` 直接上下文描述符 `0x1009d90fc`（Enum `BlockType`） | §2.2 + `r308_ty.py` 输出 |

## 七、未证实

1. **`0x1002b8ff4` 是否就是「真分页」函数**：它自己的 AFP 记录 `0x100987c48` 在 `__text` 里**零静态引用**（`r329_xref.py`：无 adrp+add、无 adrp+ldr、无 bl/b），只能作为「一等值」经 `x3 → 闭包盒 +0x10 → x1 → br x1` 动态传入（§5.4）。**判据**：若能在运行期断下 `0x100168ce0`（`ldp w8, w0, [x1]`）并打印 `x1`，看它是否等于 `0x100987c48` 即可一次性闭环；纯静态不可证。
2. **`UIViewType` 类名**：`0x1003a1c4c`（`makeUIView` 里 `bl` 的元数据访问器）走 `objc_opt_self(0x100b68bd0 → fixup 0x100b7c610 → bind _OBJC_METACLASS_$_NSObject)`；该类的 `_OBJC_CLASS_$_…` 名字与 Swift 类符号未定位（`__objc_data` 区未逐个反查）。**判据**：读 `0x100b68bd0` 槽在 `__objc_classlist` 中的类对象，取 `+0x10` 的 `data` 里的 rodata name 指针；或找 `objc_class` 的 `_OBJC_CLASS_$_` bind 名。
3. **`View` 见证表访问器 `0x1003b3e6c` 的消费者**：`bl` 计数 0（`rg`），说明 SwiftUI 侧是通过「关联一致性/类型元数据」间接取 `View` 见证表的（运行期 `swift_getWitnessTable` 的调用者不在本镜像）。**判据**：需 dyld shared cache 里的 SwiftUI `_makeView` 泛型代码路径 ⇒ 标**不可证**。
4. **`updateUIView` 里的 `bl 0x10039fc98`（fstart，size `0xa40`）是否即「按 `pageTextRange` 切页并把 `NSAttributedString` 交给视图」**：本轮未展开该函数体。**判据**：`r329_ann.py 10039fc98 10039fdb0` 看它是否引用 Coordinator `+0xb0`、`pageTextRange(0xf0)`、`layoutWidth(0xe8)`。
5. **`layoutWidth` 的 GOT 槽 `0x100b1dcf0` 绑定 `ord 0xa22` 的符号名**（是 `CGFloat`/`Double` 的 external metadata）：`r156_chain.json` 只给 ord 不给名（import 表未在 r156 里），需 imports 表反查 ⇒ 本轮只按 FOV 间距 `0xe8→0xf0 = 8 B` 推断为 8 字节类型。
6. **一条 `__TEXT.__const` 里 `{rel32, u32 len}` 串记录的用途**（`0x100987c38 → 0x100a298d0, len 0x10`；`0x100987c40 → 0x100a298e2, len 0x12`）：内容是不可打印的 typeref 字节，不是日志串，推测是「类型名/泛型参数名」的长度前缀记录，未深挖。

> 说明：草稿阶段曾把「`dismantleUIView` 见证 `0x100415d44` 的落地函数」列为未证实，本轮内已补证闭合（§4.1 末表：`0x100415d44 → b 0x10039ceec → b stub $s…UIViewRepresentablePAAE09dismantleUIView…FZ`，即 SwiftUI 扩展默认实现），故正式列表不含该项。

## 八、下一步建议（第 330 轮起）

1. **闭环未证实 1（最值钱）**：把 `0x10020dd28` 的调用面反查（谁给它的 `x3`）—— `bl 0x10020dd28` 的 `x3` 来源若是常量，就直接把「真分页函数」钉死；若是从某个字段/闭包盒 load，则继续追一层。工具：`rg -F $'\tbl\t0x10020dd28' full.asm` + `r329_ann.py` 上下文 40 条。
2. **展开 `0x10039fc98`**（`updateUIView` 的实际工作函数）与 `0x1003a1940`（第二个造 `NSAttributedString` 的函数）：能直接给出「字段 → 页面绘制」的映射，正是「分页回调」要的那一环。
3. **`0x100415d44`（dismantle）一跳闭合**（回收语义）。
4. 若继续做宿主结构：`TextReaderPageView` 的**值构造点**建议改用「字段偏移指纹」法：同时搜 `#0xd2]`（`blockType`，枚举字节）+ `#0x120]`（`absoluteStartOffset`）+ `#0x110]` 三clusters 的交集函数，能绕开「无 `Ma` 调用」的死角。

## 附录：本轮命令与脚本

```bash
cd /tmp/txtr
# 记录/AFP 解码（单条 python3 直读）
python3 - <<'PY'   # 见报告 §5.1：freak(rec) = (rec+s32(rec), u32(rec+4))
PY
python3 r329_ann.py 1002b8ff4 1002b9014      # 20 B prologue + swift_task_switch
python3 r329_ann.py 1002b9014 1002b9214      # 续体 → bl 0x100223398(w4=0xc8)
python3 r329_ann.py 10024d0d0 10024d140      # 闭包入口 → br x3
python3 r329_ann.py 10020de80 10020df20      # swift_task_create 现场
python3 r329_ann.py 1003a16d4 1003a1778      # makeUIView
python3 r329_ann.py 1003a1778 1003a187c      # updateUIView + makeCoordinator
python3 r329_ann.py 1003a187c 1003a19c0      # makeView/makeViewList/body 见证
python3 r329_ann.py 1003b3bb4 1003b3bc4      # 元数据访问器
python3 r329_ann.py 1003b3e6c 1003b3eac      # View 见证表访问器
python3 r329_ann.py 1003d6ec4 1003d6f04      # UIViewRepresentable 见证表访问器
python3 r329_ann.py 100168cc4 100168d84      # AFP 动态转发器
python3 r264_fields.py 1009db754             # 10 字段名（注意其 FOV 打印按 fov*4，须改 fov*8）
python3 r308_ty.py 1009ea5de 100a5d040 100a14584 100a5cfe4 100a5d00e 1009ead8a 100a1cc9a 1009ea59c
python3 r315_xref.py 100987c48 100984f28 100984f10 0x100b2dd90 > r329_xref.txt
rg -N "\t100984f28\$" adrp_index.txt          # 1 条：10020dedc
for t in 0x1003b3bb4 0x1003b3e6c 0x1003d6ec4 0x100223398; do rg -F -c $'\tbl\t'$t full.asm; done   # 0 / 0 / 3 / 1
```

| 文件 | 字节 | 说明 |
|---|---|---|
| `r329_ann.py` | 7909 | 带注释区间反汇编（页前缀 rg + adrp/add 值跟踪 + fixup/cstr/stub 注释） |
| `r329_xref.txt` | 2 行 | 0x100987c48 / 0x100984f28 / 0x100984f10 / 0x100b2dd90 的流扫结果 |

## 收尾统计

- 闭合条目：**7**（① TextReaderPageView 10 字段 + FOV + typeref 全表 + 「无属性包装器」；② VWT `0x100b2dd90` size/stride 0x128 + flags，并由 `memcpy 0x128` 二次印证；③ 两条一致性描述符 `0x10098c2b8 = View` / `0x10098c308 = UIViewRepresentable` 及其 6+13 条相对见证全表；④ 挂载点：三个 View 见证全部转手 `UIViewRepresentable` 默认实现，`makeUIView`/`updateUIView`/`makeCoordinator` 逐条 + Coordinator 0xc8 B 与 `+0xb0 NSAttributedString`；⑤ 元数据引用面 3 处 adrp+add / 0 条 `bl Ma` ⇒ 无显式构造者；⑥ `0x100984f28` → `0x10024d0d0` → `0x100168cc4` 动态转发链与 `swift_task_create` 的 x0..x7 现场；⑦ `dismantleUIView` 见证两跳 thunk → SwiftUI 扩展默认实现，无自定义回收）。
- 更正条目：**4**（§六）。
- 未证实条目：**6**（其中 1 条标「不可证」需 dyld shared cache）。
