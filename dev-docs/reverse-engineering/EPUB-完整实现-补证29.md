# EPUB 完整实现 · 补证 29：292 未证实 9 条逐条攻（脚本前缀 r302_）

- 轮次：第 302 轮（EPUB 补证 29）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`
- 前序：`EPUB-完整实现-补证28.md`（292，未证实 1–6）、`补证27.md`（283）

- 主攻：292 未证实 9 条逐条攻（按可静态证性排序）
- 本轮新证据面：struct 描述符尾部的 `SingletonMetadataInitialization` 三元组（desc+0x1c/+0x20/+0x24）
- 所有结论均带「地址 / 指令原文 / 中文解释」；未证实单列于 §6，与 292 的冲突列于 §7

---

（本节为标注用标题，下面各节为正文。）

---

## 0. 闭合清单（结论先行）

| # | 292 未证实项 | 结论 | 依据（节） |
|---|---|---|---|
| 1 | 126 调用点 vs 125 Incomplete 的差值 | **闭合**：差值不是 1，而是两个效应抵消 —— 125 Incomplete → 123 个 completion 入口（2 对 ICF 合并），其中 **11 个入口是尾跳 thunk** 折叠到 5 个共享终体（服务 13 个类型），剩下 **9 个调用点属于泛型结构体的 completion 函数**（不属于这 125 个）。126 = 112 + 5 + 9 | §1 |
| 2 | 补证28 未证实 1（55/68 个读不到 VWT 的 struct） | **闭合（对 Incomplete 判定）**：`MetadataInitialization == 1` 与 `VWT flags & Incomplete` 是同一个 125 元集合（双向 1:1、零例外），不可读的那批全在 mi==0/mi==2 ⇒ 不可能藏着 Incomplete | §1.1/§1.2 |
| 3 | `0x1001ccb88` 的上下界公式 | **闭合**：`(lower, upper)` = EPUB → (12.0, 28.0)；其它 → (8.0, 40.0)；落在 `pageSidePadding` 上；夹取实现 `max(v,lo)` 后 `min(·,hi)`，NaN/±Inf 回落默认 | §2.1/§2.2 |
| 4 | `0x100029a38` 是 assert 还是占位 | **闭合**：都不是；是「懒解析 mangled 类型名（`swift_getTypeByMangledNameInContext2`，实测 `ypSg` = `Any?`）→ 调 VWT[1]」的运行期例程，体内无 trap | §2.3 |
| 5 | `usesTXTSpacing` 的运行期默认值 | **负结果**：`usesTXTSpacing` 只作为反射字段名出现 1 次；两份设置字典的键集合里都没有它 ⇒ 不走「缺键回落」，默认值在 `ReaderSettings.init()` 里（位值仍未定，见 §6 未证实 1） | §4 |
| 6 | `0x1001ce9bc`（byFormat/v1 双键读取入口） | **本轮未推进**（未证实，§6 第 2 条） | — |
| 7 | `TextAnnotation` 用哪个 `JSONEncoder` | **仍未闭合**，但排除了 `0x100b73c48` 是 metadata 的误读 | §5 / §7 更正 4 |
| 8 | 55 struct VWT 槽 bind（需 dyld shared cache 一类） | 见 §7 更正 1：根因已找到（不是需要 cache）；真正需要 dyld shared cache 的是 `VWT[1]` 实参语义（§2.3 未证实 1）与 Foundation `UUID: Encodable` 的实现体 | §2.3 / §5 |

---

## 1. 闭合 补证28 未证实 2（并顺带闭合未证实 1）：126 个 `swift_initStructMetadata` 调用点 = 112 个专属 completion + 5 个共享终体 + **9 个泛型结构体 completion**，「只多 1 个」的前提本身不成立

### 1.1 关键结构发现：struct 描述符尾部三元组（本轮新增的定位手段）

`TextAnnotation` 描述符 `0x1009d8e54` 的原始字节（`__TEXT,__constg_swiftt`）：

```
1009d8e54  51 00 01 00 | 0c e4 ff ff | 38 7c fa ff | 04 3c 7e ff | 0c c4 0c 00 | 0b 00 00 00
1009d8e6c  02 00 00 00 | 50 a7 19 00 | 6c a7 19 00 | 00 3c 7e ff | ...
```

逐字段（rel32 = 字段地址 + s32）：

| 偏移 | 值 | 解析目标 | 含义 |
|---|---|---|---|
| desc+0x00 | `0x00010051` | — | `Kind = 0x51 & 0x1F = 17`（Struct）、`IsUnique`(bit6)=1、`KindSpecificFlags`(bits16-31)=**1** |
| desc+0x08 | `0xfffa7c38` | `0x100980a94` = `"TextAnnotation"` | Name |
| desc+0x0c | `0xff7e3c04` | `0x1001bca64` | AccessFunctionPtr（metadata accessor） |
| desc+0x10 | `0x000cc40c` | `0x100aa5270` | Fields（FieldDescriptor） |
| desc+0x14 | `0x0000000b` | — | NumFields = 11 |
| desc+0x18 | `0x00000002` | — | FieldOffsetVectorOffset = 2 **（单位 8 B，非 4 B）** |
| desc+0x1c | `0x0019a750` | `0x100b735c0` | `InitializationCache`（__DATA 里的 metadata cache 字） |
| desc+0x20 | `0x0019a76c` | `0x100b735e0` | 静态 metadata 地址点（= `Kind=0x200` Struct 那一个字） |
| desc+0x24 | `0xff7e3c00` | **`0x1001bca78`** | **CompletionFunction（completion 函数）** |

`desc+0x1c..0x24` 这段三元组只在 `KindSpecificFlags`（= `TypeContextDescriptorFlags`）的 `MetadataInitialization`（`(flags>>16)&3`）为 1 时存在：

- `0` = `HasNoMetadataInitialization`，`1` = `HasSingletonMetadataInitialization`，`2` = `HasForeignMetadataInitialization`。

**验证（481 个 struct 描述符全量，脚本 `r302_ism7.py`）**：

```
struct desc: 481   MetadataInitialization 分布: {2: 44, 0: 312, 1: 125}
mi==1 (SingletonMetadataInitialization): 125
  其中 cf 指向 __TEXT: 125        其中 VWT 可读: 125        其中 flags&Incomplete: 125
  125 Incomplete 里 mi 分布: {1: 125}
