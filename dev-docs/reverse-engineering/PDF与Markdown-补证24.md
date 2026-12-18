# PDF 与 Markdown 补证 24：`AppLanguage` 协议一致性与 `0x100337548`/`0x100337c74` 语义（第 218 轮）

> 轮次：218。接 `PDF与Markdown-补证23.md` §3 未证实 5 / 6 / 2。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 `0x100000000`，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信）、`r197_dump2.py` / `r215_lib.py` / `r217_lib.py` / `r172_symref.py` / `r194_typeref.py` / `r213_idx.pkl`。
> 本轮新脚本：`/tmp/txtr/r218_proto.py`、`/tmp/txtr/r218_proto2.py`（`__swift5_proto` 一致性描述符扫描）、`/tmp/txtr/r218_wt.py`（一致性头 + 见证表逐项解码：要求槽 GOT bind 名 + 实现落点）。
> 主攻：(1) `AppLanguage`（描述符 `0x1009d8c1c`）的协议一致性条目与见证表；(2) `0x100337548` / `0x100337c74` 函数体与语义；附带 `0x10004e654` / `0x100034a64` 的边界 + 大小 + callee 抄录。

## 0. 结论速览

1. **【定案 · 闭合 补证23 未证实 5】`AppLanguage` 恰有 5 条协议一致性**，全部在 `__swift5_proto`（`0x100ac33d8`，0x1d40 B = 1872 个 rel32 表项）里，且**表项连续**（`0x100ac36b8 / 36bc / 36c0 / 36c4 / 36c8` 五个 4 B 槽）：
   `Swift.Identifiable` / `Swift.CaseIterable` / `Swift.RawRepresentable` / `Swift.Hashable` / `Swift.Equatable`。
   一致性描述符落点依次为 `0x10097fc6c` / `0x10097fcb0` / `0x10097fce8` / `0x10097fd20` / `0x10097fd60`（各 16 B 头 + 紧随其后的见证表）。
   **没有 `Codable`（无 `Encodable`/`Decodable` 一致性记录）、没有 `Sendable`** ⇒ 更正 补证23 §1.4 的 `CaseIterable, Codable` 写法（见 §5）。
2. **【定案】见证表逐项命名**（§1.3）：`rawValue` getter 与 `id` getter 共用同一个 4 字节蹦床 `0x10019ceb8 → b 0x10018b08c → bl 0x10018a4b0`；`init?(rawValue:) = 0x10018b060 → 0x10019b6bc（_findStringSwitchCaseWithCache + cmp #0x24 夹取）`；`allCases` = `0x10018b0b4 → swift_initStaticObject(0x100b6ab38? 表) ` 返回**静态数组对象 `0x100b6af28`（`+0x10 = 0x24 = 36`，元素区 `+0x20 = 00 01 02 … 23`）**；`==`=`0x10018acdc`、`hashValue`=`0x10018ad60`、`hash(into:)`=`0x10018adc0`、`_rawHashValue(seed:)`=`0x10018ae00`。这 4 个正是 补证23 §1.5 里「13 函数中 4 个未定身份」的成员。
3. **【定案 · 闭合 补证23 未证实 6】`0x100337548`（0x540 B）与 `0x100337c74`（0x304 B）是「语言设置页」的两个视图构建器**：
   - `0x100337548(lang: AppLanguage, store: Bindable<AppLanguageStore>) -> some View` = **语言选项的 `Button` 行**：label 内文是 `0x100337c74` 产出的「`Text(显示名)` + 选中时的 SF Symbol `checkmark`」；`accessibilityIdentifier = "language.option." + lang.rawValue`（串字面量 `0x1009be5f0`，16 B，经 immortal 串 +32 偏置）；`accessibilityLabel = 显示名`；`store.<lang 字段> == lang` 时 `accessibilityAddTraits(.isSelected)`。
   - `0x100337c74(lang: AppLanguage, store: Bindable<AppLanguageStore>) -> 64 B view struct` = **行内容**：`Text(AppLanguage 显示名).foregroundStyle(...)` + 两串 rawValue 相等 ⇒ `Image(systemName: "checkmark")`，否则 `nil`。
   - 上游：`0x10033e384`（0x4c B，metadata-dependent partial-apply 蹦床）在 `0x100337140` 被当函数指针取址，尾调 `0x100337548`；它由 **`0x100336e6c`（0x6dc B）= `List { ForEach(AppLanguage.allCases) … }` + `navigationTitle("Language")` + `navigationBarTitleDisplayMode(.inline)` + `navigationBarHidden(true)` + `scrollContentBackground(...)`** 装配（§2.4）。`0x100337b5c`（0x118 B）把 `0x100337c74` 包进 `_FlexFrameLayout(minHeight: 32, alignment: .center)`。
