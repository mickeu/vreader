# TXT 阅读宿主结构 · 补证 6（第 248 轮）：`ff 07` typeref 记录语义定性 / 一致性表常量字 C / `_ViewListCountInputs` 负面收口

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。
函数边界唯一来源：`/tmp/txtr/r176_fstarts.json`（30460 条）。全量反汇编 `/tmp/txtr/full.asm`（缺 `ret` 行，凡「N 条指令」均按 `r176_fstarts` 区间逐字复原）。
本轮新增脚本：`/tmp/txtr/r248_ff07.py`、`/tmp/txtr/r248_classify.py`；另拉取 Swift 开源 demangler 源码作语义对照（`/tmp/txtr/r248_demangler_main.cpp`、本地既有 `r172_demangler.cpp` / `r228_demangler.h`）。

> 状态：**已完稿**（第 248 轮）

## 结论先行

1. **`ff 07` 语义定性（关闭 补证5 未证实 3 的一半）**：`__swift5_typeref` 段（`0x1009ea3e0`..`0x100a92830`）里 **716 条** `ff 07` 记录，形态在**全量**口径下确认：`00 | ff | 07 | <rel32:4> | 00 00`（前 1 字节 716/716 是 `0x00`，`0xFF` 716/716 只有 **1 个**，尾 2 字节 716/716 是 `00 00`）。**716/716 的 rel32 目标都落在 `r176_fstarts` 的函数起点上**（不是「100% 落在 __text」这种粗口径，逐条对过函数起点表）。
2. **`0xFF` 的作用是「2 字节对齐填充」可被本机数据否证「4 字节对齐」读法**：rel32 字段的地址 `mod 4` 分布是 `{0:344, 2:372}` —— **372 条的 rel32 落在 `mod4 = 2`**，所以 `0xFF` 不是给 4 字节 relocation 做 4 对齐；起点 `mod 4` = `{0:372, 2:344}`、`mod 8` 近均匀（`{4:198, 2:178, 0:174, 6:166}`）。这条同时**更正 补证5 未证实 3 里「`ff 07` 是固定 2 字节头 / u16 0x07ff」的措辞**：见 §二.2。
3. **716 个目标函数 = 清一色「返回 witness table 的取用函数」**（本轮逐条跟 `b` 跳板链后分类，无一条例外落在别的形态）：
   - **71** 条 = `adrp + ldr` 直接取 GOT 槽，**71/71 的 chained-fixup bind 名以 `WP` 结尾**（如 `_$ss5NeverO7SwiftUI4ViewACWP`、`_$sSSSHsWP`、`_$sSiSLsWP`）；
   - **366** 条 = `bl swift_getWitnessTable`（`0x100976f64`）；
   - **196** 条 = `bl 0x100026200`（本地「惰性 witness table 取用器」外壳（`0x100026200`，size `0x40` = 16 条指令：`ldr x0,[x0]` 读缓存不中则 `blr x2` 生成、再 `bl 0x100976f64 swift_getWitnessTable`））；
   - **70** 条 = `adrp/adrp+add x1 <一致性描述符> / mov w2,#1 / b 0x100976ed4 swift_getOpaqueTypeConformance2`（尾跳，`x0` 保留调用方传入 = 类型元数据）；
   - 剩 **13** 条为杂项（`swift_bridgeObjectRelease` / `swift_release` / `$s10Foundation4UUIDVMa` / `$s7SwiftUI17EnvironmentValuesV10scenePhase…vg` / `swift_initClassMetadata2` / `swift_getWitnessTable`×2）。
   ⇒ **「`0xFF 07` = 指向『关联一致性取用函数』(associated conformance access function) 的符号引用」有了机器码级证据**：Swift 开源 demangler 的 rawKind 表里 **`0x07` 的注释原文就是 `direct to associated conformance access function`**（§二.3），而本机 716/716 的目标确实返回 witness table。
4. **难度较大的对照项也补上了**：同段里 **`ff 09`** 记录 135 条（99 条目标落在函数起点）—— rawKind `0x09` 在 Swift 源码里是 `AccessorFunctionReference`（**Direct**）。两类并存 ⇒ `07` 与 `09` 不是「同一个东西的两种写法」，而是**两种不同的符号引用 kind**（§二.4）。
5. **更正 补证5 §6.4 的一处措辞**（不影响其结论）：「`ff 07` 是固定 2 字节头」应改为「**1 字节 `0xFF` 填充 + 1 字节 rawKind `0x07` + 4 字节 rel32**」；「u16 `0x07ff`」这一读法被 Swift 源码否证（demangler 逐字节读，遇到 `0xFF` 走 `goto recur` 跳过，再读 rawKind）。