mi==2 (ForeignMetadataInitialization): 44（_NSRange / CGRect / CGPoint / CGSize / UIEdgeInsets / URLResourceKey / __sFILE / __sbuf …）
```

⇒ **`MetadataInitialization == 1` 与 `VWT flags & Incomplete(0x00400000)` 在本镜像里是同一个 125 元集合，双向 1:1，零例外。**
（`Incomplete` 定义原文 `r262_MV_swift-6.2-RELEASE.h:176  Incomplete = 0x00400000`，`:296-299` 注释「True if the type with this value-witness table is incomplete, meaning that its external layout (size, etc.) is meaningless pending completion of the metadata layout.」）

### 1.2 顺带闭合 补证28 未证实 1（55/68 个读不到 VWT 的 struct 不可能藏着 Incomplete）

- 481 个 struct 描述符 = **mi==1: 125** + mi==2: 44 + mi==0: 312。
- 读不到 VWT 的那批（`meta_of` 的 VWT 槽是 dyld bind）全部落在 mi==0 / mi==2 里（因为 mi==1 的 125 个**全部** VWT 可读，见 §1.1 的 `其中 VWT 可读: 125`）。
- 而「Incomplete ⟺ mi==1」在 413 个可读样本上零例外 ⇒ **那 68 个不可读项一个都不是 Incomplete**，补证28 未证实 1 的「覆盖度缺口」对 Incomplete 判定这一用途**已闭合**（对它们是否 prefix-static 仍不可判，但结论无关）。
- 附：mi==2（44 个）是 Clang 导入的 C 结构体（`_NSRange`、`CGRect`、`UIEdgeInsets`、`AudioStreamBasicDescription` 之类），它们的尾部是「ForeignMetadataInitialization」记录（只有 1 个 rel 指针），套用 mi==1 的 +0x1c/+0x20/+0x24 公式会读出垃圾 — 这正是脚本第一版把 `cf` 读成 `0x1009d7264 (CGRect)` 这类地址的原因（见 §6 更正 1）。

### 1.3 125 个 Incomplete → 123 个 completion 入口（2 对链接期 ICF 合并）

```
Incomplete struct 数 = 125,  distinct cf = 123
共享同一 cf 的两对:
  cf=0x1004e20c8  →  ContentProtectionScheme, ContentProtectionSchemeNotSupportedError
  cf=0x1004f748c  →  AudioContentElement,        VideoContentElement