4. **`0x10004e654` / `0x100034a64` 的 r176 边界、大小、callee 抄录**见 §3（两条都是 SwiftUI 子视图构建函数，callee 面与 补证23 §2.2 一致，此处补齐计数与全部落点）。

## 1. 主攻一：`AppLanguage` 的协议一致性（闭合 补证23 未证实 5）

### 1.1 表结构与方法校正

`__swift5_proto`（`0x100ac33d8`，size `0x1d40`）**不是一致性描述符本体**，而是**一个 4 字节 rel32 表项数组**（1872 项），每项 `target = 表项自身地址 + s32(表项)` 指向 `__TEXT,__const` 里的一致性描述符：

```
100ac36b8: 60 8c fa ff   ; 0x100ac36b8 + (-0x573a0) = 0x10097fc6c
100ac36bc: 44 8c fa ff   ; → 0x10097fcb0
100ac36c0: 28 8c fa ff   ; → 0x10097fce8
100ac36c4: 00 8c fa ff   ; → 0x10097fd20
100ac36c8: c8 8b fa ff   ; → 0x10097fd60
```
一致性描述符 16 B 头（本轮 5 条逐字核对，与 179b/185 的 View 一致性同构）：

| 偏移 | 值（5 条共同形态） | 语义 |
|---|---|---|
| +0x00 | rel32，**低位置 1** | Protocol：低位=1 ⇒ 间接，槽地址 = 字段 + (raw & ~1) → `__DATA_CONST` 里的 GOT 槽（bind 到外部协议描述符 `_$s…Mp`） |
| +0x04 | rel32 低位 0 | TypeRef：直接相对 → `0x1009d8c1c` = `txt_reader.AppLanguage` 名义类型描述符 |
| +0x08 | `0x00000000` | WitnessTable = 0（表体紧随 +0x10） |
| +0x0c | `0x00030000` | flags（本镜像全部一致性同值；179b 读作 bit16 HasResilientWitnesses + bit17 HasGenericWitnessTable） |
| +0x10 | u32 count | 见证表项数，随后 count × **8 B 项** = `[4B 要求 rel（低位 1 间接 → GOT 槽）] [4B 实现 rel（直接，相对该字自身）]` |

**定位手法（可复用）**：全镜像 4 字节对齐扫 `BASE+off+s32(off) == 0x1009d8c1c` 只命中 6 处 —— 5 处是这 5 条描述符的 TypeRef 字段（`0x10097fc70 / 0x10097fcb4 / 0x10097fcec / 0x10097fd24 / 0x10097fd64`），第 6 处 `0x100ac5334` 在 `__swift5_types`（类型注册表项）。⇒ **AppLanguage 在全镜像只有 5 条一致性、1 条类型注册，没有第 6 条**（该扫描与 `TypeRef` 是否间接无关，是穷尽的）。

### 1.2 五条一致性描述符（字节原文 + 协议名）

| # | proto 表项 | 一致性描述符 | +0x00 Protocol raw → 槽 | 槽内 bind 名 | 协议 | +0x10 见证表 | count |
|---|---|---|---|---|---|---|---|
| 1 | 0x100ac36b8 | **0x10097fc6c** | `0x001a5f75` → 0x100b25be0 | `_$ss12IdentifiableMp` | `Swift.Identifiable` | **0x10097fc7c** | 3 |
| 2 | 0x100ac36bc | **0x10097fcb0** | `0x001a5f51` → 0x100b25c00 | `_$ss12CaseIterableMp` | `Swift.CaseIterable` | **0x10097fcc0** | 3 |
| 3 | 0x100ac36c0 | **0x10097fce8** | `0x001a5f39` → 0x100b25c20 | `_$sSYMp` | `Swift.RawRepresentable` | **0x10097fcf8** | 3 |
| 4 | 0x100ac36c4 | **0x10097fd20** | `0x001a5f21` → 0x100b25c40 | `_$sSHMp` | `Swift.Hashable` | **0x10097fd30** | 4 |
| 5 | 0x100ac36c8 | **0x10097fd60** | `0x001a5f09` → 0x100b25c68 | `_$sSQMp` | `Swift.Equatable` | **0x10097fd70** | 1 |

