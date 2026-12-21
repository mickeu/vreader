# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证24

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（iOS arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（2,477,266 条，漏终 `ret 0xd65f03c0`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。承接：`TXT-阅读宿主结构-补证23.md` §四 未证实 4–7。

> 状态：**第 433 轮 C 支 · 草稿（进行中，逐条追加）**
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证24.md`
> 本轮脚本前缀 `r433c_`，全部放 `/tmp/txtr/`。
> 范围：仅 4 条点名条目（1 `__swift5_capture` 3 条捕获描述符归属；2 `ReaderBackgroundCropGeometry.zoom` 字段类型；3 内嵌 Swift 运行时副本来源；4 `0x1009d7478` / `0x1009e73f8` 父描述符结构）。

## 一、结论速览

| # | 点名条目（承接补证23 §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | 未证实-4：`__swift5_capture` 3 条 CaptureDescriptor 归属 | **进行中** | 待填 |
| 2 | 未证实-5：`ReaderBackgroundCropGeometry.zoom` 字段类型 | **闭合（草稿）** | 槽 `0x100b1dcf0` 的 8B 值 `22 0a 00 00 00 00 10 80` = dyld chained-fixup **BIND**（bit63=1，ordinal=0xa22=2594，addend=0）→ 符号 `_$s12CoreGraphics7CGFloatVMn`（`r358_binds.json`）⇒ 字段静态类型 = **CoreGraphics.CGFloat**（arm64 上 = Double，8 B） |
| 3 | 未证实-6：内嵌 Swift 运行时副本（`__text` 尾 139 函数）来源 | **进行中** | 待填 |
| 4 | 未证实-7：`0x1009d7478` / `0x1009e73f8` 两条假阳性的父描述符结构 | **进行中** | 待填 |

## 二、证据链（地址 / 指令原文 / 中文解释）

### 2.1 条目 1：`__swift5_capture` 3 条 CaptureDescriptor 归属

（后补）

### 2.2 条目 2：`ReaderBackgroundCropGeometry.zoom` 字段类型 —— **闭合：`CGFloat`（CoreGraphics.CGFloat，arm64 = Double，8 B）**

**结论先行**：`zoom` 的字段类型 typeref `0x100a5cfe4` 的 kind 字节 `0x02` = 符号引用「**间接**指向上下文描述符」（`r393a_mangling.rst:88`：`{any-generic-type, protocol, opaque-type-decl-name} ::= '\x02' .{4} // Reference points indirectly to context descriptor`），其 4B rel32 落在 `__DATA_CONST.__got` 的槽 `0x100b1dcf0`；该槽的 8B 值 `22 0a 00 00 00 00 10 80` 按 dyld chained-fixup `DYLD_CHAINED_PTR_64_OFFSET` 解码为 **BIND：ordinal = 2594、addend = 0**，imports 表条目 #2594 的符号名 = **`_$s12CoreGraphics7CGFloatVMn`**（`Mn` = nominal type descriptor，`r393a_mangling.rst:136`）⇒ 字段静态类型 = **`CoreGraphics.CGFloat`**。两条独立路径（`r171_fixups.pkl` 与 `r358_binds.json`）都给出同一结论，本轮又直接解了 Mach-O 的 `LC_DYLD_CHAINED_FIXUPS`（imports 表 + 链起点 + 逐槽走链）做第三路交叉验证。

#### A. typeref 原文与目标

```
0x100a5cfe0:  e7 f7 ff 00  02 0b 0d 0c 00 00  01 85
              ^^^^^^^^^^^  ^^ ^^^^^^^^^^^
              上一条记录的尾  ★kind=0x02  ★rel32=0x000c0d0b=789771
0x100a5cfe4 + 1 (=0x100a5cfe5) + 789771 = 0x100b1dcf0  ✓（落在 __DATA_CONST.__got 0x100b18000..0x100b1e460）
```
* `0x100a5cfe4` 的 `02` 不是「类型种类」，是**符号引用 kind**（`\x01`=直接指向描述符 / `\x02`=间接指向描述符，`\x18..\x1F`=绝对 8B，见 `r393a_mangling.rst:63-68`）。
* 同一结构里 `source`/`viewport`/`offset` 三字段共用另一条 typeref `0x100a5ce0c`，字节 `02 03 16 0c 00 00 00 00`，同样 kind=`0x02`、rel=792067 → 槽 `0x100b1e410`（`__got`）。⇒ **四个字段用的是同一种「GOT 间接引用」形态**；差别只在槽内容：`CGSize` 的槽是 **rebase** 到本地"导入类型描述符" `0x1009d7398`（`r171_fixups.pkl`: `0x100b1e410 → ('rebase', 0x1009d7398)`；该描述符 `flags=0x00020011` kind=17 Struct 名 `CGSize`），`CGFloat` 的槽是 **bind** 到 CoreGraphics 自己的描述符符号（外部 dylib 提供）。这就解释了「为什么 `zoom` 与另外三个字段的槽长得不一样」——不是类型类别不同，而是**描述符的归属不同**（本地导入描述符 vs 外部符号）。

#### B. 槽字逐位解（`DYLD_CHAINED_PTR_64_OFFSET`）