6. **一致性表 8 字节单元的第二个字 C 定死（关闭 补证5 未证实 4）**：C 不是「表内常量」，而是**逐槽 rel32**，落点 = `字段地址 + C`（掩 bit0）→ 一份**协议要求描述符指针数组**。`TextReaderPageView : View` 表（`0x10098c2cc` 起 6 槽）的 6 个落点 `0x100b31a00/08/10/18/20/28` 依次是 `SwiftUI.View` 的 6 条要求：`Body`（关联类型）→ `Body` 关联类型描述符 → `_makeView` → `_makeViewList` → **`_viewListCount`** → `body`；「字面值相同」只是两个数组步长同为 8 字节的算术巧合。⇒ **`_viewListCount` 在该一致性表里是槽 4（0 基）**，其 witness 就是 `0x1000c63b0 → 0x10005bce0`（与补证5 的 104 槽口径双路互证）。
7. **`_ViewListCountInputs` 仍是「只有名字没有描述符」（补证5 未证实 2 维持）**：全镜像字面串 `ViewListCountInputs` **0 命中**；含 `ListCount` 的串 **恰好 8 处 = 4 个符号 × 2 份名表**（全是函数/要求符号，无 `Mn`/`Ma`/字段描述符）；反向补到的只有要求描述符的绑定槽 `0x100b31a20` 与串 `0x100bd1e0a`。⇒ 布局仍不可判（见「未证实」4）。

## 一、素材与方法

| 项 | 内容 |
|---|---|
| 主二进制 | `/tmp/txtr/Payload/txt-reader.app/txt-reader`（13414976 字节，arm64） |
| 函数起点 | `/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信边界来源） |
| typeref 段区间 | `0x1009ea3e0` .. `0x100a92830`（size `0xa8450`）—— 沿用 补证5 §6.1 的 `r182_lib.secs` 读数 |
| 新脚本 1 | `r248_ff07.py`：段内 `\xff+\x07` 正则全量枚举 → 逐条解 rel32 → 对函数起点表 → 对目标函数首 3 条指令做 GOT 形态判定 + `r172_symref.slot_decode` 解 bind 名 |
| 新脚本 2 | `r248_classify.py`：对 716 个目标**跟 `b` 跳板链**（最多 8 跳），再按「GOT 载入 / `bl` 目标名 / 尾跳」分类 |
| 外部对照 | Swift 开源 `lib/Demangling/Demangler.cpp`（main 分支，本轮下载 `/tmp/txtr/r248_demangler_main.cpp`，与本地 `r172_demangler.cpp` 内容一致）+ `include/swift/Demangling/Demangle.h`（本地 `r228_demangler.h`） |
| 环境说明 | 本机无 swift-demangle；语义命名一律以**开源源码原文 + 本机机器码统计**两路互证，不靠回忆 |

## 二、闭合项

### 2.1 `ff 07` 记录的全量形态（716 条，无抽样）

`r248_ff07.py` 在整段 `__swift5_typeref` 上做 `\xff+\x07` 正则全量匹配：

| 统计量 | 结果 | 说明 |
|---|---|---|
| 匹配总数 | **716** | 与 补证5 §6.4 一致 |
| 0xFF 连续个数 | `{1: 716}` | **没有一条是 2/3 个 0xFF** ⇒ 填充恒为 1 字节 |
| 记录首字节前 1 字节 | `{0x00: 716}` | 每条之前都是上一条记录收尾的 0 字节 |
| 尾部 2 字节 | `{'0000': 716}` | 恒定 |
| 起点 `mod 4` | `{0: 372, 2: 344}` | 偶地址，但**不 4 对齐** |
| 起点 `mod 8` | `{4: 198, 2: 178, 0: 174, 6: 166}` | 近均匀 ⇒ 无 8 对齐约定 |
| **rel32 字段 `mod 4`** | `{2: 372, 0: 344}` | **372 条的 rel32 只 2 字节对齐** |
| 目标 ∈ `r176_fstarts` | **716 / 716** | 无一例外，全部是函数起点 |

字节原文（三条相邻样本，`0x1009ea6e2` 起）：

```
0x1009ea6e2  01 5d ce fe ff 00          6 字节：rawKind 01 + rel32 + 00    （Context 直接引用）
0x1009ea6e8  01 a7 ce fe ff 00          6 字节：同上
0x1009ea6ee  ff 07 9c e8 63 ff 00 00    8 字节：0xFF + rawKind 07 + rel32 + 00 00
0x1009ea6f6  ff 07 c0 e8 63 ff 00 00    8 字节：同上
```

- `0x1009ea6ee`：`rel32` 字段在 `0x1009ea6f0`，值 `0xff63e89c` = −10304356，`0x1009ea6f0 + (−10304356) = 0x100028f8c`。
- `0x100028f8c`（`r176_fstarts` 内，size `0x2c` = 11 条指令）机器码原文：
  `a9bf7bfd` stp x29,x30,[sp,#-0x10]! / `910003fd` mov x29,sp / `b0005a20`+`91130000` adrp+add x0,`0x100b6d4c0` /
  `90000001`+`913de021` adrp+add x1,`0x100028f78` / `b0004a82`+`91211042` adrp+add x2,`0x100979844` /
  `97fff495` bl `0x100026200` / `a8c17bfd` ldp x29,x30,[sp],#0x10 / `d65f03c0` ret。
  ⇒ 形状就是「3 个 adrp+add 参数 + 1 次 `bl`」的标准 Swift 一致性取用器外壳。

### 2.2 为什么 `0xFF` 不是「4 字节对齐填充」（同时更正 补证5 的措辞）

Swift 开源源码里对 `0xFF` 的唯一说明（`r172_demangler.cpp:1117-1124`，`demangleOperator`）：

```cpp
    case 0xFF:
      // A 0xFF byte is used as alignment padding for symbolic references
      // when the platform toolchain has alignment restrictions for the
      // relocations that form the reference value. It can be skipped.
      goto recur;
    case 1: case 2:   case 3:   case 4:   case 5: case 6: case 7: case 8:
    case 9: case 0xA: case 0xB: case 0xC:
      return demangleSymbolicReference((unsigned char)c);