**字节原文（`0x10097fc6c` 起 0x140 B 全段，五条连续性一目了然）**：
```
10097fc60  41 70 70 4c 61 6e 67 75 61 67 65 00   AppLanguage.  (前一区末尾的 cstring)
10097fc6c  75 5f 1a 00 | ac 8f 05 00 | 00 00 00 00 | 00 00 03 00     #1 Identifiable 头
10097fc7c  03 00 00 00 | 69 5f 1a 00 ff 3d 09 00 | 69 5f 1a 00 53 a9 06 00 | 69 5f 1a 00 24 d2 81 ff
10097fcb0  51 5f 1a 00 | 68 8f 05 00 | 00 00 00 00 | 00 00 03 00     #2 CaseIterable 头
10097fcc0  03 00 00 00 | 45 5f 1a 00 cd 3d 09 00 | 45 5f 1a 00 bb 3d 09 00 | 45 5f 1a 00 dc b3 80 ff
10097fce8  39 5f 1a 00 | 30 8f 05 00 | 00 00 00 00 | 00 00 03 00     #3 RawRepresentable 头
10097fcf8  03 00 00 00 | 2d 5f 1a 00 df a8 06 00 | 2d 5f 1a 00 58 b3 80 ff | 2d 5f 1a 00 a8 d1 81 ff
10097fd20  21 5f 1a 00 | f8 8e 05 00 | 00 00 00 00 | 00 00 03 00     #4 Hashable 头
10097fd30  04 00 00 00 | 15 5f 1a 00 65 3d 09 00 | 15 5f 1a 00 20 b0 80 ff | 15 5f 1a 00 78 b0 80 ff | 15 5f 1a 00 b0 b0 80 ff
10097fd60  09 5f 1a 00 | b8 8e 05 00 | 00 00 00 00 | 00 00 03 00     #5 Equatable 头
10097fd70  01 00 00 00 | fd 5e 1a 00 64 af 80 ff
```
（`0x10097fc6c+4 = 0x10097fc70` 起 TypeRef 的 `ac 8f 05 00` = +0x58fac → 0x1009d8c1c ✓；五条的 TypeRef 字分别为 `ac 8f 05 00 / 68 8f 05 00 / 30 8f 05 00 / f8 8e 05 00 / b8 8e 05 00`。）

### 1.3 见证表逐项（要求槽 bind 名 + 实现落点）

**#1 `Identifiable`（conf 0x10097fc6c，wt 0x10097fc7c，count 3）**

| idx | 要求字段 | 要求槽 | 槽内 bind 名（语义） | 实现字段 / raw | 实施落点 |
|---|---|---|---|---|---|
| 0 | 0x10097fc80 | 0x100b25be8 | `_$ss12IdentifiableP2IDAB_SHTn`（关联类型 ID 的 `Hashable` 约束） | 0x10097fc84 / `0x93dff` | 0x100a13a83（`__swift5_typeref` 区，约束/记录） |
| 1 | 0x10097fc88 | 0x100b25bf0 | `_$s2IDs12IdentifiablePTl`（关联类型 `ID` 描述符） | 0x10097fc8c / `0x6a953` | 0x1009ea5df（类型记录，见 §4 U2） |
| 2 | 0x10097fc90 | 0x100b25bf8 | `_$ss12IdentifiableP2id2IDQzvgTq`（`id` getter） | 0x10097fc94 / `0xff81d224` | **0x10019ceb8** = `b 0x10018b08c` |

**#2 `CaseIterable`（conf 0x10097fcb0，wt 0x10097fcc0，count 3）**

| idx | 要求字段 | 要求槽 | bind 名 | 实现字段 / raw | 落点 |
|---|---|---|---|---|---|
| 0 | 0x10097fcc4 | 0x100b25c08 | `_$ss12CaseIterableP8AllCasesAB_SlTn`（`AllCases: Collection`） | 0x10097fcc8 / `0x93dcd` | 0x100a13a95（记录） |
| 1 | 0x10097fccc | 0x100b25c10 | `_$s8AllCasess12CaseIterablePTl`（关联类型 `AllCases`） | 0x10097fcd0 / `0x93dbb` | 0x100a13a8b（记录） |
| 2 | 0x10097fcd4 | 0x100b25c18 | `_$ss12CaseIterableP8allCases03AllD0QzvgZTq`（静态 `allCases` getter） | 0x10097fcd8 / `0xff80b3dc` | **0x10018b0b4** |

