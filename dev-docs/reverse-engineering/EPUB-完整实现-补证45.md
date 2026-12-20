# EPUB 完整实现 · 补证45（第 395 轮）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证，只做点名的 4 条。本轮是 39–45 系列闭合册：第 4 条给出 EPUB 阅读域结构布局总表。

## 方法

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，__TEXT vmaddr 0x100000000，vaddr→fileoff = vaddr-0x100000000）
- 全量反汇编：`/tmp/txtr/full.asm`（ret 已回补 0xd65f03c0，地址列冒号后带空格，上界 0x100977344）
- 函数边界：只采信 `/tmp/txtr/r176_fstarts.json`
- 新脚本（前缀 `r395c_`）：`r395c_types.py`（`__swift5_types` 1110 条描述符全量枚举 + mi=0 静态 FOV 直读 + 字段流解码）、`r395c_url.py`（mi=1 completer 压栈槽直读 / 24B TypeLayout 记录直读 / mi=0 FOV 打印）、`r395c_gotcall.py`（full.asm 里 adrp+ldr 取 GOT 槽的站点扫描）、`r395c_fovanchor.py`（desc→accessor→`bl` 站点 → `ldrsw [x0,#imm]` 字段下标）
- 复用未改：`r387c_fov.py`（emulate/resolve_slot/static_vwt/fields_of，本轮作库 import）、`r358_binds.json`、`r171_fixups.pkl`、`r368_stubmap.json`
- 规则：**vaddr→fileoff 用 Python 计算**；非泛型 struct FOV 基址 = `md+0x10`、每项 4 B（`/tmp/irgen_dl` StructMetadataVisitor.h:48-70）；VWT `+0x40 size / +0x48 stride / +0x50 flags`，align = (flags & 0xff) + 1；mi=0 静态 metadata/VWT 直读，mi=1 走 completer 压栈槽仿真
- 源码副本：`/tmp/irgen_dl/`（`MetadataRequest.cpp:3658-3730` 本轮新增引用）、`/tmp/rt_dl/`

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | 裁定 `Foundation.URL` 尺寸 8 vs 16 | **未证实（结构性不可证）**：`__swift5_types` 1110 条里含 `URL` 字段的 struct 共 17 个**全部 mi=1**，mi=0 样本 **0 例**（点名的「≥5 例静态 FOV」不存在）；全部 completer 对 URL 字段压的都是运行期 `md[-8]+0x40`，且 URL 值一律 `x8` sret 间接返回 ⇒ 编译期不知道 URL 尺寸 ⇒ 本二进制不含 URL 的尺寸证据。两旧说法（补证43「16 B」/ `r387c EXT_SIZE` 「8 B」）**均属源码知识，无二进制依据**，本报告不定其一；仅给出界 `8 ≤ 或 16 ≤ sizeof(URL) ≤ 40`（存在容器 `0x10099c360`）。**不影响** `AnyURL`(41/48)、`Locator`、两宿主 FOV | §2.1 |
| 2 | `Foundation.Date` / `Foundation.UUID` / `SwiftUI.Color` 的 size/align | **Color 闭合：size 8 / align 8**（3 个 mi=0 静态 FOV 样本，见 §2.2.1）；**Date 未证实**（静态 FOV 在 Date 字段处截断为 0 ⇒ resilient；`Stamp` 静态 FOV `[0,8,0,0]` 是直接证据）；**UUID 未证实**（同法：`EPUBNoteRequest` 静态 FOV `[0,0,0,0]`，截断于 field0 `id: UUID`） | §2.2 |
| 3 | `EPUBSelectionContext` / `EPUBTextAnchor` / `EPUBNoteRequest` 布局复核 | **前两者闭合（纯静态）**：`EPUBSelectionContext` size 48 / stride 48 / align 8 / FOV `[0x00,0x10,0x20]`（3 个 16 B 闭包）；`EPUBTextAnchor` size 48 / stride 48 / align 8 / FOV `[0x00,0x08,0x10,0x18,0x20]`。`EPUBNoteRequest` **强推断（mi=1，completer 仿真）**：completer `0x1000a18f4` 压 `[UUID(运行期), String, String, 厚闭包]` ⇒ FOV `[0x00,0x10,0x20,0x30]`、size 0x40（UUID=16 假设下）；55 处 bl / 13 处带 FOV 下标的锚点 | §2.3 |
| 4 | EPUB 阅读域结构布局总表（39–45 轮闭合产物） | **已出表**（21 类，含 size/stride/align/FOV/来源/出处；缺数据的标未证实） | §2.4 |

---

## 二、逐条证据

### 2.1 条目 1：`Foundation.URL` 尺寸 8 vs 16 —— 未证实（结构性不可证）

#### 2.1.1 全量扫描：`__swift5_types` 里含 URL 字段的 struct 全为 mi=1（mi=0 = 0 例）