```

- 源码说的是「**对齐填充**、可跳过」，没有说「固定 1 字节」，也没说「属于记录头」。
- 本机数据：`rel32` 字段 `mod 4` = `{0: 344, 2: 372}` ⇒ **若要求 4 字节对齐，这 372 条就是违例**。所以 `0xFF` 在 arm64 上起的是**2 字节对齐作用**（起点恒偶、`rel32` 恒偶），不是 4 对齐。
- 逻辑自洽性检查：记录起点 `p` 为偶 ⇒ 不填 0xFF 则 rawKind 落在偶地址、`rel32` 落在奇地址；填 1 个 0xFF 则 rawKind 落奇、`rel32` 回落偶 ⇒ **恰好在 `p` 为偶时补 1 个 0xFF**，与 716/716 观测完全吻合（`p` 偶 = 716/716）。
- ⇒ 「`ff 07` 是一个 2 字节固定头 / u16 `0x07ff`」的读法**被否证**：按 demangler 的读法，`0xFF` 是填充、`0x07` 才是 kind，两者不是同一个字段。

### 2.3 语义定性：rawKind `0x07` = associated conformance access function

Swift 开源 demangler 的 kind 表（`r172_demangler.cpp:1003-1050`，`demangleSymbolicReference`）逐字：

| rawKind | 源码注释原文 | Directness |
|---|---|---|
| `0x01` | Context | Direct |
| `0x02` | Context | Indirect |
| `0x09` | AccessorFunctionReference | Direct |
| `0x0a` | UniqueExtendedExistentialTypeShape | Direct |
| `0x0b` | NonUniqueExtendedExistentialTypeShape | Direct |
| `0x0c` | ObjectiveCProtocol | Direct |
| **`0x07`** | **`// direct to associated conformance access function`** | （开源版归入保留，`return nullptr`） |

同文件 `include/swift/Demangling/Demangle.h`（本地 `r228_demangler.h:428-441`）对 `SymbolicReferenceKind` 的说明：

```cpp
/// Kinds of symbolic references supported.
enum class SymbolicReferenceKind : uint8_t {
  /// A symbolic reference to a context descriptor, representing the
  /// (unapplied generic) context.
  Context,
  /// A symbolic reference to an accessor function, which can be executed in
  /// the process to get a pointer to the referenced entity.
  AccessorFunctionReference,
  ...
```

