# TOC 目录跳转专项 · 补证31（第 424 轮 e 支）

> 承接 `TOC目录跳转专项-补证30.md` §四 未证实项 **U-30-A / U-30-B / U-30-C / U-30-D**（四条全点名，不做无关领域）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`（**系统性漏 `ret` 0xd65f03c0**，本轮所有「函数体」判定均用原始字节复核）；函数边界只用 `/tmp/txtr/r176_fstarts.json`（30460 条起点，升序 int）。
> 索引：`r171_fixups.pkl`（`fix` / `rev`，**键是 int**）、`r358_binds.json`（键是 `'0x...'` 串）、`r368_stubmap.json`、`cstring_addr.txt`、`adrp_index.txt`。
> Swift 源码副本：`/tmp/rt_dl`（runtime：`Enum.cpp` / `Metadata.cpp` / `ABIMetadata.h` …）、`/tmp/irgen_dl`（IRGen）、`/tmp/r380`（`Metadata.h` / `swift_Metadata.h` / `swift_MetadataValues.h` / `vwtlist.txt` / `vwtbits.txt`）；mangling 文档 `/tmp/txtr/r393a_mangling.rst`。
> 纪律：共享目录只用 `file_write` / `file_edit`；扫描全程 `rg`；新脚本前缀 `r424e_`，全部落 `/tmp/txtr/`。

---

## 一、结论速览

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-30-C** `0x10019c810`（0x2f8 B）精确语义 | **闭合（历史结论「L(zh,en,key) 3 参本地化助手」核实为真，并补齐全部细节）**。它是一个**双语文案助手** `L(_ zh: String, _ en: String, _ key: String) -> String`：<br>· `x0/x1` = **zh**（中文文案，String 两字）；`x2/x3` = **en**（英文文案，兼作 `localizedStringForKey:value:` 的 `value`）；`x4/x5` = **key**（本地化键，**可为空串**）；<br>· 先读全局单例 `txt_reader.AppLanguageStore`（全局槽 `0x100bd8c48`，类描述符 `0x1009d8bd4`），**经 `ObservationRegistrar.access` 两次**分别访问 `_selection`（+0x10）与 `_preferredLanguages`（+0x18），调 `0x10018aafc` 解析出「当前生效语言标识」；<br>· 该标识 == `"zh-Hans"`（小串，`word1=0xe700000000000000`）→ **直接返回 zh**；<br>· 否则用该标识查全局字典 `0x100b72a70`（`[String: Bundle]`，由 `0x10018bd98` 在 `0x10018c220` 写入）→ 命中则 `objc_msgSend(bundle, "localizedStringForKey:value:table:", key.isEmpty ? en : key, en, @"Localizable")`，再 `_unconditionallyBridgeFromObjectiveC` 成 String 返回；<br>· 字典未命中/为空 → **返回 en**；<br>· **返回值为单个 Swift String（x0/x1）**，全函数只有 `0x10019c958` 一个返回汇合点（`ret` 在 `0x10019c97c`，原始字节 `c0035fd6`，full.asm 漏输出）。 | **闭合** |
| 2 | **U-30-B** `SavedTextRow.openIdentifier`(#9) / `deleteIdentifier`(#10) 写入点 | **闭合（4 个写入点，2 类来源）**。全镜像只有 4 个 `SavedTextRow` 构造器写这两槽，全部用**运行期 FOV** `ldrsw x8,[md,#0x34]`（=字段 9）/`[md,#0x38]`（=字段 10）：<br>① `0x1002d618c`（0x550 B，TOC 行构造器）`0x1002d65fc` / `0x1002d6608` 写 `stp xzr,0xe000000000000000` = **空串 `""`**；<br>② `0x1002d5418`（0x51c B，另一处行构造器）`0x1002d5854` / `0x1002d5860` 同样写 **空串**；<br>③ `0x10008e658`（0x798 B，**书签**行构造器）`0x10008ed58` 写 `"epub.bookmark.open." + UUID().uuidString`、`0x10008ed64` 写 `"epub.bookmark.delete." + UUID().uuidString`；<br>④ `0x10008f1f4`（0x784 B，**批注**行构造器）`0x10008f820` 写 `"epub.annotation.open." + UUID().uuidString`、`0x10008f82c` 写 `"epub.annotation.delete." + UUID().uuidString`。<br>即：**「标识符」= 固定前缀 + 运行期新建的 `Foundation.UUID` 的 `description`**（`CustomStringConvertible.description` 的 witness 调用 `0x100975ddc`），不是来源于 block/书签 id；TOC 那条路径（`0x1002d5934`→`0x1002d618c`）恒为空串。 | **闭合** |
| 3 | **U-30-D** typeref `0x100988d98` 串里 `A/b/C/E` 语义 | **闭合（且推翻「泛型占位符」猜想）**：`41/62/43/45` 是 **mangled name 的 `substitution`（替换回引）**，按 `r393a_mangling.rst` L1242-1246 的语法 `substitution ::= 'A' SUBST_IDX* LAST-SUBST-IDX`（小写=`[a-z]` 索引、末尾大写=`[A-Z]` 索引）：`41 41`= `AA` → 索引 0；`41 62 43`= `AbC` → 连写索引 1 **和** 2；`41 45`= `AE` → 索引 4。按出现顺序建替换表得 `[0]=SwiftUI._ConditionalContent, [1]=SavedMarksEmptyState, [2]=SavedMarksList, [3]=Bookmark, [4]=SavedTextRow, [5]=SwiftUI.Group, [6]=TextAnnotation`，**与字节流首次出现顺序逐一吻合**，全串解出 = `_ConditionalContent<_ConditionalContent<SavedMarksEmptyState, SavedMarksList<Bookmark, SavedTextRow>>, Group<_ConditionalContent<SavedMarksEmptyState, SavedMarksList<TextAnnotation, SavedTextRow>>>>`，即补证30 的 **L2**（0xd4 B 值）。 | **闭合** |
| 4 | **U-30-A** 源级 String 判定为何编译成「常量 vs 常量」 | **闭合（静态判定，不需 lldb）**：两处（`0x1002d5d5c` 与 `0x1001ae5ac`）都是同一条 12 指令序列的**逐字节复制**，两个操作数都是**立即数小串**（`"chapter"` `word1=0xe700000000000000` / `"autoBlock"` `word1=0xe90000000000006b`，长度 7 vs 9）⇒ `_stringCompareWithSmolCheck(expecting:.equal)` **恒返回 false** ⇒ `tbz w19,#0x0` 恒跳到 `0x1002d5e44`（返回 chapterTitle 或 `block.FOV[0]`），**`0x1002d5da0` 闭包支在该判定下不可达**。源级成因：被比较的 `String` 是**紧邻上方 `cmp w8,#1`（`TextBlock.type` 的 1 字节枚举 tag，FOV 槽 6）二分支上两条字符串字面量的 phi**，SIL 的常量传播把 phi 折成「本支的字面量」，但 `_stringCompareWithSmolCheck` 调用本身未被折叠 ⇒ 留下「字面量 vs 字面量」的恒假调用。**旁证**：true 支 `0x1002d5d4c` 里有 `mov x0,#0x6b; movk x0,#0xe900,lsl48; bl swift_bridgeObjectRelease` —— 那是「`"autoBlock"` 这个小串临时值」在 true 支上被作的死代码释放（小串 release 是 no-op），sibling 支正好用到同一个字面量。 | **闭合（静态）** |

**一句话总结**：四条点名全部在静态侧闭合；`0x1002d5934` 的 `"chapter"=="autoBlock"` 不是未知语义，而是「枚举 tag 二分 + 字面量 phi 常量传播」留下的**恒假死支**；`SavedTextRow` 的两个 identifier 字段由 4 个构造器写入，其中「有值」的两个只在 EPUB 书签/批注行，值为 `"epub.bookmark|annotation.(open|delete)." + UUID.description`；`0x10019c810` 是应用的**双语本地化助手**（zh/en/key 三参），Observation 访问的是 `AppLanguageStore._selection` / `._preferredLanguages`。

---

## 二、证据链

### 2.1 U-30-C：`0x10019c810` 精确语义（脚本：`r408a_fn.py 0x10019c810 0x10019cb08`，产物 `r424e_u30c_fn.txt`）

> 函数边界：`r176_fstarts.json` 中起点 `0x10019c810`，下一起点 `0x10019cb08` ⇒ **size = 0x2f8（760 B，190 条指令）**。全函数唯一 `ret` 在 `0x10019c97c`（原始字节复核 `c0035fd6`）。

#### (a) 序言：参数约定（3 个 String = 6 个寄存器）

```
10019c810: sub   sp, sp, #0x80
10019c814..0x10019c82c: 保存 x19..x28 + x29/x30（frame = sp+0x70）
10019c830: stp   x4, x5, [sp]        ; ★ 第三对字（String#3）落 [sp],[sp+8] —— 后面按 16 字节取用
10019c834: str   x3, [sp, #0x10]     ; ★ 第二对字的 word1（String#2._object）存 [sp+0x10]
10019c838: mov   x19, x2             ; x19 = String#2.word0
10019c83c: mov   x25, x1             ; x25 = String#1.word1
10019c840: mov   x24, x0             ; x24 = String#1.word0
```

ARM64 Apple ABI 下 Swift `String` 是 16 B（`_countAndFlagsBits` + `_object`），走两寄存器。这里**三对**（`x0/x1`、`x2/x3`、`x4/x5`）＝ **三个 String 形参**，且没有任何整型/布尔/指针形参被使用（`x8` 未读、无 `w` 参数），因此**签名只能是 `(String, String, String) -> String`**。

**实测参数语义**（用 `r424e_calls.py` 回溯 465 个调用点中可解码的那些）：

| 调用点 | x0/x1（String#1） | x2/x3（String#2） | x4/x5（String#3） | 说明 |
| --- | --- | --- | --- | --- |
| `0x1000406b4` | 非 ASCII 小串（`x1=0xa9000000000000a0` ⇒ 9 字节、UTF-8） | **`"Previous Page"`**（`0x7375_6f69_7665_7250` → `50 72 65 76 69 6f 75 73`="Previous"；`0xed00…65676150_20` → `" Page"`；`0xED`=0xE0\|13 ⇒ 13 字节） | `x4=x5=0`（空） | 中文/英文两稿，无 key |
| `0x100040754` | `x1=0xa9000000000000a0` | **`"Next Chapter"`**（`0x6168_4320_7478_654e` → `4e 65 78 74 20 43 68 61`="Next Cha"；`x3=0xec00…7265_7470` → `"pter"`，`0xEC`=0xE0\|12） | `x4=x5=0` | 同上 |
| `0x1002d5df8`（TOC 标题回退） | `0x8796e6a3ade6` → UTF-8 `e6 ad a3 e6 96 87` = **「正文」**（`x1=0xa600000000000000`，len=6） | `"Main Text"`（`0x786554206e69614d`，`x3=0xe900000000000074`，len=9） | `x4=[x29,#-0xa8]=chapterTitle.word0`，`x5=0`（空） | **第三参是变量**（此处恒为空串） |
| `0x100050598` | 非 ASCII 小串 | `x2=0xd000000000000000`… | — | 短串（可能是 `"确定"`/`"OK"` 类） |

⇒ **x0/x1 = 中文（zh）、x2/x3 = 英文（en）、x4/x5 = key（可空）**。这条约定由下面 (c) 的三个使用点反证：arg1 在「语言==zh-Hans」时被原样返回；(arg3 非空 ? arg3 : arg2) 进 `forKey:`；arg2 进 `value:`。

#### (b) 段 1：一次性全局初始化 + `"zh-Hans"` 常量

```
10019c844: adrp x8, 0x100b6a000
10019c848: ldr  x8, [x8, #0x930]     ; 全局 0x100b6a930（swift_once 标记/缓存）
10019c84c: cmn  x8, #0x1             ; == -1 ?
10019c850: b.ne 0x10019cad8          ; 已初始化 → 跳过
10019c854: mov  x27, #0x687a         ; ┐
10019c858: movk x27, #0x482d, lsl #16; │ x27 = 0x0073_6e61_482d_687a
10019c85c: movk x27, #0x6e61, lsl #32; │ LE 字节: 7a 68 2d 48 61 6e 73 = "zh-Hans"
10019c860: movk x27, #0x73,   lsl #48; ┘ word0 = "zh-Hans" 前 8 字节
...
10019cad8: adrp x0, 0x100b6a000 ; add x0,x0,#0x930
10019cae0: adrp x1, 0x10018b000 ; add x1,x1,#0xf4   ; init 函数 0x10018b0f4
10019cae8: bl   0x100977018                       ; _swift_once
10019caec: b    0x10019c854
```
`"zh-Hans"` 的第二字在 `0x10019c920`（比较点）才出现：`mov x8, #-0x1900000000000000` = `0xe700000000000000`（Swift 小串标记 `0xE0|len`：`0xE7` ⇒ **7 字节 ASCII 小串**）——与 `"zh-Hans"` 长度 7 严格吻合，**这是「这是一个确定的小串常量而非指针」的第一个硬证据**。

#### (c) 段 2：`Observation` 访问 `AppLanguageStore` 两个被观察属性

```
10019c864: adrp x8, 0x100bd8000
10019c868: ldr  x23, [x8, #0xc48]     ; ★ x23 = *(void**)0x100bd8c48 = AppLanguageStore 单例
10019c86c: adrp x0, 0x10097f000 ; add x0,x0,#0xda8     ; x0 = 0x10097fda8（KeyPath 描述符 #1）
10019c874: bl   0x100976e98                            ; _swift_getKeyPath → x26 = kp1
10019c878: mov  x26, x0
10019c87c: adrp x8, 0x100b72000
10019c880: ldr  x22, [x8, #0xa78]     ; x22 = *(void**)0x100b72a78（运行期常量 0）
10019c884: str  x23, [sp, #0x18]      ; 把对象指针放进栈槽（形参是泛型 A，走间接传递）
10019c888: adrp x0, 0x100b7f000 ; add x0,x0,#0x1a0     ; x0 = 0x100b7f1a0（witness 缓存槽）
10019c890: adrp x1, 0x10018b000 ; add x1,x1,#0xaf4     ; x1 = 0x10018baf4（metadata 取值 thunk）
10019c898: adrp x2, 0x10097f000 ; add x2,x2,#0xd88     ; x2 = 0x10097fd88（Observable conformance 描述符）
10019c8a0: bl   0x100026200                            ; → x28 = 「AppLanguageStore: Observable」witness table
10019c8a8: add  x0, sp, #0x18
10019c8ac: add  x20, x23, x22                          ; x20 = x23（x22==0，仅占位）
10019c8b0: mov  x1, x26                                ; kp1
10019c8b4: mov  x2, x28                                ; Observable conformance witness
10019c8b8: bl   0x100972b48                            ; ★ Observation.ObservationRegistrar.access(_:keyPath:)
10019c8bc: mov  x0, x26 ; bl 0x100977030               ; _swift_release(kp1)
10019c8c4: ldrb w26, [x23, #0x10]                      ; ★ 读 AppLanguageStore._selection（1 字节）
10019c8c8: adrp x0, 0x10097f000 ; add x0,x0,#0xdd0     ; 0x10097fdd0（KeyPath 描述符 #2）
10019c8d0: bl   0x100976e98                            ; → x21 = kp2
10019c8d8..c8ec: 再走一次 access(&local, kp2, wt)
10019c8f0: mov  x0, x21 ; bl 0x100977030               ; release(kp2)
10019c8f8: ldr  x21, [x23, #0x18]                      ; ★ 读 AppLanguageStore._preferredLanguages（Array 缓冲区指针）
10019c8fc: mov  x0, x21 ; bl 0x100976d18               ; _swift_bridgeObjectRetain
```

**对象定性**（`r412c_desc.py 0x1009d8bd4`）：

```
desc 0x1009d8bd4  flags=0x80010050 kind=16(Class) unique=True ksf=0x8001
  fullname: txt_reader.AppLanguageStore
  accessFn = 0x10018baf4          ← 正是 0x10019c890 传的那个 thunk
  [0] _selection            typeref(0x100a0a48e)   ; flags 0x2 = var
  [1] _preferredLanguages   typeref(0x100a5d1f4)   ; flags 0x2 = var
  [2] _$observationRegistrar typeref(0x100a0c976)
```

- `0x10018baf4`（0x38 B）＝ `mov x8,x0; ldr x0,[0x100b72aa8]; cbz→ swift_getSingletonMetadata(0x1009d8bd4)`，即「类 metadata 取值器」，反过来印证 `0x1009d8bd4` 就是该类型。
- 两个 keypath 描述符是 `0x10097fda8` / `0x10097fdd0`（各 0x28 B 的 KeyPath pattern，`swift_getKeyPath` 直接吃），分别对应 `\._selection`、`\._preferredLanguages`（顺序：先 access 再读 +0x10，再 access 再读 +0x18）。
- `0x100026200`（0x40 B）＝ **witness table 懒加载器**：`if (*cache==0) { wt = swift_getWitnessTable(conformance = x2, type = ((fn_t)x1)(0xff)); *cache = wt; }`（`0x10002621c mov w0,#0xff; blr x1` / `0x10002622c bl _swift_getWitnessTable` / `0x100026230 stlr x0,[x19]`）。
- **不是 `swift_getKeyPath` 的「属性观察」误判**：两次 `bl 0x100976e98`（`_swift_getKeyPath`）＋两次 `bl 0x100972b48`（`ObservationRegistrar.access`）＋`ldrb`/`ldr` 各一次，形态就是 Swift `@Observable` 类的属性 getter 内联。

#### (d) 段 3：解析「当前语言」并判定 `zh-Hans`

```
10019c900: bl   0x100976d18          ; retain(_preferredLanguages buffer)
10019c904: mov  x1, x26              ; x1 = _selection（1 字节枚举/布尔）
10019c908: bl   0x10018aafc          ; ★ x0=Array<String>缓冲, x1=selection → 返回 String
10019c90c: mov  x20, x0              ; cur.word0
10019c910: mov  x26, x1              ; cur.word1
10019c914: mov  x0, x21 ; bl 0x100976d00   ; release(_preferredLanguages)
10019c91c: cmp  x20, x27                    ; cur.word0 vs "zh-Hans".word0
10019c920: mov  x8, #-0x1900000000000000    ; 0xe700000000000000
10019c924: ccmp x26, x8, #0x0, eq           ; 若 word0 相等则再比 word1
10019c928: b.eq 0x10019c948                 ; ★ cur == "zh-Hans" → 返回 zh
10019c92c: mov  x0, x20 ; mov x1, x26
10019c934: mov  x2, x27 ; mov x3, x8
10019c93c: mov  w4, #0x0                    ; expecting = .equal
10019c940: bl   0x100975ea8                 ; _stringCompareWithSmolCheck
10019c944: tbz  w0, #0x0, 0x10019c980        ; 不等 → 走本地化查表
```

`0x10018aafc`（0x1e0 B，圆括号内的形态）：先 `0x10018a4b0(selection)` → 返回 String 与 **`"system"`**（`0x6d65_7473_7973` → `73 79 73 74 65 6d`，word1 = `-0x1a00000000000000` = `0xe600000000000000`，`0xE6`⇒6 B）比较；若等于 `"system"` 就**遍历 `_preferredLanguages`**（`ldr x25,[x19,#0x10]` 计数、元素 16 B 步长、基址 `x19+0x20`：`ldp x23,x24,[x20,#-0x8]`）并逐项 `bl 0x10019b728`（语言码归一化/匹配，`and w21,w0,#0xff` 取 tag）决定结果；否则用 selection 自身的语言串。⇒ **`0x10018aafc` = 「AppLanguageStore 生效语言解析」（system → 取系统首选语言列表首个受支持的；否则取手动选择）**，本轮只做到「结构 + 判据」，内部每项匹配规则留 §四。

#### (e) 段 4：`zh-Hans` 支（返回 zh）

```
10019c948: mov  x0, x25 ; bl 0x100976d18   ; retain(zh.word1)
10019c950: mov  x0, x26 ; bl 0x100976d00   ; release(cur)
10019c958: mov  x0, x24                    ; ★ 返回汇合点：x0/x1 = 结果 String
10019c95c: mov  x1, x25
10019c960..0x10019c978: 恢复 x19..x28 / x29,x30
10019c97c: ret                             ; c0035fd6（full.asm 未输出）
```

#### (f) 段 5：非 zh 支 —— `[String: Bundle]` 字典查表 + `NSBundle.localizedStringForKey:value:table:`

```
10019c980: adrp x8,0x100b6a000 ; ldr x8,[x8,#0x938] ; cmn x8,#-1 ; b.ne 0x10019caf0
10019caf0: ... swift_once(0x100b6a938, 0x10018b0d98)          ; 第二次一次性初始化
10019c990: adrp x8,0x100b72000 ; ldr x24,[x8,#0xa70]           ; x24 = *(void**)0x100b72a70 = 字典 [String: Bundle]
10019c998: ldr  x8, [x24, #0x10]                               ; 字典 count / 容量
10019c99c: ldr  x25, [sp, #0x10]                               ; en.word1
10019c9a0: cbz  x8, 0x10019cab0                                ; 空字典 → 走「返回 en」兜底
10019c9a4: mov  x0, x24 ; bl 0x100976d18                        ; retain(dict)
10019c9ac: ldr  x2, [GOT 0x100b1c7d0]                          ; _$sSS4hash4intoys6HasherVz_tF  (String.hash(into:))
10019c9b4: adrp x3,0x100018000 ; add x3,x3,#0xe88              ; hash 上下文/续体
10019c9bc: mov  x0, x20 ; mov x1, x26                          ; key = cur
10019c9c8: bl   0x10018c6c0                                    ; 泛型字典查表（见下）
10019c9cc: tbz  w1, #0x0, 0x10019cab8                          ; 未命中 → 兜底返回 en
10019c9d0: ldr  x8, [x24, #0x38]                               ; values 数组
10019c9d4: ldr  x8, [x8, x0, lsl #3]
10019c9d8: bl   0x100976b2c                                    ; _objc_retain_x8 → x20 = Bundle
...
10019c9f0: ldp  x22, x21, [sp]                                 ; x22 = key.word0, x21 = key.word1
10019c9f4: mov  x24, x21
10019c9f8: cbnz x21, 0x10019ca0c                               ; ★ key 非空 → 用 key 当 forKey
10019c9fc: mov  x0, x25 ; bl 0x100976d18                        ; key 为空 → 改用 en
10019ca04: mov  x22, x19 ; mov x24, x25                        ; x22/x24 = en
10019ca0c: mov  x0, x21 ; bl 0x100976d18
10019ca14: mov  x0, x22 ; mov x1, x24 ; bl 0x100974948          ; → NSString（= forKey 实参）
10019ca2c: mov  x0, x19 ; mov x1, x25 ; bl 0x100974948          ; → NSString（= value 实参，恒 en）
10019ca3c: mov  x0,#0x6f4c ; movk …,lsl16 ; …                  ; ┐ "Localizable"
10019ca58: bl   0x100974948                                    ; ┘ → @"Localizable"（table）
10019ca60: ldr  x1, [GOT 0x100b64ee8]                          ; sel "localizedStringForKey:value:table:"（rebase→0x100ab73fd）
10019ca68: mov  x0, x20                                        ; receiver = Bundle
10019ca6c: mov  x2, x21                                        ; arg0 = forKey
10019ca70: mov  x3, x19                                        ; arg1 = value
10019ca74: mov  x4, x22                                        ; arg2 = table
10019ca78: bl   0x100976964                                    ; _objc_msgSend
10019ca80: bl   0x100976a54                                    ; _objc_retainAutoreleasedReturnValue
10019ca88..0x10019ca94: 释放 4 个临时对象（x20/x21/x19/x22）
10019ca98: bl   0x10097496c                                    ; _unconditionallyBridgeFromObjectiveC → (x24,x25)
10019caac: b    0x10019c958                                    ; 返回
```

`0x10018c6c0`（0x78 B）＝ **字典查表的哈希前半段**：`Hasher._seed([x20+0x28])` → `blr x19`（= `String.hash(into:)`）→ `Hasher._finalize()` → `br x3`（跳到真正的查表续体 `0x100018e88`）。注意它用 **`x20` 作非标准入参**（`mov x21,x20; ldr x0,[x20,#0x28]`），调用方 `0x10019c9c4 mov x20,x24` 正好把字典塞进 x20 —— 这是 Swift 专用化泛型方法的一种 ABI 形态。

**兜底路径**（字典空/未命中）：

```
10019cab0: mov x0, x26 ; b 0x10019cac4
10019cab8: mov x0, x26 ; bl 0x100976d00      ; release(cur) 两字
10019cac4: bl   0x100976d00
10019cac8: mov  x0, x25 ; bl 0x100976d18     ; retain(en.word1)
10019cad0: mov  x24, x19                     ; x24 = en.word0
10019cad4: b    0x10019c958                  ; ★ 返回 en
```

#### (g) 还原成的 C 风格伪代码（可直接实现）

```swift
// 0x10019c810  (0x2f8 B)
// 参数: x0/x1 = zh (String) ; x2/x3 = en (String) ; x4/x5 = key (String, 可空)
// 返回: x0/x1 = String
func L(_ zh: String, _ en: String, _ key: String) -> String {
    // --- 段2: @Observable 读取（ObservationRegistrar.access ×2）---
    let store = AppLanguageStore.shared                 // *(0x100bd8c48)
    let sel   = store._selection                        // [store+0x10], 1 字节（access(\._selection)）
    let prefs = store._preferredLanguages               // [store+0x18], [String]（access(\._preferredLanguages)）
    // --- 段3: 当前生效语言 ---
    let cur: String = resolveLanguage(selection: sel, preferred: prefs)   // 0x10018aafc
    if cur == "zh-Hans" { return zh }                                     // 0x10019c91c..c944
    // --- 段4/5: 非中文 → 本地化表 ---
    if let bundle = localizedBundles[cur] {                               // 0x100b72a70: [String: Bundle]
        let k = key.isEmpty ? en : key
        return bundle.localizedString(forKey: k, value: en, table: "Localizable")
    }
    return en                                                             // 兜底
}
```

**语义归纳（业务）**：`L` 是「**中文直出、其它语言查 Localizable 表、表里没有就英文**」的三参本地化助手。有意思的是**中文不查表**（硬编码中文文案），只有非 zh-Hans 才走 `NSBundle`；第三参 key 用于「同一个英文文案在不同位置需要不同译法」的场景，缺省（空串）时退化为「用英文文案本身当 key」。

#### (h) 现实调用点（本轮第 4 条点名相关）

`0x1002d5934` 的「找不到 block」分支（`0x1002d5dc4`）：

```
1002d5dc4: mov  x8, #0x6b ; movk x8, #0xe900, lsl #48     ; x8 = "autoBlock".word1
1002d5dcc: mov  x0, #0xade6 ; movk x0,#0xe6a3,lsl16 ; movk x0,#0x8796,lsl32
                                                          ; x0 = 0x8796e6a3ade6 → LE e6 ad a3 e6 96 87 = "正文"
1002d5dd8: mov  x2, #0x614d ; movk x2,#0x6e69,lsl16 ; movk x2,#0x5420,lsl32 ; movk x2,#0x7865,lsl48
                                                          ; x2 = "Main Text".word0
1002d5de8: add  x3, x8, #0x9                              ; x3 = 0xe900000000000074 ("Main Text".word1, len 9)
1002d5dec: mov  x1, #-0x5a00000000000000                  ; 0xa600000000000000 ("正文".word1, 0xA6 ⇒ 6 字节 UTF-8 小串)
1002d5df0: ldur x4, [x29, #-0xa8]                         ; key = chapterTitle
1002d5df4: mov  x5, #0x0                                  ; key.word1 = 0（空串）
1002d5df8: bl   0x10019c810                               ; L("正文", "Main Text", chapterTitle)
1002d5dfc: mov  x19, x0 ; mov x20, x1                     ; 返回值 → 最终返回
```

⇒ TOC 标题在该分支上是 **`L("正文", "Main Text", chapterTitle)`**：中文界面恒得「正文」，非中文界面查 `Localizable` 的 `chapterTitle` 键（key 为空时用 `"Main Text"`），表里没有则得 `"Main Text"`。这与「目录/正文」的业务含义完全吻合。

**同族函数**：`0x10019cc70`（0xc0+ B）是两参版包装：`x0/x1`、`x2/x3` 就位后 `mov x4,#0; mov x5,#0; bl 0x10019c810`（`0x10019ccf0..0x10019ccf8`），即 `L(zh, en, "")` 的对外入口。

---

### 2.2 U-30-B：`SavedTextRow.openIdentifier`(#9) / `deleteIdentifier`(#10) 的写入点与字符串来源

#### (a) 先补静态前置：`SavedTextRow` 的 metadata 是 Singleton，FOV 由 completion function 运行期算

`r412c_desc.py 0x1009da85c` 给出 `flags=0x00010051`（`MetadataInitialization = 1 = Singleton`）→ metadata 记录静态存在，但**字段偏移向量（FOV）由完成函数在运行期填**。本轮把这条链走完了：

```
0x1002f33b4  ← SavedTextRow 的 metadata accessor（descriptor.accessFn，0x14 B）
   1002f33b4: adrp x1, 0x100b79000 ; add x1,x1,#0xc90     ; x1 = 0x100b79c90（SingletonMetadataCache）
   1002f33bc: adrp x2, 0x1009da000 ; add x2,x2,#0x85c     ; x2 = 0x1009da85c（SavedTextRow 描述符）
   1002f33c4: b    0x10002aad8                            ; = swift_getSingletonMetadata 懒加载包装
0x10002aad8:
   10002aadc: ldr x0,[x1] ; cbz→ ; 10002aafc: bl 0x100976eec   ; _swift_getSingletonMetadata
```

`TargetSingletonMetadataInitialization`（`/tmp/r380/Metadata.h` L3940-3963）就挂在描述符尾部：

```
desc 0x1009da85c + 0x1c → 0x1009da878 : rel32 0x19f418  → 0x100b79c90  = InitializationCache
desc 0x1009da85c + 0x20 → 0x1009da87c : rel32 0x19f434  → 0x100b79cb0  = IncompleteMetadata（就是 address point）
desc 0x1009da85c + 0x24 → 0x1009da880 : rel32 0xff91df38 → 0x1002f87b8 = ★ CompletionFunction
```

`0x1002f87b8`（0xc8 B）：

```
1002f87e8: mov  w0, #0x13f ; bl 0x1009727c4        ; Foundation.Date metadata accessor（字段 3 的类型）
1002f8828: add  x3, sp, #0x8                       ; fieldTypes 数组（11 项，VWT/布局指针混合）
1002f882c: add  x4, x19, #0x10                     ; fieldOffsets = md + 0x10
1002f8830: mov  x0, x19                            ; metadata
1002f8834: mov  w1, #0x100                         ; flags
1002f8838: mov  w2, #0xb                           ; ★ numFields = 11
1002f883c: bl   0x100976fb8                        ; _swift_initStructMetadata
```

⇒ **`SavedTextRow` 共 11 字段，FOV 起始 = `md + 0x10`**（Swift struct metadata 布局：`+0x00` kind=`0x200`、`+0x08` descriptor、`+0x10` 起 FOV）。静态内存 `0x100b79cb0` 里只能看到前 3 槽（`[0]=0,[1]=0x10,[2]=0x20`），`0x100b79cc8` 之后全 0，其余 8 槽（含 #9/#10）**运行期才被 `swift_initStructMetadata` 写入**。

**字段表（`r412c_desc.py 0x1009da85c`，字段名来自 FieldDescriptor `0x100aa7978`）**：

| idx | 名字 | flags | mangled 类型（typeref 地址上的串） | 静态 FOV | 推得偏移 |
| --- | --- | --- | --- | --- | --- |
| 0 | `title` | 0x0 | `0x1009ea5de` → `"SS"` = `Swift.String` | 0x00 | 0x00 |
| 1 | `excerpt` | 0x0 | `"SS"` | 0x10 | 0x10 |
| 2 | `note` | 0x0 | `0x100a5ce5c` | 0x20 | 0x20 |
| 3 | `createdAt` | 0x0 | `0x100a5cdf8` = `Foundation.Date` | 运行期 | 0x30 |
| 4 | `primaryColor` | 0x0 | `0x100a78b6c` | 运行期 | 0x38 |
| 5 | `secondaryColor` | 0x0 | 同上 | 运行期 | 0x40 |
| 6 | `dividerColor` | 0x0 | 同上 | 运行期 | 0x48 |
| 7 | `onOpen` | 0x0 | `0x100a5d43c`（闭包 16 B） | 运行期 | 0x50 |
| 8 | `onDelete` | 0x0 | `0x100a5cd20`（闭包 16 B） | 运行期 | 0x60 |
| 9 | **`openIdentifier`** | **0x2 = var** | `0x1009ea5de` → **`"SS"` = `Swift.String`** | 运行期 | 0x70 |
| 10 | **`deleteIdentifier`** | **0x2 = var** | `"SS"` = `Swift.String` | 运行期 | 0x80 |

**两条要点**：① 两字段类型是**非可选 `String`**（mangled `SS`，不是 `SSSg`），所以「没有标识符」的表示是**空串**而不是 nil；② `flags=0x2` = **var**（可变），所以它们一定在构造之后可能被改。

#### (b) 4 个写入点（全镜像穷举）

**穷举方法**：`SavedTextRow` 的 md 只有一个（`0x100b79cb0`），任何字段读写都要么 `bl 0x1002f33b4`（metadata accessor），要么从别的保存点取 md。先 `rg 'bl\s+0x1002f33b4' full.asm` 得 **7 个调用点**，逐个展开；再对每条 `ldrsw xN,[xMd,#0x34]`（字段 9）`/ #0x38`（字段 10）登记。7 个调用点是：`0x10008ecbc`、`0x10008f36c`、`0x1002d5524`、`0x1002d629c`、`0x1002dfe88`、`0x1002e0280`、`0x1002e0b60`，分属 7 个函数（下表的 4 个构造器 + 3 个读者）。

| 写入点 | 所在函数（size） | 槽 | 指令原文 | 写入值 |
| --- | --- | --- | --- | --- |
| `0x1002d65fc` | `0x1002d618c`（0x550 B，**TOC 行构造器**，`0x1002d62e8 bl 0x1002d5934` 取 title） | #9 | `ldrsw x8,[x21,#0x34]` / `add x8,x22,x8` / `mov x9,#-0x2000000000000000` / **`stp xzr,x9,[x8]`** | `""`（空串） |
| `0x1002d6608` | 同上 | #10 | `ldrsw x8,[x21,#0x38]` / `add x8,x22,x8` / **`stp xzr,x9,[x8]`** | `""`（空串） |
| `0x1002d5854` | `0x1002d5418`（0x51c B，另一处的行构造器，体形与上者几乎相同） | #9 | `ldrsw x8,[x21,#0x34]` / `add x8,x22,x8` / `mov x9,#-0x2000000000000000` / **`stp xzr,x9,[x8]`** | `""`（空串） |
| `0x1002d5860` | 同上 | #10 | `ldrsw x8,[x21,#0x38]` / `add x8,x22,x8` / **`stp xzr,x9,[x8]`** | `""`（空串） |
| `0x10008ed58` | `0x10008e658`（0x798 B，**EPUB 书签行构造器**） | #9 | `ldrsw x8,[x20,#0x34]` / `add x8,x19,x8` / **`stp x27,x28,[x8]`** | `"epub.bookmark.open." + UUID().description` |
| `0x10008ed64` | 同上 | #10 | `ldrsw x8,[x20,#0x38]` / `add x8,x19,x8` / **`stp x21,x24,[x8]`** | `"epub.bookmark.delete." + UUID().description` |
| `0x10008f820` | `0x10008f1f4`（0x784 B，**EPUB 批注行构造器**） | #9 | `ldrsw x8,[x28,#0x34]` / `add x8,x26,x8` / **`stp x22,x23,[x8]`** | `"epub.annotation.open." + UUID().description` |
| `0x10008f82c` | 同上 | #10 | `ldrsw x8,[x28,#0x38]` / `add x8,x26,x8` / **`stp x20,x21,[x8]`** | `"epub.annotation.delete." + UUID().description` |

`0xE000000000000000` 是 Swift **空小串**（`_StringObject.empty`：`countAndFlags = 0`，`_object = 0xE0<<56`，`0xE0|len` 中 len=0），所以 `stp xzr, 0xe000000000000000` = `String("")`，**不是** `.none`（这与字段类型 `SS` 非可选一致）。

#### (c) 字符串来源逐条取证 —— 书签版 `0x10008e658`

```
10008eb58: mov  x19, #-0x2000000000000000        ; 空小串 word1
10008eb60..68: 把 (xzr, x19) 写进栈上临时 String 槽（当前为空串）
10008eb6c: sub  x20, x29, #0x150
10008eb70: mov  w0, #0x15 ; bl 0x100975908       ; _StringGuts.grow(21) —— 预分配 21 字节（"epub.bookmark.open." 长度）
10008eb84: adrp x8, 0x1009b2000 ; add x8,x8,#0xe70     ; ★ CSTR 'epub.bookmark.open.'
10008eb8c: sub  x8, x8, #0x20                           ; 相对那个 32 B「不可变字面量头」回退
10008eb90: orr  x8, x8, #0x8000000000000000             ; 打上「immortal」标记（bit63）
10008eb94: mov  x21, #0x13 ; movk x21, #0xd000, lsl #48 ; x21 = 0xd000000000000013 = 长度 19 | 字面量旗标
10008eba0: stur x21, [x9, #-0x100]                      ; 写 word0（count=19）
10008eba8: stur x8,  [x9, #-0x100]                      ; 写 word1（immortal 指针）
10008ebac: mov  x0, #0x0 ; bl 0x100972824               ; Foundation.UUID metadata accessor
10008ebb4: mov  x24, x0
10008ebc0: adrp x0,0x100b6f000 ; add x0,x0,#0xcf8       ; witness 缓存槽
10008ebc8: adrp x2,0x100b19000 ; ldr x2,[x2,#0x760]     ; GOT _$s10Foundation4UUIDVs23CustomStringConvertibleAAMc
10008ebd0: bl   0x100026200                             ; → x25 = UUID : CustomStringConvertible witness
10008ebe4: bl   0x100975ddc                             ; ★ CustomStringConvertible.description.getter (UUID)
10008ebe8: mov  x27, x1                                 ; description.word1
10008ebf0: bl   0x100974c60                             ; _String.append(_: String)  → "epub.bookmark.open.<desc>"
10008ec00: ldur x27, [x8, #-0x100]                      ; ★ openIdentifier.word0
10008ec08: ldur x28, [x8, #-0x100]                      ; ★ openIdentifier.word1
...（同法构造第二条）
10008ec30: adrp x8, 0x1009b2000 ; add x8,x8,#0xe90     ; ★ CSTR 'epub.bookmark.delete.'
10008ec40: add  x9, x21, #0x2                           ; 长度 19+2 = 21
10008ec6c: bl   0x100974c60                             ; append(UUID.description)
10008ec7c: ldur x21, [x8, #-0x100]                      ; ★ deleteIdentifier.word0
10008ec84: ldur x24, [x8, #-0x100]                      ; ★ deleteIdentifier.word1
...
10008ed50: ldrsw x8, [x20, #0x34] ; add x8, x19, x8 ; stp x27, x28, [x8]   ; row.openIdentifier = 上面第一条
10008ed5c: ldrsw x8, [x20, #0x38] ; add x8, x19, x8 ; stp x21, x24, [x8]   ; row.deleteIdentifier = 上面第二条
```

常量地址核验（`r424e_ref.py str`）：`0x1009b2e70` = `'epub.bookmark.open.'`（19 B）、`0x1009b2e90` = `'epub.bookmark.delete.'`（21 B）。这与 `grow(21)` / `count=19`+`+2` 三处独立数字对得上。

#### (d) 批注版 `0x10008f1f4`

```
10008f6a0: stp  xzr, x27, [x19, #0xd8]        ; 栈/局部缓冲清空（x27 = 空小串 word1）
10008f6a8: mov  w0, #0x17 ; bl 0x100975908    ; grow(23)
10008f6bc: add  x8,x8,#0xeb0                  ; ★ CSTR 'epub.annotation.open.'（21 B）
10008f6c8: mov  x9, #0x15 ; movk x9, #0xd000, lsl #48    ; count = 0x15 = 21
10008f6d0: stp  x9, x8, [x19, #0xd8]
10008f6d8: bl   0x100972824                   ; UUID metadata
10008f6f8: bl   0x100026200                   ; UUID: CustomStringConvertible witness
10008f70c: bl   0x100975ddc                   ; UUID.description
10008f718: bl   0x100974c60                   ; append
10008f724: ldp  x22, x23, [x19, #0xd8]        ; ★ openIdentifier = "epub.annotation.open." + desc
10008f730: mov  w0, #0x19 ; bl 0x100975908    ; grow(25)
10008f744: add  x8,x8,#0xed0                  ; ★ CSTR 'epub.annotation.delete.'（23 B）
10008f750: mov  x9, #0x15 ; movk x9, #0xd000, lsl #48
10008f758: orr  x9, x9, #0x2                  ; count = 0x15 + 2 = 23
10008f75c: stp  x9, x8, [x19, #0xd8]
10008f770: bl   0x100975ddc ; 10008f77c: bl 0x100974c60
10008f788: ldp  x20, x21, [x19, #0xd8]        ; ★ deleteIdentifier = "epub.annotation.delete." + desc
10008f818: ldrsw x8,[x28,#0x34] ; add x8,x26,x8 ; stp x22, x23, [x8]
10008f824: ldrsw x8,[x28,#0x38] ; add x8,x26,x8 ; stp x20, x21, [x8]
```

常量核验：`0x1009b2e70+0x20 = 0x1009b2e90`（bookmark 两串）、`0x1009b2eb0`=`epub.annotation.open.`、`0x1009b2ed0`=`epub.annotation.delete.`。

#### (e) 结论与推论

1. **`openIdentifier`/`deleteIdentifier` 的值不是来自数据（block id / bookmark id / index）**，而是**每次构造时新建的 UUID 字符串**（`Foundation.UUID.description`，`CustomStringConvertible` witness 调用）。这两个字段因此是「**本次运行期行实例的唯一 ID**」，命名（open/delete）对应「打开/删除」两个动作的标识。
2. **TOC 目录跳转那条路径**（`0x1002d5934` → `0x1002d618c`）恒写空串 ⇒ 目录页 `SavedTextRow` 的两个 identifier 字段**永远是 `""`**。
3. 字段是 `var`（flags 0x2）但**全镜像没有第 5 个写入者**（4 个构造器全覆盖 8 条 store，其他 3 个 md 调用点是读者/复制者），所以「构造后改写」在本版本里未出现。

#### (f) 读者（顺带登记，供后续轮用）

| 读点 | 函数 | 形态 |
| --- | --- | --- |
| `0x1002e0390` | `0x1002dffbc`（0x780 B） | `ldrsw x8,[x28,#0x34] / add x8,x19,x8 / ldp x20,x27,[x8]` → 取 `openIdentifier`（两字）放进 `[x29,#-0x78]` 附近的 SwiftUI 视图值；随后 `0x1002e03bc bl _swift_getOpaqueTypeConformance2`（`buttonStyley` 相关） |
| `0x1002e05b0` | 同上 | `ldrsw x8,[x8,#0x38]`（字段 10 读点，见 §四 待续） |

---

### 2.3 U-30-D：typeref `0x100988d98` 的 `A/b/C/E` = substitution（替换回引），逐字节解

**记录形态**：`0x100988d98` = `{ i32 rel32 = 0x000bb706, u32 len = 0x38 }` → 串体 `0x100988d98 + 0xbb706` = **`0x100a4449e`，len = 56**。

**56 字节原文**（`r424e_ref.py` / 脚本 `r424e_mangle.py 0x100988d98`）：

```
02196f0d00 79 4141 79 012464f9ff 01d763f9ff 79 02053f0d00 01a463f9ff 47 47
02d17a0d00 79 4141 79 416243 79 02143c0d00 4145 47 47 47 47
```

**语法依据**（`/tmp/txtr/r393a_mangling.rst`）：

```
L59-71   symbolic-reference ::= [\x01-\x17] .{4}   // 相对符号引用
L84-88   {any-generic-type, protocol} ::= '\x01' .{4}   // 直指 context descriptor
         {any-generic-type, protocol} ::= '\x02' .{4}   // 经槽间接指 context descriptor
L727     bound-generic-type ::= type 'y' (type* '_')* type* retroactive-conformance* 'G'
L1242-46 substitution ::= 'A' INDEX                 // substitution of N+26
         substitution ::= 'A' SUBST_IDX* LAST-SUBST-IDX
         SUBST-IDX ::= [a-z]      LAST-SUBST-IDX ::= [A-Z]
L1300+   AaeB // 等价于 A a e B → 连写多个替换（末位大写），例：AaeB ≡ A_A4_A0_
```

⇒ **`41`='A' 是 substitution 的引导字节**，其后小写字母是替换索引、最后一个大写字母是末索引。**它不是泛型参数占位符**：泛型参数在 Swift mangling 里是 `'x'`（depth 0 idx 0）或 `'q' GENERIC-PARAM-INDEX`（L797-798），和 `41/62/43/45` 无关。

**逐段解析表**（偏移相对串首 `0x100a4449e`；`r424e_mangle.py` 输出）：

| off | 字节 | 类型 | 解读 |
| --- | --- | --- | --- |
| 0 | `02 196f0d00` | SYM-INDIRECT | 槽 `0x100a4449e+1+0x000d6f19 = 0x100b1b3b8` → bind `_$s7SwiftUI19_ConditionalContentVMn` ⇒ **`SwiftUI._ConditionalContent`**（替换表 **[0]**） |
| 5 | `79` | `'y'` | 该 bound-generic 类型的**泛型实参表开始** |
| 6 | `41 41` | `AA` = substitution **idx 0** | 第一个实参 = `_ConditionalContent`（[0]），并随之再开一层 `'y'` |
| 8 | `79` | `'y'` | 上一行那个 `_ConditionalContent` 的实参表 |
| 9 | `01 2464f9ff` | SYM-DIRECT | `0x100a4449e+9+1+(-0x00069bdc)` = **`0x1009da8cc`** = `SavedMarksEmptyState`（替换表 **[1]**） |
| 14 | `01 d763f9ff` | SYM-DIRECT | **`0x1009da884`** = `SavedMarksList`（替换表 **[2]**） |
| 19 | `79` | `'y'` | `SavedMarksList` 的实参表 |
| 20 | `02 053f0d00` | SYM-INDIRECT | 槽 `0x100b183b8` → rebase `0x1009d91a8` = `Bookmark`（替换表 **[3]**） |
| 25 | `01 a463f9ff` | SYM-DIRECT | **`0x1009da85c`** = `SavedTextRow`（替换表 **[4]**） |
| 30 | `47` | `'G'` | 收 `SavedMarksList<Bookmark, SavedTextRow>` |
| 31 | `47` | `'G'` | 收 `_ConditionalContent<SavedMarksEmptyState, SavedMarksList<…>>`（= **L1b**） |
| 32 | `02 d17a0d00` | SYM-INDIRECT | 槽 `0x100b1bf90` → bind `_$s7SwiftUI5GroupVMn` ⇒ **`SwiftUI.Group`**（替换表 **[5]**） |
| 37 | `79` | `'y'` | `Group` 的实参表 |
| 38 | `41 41` | `AA` = idx 0 | `_ConditionalContent`（复用 [0]） |
| 40 | `79` | `'y'` | 该 `_ConditionalContent` 的实参表 |
| 41 | `41 62 43` | `AbC` = idx **1 和 2**（连写） | 实参 = `SavedMarksEmptyState`（[1]）、`SavedMarksList`（[2]）；[2] 后面紧跟 `'y'` 开自己的实参表 |
| 44 | `79` | `'y'` | `SavedMarksList` 的实参表 |
| 45 | `02 143c0d00` | SYM-INDIRECT | 槽 `0x100b180e0` → rebase `0x1009d8e54` = `TextAnnotation`（替换表 [6]，只此一次出现） |
| 50 | `41 45` | `AE` = idx **4** | 实参 = `SavedTextRow`（[4] 复用） |
| 52..55 | `47 ×4` | `'G'`×4 | 依次收：`SavedMarksList<TextAnnotation,SavedTextRow>`、`_ConditionalContent<…>`（= L1t）、`Group<…>`、最外层 `_ConditionalContent<…>` |

**替换表**（按字节流首次出现顺序建立，与回引索引完全一致，这是自校验）：

```
[0] SwiftUI._ConditionalContent   (槽 0x100b1b3b8)
[1] SavedMarksEmptyState          (0x1009da8cc)
[2] SavedMarksList                (0x1009da884)
[3] Bookmark                      (0x1009d91a8)
[4] SavedTextRow                  (0x1009da85c)
[5] SwiftUI.Group                 (槽 0x100b1bf90)
[6] TextAnnotation                (0x1009d8e54)
```

**整串解出的类型**：

```
_ConditionalContent<
    _ConditionalContent<
        SavedMarksEmptyState,
        SavedMarksList<Bookmark, SavedTextRow>          // = L1b
    >,
    Group<
        _ConditionalContent<
            SavedMarksEmptyState,
            SavedMarksList<TextAnnotation, SavedTextRow>  // = L1t
        >
    >
>
```

**与补证30 §2.3/§2.4 完全对账**：这就是 L2 的 `0xd4` B 值（`SavedMarksList<Bookmark,…>` 与 `SavedMarksList<TextAnnotation,…>` 两个分支），也是 `0x1002d4784` / `0x1002d4b20` 传给 `_ConditionalContent.init` 的 `TrueContent` 类型名。

**顺带**：`41 45`=idx 4 这条回引，是「[4] 必须是 `SavedTextRow`」的**独立校验点**——`SavedMarksList` 声明了 2 个泛型参数且第二个实参在 L1b 与 L1t 中都是 `SavedTextRow`（[4]=`SavedTextRow`），与 `SavedMarksList<A,B>` 的字段顺序（`SavedMarksList<Bookmark,SavedTextRow>` / `<TextAnnotation,SavedTextRow>`）严格一致。

---

### 2.4 U-30-A：源级 String 判定为何编译成「常量 vs 常量」（两处站点逐指令 + 静态判定）

#### (a) 两处站点的位置与字节同一性

| 站点 | 所在函数（size） | `cmp w8,#1` / 分支 | 常量比较调用 | 结果处理 |
| --- | --- | --- | --- | --- |
| A | `0x1002d5934`（0x580 B，`title(offset:chapterTitle:)`） | `0x1002d5d44 cmp w8,#1`；`0x1002d5d48 b.ne 0x1002d5d5c` | `0x1002d5d8c bl 0x100975ea8` | `0x1002d5d90 mov x19,x0`；`0x1002d5d9c tbz w19,#0x0,0x1002d5e44` |
| B | `0x1001ae56c`（0x1e4 B，闭包，`0x1002d5da4` 调用） | `0x1001ae594 cmp w8,#1`；`0x1001ae598 b.ne 0x1001ae5ac` | `0x1001ae5dc bl 0x100975ea8` | `0x1001ae5e0 mov x21,x0`；`0x1001ae5ec tbz w21,#0x0,0x1001ae654` |

两处的 12 条「常量比较」指令（各 4 条 `mov/movk` 组 + `bl` + `tbz`）**逐字节同形**，只是寄存器编号不同（A 用 `x19`、B 用 `x21`）。这证明它们是**同一个源级表达式的两次内联**（一次在 `title(offset:chapterTitle:)` 主体，一次在 `0x1001ae56c` 闭包体）。

#### (b) 站点 A 的 12 条指令原文（`r408a_fn.py 0x1002d5934 0x1002d5eb4`，本轮逐条复核）

```
1002d5d5c: mov  x0, #0x6863            ; ┐ x0 = 0x0072_6574_7061_6863
1002d5d60: movk x0, #0x7061, lsl #16   ; │ LE 字节 = 63 68 61 70 74 65 72 00
1002d5d64: movk x0, #0x6574, lsl #32   ; │        = "chapter\0"（8 字节槽里第 8 字节是 0）
1002d5d68: movk x0, #0x72,   lsl #48   ; ┘ word0(lhs) = "chapter" 前 8 字节
1002d5d6c: mov  x2, #0x7561            ; ┐ x2 = 0x636f_6c42_6f74_7561
1002d5d70: movk x2, #0x6f74, lsl #16   ; │ LE 字节 = 61 75 74 6f 42 6c 6f 63
1002d5d74: movk x2, #0x6c42, lsl #32   ; │        = "autoBloc"（前 8 字节）
1002d5d78: movk x2, #0x636f, lsl #48   ; ┘ word0(rhs) = "autoBloc"
1002d5d7c: mov  x1, #-0x1900000000000000   ; 0xe700000000000000 → 0xE7|7 = 7 字节 ASCII 小串（lhs 的 _object）
1002d5d80: mov  x3, #0x6b ; movk x3, #0xe900, lsl #48   ; 0xe90000000000006b → 0xE9|9，低字节 'k'=0x6b（rhs 的 _object）
1002d5d88: mov  w4, #0x0                   ; expecting = .equal
1002d5d8c: bl   0x100975ea8                ; _stringCompareWithSmolCheck(lhs,rhs,expecting:.equal) -> Bool
1002d5d90: mov  x19, x0
1002d5d94: mov  x0, #-0x1900000000000000   ; 释放 lhs 临时（小串 → no-op）
1002d5d98: bl   0x100976d00                ; _swift_bridgeObjectRelease
1002d5d9c: tbz  w19, #0x0, 0x1002d5e44     ; bit0==0（不相等）→ 0x1002d5e44
```

站点 B（`0x1001ae5ac..0x1001ae5ec`）：`mov x0,#0x6863 / movk 0x7061,16 / movk 0x6574,32 / movk 0x72,48`（同 `"chapter"`）、`mov x2,#0x7561 / movk 0x6f74,16 / movk 0x6c42,32 / movk 0x636f,48`（同 `"autoBloc"`）、`mov x1,#-0x1900000000000000`、`mov x3,#0x6b + movk 0xe900,48`、`mov w4,#0`、`bl 0x100975ea8` —— **字节级完全相同**。

#### (c) 静态判定：两个操作数都是编译期常量 ⇒ 恒 false

1. `x0/x1` 与 `x2/x3` 全由 `mov/movk` 立即数拼出（**无任何内存读/寄存器继承**）：`"chapter"`（7 字节 ASCII，`_countAndFlags` 高字节 `0xE7`）、`"autoBlock"`（9 字节 ASCII，`0xE9`，低字节 `'k'`）。两者长度不同（7 ≠ 9）⇒ 按 `_stringCompareWithSmolCheck` 的语义（`StringGuts` 的先比长度/位型，再逐字节）**必然返回 false**。
2. `tbz w19,#0x0, 0x1002d5e44` 因此**恒跳转**到 `0x1002d5e44`。
3. 于是 `0x1002d5da0`（`mov x20,x21; bl 0x1001ae56c` 闭包支）在站点 A **不可达**；站点 B 同理，`0x1001ae5f0` 支（`block.title == "正文"` 比较 + `L(block.title,"Text","")`）**不可达**。
4. 结论：源级 `if` 的「真」分支在 `TextBlock.type` 已知时被折叠掉，只剩「假」分支；残留的常量比较调用**不影响行为**，是纯粹的死代码。

#### (d) 为什么会出现「常量 vs 常量」：`BlockType` 枚举的 `rawValue` 判据

`TextBlock` 的第 7 个字段（FOV 槽 6）是 `type`，其 mangled 名是**符号化串** `01 774bfc ff`：

```
field record 0x100aa516c → mangled 名 @0x100a14584 = 01 774b fcff ...
  01 = 直接符号引用；rel32 = 0xfcff4b77 (=-0x300b489)
  target = 0x100a14584 + 1 - 0x300b489 = 0x1009d90fc
  → descriptor 0x1009d90fc: flags=0x00000052 kind=18(Enum) ksf=0x0
    fullname: txt_reader.BlockType
      [0] name='chapter'      ← tag 0
      [1] name='autoBlock'    ← tag 1
```

⇒ **`ldrb w8,[x21,x8]; cmp w8,#1` 就是 `block.type == .autoBlock`（tag 1）**；反过来说 `w8 != 1` 就是 `block.type == .chapter`（tag 0）。

于是整段代码是「**枚举 rawValue 的内联**」：

```
block.type（tag）
 ├─ tag == 1 (.autoBlock) ──→ 源级 String 判定被证明为 true ──→ 直接进 body（0x1002d5da0 闭包）
 │      · 0x1002d5d4c mov x0,#0x6b ; movk x0,#0xe900,lsl48 ; bl _swift_bridgeObjectRelease
 │        ↑ 这是「rawValue 那个小串临时值」的死代码释放（小串 release = no-op）
 │        ↑ 它的 word1 = 0xe90000000000006b 正是 "autoBlock"（0xE9|9 + 'k'）⇒ 该支的 rawValue = "autoBlock"
 └─ tag == 0 (.chapter) ──→ 源级 String 判定被证明为 false ──→ 0x1002d5e44（返回 chapterTitle 或 block.title）
        · 但编译器**没有把调用折掉**，只是把两边都换成了常量：
            lhs = rawValue(chapter) = "chapter"，rhs = 源级字面量 "autoBlock"
```

**源级写法的最优解释**：`if block.type.rawValue == "autoBlock" { … }`（`BlockType: String` 的默认 rawValue 即 case 名），或等价的「把 tag 映射成 case 名字符串再比较」的写法。三条独立证据：

- **lhs 常量 == tag 0 的 rawValue**（`"chapter"`）且 **rhs 常量 == 源级字面量**（`"autoBlock"`）—— 寄存器顺序 `x0/x1 = lhs`、`x2/x3 = rhs` 与 `_stringCompareWithSmolCheck(lhs, rhs, expecting:)` 一致；
- **true 支（tag==1）里被释放的临时串是 `"autoBlock"`**（`0xe90000000000006b`）⇒ 该支的 rawValue 计算结果确实是 `"autoBlock"`，与「`.autoBlock` 的 case 名」一致；
- **`BlockType` 只有两个 case**（`chapter` / `autoBlock`），所以「tag==1 时为真、tag==0 时为假」的判断正是 `rawValue == "autoBlock"`。

编译链解释（SIL 层）：`rawValue` getter 被内联成「按 tag 选字面量」的 `select`/phi → `switch_enum` 的 tag 已知（紧邻的 `cmp w8,#1`）→ **常量传播（SILConstProp / SimplifyCFG 的 jump-threading）**把 phi 折成字面量 → 真支的 `_stringCompareWithSmolCheck("autoBlock","autoBlock")` 被连带折成 true（调用消失，只剩字面量临时值的 release）→ **假支的调用没被折**（`_stringCompareWithSmolCheck` 不是可常量折叠的 instrinsic，SIL 只做操作数替换），于是留下「`"chapter"` vs `"autoBlock"`」的恒假调用。

#### (e) 给出的一行 lldb 停点（想拿运行期实证时用）

```
(lldb) br set -a 0x1002d5d8c && br set -a 0x1002d5d44
       # 命中 0x1002d5d44 后: register read w8   → 预期 0（tag=chapter 才进比较）
       # 命中 0x1002d5d8c 后: register read x0 x1 x2 x3 → 预期 "chapter" / "autoBloc"+"k"(0xe9…)
       # 单步执行到 0x1002d5d9c: register read w19 → 预期 bit0 == 0（恒假）
       # 结论断言：br 0x1002d5da0 永不命中（死支）
```

#### (f) 该函数其余出口（补证30 §2.6 的复核 + 一处更正）

按修正后的 FOV 口径（struct metadata 的 FOV 起点 = `md + 0x10`，见 §2.2(a)），`0x1002d5934` 的三处 FOV 读取实际命中的字段是：

| 指令 | 原（补证30）标注 | 本轮复核 | 依据 |
| --- | --- | --- | --- |
| `0x1002d5d3c ldrsw x8,[x24,#0x28]` | 「FOV[4]」 | **FOV[6] = `TextBlock.type`（枚举 1 字节 tag）** | `(0x28-0x10)/4 = 6`；字段表第 6 项 = `type`（`BlockType`，`ldrb` 1 字节读取与枚举 tag 吻合） |
| `0x1002d5e84 ldrsw x8,[x24,#0x18]` | 「block 第 0 字段」 | **FOV[2] = `TextBlock.title`（String）** | `(0x18-0x10)/4 = 2`；`0x1002d5e8c ldp x19,x20,[x8]` 读 16 字节 = String 两字，与 `title` 类型 `SS` 吻合 |
| `0x1001ae5fc ldrsw x8,[x19,#0x18]`（闭包） | —— | **FOV[2] = `TextBlock.title`** | 同上；紧接着 `cmp x21,"正文"`（`0x8796e6a3ade6`），即「标题 == 正文」判断 |

⇒ `0x1002d5e44` 出口的实际语义是：**`chapterTitle` 非空则用 `chapterTitle`，否则回退 `block.title`**（不是 `block.id`）。

---

## 三、更正

| 编号 | 原文（出处） | 更正后 | 依据 |
| --- | --- | --- | --- |
| **C-31-1** | 补证30 §2.6：`0x1002d5d3c ldrsw x8,[x24,#0x28]` 读的是「`TextBlock` 的 **FOV[4]**（FOV 起点 dp+0x18）」、「`0x1002d5d40 ldrb w8,[x21,x8]` 是 block 的第 5 个存储字段的 1 字节值」 | **FOV 起点是 `md + 0x10`**（struct metadata 布局：`+0x00` kind `0x200`、`+0x08` descriptor、`+0x10` 起 FieldOffsetVector；本轮由 `SavedTextRow` 的 completion function `0x1002f87b8` 里 `add x4,x19,#0x10` + `mov w2,#0xb`（11 字段）+ `bl _swift_initStructMetadata` 实证）。故 `md+0x28` = **FOV[6] = `TextBlock.type`**（`txt_reader.BlockType` 枚举，1 字节 tag），**不是 FOV[4]（`endOffset`，Int）**；`ldrb` 的 1 字节读取也因此合理（枚举 tag）。 | §2.2(a)、§2.4(d)、§2.4(f)；`r412c_desc.py 0x1009d8ecc`（字段表）+ `0x1009d90fc`（BlockType） |
| **C-31-2** | 补证30 §2.6：「`0x1002d5e84 ldrsw x8,[x24,#0x18]` → 取 block 的**第 0 个字段**」；§四 U-30-C 描述里也沿用「block.FOV[0]」 | 该槽是 **FOV[2] = `TextBlock.title`（String）**（`ldp x19,x20,[x8]` 读两字 = String，仅 `title` 匹配）；因此「`chapterTitle` 为空时回退」取到的是 **block 的标题**，不是 block 的 id。闭包 `0x1001ae5fc` 用同一槽做「标题 == 正文」判断，独立佐证。 | §2.4(f)；`r412c_desc.py 0x1009d8ecc`；`0x1001ae5fc..0x1001ae62c` |
| **C-31-3** | 补证30 §四 U-30-D：「`A/b/C/E` 是『泛型参数引用』还是『canonical specialization 标记』未定」 | **两者都不是**：它们是 Swift mangling 的 **`substitution`（替换回引）**（`r393a_mangling.rst` L1242-1246）。`AA`=idx0、`AbC`=idx1+2（连写）、`AE`=idx4。按首次出现顺序建表，索引与字节流完全自洽（7 项替换表），整串 = L2。 | §2.3 |
| **C-31-4** | 补证30 §四 U-30-C：「`0x10019c810` 只确认是一个『String 三参构造』，`0x10019c844` 起读 `__data` 全局槽、`0x10019c8a0 bl 0x100026200`、`0x10019c8b8` 调 Observation 的 access」 | 具体化：`0x100026200` 是 **witness table 懒加载器**（不是 metadata 解析）；`0x100bd8c48` = **`txt_reader.AppLanguageStore` 单例**；两次 `access` 分别访问 `\._selection`(+0x10) 与 `\._preferredLanguages`(+0x18)；返回值是单个 String；非中文分支走 `NSBundle.localizedStringForKey:value:table:`（table=@"Localizable"）并可查 `[String: Bundle]` 全局字典 `0x100b72a70`。 | §2.1 |
| **C-31-5** | 历史备注「U-30-C 可能是 `L(zh,en,key)` 三参本地化助手（待核实）」 | **核实为真**，并补第三参语义：`key` 为空时 `forKey:` 退化为 `en` 本身（`0x10019c9f8 cbnz x21`）；`value:` 恒为 `en`。中文分支**不查表**，直接返回 zh。 | §2.1(c)(f) |
| **C-31-6** | 补证30 §2.6：「`0x1002d5e44` 出口 = 返回『调用方传入的 chapterTitle，或空串时回退 block 字段 @FOV[0]』」 | 按 C-31-2：回退的是 `block.title`（FOV[2]）。其余（非空返回 chapterTitle、空串判定 `cbz x20`（word1==0））复核为真。 | `0x1002d5e44..0x1002d5ea8` |

---

## 四、未证实

| 编号 | 项 | 现状（已排除路径 + 已拿到什么） | 下一步（可执行） |
| --- | --- | --- | --- |
| **U-31-A** | 源级那行 `if` 的**具体语法形式**（`block.type.rawValue == "autoBlock"` / `String(describing: block.type)` / 自定义 `kindName` 计算属性） | **静态只能证到「按 tag 取 case 名字符串再与字面量比较」**（§2.4(d) 三条证据）。已排除：不是变量 vs 字面量（两操作数均为立即数）；不是 `switch`（无跳转表、无 hash）；不是 `Optional` 解包（走的是槽 6 而非 `getEnumTagSinglePayload`）；不是手写字面量互比（`BlockType` 两个 case 名与两常量**逐字节相同**，巧合概率可忽略）。**未能区分**：rawValue（隐式 `String` 枚举）与自定义 `var name: String { switch self … }` 计算属性——两者内联后形态一样。 | 有源码/符号时直接看 `BlockType` 定义；纯二进制侧：找 `BlockType` 的 `rawValue` getter 符号（accessFn `0x1001d32fc` 附近）或 `swift_getEnumCaseMultiPayload`/`EnumCase` 元数据；或在 lldb `br set -a 0x1002d5d44` 确认 w8 实跑取值分布（0/1）以坐实「只有两个 tag」 |
| **U-31-B** | `0x10018aafc` 的**语言匹配细则**（`0x10018a4b0(selection)` 的返回值集合、`0x10019b728` 的归一化规则、`w21 == 0x24`（`'$'`）何意） | 只走完「结构层」：先 `0x10018a4b0(sel)` 得 String 与 `"system"` 比较；system → 遍历 `preferredLanguages`（Array 缓冲区 `[+0x10]=count`、元素 `+0x20+16i`）逐项 `0x10019b728`；非 system → 用 sel 自身。`0x10018aafc` 长 0x1e0 B，本轮读了头 0x80 B + 尾部 0x40 B，**中段 `0x10018ac20..0x10018acb8` 未逐条注**。 | `r408a_fn.py 0x10018aafc 0x10018acdc` 全量读（并 `r408a_fn.py 0x10018a4b0 0x10018a500`、`0x10019b728 0x10019b800`）；或 lldb 在 `0x10019c908` 断，打印返回的 (x0,x1) 看真机语言串 |
| **U-31-C** | `AppLanguageStore._selection` 的**类型**（typeref `0x100a0a48e`）与取值集合；`_preferredLanguages` 的 `Array<String>` 定性（由遍历形态推断） | `_selection`：只知是 1 字节 tag（`ldrb w26,[x23,#0x10]`），且 `0x10018a4b0(w0=selection)` 能把它转成 String（`0x10019c908` 调 `0x10018aafc` 时 `x1 = w26`）⇒ 大概率是一个 `enum`/`Bool` 的 1 字节载荷。未 demangle `0x100a0a48e` 与 `0x100a5d1f4`。 | `python3 -c` 读 `0x100a0a48e` 处 rel32 → 目标串（本轮已写 `r424e_mangle.py` 可复用，需按「裸 mangled 串」模式解析）；`r412c_desc.py` 对 `0x1009d8bd4` 已列出字段名，可再 `r408a_fn.py 0x10018a4b0 0x10018a500` |
| **U-31-D** | 两个 identifier 的**消费者**语义（`openIdentifier` 拿去哪、`"epub.bookmark.open."+UUID` 是否用于 `NSUserActivity` / 通知 / `ScrollViewReader` 锚点） | 已登记 2 个读点：`0x1002e0390`（`ldp x20,x27` 后放入 SwiftUI 视图值，随后 `bl _swift_getOpaqueTypeConformance2` + `buttonStyley` 相关）与 `0x1002e05b0`（`ldrsw x8,[x8,#0x38]`）。**未逐条读完全部读点**（§2.2(f) 只做了 md-accessor 7 个调用点的穷举；可能还有从缓存 md 走 `ldrsw` 的读点）。 | `r408a_fn.py 0x1002dffbc 0x1002e073c` 全量；再用 `r424e_fov9.py 0x34,0x38` 的输出过滤出「mr 来自 `0x1002f33b4`」的那些站点 |
| **U-31-E** | `SavedTextRow` 11 个字段的**运行期真实偏移**（本轮用类型尺寸推的 0x00/0x10/0x20/0x30/0x38/0x40/0x48/0x50/0x60/0x70/0x80） | 静态可见的只有 FOV[0..2] = 0/0x10/0x20；其余由 `swift_initStructMetadata`（`0x1002f87b8` 调用）在运行期算。推论依据：`Date` 8 B、`Color`(SwiftUI) 8 B、闭包 16 B、`String` 16 B，且 FOV[3] 起点 0x30 与 3 个 String 占 0x30 字节吻合。**未验证**：`Color` 到底是 8 B 还是 16 B（若 16 B，则 0x50 之后的偏移全要后移 0x18）。 | lldb 打印 `0x100b79cb0+0x10` 起 11 个 int32；或静态：`r412c_desc.py` 解 `0x100a78b6c`（Color 的 mangled 名）确认是不是 SwiftUI.Color 并查其 VWT size |
| **U-31-F** | 全局字典 `0x100b72a70`（`[String: Bundle]`）的**填充来源**：只看到 `0x10018bd98` 里 `_DictionaryStorage.allocate(capacity:)` + 一次插入（`0x10019b2f4`，`w1=1`） | 未逐条读 `0x10018bd98`（其头部 0x10018bd98..0x10018c1c8），因此「key 是语言码、value 是 `.lproj` Bundle」属**推断**（依据：`0x10019c9c8` 用当前语言串当 key 查表、命中后 receiver 直接 `objc_msgSend localizedStringForKey:value:table:` 说明 value 必须是 `NSBundle`）。 | `r408a_fn.py 0x10018bd98 0x10018c240` 全量读；重点是 `0x10019b2f4` 的入参（key 串）与 Bundle 构造点 |
| 旧项 | U-28-B / U-23-B / U-26-B / U-30-A 之外的旧挂起项 | 本轮未触碰，原样挂起 | 见补证26/27/28/30 §四 |

---

## 五、脚本与产物清单

**本轮新脚本（前缀 `r424e_`，全部落 `/tmp/txtr/`）**

| 文件 | 用途 | 用法 / 要点 |
| --- | --- | --- |
| `r424e_ref.py` | 只读内存视图：`mem <addr> <len>` 打原始字节 + 8 字节字，并把 `r171_fixups.pkl['fix']` / `r358_binds.json` 的 rebase/bind 注到行尾；`str` 读 C 串；`slot` 查一个槽；`xref` 全 full.asm 找 bl 目标 | `python3 r424e_ref.py mem 0x1009da85c 0x30`；`python3 r424e_ref.py str 0x1009b2e70 40`。**注意**：`FIX`/`BINDS` 的键类型不同（FIX 是 int、BINDS 是 `'0x…'` 串），脚本里两种都试 |
| `r424e_global.py` | **adrp+ldr/str 的全局访问扫描器**：跟踪寄存器里的 adrp 页，把 `ldr/str [xN,#imm]` 折算成绝对地址并与目标地址比对，输出「指令地址 / 指令 / 绝对地址 / 所在函数起点」。`--r` 只看读、`--w` 只看写 | `python3 r424e_global.py 0x100bd8c48,0x100b72a70`（本轮：`0x100bd8c48` 44 处引用、`0x100b72a70` 仅 `0x10018c220` 一处写入）。全量扫 101 MB 约 3-5 分钟 |
| `r424e_calls.py` | 扫 `bl/b <target>` 的**全部调用点**并回溯 `x0..x5`：从函数起点到调用点做前向立即数传播（mov/movz/movk 链），把 `(word0,word1)` 解码成 Swift 小串文本（`0xE0|len`=ASCII、`0xA0|len`=UTF-8、`0xD0…`=长字面量） | `python3 r424e_calls.py 0x10019c810 30`（共 **465** 个调用点，其中 `bl` 451、尾调用 `b` 14）。**已知局限**：遇到 `orr x0,x20,#imm` 之类复合写法时解不出（显示 `x0=?`），`movk` 低位由 `mov` 提供的链在前面几轮里已修（若出现 `00 00` 尾巴是 `mov` 未命中窗口） |
| `r424e_fov9.py` | 全镜像扫 `ldrsw xN,[xM,#0x34]` / `#0x38`（`SavedTextRow` FOV 槽 9/10）候选并打印后 4 条指令，用于穷举 identifier 的读写点 | `python3 r424e_fov9.py 0x34,0x38`（共 1356 条 `ldrsw`，过滤出后随 `add/str/ldp` 的候选；本轮真正命中的 4 个构造器在 `0x10008exxx` / `0x1002d5xxx` 段） |
| `r424e_mangle.py` | **符号化 mangled 名解析器**：读 `{i32 rel32, u32 len}` 记录 → 串体；逐字节分类 `01/02`+rel32（直/间接符号引用，解析到描述符名或 `Mn` bind 名）、`[A-Z]/[a-z]`（**substitution 回引**，按 `A SUBST_IDX* LAST-SUBST-IDX` 拆索引）、`79`='y'、`47`='G'、`5f`='_'；**按字节流首次出现顺序自动建替换表**并回填名字 | `python3 r424e_mangle.py 0x100988d98`（本轮主要用它证 U-30-D；输出见 §2.3）。**注意**：`desc_name` 的相对指针基址是「字段自身 = desc+8」，早期写成 `desc + s32` 会得到 8 字节错位名（如 `oryItem`），已修 |

**本轮新增只读产物（写到 `/tmp/txtr/` 的中间件，可弃）**

| 文件 | 内容 |
| --- | --- |
| `r424e_u30c_fn.txt` | `0x10019c810..0x10019cb08` 的 `r408a_fn.py` 注解 dump（190 行，§2.1 的全部指令原文来源） |
| `r424e_rowctor.txt` | `0x1002d618c..0x1002d66dc`（TOC 行构造器，0x550 B）注解 dump（340 行；§2.2(b) 的 `0x1002d65fc` / `0x1002d6608` 两条 `stp` 就在其中） |
| `r424e_fn8e658.txt` | `0x10008e658..0x10008ed90`（书签行构造器）注解 dump（§2.2(c) 的 `epub.bookmark.*` + UUID 链路） |
| `r424e_fn8f1f4.txt` | `0x10008f1f4..0x10008f978`（批注行构造器）注解 dump（§2.2(d) 的 `epub.annotation.*` 链路） |

**复用（只读，未改动）**：`r408a_fn.py`（函数体注解 dump）、`r326_dump.py`（区间 dump，**会漏 ret**，涉及函数尾/边界一律用 `r424e_ref.py mem` 复核原始字节）、`r412c_desc.py`（描述符 + 字段名 + typeref 地址，本轮用它拿到 `AppLanguageStore` / `BlockType` / `TextBlock` / `SavedTextRow` 四张表）、`r176_fstarts.json`（函数边界唯一来源）、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`/tmp/r380/Metadata.h`（`TargetSingletonMetadataInitialization` L3940-3963）、`r393a_mangling.rst`（`substitution` 语法 L1242-1246、`bound-generic-type` L727、`any-generic-type` L596-603、泛型参数 `'x'`/`'q'` L797-798）。

**关键地址速查（本轮定案，供后续轮直接引用）**

| 对象 | 地址 / 值 |
| --- | --- |
| `0x10019c810` = `L(_ zh: String, _ en: String, _ key: String) -> String` | 0x2f8 B；唯一 `ret` @`0x10019c97c`；返回汇合点 `0x10019c958` |
| `0x10019cc70` = 两参包装 `L(zh,en,"")` | `0x10019ccf0 mov x4,#0; mov x5,#0; bl 0x10019c810` |
| `"zh-Hans"` 常量（站点内） | `x27=0x0073_6e61_482d_687a` + `0xe700000000000000`；比较点 `0x10019c91c..0x10019c928` |
| `AppLanguageStore` 单例指针全局槽 | `0x100bd8c48`（`0x10019c868` 读） |
| `AppLanguageStore` 描述符 / accessFn | `0x1009d8bd4` / `0x10018baf4`（→ `swift_getSingletonMetadata`） |
| 两个 KeyPath 描述符 | `0x10097fda8`（第一次 access，紧跟读 `[store+0x10]` ⇒ 对 `\._selection`）、`0x10097fdd0`（第二次 access，紧跟读 `[store+0x18]` ⇒ 对 `\._preferredLanguages`）。**对应关系按「access 位置 ↔ 随后读取的偏移」推定**；keypath 自身的 mangled 名未解出（keypath pattern 的 `u32@+0` 是 `0x00234b08`，不落在 `_$s…` 串上），见 §四 |
| `Observable` conformance 描述符 / witness 缓存槽 | `0x10097fd88` / `0x100b7f1a0`；`0x100026200` = witness 懒加载器 |
| `ObservationRegistrar.access` 桩 | `0x100972b48`；`_swift_getKeyPath` 桩 `0x100976e98` |
| 语言解析函数 | `0x10018aafc`（0x1e0 B）；子函数 `0x10018a4b0`（selection→String）、`0x10019b728`（单项语言码归一化） |
| `[String: Bundle]` 全局字典槽 / 写入点 | `0x100b72a70` / `0x10018c220`（fn `0x10018bd98`） |
| 字典查表 helper | `0x10018c6c0`（哈希段，x20 = 字典、x3 = 续体 `0x100018e88`） |
| `"Localizable"` 小串 / 选择子 | `0x10019ca3c..ca58`（`0x6f4c/0x6163/0x696c/0x617a` + `0xeb`）；GOT `0x100b64ee8` → `'localizedStringForKey:value:table:'`（`0x100ab73fd`） |
| `SavedTextRow` desc / md / Singleton cache / completion | `0x1009da85c` / `0x100b79cb0` / `0x100b79c90` / `0x1002f87b8`（`swift_initStructMetadata(numFields=11, offsets=md+0x10)` @`0x1002f883c`） |
| `SavedTextRow` md accessor | `0x1002f33b4`（7 个调用点：`0x10008ecbc`、`0x10008f36c`、`0x1002d5524`、`0x1002d629c`、`0x1002dfe88`、`0x1002e0280`、`0x1002e0b60`） |
| identifier 4 个写入者 | `0x1002d618c`（空串）、`0x1002d5418`（空串）、`0x10008e658`（epub.bookmark.*）、`0x10008f1f4`（epub.annotation.*） |
| identifier 前缀常量 | `0x1009b2e70` `epub.bookmark.open.`、`0x1009b2e90` `epub.bookmark.delete.`、`0x1009b2eb0` `epub.annotation.open.`、`0x1009b2ed0` `epub.annotation.delete.` |
| UUID 链路 | `0x100972824`（UUID metadata）、GOT `0x100b19760`（`UUID: CustomStringConvertible` conformance）、`0x100975ddc`（`CustomStringConvertible.description` 调用）、`0x100974c60`（`String.append(_:)`）、`0x100975908`（`_StringGuts.grow`） |
| `TextBlock` 字段表（9 字段） | `id`(0) `bookId`(1) `title`(2) `startOffset`(3) `endOffset`(4) `index`(5) **`type`(6)** `chapterStartOffset`(7) `continuesParagraph`(8)；desc `0x1009d8ecc` |
| `BlockType` 枚举 | desc `0x1009d90fc`（kind 18 Enum），cases `[0] chapter` / `[1] autoBlock`；`TextBlock.type` 的 mangled 名 @`0x100a14584` = `01 774bfcff` → `0x1009d90fc` |
| 常量比较站点 | `0x1002d5d8c`（站点 A）/ `0x1001ae5dc`（站点 B）；`bl 0x100975ea8` = `_stringCompareWithSmolCheck`；`tbz` @`0x1002d5d9c` / `0x1001ae5ec` |
| 12 条同形常量指令 | `0x1002d5d5c..0x1002d5d9c` ≡ `0x1001ae5ac..0x1001ae5ec`（`"chapter"` `0x0072_6574_7061_6863`+`0xe7…`；`"autoBlock"` `0x636f_6c42_6f74_7561`+`0xe9…6b`） |
| typeref 记录 → 类型（沿用补证30） | `0x100988d98` = L2（56 B @`0x100a4449e`）；替换表见 §2.3 |

（本轮报告结束）