`r395c_types.py stats`（`__TEXT,__swift5_types` = 0x100ac5118 / size 0x1158 ⇒ 1110 个 rel32 条目，逐条 `t = entry + s32(entry)`）：

```
__swift5_types 条目 1110
  kind=class  mi=0 324 / mi=1 70 / mi=2 8
  kind=enum   mi=0 198 / mi=1 22 / mi=2 7
  kind=struct mi=0 312 / mi=1 125 / mi=2 44
```

`r395c_types.py findurl '_$s10Foundation3URLVMn'`（GOT 槽 `0x100b19458` = bind `_$s10Foundation3URLVMn`，`r358_binds.json`）命中 21 条字段记录、分布在 **17 个 struct**，**mi 全部 = 1**：

| desc | 名字 | 命中字段 | mi |
|---|---|---|---|
| 0x1009d742c | Entry | [3] `directURL`（`Say<URL>_…tG`） | 1 |
| 0x1009d7bf0 | LocalPublicationView | [0] `url`、[1] `root` | 1 |
| 0x1009d7c58 | ContinuousEPUBView | [1] `url` | 1 |
| 0x1009d7d74 | EbookReaderView | [14] `_source…_state` = `State<URL>` | 1 |
| 0x1009d7de8 | EPUBMarksLibraryView | [1] `url` | 1 |
| 0x1009d7e5c | EbookPreviewView | [3] `_source…_state` = `State<URL>` | 1 |
| 0x1009d7eac | EPUBSavedMarksDestination | [5] `State<URL>` | 1 |
| 0x1009d8290 | PagedEPUBView | [1] `url` | 1 |
| 0x1009d859c | EbookTextSearchView | [0] `url` | 1 |
| 0x1009d96c4 | Entry | [0] `url` | 1 |
| 0x1009d9c2c | BookShareFile | [0] `url` | 1 |
| 0x1009d9e58 | BookShareRequest | [1] `url`（+ `…ID`） | 1 |
| 0x1009e0c6c | FileURL | [0] `url` | 1 |
| 0x1009e0c94 | HTTPURL | [0] `url` | 1 |
| 0x1009e0cbc | UnknownAbsoluteURL | [0] `url` | 1 |
| 0x1009e0d0c | RelativeURL | [0] `url` | 1 |
| 0x1009e7264 | ProcessedFilePath | [0] `url` | 1 |

同法扫描 `3URLV` 字面（防止 `Optional<URL>` 等 OR 型流漏网）：**312 个 mi=0 struct 中无一条流引用 URL**（`r395c_types.py` 内联扫描，输出 0 行）。
⇒ 点名要求的「≥5 例 mi=0 静态 FOV + 相邻字段偏移差」在本二进制**不存在**，此路证不出 8/16。

#### 2.1.2 completer 路径：URL 字段一律走运行期 VWT（不是 24 B 静态记录）

`r395c_url.py slots` 对 6 个 URL 宿主：

```
RelativeURL(0x1009e0d0c)  completer 0x1005b7590  numFields=1
   trace 0x1005b75a8 bl extMa _$s10Foundation3URLVMa
   trace 0x1005b75d4 bl swift_initStructMetadata  numFields=1 fieldTypes=sp+0x8
   slot0 = vwt40(md extMa _$s10Foundation3URLVMa)      ← 无 24B 记录
FileURL(0x1009e0c6c)      completer 0x1005b25b4  slot0 = vwt40(md URL)；slot1/2 = 24B@0x10099c018 {size 16,flags 0x10007}（String）、slot3 = 24B@0x10099c030 {size 16,flags 0x2210007,xi 0x7ffffffe}（Optional<String>）
HTTPURL(0x1009e0c94)      completer 0x1005b30b8  slot0 = vwt40(md URL)；slot1 = 24B@0x10099c140（String）
UnknownAbsoluteURL(0x1009e0cbc) completer 0x1005b358c slot0 = vwt40(md URL)；slot1 = 24B@0x10099c178、slot2 = 24B@0x10099c190（Optional<String>）
BookShareFile(0x1009d9c2c) completer 0x10024c8a0 slot0 = vwt40(md URL)；slot1 = 24B@0x1009842d8（String）
```

`vwt40(md …)` 的机器码形态（在 Book 的 completer 里逐字节可见，`0x1001bf448` 是 `bl 0x1001bbd70`＝SwiftUI.Color Ma，同形）：

```
1001bf454: ldur x8, [x0, #-0x8]      ; x0 = 类型 metadata → VWT 指针
1001bf458: add  x8, x8, #0x40        ; → VWT + 0x40 = size/stride 字段
```

判据（`/tmp/irgen_dl/MetadataRequest.cpp:3706-3730`，`EmitTypeLayoutRef::visitType` 逐字）：