```
0x100b1dcf0:  22 0a 00 00 00 00 10 80   →  word = 0x8010000000000a22
```
| 位域 | 取值 | 说明 |
|---|---|---|
| bit63 `bind` | **1** | 这是 bind（objc/swift 符号绑定），不是 rebase |
| bits51..62 `next` | **2** | `next × 4 B` = **8 B** ⇒ 下一条 = `0x100b1dcf8` ✓（实测该槽是 ordinal 2595） |
| bits0..23 `ordinal` | **0x0a22 = 2594** | imports 表下标 |
| bits24..31 `addend` | **0** | 无偏移 |
| 位域归属 | — | 二进制 `seg[2]` 的 `dyld_chained_starts_in_segment.pointer_format = 6` = **`DYLD_CHAINED_PTR_64_OFFSET`**（该枚举从 1 起，1=ARM64E/2=PTR_64/…/6=PTR_64_OFFSET）；`page_size=0x4000`、`seg_offset=0xb18000`、`page_count=13`、链起点 13 个（`0x100b18000`、`0x100b1c000`、`0x100b20008`…）。同格式 rebase 槽的靶 = `word & 0xfffffffff` + image base（实测 `0x100b18000` 的 `0x00100000001a4390` → `0x1001a4390`，与 `r171_fixups` 逐条吻合） |

逐槽走链（从本槽起，`r433c_fixup.py` 输出）：

```
slot 0x100b1dcf0 word=0x8010000000000a22 bind=1 next=2(8B) ord=2594 add=0
slot 0x100b1dcf8 word=0x8010000000000a23 bind=1 next=2(8B) ord=2595 add=0
slot 0x100b1dd00 word=0x8010000000000a24 bind=1 next=2(8B) ord=2596 add=0
slot 0x100b1dd08 word=0x8010000000000a25 bind=1 next=2(8B) ord=2597 add=0
slot 0x100b1dd10 word=0x8010000000000a26 bind=1 next=2(8B) ord=2598 add=0
```
（`next=2` 恒为 8 B，ordinal 递增 ⇒ 这三个槽在一条链上且与邻槽语义自洽。）

#### C. imports 表（`LC_DYLD_CHAINED_FIXUPS` → `dyld_chained_fixups_header`）

```
LC_DYLD_CHAINED_FIXUPS dataoff=0xbb0000 datasize=0x25f18
fixups_version=0 starts_offset=0x20 imports_offset=0xb0 symbols_offset=0x334c
imports_count=3239 imports_format=1 (DYLD_CHAINED_IMPORT，每条 4 B) symbols_format=0

import[2593] raw=0x03883f21 lib_ordinal=33 weak=1 name_off=0x1c41f  _swift_willThrowTypedImpl
import[2594] raw=0x03887223 lib_ordinal=35 weak=0 name_off=0x1c439  _$s12CoreGraphics7CGFloatVMn   ★
import[2595] raw=0x0388ac23 lib_ordinal=35 weak=0 name_off=0x1c456  _$s12CoreGraphics7CGFloatVN
```
* 4 B 条目位域：`lib_ordinal:8 | weak:1 | name_offset:23`，`0x03887223` → lib_ordinal=0x23=35, weak=0, name_off=0x1c439 ✓。
* 邻槽 `0x100b1dcf8`（ordinal 2595）→ `_$s12CoreGraphics7CGFloatVN`（CGFloat 的 type metadata 地址点），`0x100b1dd00`（ordinal 2596）→ `_$s12CoreGraphics7CGFloatVSBAAMc`（`Comparable` conformance）⇒ 这一组三个槽就是 CoreGraphics.CGFloat 的「描述符 / 元数据 / 一致性」三件套，语义自洽。
* 三条独立来源一致：`r171_fixups.pkl` 记 `0x100b1dcf0 → ('bind', 2594, '_$s12CoreGraphics7CGFloatVMn')`；`r358_binds.json` 记 `"0x100b1dcf0": ["_$s12CoreGraphics7CGFloatVMn", 0]`；本轮 Mach-O 直解 imports[2594]。全镜像 `bind` 槽 9546 个（top2 位恒 `0b10`）、`rebase` 槽 25766 个（top2 位恒 `0b00`）——位域判别位由这两组统计钉死。

#### D. 符号反解

```
_$s12CoreGraphics7CGFloatVMn
  $_s  = Swift mangled 前缀
  12CoreGraphics = 模块名 CoreGraphics（长度 12）
  7CGFloat       = 实体名 CGFloat（长度 7）
  V              = nominal type 区（结构体）
  Mn             = 后缀「nominal type descriptor」（r393a_mangling.rst:136：global ::= nominal-type 'Mn' // nominal type descriptor）
```
⇒ 槽指向 **`CoreGraphics.CGFloat` 的 nominal type descriptor**（= `TargetStructDescriptor`）。`CGFloat` 在 64 位 Swift 上定义为 `public typealias CGFloat = Double`，布局 = 8 B IEEE-754 双精度。

**判定**：`ReaderBackgroundCropGeometry.zoom` 的静态类型 = **`CGFloat`**（等价 `Double`，size 8 / stride 8 / align 8）。条目 2 **闭合**。附带产出：该结构四个字段类型全部定位 —— `source / viewport / offset : CGSize`（`02 <rel>` → `__got` rebase 槽 `0x100b1e410` → 本地导入描述符 `0x1009d7398`）、`zoom : CGFloat`（`02 <rel>` → `__got` bind 槽 `0x100b1dcf0` → `_$s12CoreGraphics7CGFloatVMn`）。

### 2.3 条目 3：内嵌 Swift 运行时副本来源

（后补）

### 2.4 条目 4：`0x1009d7478` / `0x1009e73f8` 的父描述符

（后补）

## 三、更正

（逐条追加）

## 四、未证实

（逐条追加）

## 五、本轮新脚本与产物清单

（逐条追加）