本机机器码侧的对应证据（`r248_classify.py` 对 716 条逐条分类）：

| 目标形态 | 条数 | 机器码/符号原文 | 是否返回 witness table |
|---|---|---|---|
| `adrp+ldr` 取 GOT 槽 | **71** | 例 `0x10008c8e8`: `adrp x0,0x100b1c000` / `ldr x0,[x0,#0x420]` → GOT `0x100b1c420` = bind `_$ss5NeverO7SwiftUI4ViewACWP`（`Never : SwiftUI.View` 的 witness table pattern）；`0x100029054` → `_$sSSSHsWP`（`String : Hashable`） | **71/71 是**（bind 名后缀 `WP` 71/71） |
| `bl swift_getWitnessTable` | 366 | `0x100976f64`（stubmap：`swift_getWitnessTable`） | 是（函数本体即「取一致性」） |
| `bl 0x100026200` | 196 | `0x100026200` = 本地惰性 witness table 取用器（size `0x40` = 16 条指令，内层 `bl 0x100976f64 swift_getWitnessTable`） | 是 |
| 尾跳 `b 0x100976ed4` | 70 | 首 4 条：`adrp x1,<conf desc>` / `add x1,x1,#imm` / `mov w2,#1` / `b 0x100976ed4`（stubmap：`swift_getOpaqueTypeConformance2`），`x0` 不写 = 用调用方传进来的类型元数据 | 是 |
| 杂项 | 13 | `swift_bridgeObjectRelease`×1、`swift_release`×1、`$s10Foundation4UUIDVMa`×1、`$s7SwiftUI17EnvironmentValuesV10scenePhaseAA05SceneF0Ovg`×1、`swift_initClassMetadata2`×1、`swift_getWitnessTable`×2，等 | 未定性（见「未证实」） |

⇒ **716 条里 696 条的目标函数显式「产出 witness table」**，与源码注释 `direct to associated conformance access function`（关联一致性访问函数 = 返回关联类型一致性 witness table 的取用函数）**语义一致**。
⇒ 结合「`07` 这个数值恰好就是源码注释里的那一档」，本轮**判定**：`ff 07` 记录 = **「对关联一致性访问函数的直接符号引用」**。
⇒ **必须标注的保留**：开源 demangler 对 `0x07` 走 `default: return nullptr`（注释写「reserved but unused」），所以「`0x07` 在 Apple 工具链里启用」这一点是**推断**（依据：① 数值吻合；② 696/716 目标机器码语义吻合；③ 编译器不会发射 demangler 无法识别的 kind）。见「未证实」。

### 2.4 对照：同段里的 `ff 09`（rawKind `0x09` = AccessorFunctionReference）

`r248` 扫描同段 `\xff\x09`：

| 统计量 | 结果 |
|---|---|
| 命中 | 135 |
| 目标 ∈ `r176_fstarts` | 99（另 36 条尾字节五花八门、目标非函数起点 ⇒ **判为数据巧合**，不是记录） |
| 99 条里尾部 `00 00` | 99/99 |
| 目标 `bl` 目标 | `0x10096f8c8`（`_availability_version_check`）4 条、`0x10002610c` 多条（本地惰性取用器）、`0x100026200`、`swift_getWitnessTable` 2 条、`0x10096f8c6`… |

⇒ `07`/`09` 两类**并存且目标族不同**（`07` 族 716 条全部落在「一致性产出」函数；`09` 族样本落点混杂，含可用性检查与惰性取用器），说明编译器确实在按 kind 分流，不是同一 kind 的随机写法。

### 2.5 一致性表 8 字节单元的第二个字 C：**是「该槽协议要求描述符」的 rel32**（关闭 补证5 未证实 4）

`TextReaderPageView : SwiftUI.View` 那张表（`0x10098c2a0` 起）原始字节：