```cpp
if (IGF.IGM.IsWellKnownBuiltinOrStructralType(t)) return emitFromValueWitnessTable(t);
if (SILType singletonFieldTy = getSingletonAggregateFieldType(…)) return visit(singletonFieldTy…);
if (auto fixed = dyn_cast<FixedTypeInfo>(&ti)) return IGF.IGM.emitFixedTypeLayout(t, *fixed);
return emitFromTypeMetadata(t, request);        // ← == md[-8]+0x40
```

⇒ 只有 `getTypeInfo()` **不是 FixedTypeInfo** 时才走 `md[-8]+0x40`。URL（以及 Date / UUID / SwiftUI.Color）在本 SDK 里对客户端模块是 **resilient（无固定布局）**，因此：不存在 24 B 静态 TypeLayout 记录、也不存在静态 FOV。

#### 2.1.3 调用约定旁证：URL 返回值全部走 `x8` sret（编译期不知道尺寸）

`r395c_gotcall.py 0x100b19450`（URL **Ma**）64 处调用点；`0x100b19458`（URL **Mn**）**0 处**（`__text` 从不直接碰 URL 的 metadata 数据）。

URL 函数调用走 stub，例：`0x100972350` = `br x16; adrp x16,0x100b19000; ldr x16,[x16,#0x340]; br x16`（`r368_stubmap.json` = `_$s10Foundation3URLV08absoluteB0ACvg`）。其调用点：

```
1005b29d8: mov  x8, x22          ; x8 = sret 目的缓冲（Swift arm64 间接返回寄存器）
1005b29dc: bl   0x100972350      ; URL.absoluteURL  → 结果写进 [x22]，不是 x0
1005b29e0: mov  x0, #0x0
1005b29e4: bl   0x1009724e8      ; _$s10Foundation3URLVMa（元数据访问器，运行期取 md）
1005b29e8: mov  x1, x0
1005b29ec: ldur x8, [x0, #-0x8]  ; md[-8] = VWT
1005b29f0: ldr  x8, [x8, #0x8]   ; VWT+0x08 = destroy
1005b29f4: mov  x0, x20
1005b29f8: blr  x8               ; destroy(x20, md)
```

同形 sret 站点：`0x1004ae3a8/0x1004ae3b0`、`0x10049e744/0x10049e74c`、`0x1005b47fc` 后的 `0x1005b5888`、`0x1005b5a48`、`0x1005b6ac8`。
⇒ URL 值**不能**用寄存器返回（尺寸编译期未知）⇒ URL 的 size 在本二进制里根本不以常量形式出现。「16 vs 8」在此不可判。

#### 2.1.4 结论与影响面

- 裁定：**未证实（结构性不可证）**。补证44 §四-1 保持未证实；同时更正「两条说法之一必错」的表述——**两者都没有二进制依据**（详见 §三-2）。
- 影响面（与补证44 §2.1 一致）：`AnyURL` payloadSize = max(存在容器 40, sizeof(RelativeURL)=max(8,16)=16) = 40 ⇒ `AnyURL` size 41 / stride 48、`Locator` size 0xd8 / FOV `[0x00,0x30,0x58,0x68,0xa8]`、`ImageContentElement` 0x1a8 / `SVGContentElement` 0x100 **全部不受影响**。
- 唯一可给的界：`sizeof(URL) ≤ 40`（存在容器 0x10099c360 = `0x28/0x28` flags `0x00030007` xi `0x7fffffff`），且 ≥ 8（URL 至少持一个 NSURL 引用）。

### 2.2 条目 2：`Date` / `UUID` / `SwiftUI.Color` 的 size/align

#### 2.2.1 `SwiftUI.Color` = **size 8 / align 8（闭合，3 个 mi=0 静态样本）**

| # | desc / 名字 | 静态 md / VWT | size / stride / align | FOV | 相邻字段算 Color |
|---|---|---|---|---|---|
| 1 | 0x1009d8cbc `AdaptivePageWidth` | md 0x100b26080 / VWT 0x100b26018 | 16 / 16 / 8（flags 0x10007） | `[0x00,0x08]` | `maximum: CGFloat`@0x00（8 B）→ `background: Color`@0x08，总 size 16 ⇒ **Color = 8** |
| 2 | 0x1009dbba4 `ReaderScrollRestoreHint` | md 0x100b306e0 / VWT 0x100b30678 | 24 / 24 / 8（flags 0x10007） | `[0x00,0x08]` | `background: Color`@0x00 → `_showsHint: State<Bool>`@0x08（State<Bool>=16，`State<T>`=sizeof(T)+8）⇒ **Color = 0x08-0x00 = 8** |
| 3 | 0x1009dbc6c `ReaderBlockText` | md 0x100b309e8 / VWT 0x100b30980 | 336 / 336 / 8（flags 0x2030007） | `[0x00,0x10,0x18,0xe0,0xe8,0xf0,0xf8,0x108,0x110,0x118,0x120,0x130,0x140]` | `width: CGFloat`@0xe0 → `textColor: Color`@0xe8 → `isSelectable: Bool`@0xf0 ⇒ **Color = 0xf0-0xe8 = 8** |