`0x10018b0b4`（0x28 B）：
```
10018b0c0  mov  x19, x8
10018b0c4  adrp x0,0x100b72000 ; add x0,#0xb70   → 0x100b72b70（缓存槽）
10018b0cc  adrp x1,0x10097f000 ; add x1,#0xe18   → 0x10097fe18（holder）
10018b0d4  bl   0x1000260c8                     ; 元数据（[AppLanguage] 的静态数组类型）
10018b0d8  adrp x1,0x100b6a000 ; add x1,#0xf28   → 0x100b6af28（静态对象地址）
10018b0e0  bl   0x100976fac                     ; swift_initStaticObject
10018b0e4  str  x0,[x19]                        ; 写入 sret（+0x00）
```
⇒ **`allCases` 直接返回编译器生成的静态数组对象 `0x100b6af28`**。该对象字节：
```
100b6af28  00×16                ; +0x00 元数据/保留位（chained fixup 槽）
100b6af38  24 00 00 00 00 00 00 00   ; +0x10 count = 0x24 = 36  ★
100b6af40  48 00 00 00 00 00 00 00   ; +0x18 = 0x48 = 72（capacity/容量相关）
100b6af48  00 01 02 03 ... 1f         ; +0x20 元素区 = 0x00..0x1f（32 B）
100b6af68  20 21 22 23               ; 余下 4 B = 0x20..0x23（凑满 36 个 1 B 枚举值）
```
⇒ **`allCases` 就是 `[0,1,2,…,35]` 顺序的静态数组，36 个元素，值 = case 序号**；与 补证23 §1.2 的 FD 记录顺序 / §1.3 跳表索引三方再次对齐（第三重独立证据）。

**#3 `RawRepresentable`（conf 0x10097fce8，wt 0x10097fcf8，count 3）**

| idx | 要求字段 | 要求槽 | bind 名 | 实现字段 / raw | 落点 |
|---|---|---|---|---|---|
| 0 | 0x10097fcfc | 0x100b25c28 | `_$s8RawValueSYTl`（关联类型 `RawValue`） | 0x10097fd00 / `0x6a8df` | 0x1009ea5df（与 `ID` 同一记录 ⇒ `RawValue == ID`） |
| 1 | 0x10097fd04 | 0x100b25c30 | `_$sSY8rawValuexSg03RawB0Qz_tcfCTq`（`init?(rawValue:)`） | 0x10097fd08 / `0xff80b358` | **0x10018b060** |
| 2 | 0x10097fd0c | 0x100b25c38 | `_$sSY8rawValue03RawB0QzvgTq`（`rawValue` getter） | 0x10097fd10 / `0xff81d1a8` | **0x10019ceb8**（与 `id` 同一蹦床） |

`0x10018b060`（0x28 B）逐条：
```
10018b06c  mov x19, x8          ; sret（Optional tag 字节）
10018b070  ldp x8, x1, [x0]     ; x8 = String bits, x1 = countAndFlags
10018b074  mov x0, x8
10018b078  bl  0x10019b6bc      ; String -> Int（找不到返回 36）
10018b07c  strb w0, [x19]       ; .some(Bool) 的 tag 字节：0 = found, 1 = nil
```
`0x10019b6bc`（0x68 B）逐条：
```
10019b6d0..10019b6e0  bl 0x1000260c8 (x0=0x100b72f40 缓存槽, x1=0x10097b460 holder)
10019b6e4..10019b6ec  swift_initStaticObject(x1=0x100b6ab38)   ; 36 个 rawValue 的 StaticString 表
10019b6f0..10019b6fc  x3=0x100b6aeb8（缓存）; x1=字符串bits ; x2=countAndFlags
10019b700  bl 0x100975ef0      ; _$ss30_findStringSwitchCaseWithCache5cases6string5cacheSiSays06StaticB0VG_SSs07_OpaquebcF0VztF
10019b704  mov x20, x0
10019b708  bl 0x100976d00      ; swift_bridgeObjectRelease(输入串)
10019b710  cmp x20, #0x24      ; ★ 36
10019b714  mov w8, #0x24
10019b718  csel x0, x20, x8, lo ; 结果 < 36 用命中下标，否则夹到 36（= 未命中）
```
⇒ `init?(rawValue:)` 是**编译器生成的字符串 switch**（`_findStringSwitchCaseWithCache` + 36 项表 + 结果夹到 0x24），**再次确认 case 数 = 0x24 = 36**（第四重证据）。

**#4 `Hashable`（conf 0x10097fd20，wt 0x10097fd30，count 4）**