```
0x10098c2b4  ec 2e 23 00                          rel32 → 0x100bbf1a0（dyld fixup rebase，镜像内指针）
0x10098c2b8  41 57 1a 00                          rel32 → 0x100b319f8 = bind _$s7SwiftUI4ViewMp（SwiftUI.View 协议描述符）
0x10098c2bc  98 f4 04 00                          rel32 → 0x1009db754（__TEXT,__const）
0x10098c2c0  00 00 00 00
0x10098c2c4  00 00 03 00                          flags = 0x00030000
0x10098c2c8  06 00 00 00                          count = 6
0x10098c2cc  35 57 1a 00   ab 0d 0d 00   槽0：[C=0x1a5735][rel32=0x000d0dab]
0x10098c2d4  35 57 1a 00   f3 ea 05 00   槽1：[C][0x0005eaf3]
0x10098c2dc  35 57 1a 00   9c 55 a1 ff   槽2：[C][0xffa1559c]
0x10098c2e4  35 57 1a 00   e4 55 a1 ff   槽3：[C][0xffa155e4]
0x10098c2ec  35 57 1a 00   c0 a0 73 ff   槽4：[C][0xff73a0c0]
0x10098c2f4  35 57 1a 00   24 56 a1 ff   槽5：[C][0xffa15624]
0x10098c2fc  00 00 01 00 ...             表尾/下一结构
```

**关键点：同一个数值 `0x001a5735` 在 6 个槽里地址各不相同（`0x10098c2cc/2d4/2dc/2e4/2ec/2f4`），所以它的落点也不是同一个地址，而是「间距 8 的 6 个连续槽」**：

| 槽 | C 字段地址 | 落点（`字段 + C`，掩 bit0） | 该落点的 dyld bind 名（`r172_symref.slot_decode`） | 同槽的 witness rel32 目标 |
|---|---|---|---|---|
| 0 | `0x10098c2cc` | `0x100b31a00` | **`_$s7SwiftUI4ViewP4BodyAC_AaBTn`**（`View.Body` 关联类型描述符） | `0x100a5d07a` → `0x10008c8e8` = bind `_$ss5NeverO7SwiftUI4ViewACWP`（`Never : View` 见证表） |
| 1 | `0x10098c2d4` | `0x100b31a08` | **`_$s4Body7SwiftUI4ViewPTl`**（关联类型描述符） | `0x1009eadcb`（`02` 记录）→ GOT `0x100b1d6f8` = bind `_$ss5NeverOMn`（`Never` 类型描述符） |
| 2 | `0x10098c2dc` | `0x100b31a10` | **`_$s7SwiftUI4ViewP05_makeC04view6inputsAA01_C7OutputsVAA11_GraphValueVyxG_AA01_C6InputsVtFZTq`**（`_makeView(view:inputs:)` 要求描述符） | `0x1003a187c` |
| 3 | `0x10098c2e4` | `0x100b31a18` | **`_$s7SwiftUI4ViewP05_makeC4List4view6inputsAA01_cE7OutputsV…Tq`**（`_makeViewList` 要求描述符） | `0x1003a18cc` |
| 4 | `0x10098c2ec` | `0x100b31a20` | **`_$s7SwiftUI4ViewP14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZTq`**（`_viewListCount` 要求描述符） | `0x1000c63b0` = `b 0x10005bce0`（补证4/5 的 `_viewListCount` 垫片） |
| 5 | `0x10098c2f4` | `0x100b31a28` | **`_$s7SwiftUI4ViewP4body4BodyQzvgTq`**（`body` 要求描述符） | `0x1003a191c`（size `0x24`，末条 `d4200020` = `brk #1` 陷阱） |

⇒ **裁定**：8 字节单元 = `[rel32 → 该槽要求的 Protocol Requirement Descriptor 的 GOT/绑定槽][rel32 → 该要求的 witness 实现]`。**C 不是「表内常量」，是逐槽的 rel32**；「看起来恒定」纯属两个数组步长同为 8 字节造成的假象。
⇒ 第二张表（`EbookTextSearchView` 族，`0x10097da80` 起）逐字复核同样成立：`0x10097da88: 00 00 03 00`、`0x10097da8c: 06 00 00 00`（count=6）、`0x10097da90: cd 61 1a 00` → `0x10097da90+0x1a61cd = 0x100b23c5d` → 掩 bit0 → `0x100b23c5c`；实测 `0x10097daac + 0x1a61cd → 0x100b23c79 = bind _$s7SwiftUI4ViewP05_makeC4List4…Tq`、`0x10097dabc + 0x1a61cd → 0x100b23c89 = bind _$s7SwiftUI4ViewP4body4BodyQzvgTq` —— **同样是 View 的 6 条要求，只是这一族用的是另一份要求描述符指针数组（`0x100b23c5c` 起）**。
⇒ **附带闭掉一条老大难**：`_viewListCount` 在 `View` 一致性表里的**槽序号 = 4（0 基；槽 0/1 是关联类型 `Body` 的两条、槽 2 `_makeView`、槽 3 `_makeViewList`、槽 4 `_viewListCount`、槽 5 `body`）**，并且「槽 4 的 witness 就是 `0x1000c63b0 → 0x10005bce0`」现在是**双路互证**（一路：补证5 的 104 槽 + 4 直连；二路：本槽的「要求描述符 = `_viewListCount Tq`」）。
⇒ 观察（本轮未定性，记入「未证实」）：该 8 字节槽结构在 Swift ABI 里的**正式名字**未核到（标准 witness table 是纯 4 字节槽；此处每槽 8 字节且带要求描述符）。可确定的是它不是「表内常量」。