三次独立样本同值，且 `#3` 的后继字段紧邻 0xf0 ⇒ align 只能 ≤ 8，结合 size 8 且 SwiftUI.Color 是引用持有型（POD=false，flags 的 0x00010007/0x02030007 均置非 POD 位）⇒ **align = 8**。
`minimum difference = 8`（三样本一致）。

注（张力说明，非反证）：Book 的 completer `0x1001bf448` 对 Color 仍用 `md[-8]+0x40`（§2.1.2 判据），说明 IRGen 在「TypeLayout 引用」上走运行期分支；但 mi=0 静态 FOV 是编译期已落盘的常量，**直接给出宽度 8**，两者不冲突（运行期 VWT+0x40 也会给 8）。为何 Color 走 md 分支：待验证（见 §四-1）。

#### 2.2.2 `Foundation.Date`：**未证实**，且证明「二进制内无色可读」

- 无 mi=0 直接样本：312 个 mi=0 struct 中引用 Date 的只有 3 处，全是容器/闭包（`DailyMonthStatsView.secondsByDay: [Date:Int]`、`_selectedDate: Binding<Date>`、`ReaderActivityObserver.onActivity: (Date)->()`）⇒ 不产生 Date 的直接字段偏移。
- mi=1 样本 `Stamp`（desc 0x1009d7454，4 字段，completer 0x100027d08）的**静态 metadata 0x100b6d318**（VWT size=0/stride=0/flags=0x400000 Incomplete，mi=1 占位）里的 FOV 向量是：

```
FOV@0x100b6d328 = [0x0, 0x8, 0x0, 0x0]
 0 size     UInt64          @0x00
 1 inode    UInt64          @0x08
 2 modified Foundation.Date @0x00  ← 截断起点
 3 type     FileAttributeType @0x00
```

**静态 FOV 恰好在 field2（`modified: Date`）处归零** ⇒ 编译器不知道 Date 的尺寸（resilient）⇒ 不存在能给出 Date 宽度的静态常量。completer 侧：`r395c_url.py slots 0x1009d7454`

```
slot0 = vwt40(GOT 0x100b1c538 = _$sBi64_WV / Builtin.Int64)  size 8
slot1 = vwt40(0x100b1c538 = Builtin.Int64)                   size 8
slot2 = vwt40(md _$s10Foundation4DateVMa)   ← 运行期
slot3 = 24B@0x1009793c8 {size 8, stride 8, flags 0x10007, xi 0x7fffffff}  ← FileAttributeType
```
（sysm 交叉：`Book` 槽 6/7 同样是 Date 的 md 路径。）

⇒ **判：Date 在二进制内不可判**；若必须落地实现，只能引用外部（Foundation 源码 `Date._time: TimeInterval(Double)` ⇒ 8 B / align 8）——标未证实。可用界：`8 ≤ sizeof(Date) ≤ 8?` 无法证明；仅可由「Date 是最内层字段且 Stamp 后继 type 字段存在」给出 `sizeof(Date) ≤ size(Stamp)`。

#### 2.2.3 `Foundation.UUID`：**未证实**（同法）

- 无 mi=0 直接样本（UUID 只以 `Set<UUID>` / `[UUID:Int]` / 闭包参数出现）。
- mi=1 样本 `EPUBNoteRequest`（desc 0x1009d7d0c）的静态 metadata 0x100b6e618（VWT size 0/stride 0/flags 0x400000）静态 FOV = **`[0x0,0x0,0x0,0x0]`**，**截断起点 = field0 `id: UUID`** ⇒ UUID resilient。
- `Book`（desc 0x1009d8f2c，27 字段）completer 0x1001bf3c4 slot0 = `vwt40(md _$s10Foundation4UUIDVMa)`（运行期），slot1/2/3 = 24B@0x100980aa8 `{size 16, stride 16, flags 0x10007, xi 0x7fffffff}`（String 族字段），slot 4.. = 其它。
  ⇒ 与补证44 的「Book id UUID@0 / title@0x10」只在本报告 §2.3 的 EPUBNoteRequest 里间接用到（UUID 宽度不影响 HashSet/Dict 的 8 B 引用字段）。
- 判：**未证实**；外部依据 `uuid_t = (UInt8×16)` ⇒ size 16 / align 1（有争议：若按 8 字对齐则 align 8），二进制内不可判。