```

### 1.4 11 个 cf 不是函数体而是**尾跳 thunk**（4 字节 `b <共享终体>`）

`r302_final.py` 单遍扫 full.asm 解析 thunk 链的结果（每条给指令原文）：

| cf（thunk 地址） | 服务的类型 | thunk 原文 | 终体 | 终体内调用点 |
|---|---|---|---|---|
| `0x100133dc4` | `Entry` | `100133dd8 b 0x100138aec` | `0x100138aec` | `0x100138b34` |
| `0x100138ad8` | `Envelope` | （同上链） | `0x100138aec` | 同上 |
| `0x10016c420` | `PendingDuplicateBatch` | `10016c434 b 0x100138aec` | `0x100138aec` | 同上 |
| `0x1001824e8` | `ImportedBookResult` | `1001824f8 b 0x100138aec` | `0x100138aec` | 同上 |
| `0x1001d9f10` | `TextEditResult` | `1001d9f20 b 0x1001dc088` | `0x1001dc088` | `0x1001dc0e0` |
| `0x1001dc070` | `DailyReadingSummary` | （同一终体） | `0x1001dc088` | 同上 |
| `0x1004f3fec` | `ImageContentElement` | `1004f4000 b 0x1004f4c30` | `0x1004f4c30` | `0x1004f4c8c` |
| `0x1004f4c18` | `SVGContentElement` | （同一终体） | `0x1004f4c30` | 同上 |
| `0x1004f71d8` | `Segment` | （同一终体） | `0x1004f71e4` | `0x1004f723c` |
| `0x1004f748c` | `AudioContentElement` / `VideoContentElement` | `1004f748c b 0x1004f2010`；`1004f2018 b 0x1004f71e4` | `0x1004f71e4` | 同上 |
| `0x1004e20c8` | `ContentProtectionScheme` / `…NotSupportedError` | `1004e20c8 b 0x1004e18c4`；`1004e18c4 b 0x1004e1c0c` | `0x1004e1c0c` | `0x1004e1c50` |

- thunk 的形态（以 `0x100133dc4` 为例）：`adrp x8,0x100b1c000 / ldr x8,[x8,#0x538]`（`_$sBi64_WV`，Int64 的 VWT）+ `adrp x3,0x1001bf000 / add x3,x3,#0x3b0`（该类型自己的 TypeLayout 常量）+ `add x4,x8,#0x40` + `b <终体>` ⇒ 只做「fieldTypes 数组指针 / fieldOffsets 指针」的参数准备，**把 `swift_initStructMetadata` 的调用留给共享终体**。
- ⇒ **5 个共享终体各含 1 个调用点，共 5 个调用点，服务 13 个类型**（Entry/Envelope/PendingDuplicateBatch/ImportedBookResult、TextEditResult/DailyReadingSummary、ImageContentElement/SVGContentElement、Segment、AudioContentElement/VideoContentElement/ContentProtectionScheme×2）。
- 「共享终体」= 链接器的 identical-code-folding：同形状（字段数、字段类型、偏移都相同）的结构体共用同一个 completion 函数体，差异只在入口 thunk 传入的 TypeLayout 常量数组。

### 1.5 剩余 9 个调用点：**泛型结构体的 completion 函数**（不属于 125）

| site | 该函数入口 | 字段数 w2 | 泛型实参读取（指令原文） | 佐证 |
|---|---|---|---|---|
| `0x10031f928` | `0x10031f890` | 5 | `10031f8f0 ldr x1,[x19,#0x10]`；`10031f8f8 bl 0x100976d30`（`swift_checkMetadataState`） | `10031f8d8 bl 0x100077fe4`（lazy metadata cache，见下）；`x4 = x19+0x20` |
| `0x1002f8ed8` | `0x1002f8e44` | 7 | `1002f8eac bl 0x100077fe4`（`SwiftUI.DismissAction` / `SwiftUI.Environment<Content>` accessor 作实参） | `x4 = x19+0x20` |
| `0x100400d60` | `0x100400cb8` | — | `100400cdc ldr x1,[x0,#0x20]`；`100400ce0 ldr x2,[x0,#0x10]`；`100400cf8 bl 0x100976e38`（`swift_getAssociatedTypeWitness`，w0=0xff） | 取 `Identifiable` 协议关联类型 |
| `0x10045e164` | `0x10045e100` | 5 | `10045e130 ldr x1,[x0,#0x10]`；`10045e138 bl 0x100976d30` | `x4 = x19+0x20` |
| `0x1005bc0b8` | `0x1005bc070` | 1 | `1005bc084 ldr x1,[x0,#0x10]`；`1005bc08c bl 0x100976d30` | `x4 = x19+0x18` |
| `0x1008afbac` | `0x1008afb48` | 5 | 同上形态 | — |
| `0x10092199c` | `0x100921900` | — | `10092191c ldp x21,x20,[x0,#0x10]`；`100921940 swift_getAssociatedTypeWitness`；`100921960 swift_getAssociatedConformanceWitness`；`100921970 bl 0x100975380`（`$sSnMa`） | 取 `Collection.Index` 关联类型 |
| `0x1009220f0` | `0x10092209c` | 2 | `1009220b0 ldr x1,[x0,#0x10]`；`1009220b8 bl 0x100976d30` | `x4 = x19+0x20` |
| `0x10093aa38` | `0x10093a9f0` | 1 | `10093aa04 ldr x1,[x0,#0x18]`；`10093aa0c bl 0x100976d30` | `x4 = x19+0x38`（泛型参数区更长） |

- **`0x100077fe4`（被 `0x10031f890` / `0x1002f8e44` 调用）的语义（指令原文）**：

```
100077ff8 ldr x0,[x1]            ; 读 cache 字
100077ffc cbz x0,0x100078008     ; 已缓存 → 直接返回
100078010 mov w0,#0xff           ; 未缓存 → 以 request=0xff 调 x2（第一个 metadata accessor）
100078014 blr x2
100078018 mov x1,x0
10007801c mov x0,x20             ; request
100078020 blr x19                ; 调 x3（第二个 accessor / 泛型实参）
100078028 stlr x0,[x21]          ; 回填 cache（stlr = release 语义）
```

⇒ 这是「依赖泛型实参的 metadata 懒缓存」helper，`0x10031f890` / `0x1002f8e44` 用它把泛型实参 metadata 取出来塞进 fieldTypes 数组 ⇒ **泛型结构体 completion 函数的判据**。

- 这 9 个函数**没有任何 `b`/`bl` 指向它们**（`r302_acc.py` 全量扫 full.asm 的 b/bl 目标，9 个全空），fixup 表（`r171_fixups.pkl`）里也没有 rebase 指向它们；rel32 的唯一「命中」落在 ASCII 文本里（`0x100989b14`→"ew"、`0x1009a1e0c`→"CentralDirectoryStructure" 等，属误命中，见 §6 更正 2）⇒ **它们不是任何 mi==1 描述符的 CompletionFunction**。
- 为什么 125 里没有它们：`__swift5_types`（0x100ac5118，长 0x1158 = 1110 条）里 **1110 个描述符的 `IsGeneric`（flags bit5 = 0x20）全为 0**（kind 分布 class 16:402 / struct 17:481 / enum 18:227）⇒ **本镜像里没有一个泛型 nominal 类型的描述符**，这 9 个泛型 completion 函数所属类型在本镜像内找不到描述符（**未证实**：描述符应在别处，见 §7）。

### 1.6 终账（126 = 112 + 5 + 9）

| 归属 | 函数数 | 调用点数 | 说明 |
|---|---|---|---|
| 125 Incomplete struct 的专属 completion 函数 | 112 | 112 | 每个 1 个 site，与 cf 一一对应（`cf_own: 112`） |
| 11 个 thunk 指向的 5 个共享终体 | 5 | 5 | 服务 13 个类型（§1.4） |
| 泛型结构体 completion 函数 | 9 | 9 | 不属于 125（§1.5） |
| **合计** | **126** | **126** | 与 `bl 0x100976fb8` 全量 126 条逐一对应 |

- 校验：123（distinct cf）= 112（专属）+ 11（thunk）✓；126（site）= 112 + 5 + 9 ✓；125（Incomplete struct）= 112 + 13（thunk 服务的类型数）✓。
- **结论**：补证28 未证实 2 里「126 vs 125 差 1」的提法**前提不成立**（见 §6 更正 3）——差值是 **9 个泛型结构体 completion 函数** 与 **11 个 thunk 折叠掉 6 个入口** 两个效应相互抵消后的净 +1。真正多出来的是 **9 个泛型结构体**，不是 1 个。

---

## 2. 闭合补证27 未证实 3 / 4：`0x1001ccb88`（夹取上下界）与 `0x100029a38`（不是 assert，是「懒解析 mangled 类型名 → 调 VWT[1]」的运行期例程）

### 2.1 `0x1001ccb88`（fstart `0x1001ccb88`，区间 `0x1001ccb88..0x1001ccd34`，长 `0x1ac`，在 `r176_fstarts.json` 里是独立函数）

唯一调用点在 `0x1001cd104`（`fmov d2,d0 / fmov d3,d1` 后作为 `d1/d2` 传给 `0x1001b4598`）。

**返回两个 double（d0, d1），实测取值只有两组：**

| 判据 | 指令原文 | (d0, d1) |
|---|---|---|
| `format == "TXT"`（第一次比较相等） | `1001ccc48 fmov d0,#8.0`；`1001ccc4c tbnz w22,#0x0,0x1001cccc0`；`1001cccc0 mov x8,#0x4044000000000000`；`1001cccc4 fmov d1,x8` | **(8.0, 40.0)** |
| `format == "EPUB"`（第二次比较相等） | `1001ccd08 fmov d0,#12.0`；`1001ccd0c fmov d1,#8.0`；`1001ccd10 fcsel d0,d1,d0,ne`；`1001ccd14 mov x8,#0x4044000000000000`；`1001ccd1c fmov d2,#28.0`；`1001ccd20 fcsel d1,d1,d2,ne` | **(12.0, 28.0)** |
| 其它（PDF / MD / MOBI / AZW / AZW3 / 枚举 0） | 同上 `fcsel` 的 `ne` 分支 | **(8.0, 40.0)** |

- 常量反解：`0x4044000000000000` = **40.0**（指数 0x404 → 2^5=32，尾数 1.25 → 40.0）；`fmov d0,#8.0` / `#12.0` / `#28.0` 直接是立即数。
- 枚举→格式名的内联字符串构造（小字符串 small-string，第一字 = 内容、第二字 = `0xE3/0xE4/0xE2` 长度标记）：
  - `1001ccb9c mov w19,#0x4450; 1001ccba0 movk w19,#0x46,lsl16` → `0x00464450` → bytes `50 44 46` = **"PDF"**
  - `1001ccc28 mov w2,#0x5854; 1001ccc2c movk w2,#0x54,lsl16` → `0x00545854` → bytes `54 58 54` = **"TXT"**（第一次比较的对手串）
  - `1001ccce4 mov w2,#0x5045; 1001ccce8 movk w2,#0x4255,lsl16` → `0x42555045` → bytes `45 50 55 42` = **"EPUB"**（第二次比较的对手串）
  - `1001ccbb8/…` → `0x00575a41` = "AZW"；`0x33575a41` = "AZW3"；`0x0000444d` = "MD"；`0x49424f4d` = "MOBI"
  - 比较调用：`bl 0x100975ea8` = `$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF`
- **边界被用在哪个字段**：`0x1001cd110..0x1001cd12c` 内联构造的 key 小字符串是 `pageSidePadding`（`mov x0,#0x6170 / movk #0x6567,lsl16 / movk #0x6953,lsl32 / movk #0x6564,lsl48` = `70 61 67 65 53 69 64 65` = `"pageSide"`；`mov x1,#0x6150 / movk #0x6464,lsl16 / movk #0x6e69,lsl32 / movk #0xef67,lsl48` = `50 61 64 64 69 6e 67 ef` = `"Padding"` + small-string 标记）⇒ 这对上下界就是 **`pageSidePadding` 的夹取区间**。
- 传参顺序（`0x1001cd0fc..0x1001cd140` 原文）：
  ```
  1001cd100 mov  x0, x24          ; 格式枚举
  1001cd104 bl   0x1001ccb88      ; -> d0=lower, d1=upper
  1001cd108 fmov d2, d0
  1001cd10c fmov d3, d1
  1001cd130 fmov d0, d10          ; d0 = 默认值
  1001cd134 fmov d1, d2           ; d1 = lower
  1001cd138 fmov d2, d3           ; d2 = upper
  1001cd140 bl   0x1001b4598      ; 读 Double 并夹取
  ```
  ⇒ **`d0` 是下界、`d1` 是上界**（分别进 `0x1001b4598` 的 `d1`/`d2`）。

### 2.2 夹取公式（`0x1001b4598`，长 `0x11c`）——补证27 只写「读+夹取」，这里给逐指令

```
1001b45c0 fmov d8, d2        ; upper
1001b45cc fmov d11, d1       ; lower
1001b45d0 fmov d10, d0       ; default
… Dictionary.index(forKey:) + 取 NSNumber + objc_msgSend(doubleValue) → d9
1001b4660 and  x8, x20, #0x7fffffffffffffff
1001b4664 mov  x9, #0x7fefffffffffffff
1001b4668 cmp  x8, x9
1001b466c fmov d0, d10
1001b4670 b.gt 0x1001b4698   ; |bits| > DBL_MAX ⇒ NaN/±Inf ⇒ 直接用 default
1001b4674 fcmp d9, d11
1001b4678 fcsel d0, d11, d9, ls   ; d9 <= lower ⇒ lower，否则 d9   （= max(d9, lower)）
1001b467c fcmp d0, d8
1001b4680 b.le 0x1001b4698
1001b4684 fmov d0, d8             ; > upper ⇒ upper
```

伪代码（可直接实现）：

```c
double readClampedDouble(Dict dict, String key, double dflt, double lo, double hi) {
    NSNumber *n = (NSNumber *)dict[key];         // 0x1001b45ec..0x1001b4650
    if (!n) return dflt;                          // 0x1001b45e8 tbz → 0x1001b468c/0x1001b4694
    double v = [n doubleValue];
    if (fabs_bits(v) > 0x7fefffffffffffffULL) return dflt;   // NaN / ±Inf
    double r = (v <= lo) ? lo : v;                // fcsel … ,ls
    if (r > hi) r = hi;
    return r;
}
```

⇒ **`pageSidePadding` 的合法区间：EPUB = [12.0, 28.0]，其余格式（TXT/PDF/MD/MOBI/AZW/AZW3/未识别）= [8.0, 40.0]**；值来源是 v1 字典里的 `NSNumber`（`objc_msgSend(doubleValue)`），非数值/NaN/Inf 一律回落默认值。

### 2.3 `0x100029a38`（fstart `0x100029a38`，区间 `0x100029a38..0x100029a78`，长 `0x40`）：**不是 assert / trap**

完整指令原文：

```
100029a38 stp  x20,x19,[sp,#-0x20]!
100029a3c stp  x29,x30,[sp,#0x10]
100029a44 mov  x19, x0             ; x19 = dest（被写入的 32 B Any 容器）
100029a48 mov  x0, x1              ; x0 = 懒缓存字地址
100029a4c mov  x1, x2              ; x1 = mangled-name 引用结构
100029a50 bl   0x1000260c8         ; -> x0 = 类型 metadata（并回填 cache）
100029a54 mov  x1, x0              ; x1 = metadata
100029a58 ldur x8, [x0,#-0x8]      ; x8 = VWT
100029a5c ldr  x8, [x8,#0x8]       ; x8 = VWT[1]
100029a60 mov  x0, x19             ; x0 = dest
100029a64 blr  x8                  ; VWT[1](dest, metadata, …)
100029a68 mov  x0, x19
```

- **体里没有任何 `brk` / `udiv 0` / `unreachable` / `swift_reportError` / `fatalError` 调用** ⇒ 不是 assert、不是 trap、不是占位。
- `0x1000260c8`（被调用者，长 `0x44`）逐指令：`ldr x0,[x0]` 读缓存 → 为空则 `x9=[x1]; x8=x9>>32(长度); x0=x1+(int32)x9` → `bl 0x100976f40`（**`swift_getTypeByMangledNameInContext2`**）→ `str x0,[x19]` 回填。⇒ **懒解析 mangled 类型名的缓存heck**。
- 在 `0x1001cd6dc`（`0x1001ccd34` 内）这次调用的实参：`x15=x0=sp+0x210`（被写入的 Any 容器）、`x1=0x100b6d590`（__DATA 里一个全 0 的缓存字）、`x2=0x10097e690`（mangled-name 引用：低 32 位 rel=`0xdea98`、高 32 位 len=**4**）→ `0x10097e690 + 0xdea98 = 0x100a5d128`，4 字节 = **`ypSg`** = Swift mangling 的 **`Any?`**（`yp` = Any，`Sg` = Optional）。
- 调用点前后（`0x1001cd680..0x1001cd6e4`）：`movi.16b v0,#0` + `stp q0,q0,[sp,#0x140]` 清零 → `ldp/stp` 拷 32 B 到 `sp+0x210` → `ldr x8,[sp,#0x228]`（Any 的 metadata 字）→ `cbz` 为空则走 `0x1001cd6c8` 分支 → `bl 0x100029a38` → 紧接着 `1001cd6e0 mov w8,#1` → `1001cd6e4 str w8,[sp,#0x38]`。
  ⇒ **该分支的结果是常量 `true`**；`sp+0x210` 在这次调用后再没被读（下一条引用 `#0x210` 的指令是 `0x1001cd724`，属下一个字段的读，先被 `stp q1,q0,[sp,#0x210]` 覆盖）⇒ 这次调用写入的内容是**死存**，只有「把 `Any?` 的 metadata 解析进 `0x100b6d590`」这个副作用留下。
- 全二进制 `bl 0x100029a38` 共 **3208** 个调用点（`r302` 统计），是该编译器（`x ?? default` / `as?` 回落一类）批量生成的固定套路，不是本函数专用。

---

## 3. §2 附带的两个待验证点（并回 §6 未证实）

1. **`0x100029a38` 里 `VWT[1]` 的实参语义**：`VWT+0x08` 按 `TargetValueWitnessTypes` 是 `initializeBufferWithCopyOfBuffer(dest, src, metadata)`（3 参），但代码只备了 `x0=dest, x1=metadata`（`x2` 保持调用者的 `0x10097e690`）。**待验证**：可能是该 VWT 槽在本编译器版本被用于「把默认值写入 Any 容器」的单参变体，需 libswiftCore 的 `_$sypSgWV` 才能定论（见 §5）。
2. **`format` 枚举（`0x1001ccb88` 的 `x0`）的完整 case 表**：本轮只钉死「PDF / TXT / EPUB / MD / MOBI / AZW / AZW3」这 7 个字面量与 0..5 的对应（`w8<=5`），未定枚举类型名（`x24` 的来源在 `0x1001ccd34` 的入参链上）。

---

## 4. 补证27 未证实 4（`usesTXTSpacing` 的运行期默认值）：**负结果** —— 该字段根本没有持久化键，默认值不走「缺键回落」

事实（可验证）：

1. 字符串 `usesTXTSpacing` 在 13,414,976 B 全文件里**只出现 1 次**：`0x100a951c1`，落在 `__TEXT,__swift5_reflstr`（`0x100a92830`, 长 `0xf482`，字段名反射串区）⇒ 它只是 `ReaderSettings` 的**属性名**（FieldDescriptor 的 name 引用），不是任何字典的 key。
2. 设置键区（`__TEXT,__cstring` @ `0x1009b9a90..0x1009b9e00`）逐串穷举，**没有任何含 `TXTSpacing` / `txtSpacing` 的键**：

```
0x1009b9a90 reader.settings.v1
0x1009b9ab0 reader.settings.byFormat.v1
0x1009b9ad0 paragraphSpacing
0x1009b9af0 characterSpacing
0x1009b9b10 reader.firstLineIndentCharacters
0x1009b9b40 firstLineIndentCharacters
0x1009b9b60 showReadingStatusBar
0x1009b9b80 reader.showReadingStatusBar
0x1009b9ba0 showReadingProgress
0x1009b9bc0 reader.showReadingProgress
0x1009b9be0 reader.lightBackgroundHex
0x1009b9c00 nightBackgroundHex
0x1009b9c20 reader.nightBackgroundHex
0x1009b9c40 backgroundAppearanceVersion
0x1009b9c60 dayBackgroundDesign
0x1009b9c80 nightBackgroundDesign
0x1009b9ca0 reader.dayTextHex
0x1009b9cc0 reader.nightTextHex
0x1009b9ce0 dayTextMatchesBackground
0x1009b9d00 nightTextMatchesBackground
0x1009b9d80 textEncodingRawValue
0x1009b9dc0 reader.progress-persistence
```

   全量 `reader\.` 前缀串共 61 条（`r302` 扫），其中与 ReaderSettings 相关的也只有上表这些。
3. ⇒ **`usesTXTSpacing`（`ReaderSettings + 0x28`，字段索引 4）不在 `reader.settings.v1` 也不在 `reader.settings.byFormat.v1` 的键集合里**（两处都是同一批键），所以它的取值不可能来自「字典缺键 → 硬默认」这条路；只能是 `ReaderSettings` 默认初始化器（编译器合成的 `init()`）里写死的常量，或者是运行期由别的逻辑赋值（例如「文档为 TXT 格式则强制 true」）。
4. **具体位值本轮未定**（未定位到 `ReaderSettings.init()` 的默认赋值点，见 §6 未证实 1）。已排除的路径：「UserDefaults 缺键回落」。

---

## 5. 补证28 未证实 5 的一条更正：`0x100b73c48` **不是** Swift metadata 地址点

- 实测 `u32(0x100b73c48) = 0`、`u32(0x100b73c40) = 0`；`r171_fixups.pkl` 在 `0x100b73c48-8 = 0x100b73c40` 处**没有 rebase**（真 metadata 的 `md-8` 必有 VWT 指针 rebase），`md+8` 也没有指向描述符的 rebase。
- ⇒ 补证28 §未证实 5 把 `0x1001b5118` 站点里的 `x0 = 0x100b73c48` 当作「某类型的 metadata」是**误读**（见 §7 更正 4）。`TextAnnotation` 究竟由 22 个 `JSONEncoder` 实例中的哪一个编码，**本轮仍未闭合**。

---

## 6. 未证实（本轮）

1. **`usesTXTSpacing` 的默认位值**（补证27 未证实 4）：键路径已排除（§4）；尚未定位 `ReaderSettings` 默认初始化器的赋值指令。下一步：从 `ReaderSettings` 描述符 `0x1009d8e38` 的 `AccessFunctionPtr`（`desc+0x0c`）与 `init()` 的调用点（`EbookReaderView` 里的 `State<ReaderSettings>` 初值）入手，找 `strb w?, [x?,#0x28]` 附近的 `mov w?,#0x0/#0x1`。
2. **`0x1001ce9bc`（`0x1001ce9bc..0x1001cf79c`，长 `0xde0`，byFormat / v1 双键读取入口）本轮未逐指令展开**（时间用于 §1 的调用点终账）。补证27 已证的「唯一同时引用两个键的函数」不变。
3. **`TextAnnotation` 用哪个 `JSONEncoder`**（补证28 未证实 5）仍未闭合，但 §5 排除了一个错误线索。
4. **§1.5 的 9 个泛型结构体 completion 函数所属类型**：`__swift5_types` 1110 个描述符 `IsGeneric` 位全 0 ⇒ 这 9 个类型的描述符不在本镜像的 `__swift5_types`；**待验证**它们的描述符在哪个段（可能：`__TEXT,__constg_swiftt` 里未被 `__swift5_types` 收录的 generic 记录，或需从 `0x100077fe4` 的 mangled-name 实参反查）。
5. **§3.1 的 `VWT[1]` 实参语义**（见 §2.3）。

---

## 7. 更正

| # | 原表述（位置） | 更正（附证据） |
|---|---|---|
| 1 | 补证28 §7 未证实 1：55 个 struct「VWT 槽是 bind，读不到静态 flags」 | 根因不是「VWT 由外部 dylib 提供」，而是**这些结构体的 `MetadataInitialization` 不是 1**（`(desc_flags>>16)&3` = 0 或 2）。481 个 struct 描述符的分布：**mi==1: 125（= 全部 Incomplete，VWT 全可读）**、mi==2: 44（Clang 导入的 C 结构体，尾部是 ForeignMetadataInitialization 单指针）、mi==0: 312。`r292_prefixstatic.py` 对 mi==2 的 44 个套用 `+0x1c/+0x20/+0x24` 三元组公式会读出垃圾（例如把 `cf` 读成 `0x1009d7264 = CGRect` 描述符），本轮一版脚本正是这么错的。 |
| 2 | — | **rel32 反查函数引用会有文本误命中**：搜「谁引用 0x10031f890」时唯一 rel32 命中在 `0x100989b14`，其 4 字节上下文是 ASCII（`"ew"`、`"shIndicator"`、`"CentralDirectoryStructure"` 等），属误命中。判据：命中的落点必须落在 `__constg_swiftt` 的**描述符字段**（desc+0x0c / +0x1c / +0x20 / +0x24）或 `__DATA` 的指针槽（fixup）里，否则不采信。 |
| 3 | 补证28 §7 未证实 2：「126 个调用点 vs 125 个 Incomplete，差 1 个，推测某结构体被两个 specialization 各调一次」 | **两项都错**：(a) 126 个调用点分布在 **126 个互不相同**的 r176 函数里（`r302_ism.py`: `distinct owner functions: 126`, `owners with >1 call site: 0`），没有任何函数调两次；(b) 真实结构是 **112 个专属 completion + 5 个共享终体（由 11 个 thunk 折叠而来，服务 13 个类型）+ 9 个泛型结构体 completion 函数**。净差值 +1 是两个相反效应抵消的结果，**多出来的是 9 个泛型结构体**，不是 1 个。 |
| 4 | 补证28 §7 未证实 5：「`x0 = 0x100b73c48`（某类型的 metadata）」 | `0x100b73c48` **不是** metadata 地址点：`u32 = 0`，`md-8`(0x100b73c40) 无 VWT rebase，`md+8` 无描述符 rebase（§5）。 |
| 5 | `r264_fields.py` 打印 `vec@md+%#x % (fov*4)` | `FieldOffsetVectorOffset` 的单位是**指针字（8 B）**，不是 4 B：`ReaderSettings` `fov=2` → 向量在 `md+0x10`（实测 `vec@md+0x10 = [0,8,24,32,40,…]` 与实际字段偏移一致；`vec@md+fov*4` 读到的前两项是 `0x9d8e38`(描述符指针) 和 `0xc00000`(chained-fixup 高位)，明显是 metadata 装头部）。r292 的结论不受影响，因为它直接用了 `md+0x10+4*i`。 |
| 6 | 补证27 §未证实 4：「`0x1001cd6c8` 处的 `0x100029a38` 可能是 assert/trap」 | 不是。`0x100029a38` 体内无任何 trap 指令，是「懒解析 mangled 类型名 → 调 VWT[1]」的运行期例程（§2.3）。 |

---

## 8. 本轮脚本与命令（前缀 `r302_`，全部在 `/tmp/txtr/`）

```sh
cd /tmp/txtr
# ① 126 个 swift_initStructMetadata 调用点 -> 所属函数去重
python3 r302_ism.py        # sites:126, distinct owner fns:126, owners with >1 site:0
# ② 描述符尾部三元组 + MetadataInitialization 分布 + 与 126 站点匹配
python3 r302_ism7.py       # 481 struct: mi{2:44, 0:312, 1:125}；mi==1 的 125 个 VWT 全可读且全 Incomplete；匹配 117 / 未匹配 9
python3 r302_ism6.py       # 未按 mi 过滤的反例（读出 0x1009d7264 这类垃圾 cf）——用于验证 mi 判据必要性
# ③ completion 入口的尾跳 thunk 解析（窗口内第一条 b）
python3 r302_thunk.py / r302_thunk2.py
# ④ 126 站点终账分类（单遍扫 full.asm）
python3 r302_final.py      # cf_own:112  thunk_body:4  other:10（其中 9 个泛型 + 1 个共享终体）
python3 r302_acc.py        # struct 描述符 481，IsGeneric=0；9 个孤立函数无任何 b/bl 引用
# ⑤ 0x100029a38 / 0x1000260c8 / mangled 名 / 键串
python3 r292_dump2.py 0x100029a38 0x100029aa0
python3 r292_dump2.py 0x1000260c8 0x100026110
python3 -c "…u32(0x10097e690)=0xdea98,hi=4 → 0x100a5d128 = 'ypSg'…"
# ⑥ 0x1001ccb88 上下界 + 0x1001b4598 夹取
python3 r292_dump2.py 0x1001ccb88 0x1001ccd34 | tee r302_ccb88.txt   # 两组 (8.0,40.0)/(12.0,28.0)
python3 r292_dump2.py 0x1001b4598 0x1001b46b4                        # fcsel/fcmp 夹取
# ⑦ usesTXTSpacing 负结果
python3 -c "…re.finditer(b'usesTXTSpacing')…"    # 仅 1 处 0x100a951c1（__swift5_reflstr）
python3 -c "…re.finditer(rb'reader\.[A-Za-z0-9_.]{2,60}')…"  # 61 条，无 TXTSpacing
```

**脚本**：`r302_ism.py`（owner 去重）、`r302_ism2.py`（x0 解析失败版，x0 是入参不可静态解）、`r302_ism3.py`（fixup 反查，无命中）、`r302_ism4.py`（+0x1c/+0x20/+0x24 三元组 vs 调用点双向差集）、`r302_ism5.py`（窗口匹配）、`r302_ism6.py`（未过滤 mi 的反例）、`r302_ism7.py`（mi 过滤 + 匹配，**结论版**）、`r302_final.py`（126 站点终账，单遍扫）、`r302_acc.py`（IsGeneric 统计 + 孤立函数引用扫描）、`r302_thunk.py` / `r302_thunk2.py`（thunk 链）。
**dump 产物**：`r302_ccb88.txt`（0x1001ccb88 全函数 108 行）、`r302_cd6e4.txt`（0x1001cd6e4 起 1066 行，0x1001ccd34 的后半段）。