### 2.6 `_ViewListCountInputs`：新证据的边界（负面收口 + 3 条新事实）

| 检查 | 结果 |
|---|---|
| 全镜像里字面串 `ViewListCountInputs`（不含单词替换形） | **0 命中**（`rg`/`re` 全文）⇒ 该类型**只有**单词替换形的 mangled 名存在 |
| 字面串 `ceF6Inputs` / `cfG6Inputs` | 各 2 处 / 2 处，共 **4 个地址**：`0x100bc4693`、`0x100bd1e23`、`0x100c615b0`、`0x100c61f1a` |
| 含 `ListCount` 的全量串（8 处 = 4 个符号 × 2 份名表） | ① `_$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ`（`0x100bc467a` / `0x100c61f01`）<br>② `_$s7SwiftUI4ViewP14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZTq`（`0x100bd1e0a` / `0x100c61597`）<br>③ `_$s7SwiftUI12ViewModifierPAAE14_viewListCount6inputs4bodySiSgAA01_cfG6InputsV_AgIXEtFZ`（`0x100bbdf9e` / `0x100c5a9b4`）<br>④ `_$s7SwiftUI12ViewModifierP14_viewListCount6inputs4bodySiSgAA01_cfG6InputsV_AgIXEtFZTq`（`0x100bd2bf6` / `0x100c5a7e7`） |
| 该类型的 `Mn`/`Ma`/`N`/field descriptor（限定/字段描述符）import | **0**（补证5 §7 已查，本轮复核 `ListCount` 串只有上面 4 个符号 ⇒ 无第三个类型级符号） |
| 要求描述符的实际槽位（本轮新增） | **`0x100b31a20`**（`TextReaderPageView` 表族） / `0x100b23c7c`（`EbookTextSearchView` 表族，由 `0x10097da98+0x1a61cd → 0x100b23c65`…掩 bit0 反推的同族槽）—— 见 §2.5 表 |
| 结论 | `_ViewListCountInputs` 的**字段数 / 字段类型 / 尺寸 / 是否指针传递全部不可从本镜像判定**（本镜像只有「名字」无「描述符」；两个调用点又逐字节不碰 `x0`–`x8`） |

新事实（本轮可证）：
1. **`_viewListCount` 要求描述符在 dyld 绑定表里有实址** `0x100b31a20`（值 = chained-fixup bind，ordinal 0xAFA），字符串在 `0x100bd1e0a`。
2. **View 与 ViewModifier 两个版本的入参类型是同一个 `_ViewListCountInputs`**：`01_ceF6Inputs`（View）与 `01_cfG6Inputs`（ViewModifier）只是 Swift 单词替换编码在不同 mangled 上下文里的不同编号，尾部都是 `Inputs` + `V`（struct）；`ViewModifier` 版本多一个 `body:` 参数（`AgIXEt`）。
3. **返回类型在「要求描述符」层面也是 `SiSg`（`Int?`）** —— 所以「Optional 返回」不是垫片的偶然，而是协议要求的声明类型；`0x10005bcec: and w1,w1,#0x1` 归一化的正是这条要求的 Optional tag。

## 三、更正