### 2.3 条目 3：`EPUBSelectionContext` / `EPUBTextAnchor` / `EPUBNoteRequest` 布局复核

#### 2.3.1 `EPUBSelectionContext`（desc 0x1009d7bcc）—— 闭合（纯静态）

```
desc 0x1009d7bcc kind=17 struct mi=0  NumFields=3  FOVOff=2  AccessFunction(desc+0xc)=0x100087d3c
静态 md = 0x100b1f7e8   VWT = 0x100b1f780  size=48  stride=48  flags=0x00030007(align 8)
FOV@0x100b1f7f8 = [0x00, 0x10, 0x20]
 0 onSearch    ySSc                              (String)->()   16 B @0x00
 1 onNote      y<SR1 0x1009d7d0c EPUBNoteRequest>c (EPUBNoteRequest)->() 16 B @0x10
 2 onSelection ySbc                              (Bool)->()     16 B @0x20
```
自检：0x00+16=0x10、0x10+16=0x20、0x20+16=0x30=48 ✓（3 个厚闭包各 16 B）。
代码锚点：
- `0x100087d3c: adrp x0,0x100b1f000; add x0,x0,#0x7e8; mov x1,#0; ret`——元数据访问器直返 md 0x100b1f7e8（`FOVOff=2` ⇒ FOV 起 md+0x10，与表一致）。
- `0x10008ba98: add x1, x1, #0x7e8` + `bl 0x100087b48`（=0x100087b48 是 copy/init 辅助，x1=md 传入）——md 作为 VWT/metadata 实参的第 2 处引用。
- 闭合度：desc / md / VWT / size / stride / align / FOV / 字段类型 全部来自静态数据，无需 completer。

#### 2.3.2 `EPUBTextAnchor`（desc 0x1009d7bb0）—— 闭合（纯静态）

```
desc 0x1009d7bb0 kind=17 struct mi=0  NumFields=5  FOVOff=2  Accessor=0x100087b38
静态 md = 0x100b1f758   VWT = 0x100b1f6f0  size=48  stride=48  flags=0x02030007(align 8)
FOV@0x100b1f768 = [0x00, 0x08, 0x10, 0x18, 0x20]
 0 startPath  [Int]   (SaySiG)  8 B @0x00
 1 startOffset Int    (Si)      4 B @0x08
 2 endPath    [Int]   (SaySiG)  8 B @0x10
 3 endOffset  Int     (Si)      4 B @0x18
 4 text       String  (SS)     16 B @0x20   → 0x20+0x10 = 0x30 = 48 ✓
```
代码锚点（`add …, #0x758` 即 md 0x100b1f758 的 4 处引用 + accessor）：
- `0x100087b38: adrp x0,0x100b1f000; add x0,x0,#0x758; mov x1,#0; ret`（accessor 直返 md）
- `0x100083778 → 0x10008377c: add x3,x3,#0x758`（随后 `sub x0,x29,#0x70 / sub x1,x29,#0x71 / mov x2,x19`，是 hash/== 类运算是把 md 作 x3）
- `0x100083ac4 → 0x100083ac8: add x0,x0,#0x758`；`0x10009ebd4 → 0x10009ebd8: add x0,x0,#0x758`
- `0x1000a07f8 → 0x1000a07fc: add x1,x1,#0x758` + `bl 0x100976f64`（`swift_getWitnessTable`）→ 结果 `stlr` 到 0x100b6e4b0（Readium 侧 conformance 缓存）
- `0x1000a1b34 → 0x1000a1b38: add x1,x1,#0x758` + `bl 0x100976f64` → `stlr` 0x100b6e710
- `0x100117dd8 → 0x100117ddc: add x1,x1,#0x758`（+ `add x0,x19,#0x30`，随后 `bl 0x100971e1c`）

#### 2.3.3 `EPUBNoteRequest`（desc 0x1009d7d0c）—— 强推断（mi=1，completer 仿真）

