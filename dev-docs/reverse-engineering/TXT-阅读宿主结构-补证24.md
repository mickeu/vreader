# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证24

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（iOS arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（2,477,266 条，漏终 `ret 0xd65f03c0`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。承接：`TXT-阅读宿主结构-补证23.md` §四 未证实 4–7。

> 状态：**第 433 轮 C 支 · 残稿 + 433c2 回填完成（4 条点名条目全闭合；条目 1/4 结论见 `补证24b.md`，§三/§四/§五 已由 433c2 补全）**
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证24.md`
> 本轮脚本前缀 `r433c_`，全部放 `/tmp/txtr/`。
> 范围：仅 4 条点名条目（1 `__swift5_capture` 3 条捕获描述符归属；2 `ReaderBackgroundCropGeometry.zoom` 字段类型；3 内嵌 Swift 运行时副本来源；4 `0x1009d7478` / `0x1009e73f8` 父描述符结构）。

## 一、结论速览

| # | 点名条目（承接补证23 §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | 未证实-4：`__swift5_capture` 3 条 CaptureDescriptor 归属 | **见 补证24b** | 见 补证24b §2.1（闭合：节为内联记录数组 1474 条，3 条 = 序号 #603/#610/#648；各有 1 条 chained-fixup rebase 槽 → 闭包私有元数据（Kind 0x400 HeapLocalVariable）→ 创建点 `0x1001df7e8` / `0x1001ee2a8` / `0x10020c738`） |
| 2 | 未证实-5：`ReaderBackgroundCropGeometry.zoom` 字段类型 | **闭合** | 槽 `0x100b1dcf0` 的 8B 值 `22 0a 00 00 00 00 10 80` = dyld chained-fixup **BIND**（bit63=1，ordinal=0xa22=2594，addend=0）→ 符号 `_$s12CoreGraphics7CGFloatVMn`（`r358_binds.json`）⇒ 字段静态类型 = **CoreGraphics.CGFloat**（arm64 上 = Double，8 B） |
| 3 | 未证实-6：内嵌 Swift 运行时副本（`__text` 尾 139 函数）来源 | **闭合（部分，决定性）** |
| 4 | 未证实-7：`0x1009d7478` / `0x1009e73f8` 两条假阳性的父描述符结构 | **见 补证24b** | 见 补证24b §2.2（闭合：不是描述符；`Parent rel32=0` 被无 null 判定的 `rel()` 退化成「自身地址」拼出的伪 Module 描述符，名字 rel 碰巧落在裸 C 串 `UIKit` / `__C`） |

## 二、证据链（地址 / 指令原文 / 中文解释）

### 2.1 条目 1：`__swift5_capture` 3 条 CaptureDescriptor 归属 —— **闭合（详见 `补证24b.md` §2.1）**

本支（433c2）已闭合，结论摘要：

* `__swift5_capture`（`0x100abca00..0x100ac33d8`）是**内联记录顺序数组**（非 4B 指针表）：顺序走 `12 + 4*nc + 8*ns` 恰好 **1474 条**、终点精确 = 节尾 `0x100ac33d8`。三条点名头 = **序号 #603（`0x100abf5a0`）/ #610（`0x100abf614`）/ #648（`0x100abf8c4`）**，捕获类型分别是 `{UIImage, ReaderBackgroundCropGeometry}` / `{ReaderBackgroundCropper, ReaderBackgroundCropGeometry}` / `{LibraryTXTFilter}`（`NumMetadataSources = NumBindings = 0`）。
* 上一轮「4B/8B/rebase 入边全 0」**被推翻**：每个头各有一条 **chained-fixup rebase** 槽（`0x100b27dd0` / `0x100b27f10` / `0x100b29008`），槽位于 0x28 B 的「闭包私有元数据」（`GenHeap.cpp:520-566`：析构指针 / 空 witness / `MetadataKind=0x400 HeapLocalVariable` / offsetToFirstElement / `CaptureDescriptor`）。
* 元数据地址（`0x100b27dc0` / `0x100b27f00` / `0x100b28ff8`）各有 1 条 `adrp+add` 站点（`0x1001df8ac` / `0x1001ee874` / `0x10020cd54`）→ `_swift_allocObject`（`0x100976ca0`），所在函数 = **`0x1001df7e8` / `0x1001ee2a8` / `0x10020c738`**，size 0x50 / 动态 / 0x20 与捕获布局逐一吻合。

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

### 2.3 条目 3：内嵌 Swift 运行时副本（`__text` 尾 139 函数）的来源 —— **判定：是（部分，但决定性）**：4 个 hook 节的 118 个槽里有 **6 个非零槽，全部落在内嵌副本区间且都精确等于函数起点**，其中 2 个（`__swift_hooks[11]`、`__swift51_hooks[11]`）指向 `0x100970008`（补证23 认定的那个"无引用"的元数据查找函数）⇒ **这份内嵌副本就是本 App 自己安装的 Swift runtime hook 实现表**，由 4 个 hook 节按槽位挂钩（不是被 app 代码 `bl` 进来的）

**结论先行**：

1. **4 个 hook 节全部在场**（`r379b_sections.txt`）：`__DATA.__swift_hooks` 0x100bae630..0x100bae6e8（184 B = 23 槽）、`__DATA.__swift51_hooks` 0x100bae6e8..0x100bae7a0（184 B = 23 槽）、`__DATA.__s_async_hook` 0x100bae7a0..0x100bae930（400 B = 50 槽）、`__DATA.__swift56_hooks` 0x100bae930..0x100bae9e0（176 B = 22 槽）。合计 **118 槽**。
2. **非零槽 = 6 个（其余 112 槽文件里全 0）**，6/6 都是 chained-fixup **rebase**（`bind` bit63=0），靶地址**全部落在内嵌区间 `0x10096d000..0x100971bf4`**，且**逐个精确等于 `r176_fstarts.json` 的函数起点**（差值 0）。

#### A. 逐槽表（`r433c_hooks.py`，槽值按 `DYLD_CHAINED_PTR_64_OFFSET` 解：`target = word & 0xfffffffff`）

| 节 | 槽序号 | 槽地址 | 8B 原文 | 解出 target | 目标函数（起点/长度） | 是否内嵌区间 |
|---|---|---|---|---|---|---|
| `__DATA.__swift_hooks` | [10] | `0x100bae680` | `80 fd 96 00 00 00 10 00` | `0x10096fd80` | `0x10096fd80`，108 B | **是** |
| `__DATA.__swift_hooks` | [11] | `0x100bae688` | `08 00 97 00 00 00 70 01` | `0x100970008` | `0x100970008`，1300 B | **是** |
| `__DATA.__swift51_hooks` | [11] | `0x100bae740` | `08 00 97 00 00 00 20 01` | `0x100970008` | `0x100970008`，1300 B | **是** |
| `__DATA.__s_async_hook` | [6] | `0x100bae7d0` | `a4 12 97 00 00 00 10 00` | `0x1009712a4` | `0x1009712a4`，16 B | **是** |
| `__DATA.__s_async_hook` | [7] | `0x100bae7d8` | `94 10 97 00 00 00 10 00` | `0x100971094` | `0x100971094`，232 B | **是** |
| `__DATA.__s_async_hook` | [8] | `0x100bae7e0` | `84 11 97 00 00 00 00 00` | `0x100971184` | `0x100971184`，272 B | **是** |

非零槽计数（`r433c_hooks.py` 原文）：

```
__DATA.__swift_hooks    非零 2 / 23   ([10] 0x100bae680 -> 0x10096fd80, [11] 0x100bae688 -> 0x100970008)
__DATA.__swift51_hooks  非零 1 / 23   ([11] 0x100bae740 -> 0x100970008)
__DATA.__s_async_hook   非零 3 / 50   ([6] 0x100bae7d0 -> 0x1009712a4, [7] -> 0x100971094, [8] -> 0x100971184)
__DATA.__swift56_hooks  非零 0 / 22   （文件里全 0）
四节总槽数 118，非零槽 6
指向内嵌副本区间 0x10096d000..0x100971bf4 的槽: 6 条
```
（`__swift56_hooks` 全 0 ⇒ 这份副本**没有**安装 5.6 版 hooks；`__swift_hooks` / `__swift51_hooks` 各有 23 槽、`__s_async_hook` 50 槽，与「按 runtime 版本分段的 hook 结构」形态一致。）

#### B. 「谁引用内嵌副本」全口径（`r433c_emb.py`，输出 `r433c_emb.out`）

| 口径 | 命中数 | 关键内容 |
|---|---|---|
| **chained-fixup 槽（`r171_fixups.pkl` rebase，靶在区间内）** | **31** | 19 条在 `__DATA_CONST,__const`（如 `0x100b45b08 → 0x10096dbe0` 36 B、`0x100b48610 → 0x10096dc98` 92 B、`0x100b4a170 → 0x10096e9ac` 136 B…）、6 条在 `__DATA,__data`（`0x100bae438 → 0x10096e988`、`0x100bae4b8 → 0x10096e6a0` 100 B、`0x100bae4f0 → 0x10096ee94` 44 B…）、**6 条在 4 个 hook 节**（见 A 表） |
| `adrp+add` 取址（`adrp_index.txt`，final addr 在区间内） | **25** | 除 2 条（`0x1009549f0 → 0x10096eb6c`、`0x100954a0c → 0x10096ea44`，在主体 `__text`）外，**23 条全部来自内嵌区间自身**（`0x10096fdf0`、`0x100970560`、`0x100970dc0…`、`0x1009716e8…`）⇒ 内嵌副本自引用为主 |
| 4B rel32 穷举（字节级 4 相位） | 1902 | 绝大多数是 ARM64 27 位分支偏移/指令内部字节相撞的噪声（按节：`__text` 1831、`__const` 30、`__constg_swiftt` 14、`__eh_frame` 22、`__swift5_typeref` 1）⇒ 该口径**不可单独当"代码引用"**使用（见 §四 停点） |
| 8B 绝对指针 | 0 | 内嵌副本的地址**从不出现在 8B 绝对指针里**（本镜像所有数据指针都走 chained fixup） |

⇒ **补证23 的「`0x100970008` / `0x10097057c` / `0x10097082c` 在镜像里没有任何 rel32/8B 引用」需要更正**：它**有**引用 —— 是 **chained-fixup 槽**（`__swift_hooks[11]` 0x100bae688 与 `__swift51_hooks[11]` 0x100bae740，两条都 → `0x100970008`）。补证23 的扫描口径只覆盖 "4B rel32 / 8B 绝对指针"，**漏了 chained-fixup 槽**（本镜像数据指针 100% 走 fixup）。

#### C. 内嵌副本的「自带性」证据（字符串簇 + 导入符号）

`__cstring` 里有一簇符号名字符串（`0x1009d6f80..0x1009d7090`），**只被内嵌区间自身的代码点名**（`adrp_index.txt` 全部 14 条 xref 都在区间内）：

```
0x1009d6f87 ← 0x10096fd04      0x1009d6f90 ← 0x10096fe08 / 0x100970c04
0x1009d6f97 = "swift_getObjCClassMetadata"   ← 0x10097095c
0x1009d6fb2 = "_TtCs12_SwiftObject"          ← 0x10097098c
0x1009d6fc6                                  ← 0x1009709b8
0x1009d6fe5 = "objc_addLoadImageFunc"        ← 0x100970548
0x1009d6ffb ← 0x100970c0c                   0x1009d700a ← 0x100971170
0x1009d703a = "swift_task_escalate"          ← 0x1009715d8
0x1009d704e ← 0x100971928
0x1009d7052 = "voucher_needs_adopt"          （libdispatch 侧符号）
0x1009d7071 = "__tsan_acquire"               ← 0x100971a00
0x1009d7080 ← 0x100971a30                   0x1009d708f ← 0x100971b50
```
导入表里对应三个「运行期查询」符号（`r358_binds.json`）：`_dlsym`（GOT `0x100b19f90`）、`_getsectiondata`（GOT `0x100b1a020`）、`_voucher_adopt`（GOT `0x100b1a170`）。**⇒ 内嵌副本是用 `dlsym` 按符号名反查 `swift_getObjCClassMetadata` / `_TtCs12_SwiftObject` / `objc_addLoadImageFunc` / `swift_task_escalate` / `__tsan_acquire` / `voucher_needs_adopt` 的**，即它是一段「**以 libswiftCore / libdispatch 的符号名为 ABI 契约、自带实现 + 运行期作符号探测**」的代码 —— 典型的「app 侧静态链接的 Swift runtime hook 实现（或运行时兼容层）」，而不是 libswiftCore 的动态导入。

**判定（条目 3）**：**是（部分）** —— 4 个 hook 节的 6 个槽**确实**指向 `__text` 尾部这片 139 函数，其中 `__swift_hooks[11]` 与 `__swift51_hooks[11]` 共同指向 `0x100970008`（1300 B，内含 `equalContexts` 0x1009709d4 的调用点 0x1009702c0）。另有 31 条 chained-fixup 槽（含 `__DATA_CONST.__const` 19 条、`__DATA.__data` 6 条）把这片函数当作**函数指针表**引用 ⇒ 「这片函数是被按节/静态表挂钩使用」的结论，本轮从"推断"升级为**实测**。**未定部分（停点）**：4 个 hook 结构各自的**槽位字段名**（Swift 侧 `SwiftHooks` / `Swift51Hooks` / `Swift56Hooks` / `_swift_async_hook` 的成员定义）本机源码（`/tmp/rt_dl` 等）没有，外网 `grep.app` / `sourcegraph` 被拦（429/403）、`raw.githubusercontent` 找不到该符号定义文件 ⇒ **槽名未证实**，只给索引与靶函数；`__swift5_entry`（`0x100ac9518`，8 B = `c4 08 97 ff 01 00 00 00`，rel32 = −6879036 → `0x100439ddc`）的语义亦未展开（指向主体 `__text` 的一个函数，不是内嵌区间）。

### 2.4 条目 4：`0x1009d7478` / `0x1009e73f8` 的父描述符 —— **闭合（详见 `补证24b.md` §2.2）**

结论摘要：两处的「父描述符」**不是描述符**。`Parent` 相对偏移为 0 在 ABI 里表示**无父**（`/tmp/rt_dl/ABIMetadata.h:3078-3080`），上一轮 `rel(a) = a + s32(a)` 未做 null 判定 ⇒ 把 `cand+4` 自身当地址；而 `cand+4`（4 个 0 字节）= `Flags 0` → 被读成 `kind=0 Module`，其 `Name` 字段（`cand+0xc`）rel 恰好分别落到 `__const` 的 ASCII 串 `UIKit`（`0x100979508`，`55 49 6b 69 74 00`）与 `__cstring` 的 `__C`（`0x1009a0995`，`5f 5f 43 00`）。穷举 `__constg_swiftt` 全部 Name 字段：指向这两串的**只有**这两个伪父自己 ⇒ 裸 C 字符串巧合。两候选本身也是垃圾（`Flags=0xff650890` / `0xffe83950`，`kindSpecificFlags` 被污染、`Name rel=0`）。

## 三、更正

| # | 原表述（出处） | 更正后 | 依据 |
|---|---|---|---|
| **更正 1** | 本报告 §2.3 B「chained-fixup rebase / 8B 绝对指针 0」容易被读成「内嵌副本零指针引用」 | 「rebase 0」**只对「靶落在内嵌区间 `0x10096d000..0x100971bf4`」这一过滤条件成立**。该区间外的同名口径不成立：`__swift5_capture` 的 3 条 `CaptureDescriptor`（`0x100abf5a0`/`0x100abf614`/`0x100abf8c4`）**各有 1 条 chained-fixup rebase 入边**（槽 `0x100b27dd0`/`0x100b27f10`/`0x100b29008`），上一轮（补证23 §四-4）与本报告 §一 条 1 的「入边全 0」须作废 | `补证24b.md` §2.1（`r433c2_capture.py`；`r171_fixups.pkl` `rev` 反查） |
| **更正 2** | 本报告 §2.3 开头「条目 3 只到 hook 表槽」+「`__swift5_entry` 未展开」 | `__swift5_entry`（`0x100ac9518`，8 B = `c4 08 97 ff 01 00 00 00`）按 rel32 = −6,879,036 解出 = **`0x100439ddc`**（主体 `__text`，非内嵌区间）—— 语义（入口函数/替换入口）**仍未展开**，列 §四 3 | 补证23 §四 记的字节原文 + rel32 直算 |
| **更正 3** | 补证23 §四-7 / §2.3「两条假阳性父 = `UIKit` / `__C`（零 flags + parent 0 + 名字 rel 的结构）」 | 该「父」**不是描述符**：`Parent` 相对偏移 0 = ABI 明文**无父**（`ABIMetadata.h:3078-3080`），旧 `rel(a)=a+s32(a)` 无 null 判定 ⇒ 落到 `cand+4`（本身 4 个 0 字节）被读成 `kind=0 Module`，其 Name 字段（`cand+0xc`）rel 恰落裸 C 串 `UIKit`（`0x100979508`）/`__C`（`0x1009a0995`）；`__constg_swiftt` 穷举里指向这两串的只有这两个伪父本身。口径建议：一切 parent 解析先 `s32(field)==0 → 无父` | `补证24b.md` §2.2（`r426b_rd.py`/直读字节 + 16 进制原文） |
| **更正 4** | 本支草稿阶段曾把 `0x1001f9524` / `0x1001f9e58` / `0x10024d7e8` 猜作「闭包体函数」 | 三者分别是**其后一条**闭包私有元数据记录的析构指针（`0x1001f9524` 体 = `mov x0,x20; mov w1,#0x20; mov w2,#0x7; b 0x100976d84 = _swift_deallocObject` ⇒ `size=0x20`），**不是**本 3 条闭包的体函数；本 3 条的析构指针是 `0x1001f94f4` / `0x1001f97d4` / `0x10024cf98`（`0x100b27db0` / `0x100b27ef0` / `0x100b28fe8` 三个 0x28 B 结构基址的第 1 个字） | `补证24b.md` §2.1 第 4-5 段（`r426b_rd.py` 逐条反汇编） |
| **更正 5** | 本报告 §一 速览表行 1/2/3/4 的状态列（原为「进行中」/「闭合（草稿）」/「进行中」/「进行中」与「待填」） | 状态列占位同步：行 1 / 行 4 → **见 补证24b**（结论见 24b §2.1/§2.2）；行 2 → **闭合**（§2.2 已写完）；行 3 → **闭合（部分，决定性）**（§2.3 已写完）。§2.1/§2.4 两处「（后补）」占位改为结论摘要 | 本轮（433c2）回填 |