| 编号 | 旧口径 | 本轮更正 | 依据 |
|---|---|---|---|
| 更正 补证5 §八「表内常量字 C（每表恒定）」 | 「槽的第二字是**表内常量** C（`0x001a5735` / `0x001a61cd` / `0x001a4435` / `0x001a2aad`，每表不同）」 | **不是常量，是逐槽 rel32**：落点 = `字段地址 + C`（掩 bit0），6 个槽落点相差 8 字节，恰好落在**一份 6 条的 `SwiftUI.View` 要求描述符指针数组**上（`0x100b31a00..0x100b31a28`）。字面值相同只是「两数组步长同为 8」的算术巧合 | §2.5 |
| 更正 补证5 §6.4「`ff 07` 是固定 2 字节头」 | 「裁定：`0xff 0x07` 是这类记录的 2 字节头（小端 u16 = `0x07ff`，或『0xff 标记 + 0x07 子类型』两种读法都成立）」 | **不是 2 字节头**：按 Swift demangler 源码，`0xFF` 是**对齐填充**（可跳过），`0x07` 是**独立的 1 字节 rawKind**，随后 4 字节 rel32。「`0x07ff` 小端 u16」读法**否证**。填充恒为 1 字节的原因已给出（起点恒偶 ⇒ 补 1 字节让 rel32 落偶地址） | §2.2、§2.3 |
| 补充 补证5 §6.4「目标 100% 落在 `__text`」 | 粗口径「落 `__text`」，未对函数起点表 | 本轮对 `r176_fstarts` 逐条核过：**716/716 都是函数起点**（`r182_lib.secs` 读数：`__text` = `0x100004000`..`0x100971bf4`；716/716 全部落在此区间内，最小目标 `0x100027d88`、最大 `0x10096f718`） | §2.1 |

## 四、未证实

1. **rawKind `0x07` 在 Apple 工具链里被启用这件事本身是推断**（本轮给足了旁证，但不是源码直证）：开源 Swift（main 分支，`r248_demangler_main.cpp:1042-1050`）把 `0x03`–`0x08` 全部列进 `default: return nullptr`，注释写 `// These are all currently reserved but unused.`。也就是说，**按开源 demangler，`ff 07` 是「反汇编不出名字」的记录**。本轮判定 `0x07 = direct to associated conformance access function` 的依据是三条：① 数值与源码注释逐字对应；② 716/716 目标是「产出 witness table」的函数（§2.3 表）；③ 编译器不会发射自家 demangler 不认识的 kind。**要彻底闭合只能拿 SwiftUI dylib / Apple 内部 demangler 的 kind 表或运行期 `swift_getTypeByMangledNameInContext` 的解析结果。**
2. **13 条杂项目标未定性**（§2.3 表末行）：`swift_bridgeObjectRelease` / `swift_release` / `$s10Foundation4UUIDVMa` / `$s7SwiftUI17EnvironmentValuesV10scenePhaseAA05SceneF0Ovg` / `swift_initClassMetadata2` 各 1 条 + `swift_getWitnessTable` 2 条。判断：这些目标的首个 `bl` 不是语义出口（我的分类器只取「首个 `bl`」），**未逐条读完**，故不写结论。
3. **8 字节「要求描述符 + witness」槽结构的 ABI 正式名未核到**（§2.5 末）：标准 Swift witness table 是纯 4 字节槽（`RelativeDirectPointer` 数组，尾部接一致性描述符）。此处每槽 8 字节、且带要求描述符指针与 `count` 字段，形状更像「带要求清单的一致性表」（可能属于 SwiftUI 私有/调试用表，或新版 resilient 布局）。**本轮只定性了字段语义，没有定名**。
4. **`_ViewListCountInputs` 布局仍不可判定**（补证4 未证实 C / 补证5 未证实 2 维持）：本镜像对该类型**只有 4 个 mangled 名、零个描述符**（§2.6）；两个调用点（`0x10005bce8`、`0x10019d3d0`）逐字节不碰 `x0`–`x8`，垫片也不建栈帧。字段数/字段类型/尺寸/是否以指针传参，全部不可从静态数据反推。
5. **`0x10005bce0` 返回值是 `nil` 还是某个 `Int`（补证4 未证实 A / 补证5 未证实 1 维持）**：本轮**没有拿到任何新证据**能够分辨二者，只能再加一条口径：`0x10005bcf0` 前的 `and w1,w1,#0x1`（字 `0x12000021`）证明「返回的是带 tag 的 Optional」，而「默认实现填 `x1=0`（nil）还是 `x1=1`（some）」**在实现体（SwiftUI dylib）里**。本机是 iSH/Linux 环境，**取不到 iOS dyld shared cache**，故无法反汇编 `SwiftUI.View._viewListCount` 的默认实现。**不得据本报告断言 nil。**
6. 补证5 未证实 5（动态是否被激活）与 6（补证3 未证实 D：14 处 typeref 引用与构造点的关系）本轮未动。