```
desc 0x1009d7d0c kind=17 struct mi=1  NumFields=4  FOVOff=2  Accessor=0x1000a08e8  completer=0x1000a18f4
静态 md = 0x100b6e618  VWT size=0 stride=0 flags=0x400000(Incomplete)  FOV=[0,0,0,0]
completer 0x1000a18f4 压栈 n=4（fieldTypes=sp+0x0）：
  slot0 = vwt40(md _$s10Foundation4UUIDVMa)      运行期 VWT+0x40（§2.1.2 判据）
  slot1 = 24B@0x10097aed8 {size 16,stride 16,flags 0x10007,xi 0x7fffffff}   String
  slot2 = 24B@0x10097aed8（同记录，共享）                                   String
  slot3 = vwt40(GOT 0x100b1d968 = _$syycWV)  → 16 B 厚闭包 (String) throws -> ()
字段（FieldDescriptor）：
 0 id    UUID
 1 text  String
 2 note  String
 3 save  ySSKc  = (String) throws -> ()
```
布局（performBasicLayout：`size = roundUp(size, align_i); FOV[i]=size; size+=size_i`）：
`0x00 UUID(16) → 0x10 text(16) → 0x20 note(16) → 0x30 save(16) → size 0x40=64, stride 64, align 8`（UUID 取 16 时；UUID 取 8 时为 `[0x00,0x08,0x18,0x28]` size 0x38）。**取 16**（与 §2.2.3 的外部依据一致）。
代码锚点（`r395c_fovanchor.py 0x1009d7d0c`：**55 处** `bl 0x1000a08e8`，其中紧随出现 `ldrsw [x0,#…]` 的 **13 处**——FOV[1] `#0x14` ×9、FOV[2] `#0x18` ×3、FOV[3] `#0x1c` ×1；其余站点直接用 md 做 VWT/派发）：`0x100083db4`（`ldrsw x8,[x0,#0x14]`=FOV[1]，随后 `ldp x9,x22,[x8]` = 16 B ⇒ **text: String**）、`0x100083ffc`（`ldrsw x8,[x0,#0x1c]`=FOV[3]，`ldp x28,x24,[x8]` 16 B ⇒ **save: 闭包**）、`0x100090190`（FOV[1]）、`0x1000b80c4/0x1000b8224/0x1000b8318/0x1000b8468/0x1000b8738`（FOV[1]，其中 `0x1000b8620: ldr q0,[x20,x8]; str q0,[x19,x8]` 16 B 拷贝）、`0x1000b8898/0x1000b8960`（同函数内 FOV 相关）。

### 2.4 条目 4：EPUB 阅读域结构布局总表（39–45 轮闭合产物）

来源列：`静态` = mi=0 desc+md+VWT 直读（本报告 `r395c_url.py fov` / `r394c_vwt.py`）；`completer` = mi=1 completer 压栈槽仿真（`r387c_fov.py`/`r395c_url.py slots`）；`锚点` = 代码现场 `ldrsw [md,#0x10+4i]` 与拷贝宽度。

| 类型（desc） | size | stride | align | FOV | FOV 来源 | 锚点 | 出处 |
|---|---|---|---|---|---|---|---|
| `ReaderCatalogList` 0x1009db9e4 | 未证实 | 未证实 | — | 未证实 | mi=0 但未找到静态 md/VWT | 0 | 本报告（§四-2） |
| `EbookPublication` 0x1009d7320 | 144(0x90) | 144 | 8 | `[0x00,0x10,0x20,0x28,0x29,0x30,0x40,0x50,0x58,0x68,0x78,0x88]` | 静态（md 0x100b1e6a8 / VWT 0x100b1e640） | 本轮直读 | 本报告 §2.4 |
| `EbookSection` 0x1009d7658 | 32 | 32 | 8 | `[0x00,0x10]` | 静态（md 0x100b1eee8 / VWT 0x100b1ee80） | 本轮直读 | 本报告 §2.4 |
| `EbookNavigationItem` 0x1009d763c | 56 | 56 | 8 | `[0x00,0x10,0x20,0x30]` | 静态（md 0x100b1ee60 / VWT 0x100b1edf8） | 本轮直读 | 本报告 §2.4 |
| `EPUBPrintSource` 0x1009d7620 | 80 | 80 | 8 | `[0x00,0x10,0x18,0x20,0x28,0x30,0x40,0x48]` | 静态（md 0x100b1edc8 / VWT 0x100b1ed60） | 本轮直读 | 本报告 §2.4 |
| `EbookLocation` 0x1009d737c | 65 | 72 | 8 | `[0x00,0x08,0x10,0x20,0x30]` | 静态（md 0x100b1e7f8 / VWT 0x100b1e790） | 与本报告一致 | 任务书 + 本报告 |
| `EbookReadingState` 0x1009d7728 | 96(0x60) | 96 | 8 | `[0x00,0x10,0x58]` | 静态（md 0x100b1f2c0 / VWT 0x100b1f258） | 本轮直读 | 任务书 + 本报告 |
| `ArchivedReadingBook` 0x1009d9258 | 未闭合 | — | — | — | completer 0x1001db1c4（11 字段，未逐槽仿真） | — | 未证实（§四-4） |
| `EbookBookmark` 0x1009d7830 | 未闭合 | — | — | — | completer 0x10002b3f8（4 字段：…Date、…） | — | 未证实（§四-4） |
| `EPUBSelectionContext` 0x1009d7bcc | 48 | 48 | 8 | `[0x00,0x10,0x20]` | 静态（md 0x100b1f7e8 / VWT 0x100b1f780） | 3 处 md 引用 | 本报告 §2.3.1（闭合） |
| `EPUBTextAnchor` 0x1009d7bb0 | 48 | 48 | 8 | `[0x00,0x08,0x10,0x18,0x20]` | 静态（md 0x100b1f758 / VWT 0x100b1f6f0） | 7 处 md 引用 | 本报告 §2.3.2（闭合） |
| `EPUBNoteRequest` 0x1009d7d0c | 64(0x40) | 64 | 8 | `[0x00,0x10,0x20,0x30]` | completer 0x1000a18f4 仿真（UUID=16 假设） | 13 | 本报告 §2.3.3（强推断） |
| `ContentAttribute` 0x1009dddd0 | 56 | 56 | 8 | `[0x00,0x10]`（key@0x00, value AnyHashable@0x10, 40 B） | 静态（md 0x100b37cf0 / VWT 0x100b37c88） | — | 补证44 §2.4 + 本报告复核 |
| `Locator` 0x1009dd650 | 216(0xd8) | 216 | 8 | `[0x00,0x30,0x58,0x68,0xa8]` | completer 0x1004c6e28 + 12 锚点 | 12 | 补证44 §2.2 |
| `ImageContentElement` 0x1009ddcd8 | 424(0x1a8) | 424 | 8 | `[0x00,0xd8,0x190,0x198]` | completer 0x1004f3fec + 锚点 | 7 | 补证44 §2.3 |
| `SVGContentElement` 0x1009ddd00 | 256(0x100) | 256 | 8 | `[0x00,0xd8,0xe0,0xf0]` | completer 0x1004f4c18 + 锚点 | 10 | 补证44 §2.3 |
| `EPUBCanvasSnapshot` 0x1009d82b8 | 40 | 40 | 8 | `[0x00,0x08]` | 静态（md 0x100b225e0 / VWT 0x100b22578） | 本轮直读 | 本报告 §2.4 |
| `ReaderSettings` 0x1009d8e38 | 194(0xc2) | 200 | 8 | `[0,8,24,32,40,48,56,64,72,73,74,75,80,96,100,104,144,184,188,192,193]` | 静态（md 0x100b26478 / VWT 0x100b26410） | — | 任务书 + 本报告复核（与 275 轮一致） |
| `ReaderBackgroundDesign` 0x1009d93a8 | 40 | 40 | 8 | `[0x00,0x08,0x10,0x18]` | 静态（md 0x100b27810 / VWT 0x100b277a8） | — | 任务书 + 本报告复核 |
| `SwiftUI.Color`（字段宽） | 8 | 8 | 8 | — | 3 个 mi=0 静态样本夹逼 | 3 | 本报告 §2.2.1（闭合） |