| idx | 要求字段 | 要求槽 | bind 名 | 实现字段 / raw | 落点（`__text` 函数起点一致） |
|---|---|---|---|---|---|
| 0 | 0x10097fd34 | 0x100b25c48 | `_$sSHSQTb`（继承 `Equatable`） | 0x10097fd38 / `0x93d65` | 0x100a13a9d（`Equatable` 一致性记录） |
| 1 | 0x10097fd3c | 0x100b25c50 | `_$sSH9hashValueSivgTq`（`hashValue`） | 0x10097fd40 / `0xff80b020` | **0x10018ad60** |
| 2 | 0x10097fd44 | 0x100b25c58 | `_$sSH4hash4intoys6HasherVz_tFTq`（`hash(into:)`） | 0x10097fd48 / `0xff80b078` | **0x10018adc0** |
| 3 | 0x10097fd4c | 0x100b25c60 | `_$sSH13_rawHashValue4seedS2i_tFTq`（`_rawHashValue(seed:)`） | 0x10097fd50 / `0xff80b0b0` | **0x10018ae00** |

（这三个函数正是 补证23 §1.5 表里「0x10018ad60 / 0x10018adc0 / 0x10018ae00 各 1 处 bl 0x10018a4b0」的宿主 —— 现在有了名字。）

**#5 `Equatable`（conf 0x10097fd60，wt 0x10097fd70，count 1）**

| idx | 要求字段 | 要求槽 | bind 名 | 实现字段 / raw | 落点 |
|---|---|---|---|---|---|
| 0 | 0x10097fd74 | 0x100b25c70 | `_$sSQ2eeoiySbx_xtFZTq`（`==(lhs:rhs:)`） | 0x10097fd78 / `0xff80af64` | **0x10018acdc** |

`0x10018acdc`（0x78 B）= 派生的 `==`（与 补证23 §1.5 里「0x10018acdc 有 2 处 bl 0x10018a4b0」吻合）：
```
10018acec  ldrb w0,[x0]        ; lhs tag
10018acf0  ldrb w20,[x1]       ; rhs tag
10018acf4  bl   0x10018a4b0    ; lhs.rawValue → (x21, x19)
10018ad00  mov  x0, x20
10018ad04  bl   0x10018a4b0    ; rhs.rawValue → (x0, x1)
10018ad0c  cmp  x21, x0
10018ad10  ccmp x19, x1, #0x0, eq     ; 双字快路相等判定
10018ad14  b.eq 0x10018ad38    ; → w21 = 1
10018ad18..10018ad2c  _stringCompareWithSmolCheck(...)   ; 慢路
10018ad38  mov  w21, #0x1
10018ad3c..10018ad48  swift_bridgeObjectRelease ×2
10018ad4c  and  w0, w21, #0x1
```
`0x10018b08c`（0x28 B，`0x10019ceb8` 的目标）= `rawValue`/`id` 的**协议见证蹦床**（swiftself 在 x20、sret 在 x8/x19）：
```
10018b098  mov  x19, x8
10018b09c  ldrb w0, [x20]      ; ★ swiftself 取 tag（与 0x10018a4b0 的 x0 约定一致）
10018b0a0  bl   0x10018a4b0    ; 真 getter
10018b0a4  stp  x0, x1, [x19]  ; 写回 String
```
`0x10019ceb8` 本体只有 1 条指令：`b 0x10018b08c`（4 B，两条一致性共用 ⇒ `AppLanguage.id` 与 `rawValue` 返回同一串，未单独实现 `id`）。

### 1.4 Swift 级定义（更正 补证23 §1.4 的协议列表）

```swift
public enum AppLanguage: String, CaseIterable, Hashable, Identifiable {   // Codable 不存在（见 §5 更正 1）
    case system = "system"
    …（36 条 rawValue 见 补证23 §1.3 表，未变）
    // Identifiable 的 id 见证 = rawValue getter 本身（0x10019ceb8 → 0x10018b08c → 0x10018a4b0）
    public var id: String { rawValue }      // 编译器未单独生成实现，见证槽与 rawValue 共用
}
```
约束（字节实证）：
- `Hashable` 隐含 `Equatable`，但两者在 `__swift5_proto` 里是**两条独立一致性**（0x10097fd20 / 0x10097fd60），且 `Hashable` 见证表 idx0 用「继承要求槽 `_$sSHSQTb`」指向 Equatable 一致性记录 `0x100a13a9d` —— 这是 Swift 标准布局。
- `Identifiable` 的 `ID` 与 `RawRepresentable` 的 `RawValue` 指向**同一条类型记录 `0x1009ea5df`** ⇒ `typealias ID = String`、`RawValue = String`，与 `enum AppLanguage: String` 自洽。
- `CaseIterable.AllCases = [AppLanguage]`（静态对象 0x100b6af28，36 项 = `0…35`）。