## 四、未证实

1. **（本支 §四-1）3 条闭包捕获记录的「闭包体函数（被调函数）」**：未证实。已知创建点已定到函数粒度（`0x1001df7e8` / `0x1001ee2a8` / `0x10020c738`，见 `补证24b.md` §2.1），但闭包体入口（闭包对象的被调函数 / `partial_apply` 目标）**尚未**从这些函数体里的 `adrp+add → __text` + 写入闭包对象的纸条对里追出来。已排除：`0x1001f9524` / `0x1001f9e58` / `0x10024d7e8` 及其簇（都是析构指针/共享 dealloc 档，不是体函数，见 §三 更正 4）。下一步：从 `0x1001df8a0..0x1001df940` / `0x1001ee860..0x1001ee9c0` / `0x10020cd40..0x10020ce20` 取 `adrp+add` 得到的 `__text` 地址，逐个对照 `r176_fstarts.json`。
2. **（本支 §四-2）4 个 hook 节的槽位字段名**：未证实。已知：`__DATA.__swift_hooks`（23 槽）/`__swift51_hooks`（23 槽）/`__s_async_hook`（50 槽）/`__swift56_hooks`（22 槽）共 118 槽，非零 6 槽（`[10]→0x10096fd80`、`[11]→0x100970008`×2 节、`__s_async_hook[6..8]→0x1009712a4/0x100971094/0x100971184`），**槽名**（Swift 侧 `SwiftHooks` / `Swift51Hooks` / `Swift56Hooks` / `_swift_async_hook` 的成员定义）镜像内无源码。已排除：`/tmp/rt_dl`、`/tmp/irgen_dl`、`/tmp/r425d_sw` 无这些结构定义；上一支外网（grep.app / sourcegraph）被 429/403。下一步：取 swift 仓库 `include/swift/Runtime/HeapObject.h`/`Metadata.h` 的 hook 段或反汇编 libswiftCore 的初始化函数（读节内槽位下标）。
3. **（本支 §四-3）`__swift5_entry`（`0x100ac9518`）语义**：未证实。字节 `c4 08 97 ff 01 00 00 00` 解 rel32 = −6,879,036 → `0x100439ddc`（主体 `__text`）。已排除：「入口是 `main`」的猜测未验证（需看 `0x100439ddc` 函数体与谁指向 `0x100ac9518`）。下一步：反汇编 `0x100439ddc` + 在 `__constg_swiftt`/`__data` 找指向 `0x100ac9518` 的 rebase/rel32。
4. **（本支 §四-4）`__swift5_capture` 1,474 条记录里 BoxDescriptor / CaptureDescriptor 的逐条分类计数**：未证实。已证实的是：顺序走完全节（1474 条，终点 = 节尾），3 条点名头 = #603/#610/#648 且 3/3 都有 rebase 槽 → `HeapLocalVariable` 私有元数据 ⇒ 3/3 是 `CaptureDescriptor`。未做：1474 条逐条按「有无 rebase 槽」分类统计（未在预算内跑完）。下一步：遍历 1474 条，用 `r171_fixups.pkl` `rev` 判定哪些头有主。
5. **（本支 §四-5）捕获描述符在运行期是否真被读到**：未证实。静态上代码**从不** `adrp` 到 `__swift5_capture`（`adrp_index.txt` 132,022 条里 0x100a9..0x100ac 页 0 命中），描述符只被「闭包私有元数据 `metadata+0x10`」附带引用，且 `GenReflection.cpp:1318-1320` 注明「For now capture descriptors are only used by out-of-process reflection」⇒ 只有带外反射/调试器会读。判据：lldb 断在 `0x100976ca0`（`swift_allocObject`）时读 `x0+0x10`。
6. **`ReaderBackgroundCropGeometry.zoom` = `CGFloat`**：**无需再证**（§2.2 三路交叉：`r171_fixups.pkl` / `r358_binds.json` / 直解 `LC_DYLD_CHAINED_FIXUPS` imports[2594] = `_$s12CoreGraphics7CGFloatVMn`，且 `0x100b1dcf8`/`0x100b1dd00` 邻槽 = `CGFloat` 元数据 + `Comparable` 一致性自洽）。
7. **（挂起·外部域，沿用补证23 §四 1–3 不再展开）**：`_$sypN + 8` 的 libswiftCore 侧语义 / `swift_dynamicCast → AnyHashable` 是否调 `swift_conformsToProtocol` / `isUnique` 运行期命中；判据见补证23 §四，本支不涉及。