---

## 三、更正

1. **更正任务书/补证44 的隐含前提「mi=0 struct 里能读到 URL 字段样本」**：`__swift5_types` 1110 条中引用 `_$s10Foundation3URLVMn` 的 struct 共 17 个，**全部 mi=1**；mi=0 引用 **0**（§2.1.1）。因此补证44 §四-1 不是「本轮没做」，而是**此路不可行**。
2. **更正补证43 §2.2.4 与 `r387c_fov.py` `EXT_SIZE` 的冲突定性**：`EXT_SIZE['_$s10Foundation3URLVMn'] = (8,8,'…_url: NSURL 单字')` 与 补证43「URL = 16 B」**两者都没有二进制依据**（URL 是 resilient 类型：completer 走 `md[-8]+0x40`、调用走 `x8` sret、`__swift5_types` 无 mi=0 样本）——不是「一方对一方错」，而是**同一类源码知识分歧**。落实现时须标注未证实，且不得让该假设污染 `AnyURL`/`Locator`/两宿主（它们不受影响）。
3. **更正补证44 §四-2（AnyHashable 尺寸）**：仍为 40 B（ContentAttribute 静态 FOV `[0x00,0x10]` + VWT size 56 的夹逼），本轮复核不变。
4. **新增（对旧「Date=8」的边界修正）**：Date / UUID 与 URL 同为 **resilient**（静态 FOV 在这两类字段处**归零截断**：`Stamp` md 0x100b6d318 FOV `[0x0,0x8,0x0,0x0]`（Date 在 field2）、`EPUBNoteRequest` md 0x100b6e618 FOV `[0,0,0,0]`（UUID 在 field0））。旧报告凡以「静态 FOV 可读 Date/UUID 宽度」为前提的推断，一律改为**未证实**（本轮扫描确认旧报告未实际用到二者的宽度做结论，故无既有结论被推翻）。
5. **更正 `r385b_ty.py`（及沿用其逻辑的脚本）的字段名解码**：它按 `DATA[np] & 0x0F` 当长度取名字，实际 FieldRecord.Name 是**裸 C 串**（`np` 处即首字符）。实证：`0x100a9ac0b` = `key\0value\0…`（ContentAttribute 的 rec0 名 = `key`）、`0x100a930bc` = `url\0root\0fraction\0…`。`r385b_ty.py` 打印出的 `irec`/`rl ro` 类乱名即由此产生（不影响其类型流解码）。新脚本 `r395c_types.py` 已按裸 C 串解码。