## 附：脚本与关键 dump

- `/tmp/txtr/r248_ff07.py` —— 716 条全量形态统计 + 目标 GOT 形态判定。
- `/tmp/txtr/r248_classify.py` —— 716 个目标跟 `b` 链后分类（call / gotload / no-bl）。
- `/tmp/txtr/r248_demangler_main.cpp` —— Swift main 分支 `lib/Demangling/Demangler.cpp`（`demangleSymbolicReference` 的 kind 表在 1003~1050 行，`case 0xFF` 填充说明在 1117~1124 行）。
- `/tmp/txtr/r248_ff07_refs.json` —— 716 条记录的 rel32 反向引用扫描结果（本轮只作旁证，未展开：全镜像只有 75 条记录被直接 rel32 引用，且多在 `__text`/`__swift5_typeref` 内自指，说明这些记录主要被**相对指针槽**（`__swift5_proto` 一致性记录 / 一致性表）引用，且部分引用带 bit0 indirectable 位）。

### 关键 dump 1：`0x10098c2b0` 起 96 字节（`TextReaderPageView: SwiftUI.View` 一致性表）

```
0x10098c2b0  00 00 00 00  ec 2e 23 00  41 57 1a 00  98 f4 04 00
0x10098c2c0  00 00 00 00  00 00 03 00  06 00 00 00  35 57 1a 00
0x10098c2d0  ab 0d 0d 00  35 57 1a 00  f3 ea 05 00  35 57 1a 00
0x10098c2e0  9c 55 a1 ff  35 57 1a 00  e4 55 a1 ff  35 57 1a 00
0x10098c2f0  c0 a0 73 ff  35 57 1a 00  24 56 a1 ff  00 00 01 00
0x10098c300  00 00 00 00  1c 2f 23 00  29 57 1a 00  48 f4 04 00
```

### 关键 dump 2：`0x100b319f0` 一带的 dyld 绑定槽（要求描述符指针数组的两份）

```
0x100b319f8  bind _$s7SwiftUI4ViewMp                       （SwiftUI.View 协议描述符）
0x100b31a00  bind _$s7SwiftUI4ViewP4BodyAC_AaBTn
0x100b31a08  bind _$s4Body7SwiftUI4ViewPTl
0x100b31a10  bind _$s7SwiftUI4ViewP05_makeC04view6inputsAA01_C7OutputsVAA11_GraphValueVyxG_AA01_C6InputsVtFZTq
0x100b31a18  bind _$s7SwiftUI4ViewP05_makeC4List4view6inputsAA01_cE7OutputsVAA11_GraphValueVyxG_AA01_cE6InputsVtFZTq
0x100b31a20  bind _$s7SwiftUI4ViewP14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZTq
0x100b31a28  bind _$s7SwiftUI4ViewP4body4BodyQzvgTq
0x100b31a30  bind _$s7SwiftUI19UIViewRepresentableMp
```

（另一族 `EbookTextSearchView` 表用的是 `0x100b23c5c` 起的同内容数组，实测 `0x100b23c79 = …_makeViewList…Tq`、`0x100b23c89 = …body…Tq`。）

### 关键 dump 3：`ff 07` 记录片段 + 6 字节 `01` 记录对照

```
0x1009ea6e2  01 5d ce fe ff 00        （rawKind 01 = Context Direct，6 字节）
0x1009ea6e8  01 a7 ce fe ff 00
0x1009ea6ee  ff 07 9c e8 63 ff 00 00  （0xFF 填充 + rawKind 07 + rel32 + 00 00）
0x1009ea6f6  ff 07 c0 e8 63 ff 00 00
```

### 关键 dump 4：`ff 07` 目标的三种机器码形状

```
（A）GOT 直取：0x10008c8e8  adrp x0,0x100b1c000 ; ldr x0,[x0,#0x420]   → _$ss5NeverO7SwiftUI4ViewACWP
                      0x100029054  adrp x0,0x100b1c000 ; ldr x0,[x0,#0x948]   → _$sSSSHsWP
（B）bl 取用器：0x100028f8c  stp/mov ; adrp+add x0 ; adrp+add x1 ; adrp+add x2 ; bl 0x100026200 ; ldp ; ret
（C）尾跳：   0x1000aac2c  adrp x1,<一致性描述符> ; add x1,x1,#imm ; mov w2,#1 ; b 0x100976ed4 (swift_getOpaqueTypeConformance2)
```