## 五、本轮新脚本与产物清单

| 文件（`/tmp/txtr/`） | 说明 | 关键产物 |
|---|---|---|
| `r433c_fixup.py`（5,548 B） | **条目 2**：独立解析 Mach-O `LC_DYLD_CHAINED_FIXUPS`（`dyld_chained_fixups_header` + `dyld_chained_starts_in_segment` + imports 表），逐位解 `__got` 槽 `0x100b1dcf0` 并沿链走 5 槽 | 槽 `0x100b27...`→ `0x100b1dcf0` word `0x8010000000000a22` = BIND、next=2(8 B)、ordinal=2594、addend=0；`imports[2594]` → lib_ordinal 35, weak 0, name_off 0x1c439 → `_$s12CoreGraphics7CGFloatVMn`；邻槽 2595 `_$s12CoreGraphics7CGFloatVN`、2596 `CGFloatVSBAAMc` |
| `r433c_emb.py`（4,083 B）+ `r433c_emb.out`（10,160 B） | **条目 3**：内嵌区间 `0x10096d000..0x100971bf4` 的「谁引用它」全口径（chained-fixup 槽 / 4 相位 4B rel32 / 8B 绝对 / `__swift5_entry` 字节 / 区间函数数） | fixup rebase 槽 31 条命中（`__const` 19 / `__data` 6 / hook 节 6）；4B rel32 1902 条噪声；8B 绝对 0；`__swift5_entry` = `0x100ac9518` 8 B → `0x100439ddc` |
| `r433c_hooks.py`（2,289 B） | **条目 3**：4 个 hook 节 118 槽逐槽解码（`DYLD_CHAINED_PTR_64_OFFSET`） | 非零 6/118，全部 rebase 落内嵌区间且 = 函数起点：`__swift_hooks[10]`→`0x10096fd80`、`[11]`→`0x100970008`、`__swift51_hooks[11]`→`0x100970008`、`__s_async_hook[6]`→`0x1009712a4`、`[7]`→`0x100971094`、`[8]`→`0x100971184` |
| `r433c2_capture.py`（6,441 B）+ `r433c2_capture.out`（2,009 B） | **条目 1（本支）**：`__swift5_capture` 节全枚举。① 先按「4B 相对指针表」试解（6774 槽，4422 落节内，**0** 个能解析成 `CaptureDescriptor`）⇒ 否掉表格式；② 改按「内联记录顺序走」`12+4*nc+8*ns` 走完 **1474 条**，终点 = 节尾 `0x100ac33d8`；③ 3 个点名头定位序号与捕获类型解码 + rebase 槽反查 | 序号 **#603 `0x100abf5a0`**（{`UIImage`, `ReaderBackgroundCropGeometry`}）/ **#610 `0x100abf614`**（{`ReaderBackgroundCropper`, `ReaderBackgroundCropGeometry`}）/ **#648 `0x100abf8c4`**（{`LibraryTXTFilter`}）；`__constg_swiftt` 描述符 `Name` 字段穷举（`UIKit` / `__C` 只有那两个伪父指向） |
| `r426b_rd.py`（复用） | 按地址区间直读 `full.asm` 反汇编（带 GOT 槽 bind/fixup 注解），本支用于：3 个闭包私有元数据析构指针、3 个 `adrp+add` 站点、3 个 `HeapLocalVariable` 元数据结构的 dtor 指针逐个核对 | `0x1001df8b8`/`0x1001ee880`/`0x10020cd60` 三处 `bl 0x100976ca0`（`_swift_allocObject`，`r368_stubmap.json`）；`0x1001f94f4`/`0x1001f97d4`/`0x10024cf98` 三个析构（`ldr [x20,#0x10]` → `bl` release 档）；`0x1001f9524` = `mov w1,#0x20 … b _swift_deallocObject` |
| `r428a_typeref.py` + `r428a_typeref.out`（复用，上一支产物） | 既有 FD / `__swift5_capture` 解析（本支沿用其 `CaptureTypeRecord` 解码） | `0x100abf8c4`/`0x100abf5a0`/`0x100abf614` 与 6 个记录址；本轮在其基础上加了节级全枚举 |
| 外部源码（只读引用） | `Records_ok.h:486-627`（`CaptureTypeRecord` / `CaptureDescriptor` 布局）、`GenReflection.cpp:1297-1335`（`BoxDescriptorBuilder` / `CaptureDescriptorBuilder`，「only used by out-of-process reflection」）、`GenReflection.cpp:1706-1721`（`getAddrOfCaptureDescriptor` → `IRGen.Opts.ReflectionMetadata == Runtime` 才发射）、`GenHeap.cpp:520-566`（`buildPrivateMetadata`：dtor / null witness / `MetadataKind::HeapLocalVariable` / offset / `captureDescriptor`）、`GenHeap.cpp:573-590`（`emitUnmanagedAlloc` → `swift_allocObject`）、`ABIMetadata.h:3078-3080`（`Parent`，「or null if this is a top-level context」） | — |

复现命令（均在 60s 内）：

```bash
cd /tmp/txtr
python3 r433c2_capture.py > r433c2_capture.out   # 条目1（本支）：节全枚举 + 3 条归属
python3 r433c_fixup.py                            # 条目2：__got 槽 0x100b1dcf0 直解
python3 r433c_hooks.py                            # 条目3：118 hook 槽
python3 r433c_emb.py > r433c_emb.out              # 条目3：内嵌区间入边全口径
```