---

## 四、未证实 / 待验证

1. **`SwiftUI.Color` 为何在 Book 的 completer 里走 `md[-8]+0x40`，却在 3 个 mi=0 struct 里被按 8 B 静态内联**（§2.2.1 末注）。假设（待验证）：SwiftUI.Color 在 SDK 中 `@frozen` 但 IRGen 对跨模块 @frozen 类型的 TypeLayout 引用仍走 `emitTypeMetadata` 分支，或 Color 是 singleton-aggregate 且其唯一字段为 resilient 型（后者可解释 md 分支但会与 mi=0 冲突）。无需 SDK 副本无法一锤定音。**结论数值（8/align 8）不受影响**（三样本静态 FOV 是硬证据）。
2. **`ReaderCatalogList`（desc 0x1009db9e4，mi=0，6 字段）未找到静态 md/VWT**：`static_md()` 反查 rebase→desc 的槽为空（可能 metadata 落在本 fixup 表未覆盖的段，或为模板化/去重记录）。size/stride/FOV 均未证实。
3. **`EbookBookmark`（0x1009d7830，mi=1，completer 0x10002b3f8，4 字段含 Date）与 `ArchivedReadingBook`（0x1009d9258，mi=1，completer 0x1001db1c4，11 字段）未做逐槽仿真**：两者 FOV/size 待下一轮用 `r395c_url.py slots` 补齐（注意二者都含 Date（resilient）⇒ 其含 Date 之后的偏移属运行期值，静态只能给「前缀 + 类型序」）。
4. **`__TEXT,__swift5_types` 之外的描述符**（扩展、嵌套类型、条件编译产物）未纳入本轮统计；本轮 1110 条覆盖本地 nominal 类型。
5. **`Foundation.Date`/`UUID`/`URL` 的真实宽度**仍需外部证据（Foundation.framework 二进制或 swiftinterface），本二进制内不可证（§2.1、§2.2.2、§2.2.3）。

---

## 五、脚本清单（前缀 `r395c_`）

| 脚本 | 作用 | 本轮产出 |
|---|---|---|
| `/tmp/txtr/r395c_types.py` | `__swift5_types` 全量枚举（`stats`）；mi=0 struct 静态 metadata→VWT→FOV 直读（`structs`、`dump <desc>`）；按符号名筛字段流（`findurl <sym>`）。修了字段名裸 C 串解码（§三-5） | 1110 条 kind/mi 直方图；17 个 URL 宿主全 mi=1；Color 三样本 FOV；EPUB 三类型 desc/md/VWT/FOV |
| `/tmp/txtr/r395c_url.py` | `slots <desc>` = mi=1 completer 压栈槽 + 24B-TypeLayout 直读；`fov <desc>` = mi=0 静态 FOV+字段流；`tl <addr>` = 读 24 B 记录 | URL/Date/UUID/Color 槽解析、Stamp/Book/EPUBNoteRequest 槽表、AdaptivePageWidth/ReaderScrollRestoreHint/ReaderBlockText FOV |
| `/tmp/txtr/r395c_gotcall.py` | full.asm 里 adrp+ldr 解析 GOT 槽命中（`--n`/`--after` 控上下文）——用于「哪些 GOT 槽被 __text 直接取用」 | `0x100b19458`(URL Mn) = 0 处；`0x100b19450`(URL Ma) = 64 处；URL 函数桩 `0x100972350/0x1009724d0/0x1009724bc` |
| `/tmp/txtr/r395c_fovanchor.py` | desc → AccessFunction(desc+0xc) → full.asm 里 `bl <accessor>` 站点 + 紧随 `ldrsw [x0,#imm]`（字段下标 = (imm-0x10)/4） | EPUBNoteRequest 55 站点（含 13 个带 FOV 下标）；两个 mi=0 类型的 accessor 0 调用（走 md 直接引用） |

**复用（未改）**：`r387c_fov.py`（import 作库：`emulate/resolve_slot/static_vwt/fields_of/get_asm`）、`r385c_macho.py`（节表）、`r358_binds.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r176_fstarts.json`、`/tmp/txtr/full.asm`；源码 `/tmp/irgen_dl/MetadataRequest.cpp:3658-3730`。

**纪律**：未改 `进度.md`，未触碰 `/tmp/vr-tools`；点名 4 条全部有结论（1 = 未证实+可行性否证；2 = Color 闭合 / Date、UUID 未证实+证明不可读；3 = 2 闭合 + 1 强推断；4 = 总表已出，2 类缺数据标未证实）。
