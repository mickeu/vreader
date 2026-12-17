# TOC 目录跳转专项 · 补证 7（第 205 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff，基址 0x100000000）。
承接：`TOC目录跳转专项-补证6.md`（180b）§6.1 三处 ENI 读点、§9 未证实 1/2/3。
函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信来源）。dump 器：`r197_dump2.py`。

本轮两件事：
1. **R1 `0x10001ee8c`** 所在函数 `0x10001edd8`（size 0x3a4）的 fragment 变换规则 —— 逐条指令还原（§2）。
2. **R2 `0x100070b14`** 所在函数 `0x1000706f8`（Coordinator 方法，size 0x730）的完整语义 —— 「按 path 匹配」的后半段（§3）。

（草稿建立于开工，以下各节随取证追加）

## 1. 前提复核（沿用补证 6，本轮不改）

| 项 | 值 |
|---|---|
| ENI 布局 | title@0x00 / path@0x10 / fragment@0x20 / depth@0x30，sizeof 0x38；fragment 类型串 `SSSg` = `String?` |
| 三处读点 | R1 `0x10001ee8c`（函数 `0x10001edd8`）/ R2 `0x100070b14`（函数 `0x1000706f8`）/ R3 `0x10009829c`（函数 `0x1000980b8`） |
| 约定 | 本系列报告里的 `0x100b1xxxx` 类地址 = adrp 结果再 add 之后的真实 VA（9 位十六进制），例如 `adrp x2,0x100b1e000; add x2,x2,#0xdc8` → `0x100b1edc8` |

---

## 2. R1 `0x10001ee8c` —— fragment 变换规则**已完全解出**（本轮硬结论）

### 2.0 结论先行

**R1 与「TOC 目录跳转」无关 —— 它是「打印/导出 PDF 的打印源（PrintSource）映射」**。函数 `0x10001edd8` 是一个纯函数：

```
func remapForPrint(items: [EbookNavigationItem],                    // x0
                   sources: UnsafePointer<[EPUBPrintSource]>,        // x1 = &某个 Array<EPUBPrintSource>
                   seen: UnsafeMutablePointer<Set<String>>)          // x2 = &去重集合
    -> [EbookNavigationItem]
```

它对每个 `item` 做三件事：

1. **按 `item.path == source.path` 在 `sources` 里找第一条匹配的 `EPUBPrintSource`**；找不到 → **原样拷贝**该 ENI（title/path/fragment/depth 一字不改）。
2. 找到了且 `source.path == source.readingPath` → 也是**原样拷贝**（不改 fragment）。
3. 找到了且 `source.path != source.readingPath` → **改写两项**：`item.path = source.readingPath`（`0x10001ef64`）×`item.fragment = "jingye-source-\(source.member)" + (原fragment.isEmpty ? "" : "-\(原fragment)")`；`title/depth` 不变；并且**用 `"\(source.section):\(normalize(item.title))"` 作为去重键**，键已存在则**丢弃该元素**。

`jingye-source-<N>` 正是打印 HTML 里的锚点 id 前缀（`0x1009aa310` = `" id=\"jingye-source-"`，`0x1009aa2f0` = ` data-jingye-print-member="`）。所以 R1 是把「TOC 里的锚点」翻译成「打印文档里的锚点」。

### 2.1 关键数据结构：`EPUBPrintSource`（本轮新解，0x50 字节）

| 项 | 值 |
|---|---|
| 类型描述符 | `0x1009d7620`：`flags=0x51`（kind 17=Struct）/ parent `0x1009d7264` / name `0x100979776` = ASCII **`EPUBPrintSource`** / fields `0x100aa21a4` / numFields **8** / FieldOffsetVectorOffset=2 |
| 元数据 | `0x100b1edc8`：`+0x00=0x200`、`+0x08`→描述符、`+0x10` 起偏移向量 `0x00,0x10,0x18,0x20,0x28,0x30,0x40,0x48` → sizeof **0x50** |
| 证据 | `0x1000298f8 bl 0x10002883c`（手工拷贝 0x00/0x10/0x20/0x30/0x40 + 两次 `swift_bridgeObjectRetain`，步长恰 0x50）；R1 里 `add x23,x8,#0x50` 步进 |

字段表（FieldDescriptor `0x100aa21a4`，12B/条，name/type 各相对自己）：

| idx | 偏移 | 名字 | 类型串 | 类型 |
|---|---|---|---|---|
| 0 | 0x00 | `path` | `SS` | String |
| 1 | 0x10 | `originalSection` | `Si` | Int |
| 2 | 0x18 | `section` | `Si` | Int |
| 3 | 0x20 | `member` | `Si` | Int |
| 4 | 0x28 | `count` | `Si` | Int |
| 5 | 0x30 | `readingPath` | `SS` | String |
| 6 | 0x40 | `start` | `Sd` | Double |
| 7 | 0x48 | `length` | `Sd` | Double |

### 2.2 逐条指令（`0x10001edd8`，size 0x3a4，232 条；完整 dump 见 `/tmp/txtr/r205_R1.txt`）

**入口 / 快速返回**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10001edf8` | `stp x21, x2, [sp, #0x8]` | 保存 caller x21，并把 **x2（&seen）存到 `[sp,#0x10]`**（后面 `0x10001f024 ldr x20,[sp,#0x10]` 取回作 swiftself） |
| `0x10001ee00` | `ldr x23, [x0, #0x10]` | x23 = items.count（Array 缓冲头 count@0x10） |
| `0x10001ee04` | `cbz x23, 0x10001f140` | count==0 → 取 `__swiftEmptyArrayStorage` 直接返回空数组 |
| `0x10001ee14` | `ldr x8, [0x100b1d970]` | `__swiftEmptyArrayStorage`，作为结果数组初值存 `[sp,#0x30]` |
| `0x10001ee1c` | `add x8, x0, #0x20` | **元素基址 = 缓冲 + 0x20**（`stp x8, x23, [sp,#0x18]` 存 {基址, count}） |

**主循环（i = x28）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10001ee60/64` | `cmp x28,x23; b.hs 0x10001f174(brk)` | 越界陷阱 |
| `0x10001ee74/78` | `mov w9,#0x38; madd x8,x28,x9,x8` | 步长 0x38 → ENI |
| `0x10001ee7c/80/84` | `ldp x11,x9,[x8]` / `str x11,[sp,#0x58]` / `stur x9,[x29,#-0x48]` | **title**：word0→`[sp,#0x58]`，word1(对象)→`[sp+0x110-8]`=`x29-0x48` |
| `0x10001ee88` | `ldp x26, x22, [x8, #0x10]` | **path**：word0→x26，word1→x22 |
| **`0x10001ee8c`** | **`ldp x9, x24, [x8, #0x20]`** | **fragment（String?）两字**：word0→x9→`[sp,#0x60]`（`0x10001ee90`），word1(对象)→x24 |
| `0x10001ee94/98` | `ldr x8,[x8,#0x30]`；`stp x8, x10, [sp,#0x38]` | **depth** → `[sp,#0x38]`；同时把 i+1（x10）存 `[sp,#0x40]`/`[sp,#0x48]` |

> 注意：fragment 的 word1（x24）**不判空**就被 `swift_bridgeObjectRetain_n(…,2)`、`swift_bridgeObjectRelease` 当作 String 对象指针来用（`0x10001ef20`、`0x10001f0e0`）。nil 时该字为 0，retain/release 对 0 是 no-op，与 `String?` 的 nil 非独立 tag 编码一致（补证6 §6 结论复证）。

**逐条回答任务书三问（R1 到底做了什么）**

| 问 | 答 | 依据 |
|---|---|---|
| 读值后**拼 URL**？ | **否**。拼的是**打印文档的锚点 id 片段** `"jingye-source-\(source.member)"`（可选 `-\(原fragment)`），不是 URL；也不碰 `path` | §2.3 `0x100016a50..a70` 的 movk 立即数 = `"jingye-source-"`；cstring `0x1009aa310` `" id=\"jingye-source-"` |
| **写回**？ | **不写回原数组**。函数返回一个**新** `[ENI]`（`0x10001f14c ldr x0,[sp,#0x30]`），原数组只读；`sources`（x1）也只读（从未 `str` 回 `[x1]`）。新数组里 **fragment 与 path 被改写**（path → `source.readingPath`），title/depth 原样；**重复键的元素直接被丢弃**（不追加） | §2.2 追加端 `0x10001f0ac/0b4/0b8/0c0`；丢弃 `0x10001f040 tbz w20,#0 → 0x10001ee28` |
| **判空**？ | **只在变换函数里判一次**：`0x100016ab0 cbz x1`（fragment.word1==0）→ 原 fragment 为空则只输出 `"jingye-source-<member>"`，非空才追加 `"-<fragment>"`。**没有**任何 `Optional` tag 读取（`String?` 无独立 tag 字节） | §2.3 |

**在 sources 里线性查 `source.path == item.path`**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10001eea0/04` | `ldr x8,[sp,#0x28]`；`ldr x8,[x8]` | x1 是**指针**（`&Array<EPUBPrintSource>`），取数组缓冲 |
| `0x10001eea8` | `ldr x9, [x8, #0x10]` | sources.count → 循环计数初值 `x28 = count+1`（`0x10001eeb0 add x28,x9,#1`） |
| `0x10001eeac` | `add x23, x8, #0x50` | 指向 element0+0x30（缓冲 0x20 + 元素 0x30） |
| `0x10001eed8/edc` | `subs x28,x28,#1; b.eq 0x10001f048` | 扫完 → **未找到**分支 |
| `0x10001eee0..0x10001eefc` | `ldur q0,[x23,#-0x30]` / `ldp q0,q1,[x23,#-0x20]` / `ldp q2,q3,[x23]` / `ldr q0,[x23]` + 4 条 `stp/str` | 把 0x50 字节的 source 拷到栈 `sp+0xc0`（+`sp+0x110` 另存一份 `readingPath`，供 `ldp x28,x23,[x29,#-0x70]` 读） |
| `0x10001ef00` | `ldr x19, [sp, #0xd8]` | x19 = `source.section`（temp+0x18） |
| `0x10001ef04..14` | `ldp x25,x20,[sp,#0xc0]`；`cmp x25,x26; b.ne`；`cmp x20,x22; b.ne` | Swift `String.==` 的指针快路径：source.path vs item.path |
| `0x10001eecc/ed0/ed4` | `mov w4,#0; bl 0x100975ea8`；`tbnz w0,#0,+FOUND` | `_stringCompareWithSmolCheck`（慢路径，同一对 String） |
| `0x10001eeb8` | `add x23,x23,#0x50` | 下一个 source |

**未找到（`0x10001f048`）→ 原样输出**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10001f048/05c` | `mov x0,x24; bl swift_bridgeObjectRetain` / `mov x0,x22; bl retain` | retain fragment.word1、path.word1（title 在 `0x10001f050` 同一处理） |
| `0x10001f060` | `str x22, [sp, #0x50]` | 新元素 path.word1 = item.path.word1（不改） |
| `0x10001f06c` | `mov x25, x24` | 新元素 fragment.word1 = item.fragment.word1（不改） |

**找到（`0x10001ef1c`）→ 先拷一份 source，再判 `path == readingPath`**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10001ef1c` | `ldp x28, x23, [x29, #-0x70]` | x28/x23 = `source.readingPath` |
| `0x10001ef44` | `bl 0x1000298f8`（→ `0x10002883c`） | `(sp+0xc0)→(sp+0x70)`：**值拷贝一个 EPUBPrintSource**（0x00/0x10/0x20/0x30/0x40 + 2×retain） |
| `0x10001ef50` | `bl 0x10002992c` | `String.initWithCopy(dst=x29-0x70, src=sp+0x70)`：取出副本的 `path` 作新 String（`0x100029940 ldr x2,[_$sSSN]` + VWT[0x10]） |
| `0x10001ef64/68` | `ldp x26, x8, [x29, #-0x70]`；`str x8,[sp,#0x50]` | **更正**：`[x29-0x70]` = `sp+0x110`，是 `0x10001eefc str q0,[x27,#0x50]` 存的 **`source.readingPath`**（不是副本的 path）⇒ 新元素 **path ← `source.readingPath`** |
| `0x10001ef6c..0x10001ef90` | `cmp x25,x28`/`cmp x20,x23`/`bl 0x100975ea8`；`tbnz w0,#0 → 0x10001f0c8` | **`source.path == source.readingPath` 则跳 0x10001f0c8：不改 fragment**（`0x100029968` 析构副本后原样追加） |

**改写分支（`0x10001ef98`，即 `source.path != source.readingPath`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10001ef98` | `add x20, sp, #0xc0` | **swiftself = 指向栈上 source 副本**（下面 `bl 0x100016a10` 要用 `self.member`） |
| `0x10001ef9c/a0/a4` | `ldr x0,[sp,#0x60]`；`mov x1,x24`；`bl 0x100016a10` | **fragment 变换 = `transform(原fragment)`**，入参是 fragment 两字 |
| `0x10001efa8/ac` | `str x0,[sp,#0x60]`；`mov x25,x1` | 新 fragment（word0→`[sp,#0x60]`、word1→x25），旧对象 `0x10001efb0 bl swift_bridgeObjectRelease(x24)` |
| `0x10001efb8` | `str x19, [sp, #0x68]` | 存 `source.section` |
| `0x10001efc0..0x10001efd0` | `ldr x0,[0x100b1cc78]`（`_$sSiN`）+ `ldr x1,[0x100b1ccc8]`（`_$sSis23CustomStringConvertiblesWP`）+ `bl CustomStringConvertible.description` | `String(describing: source.section)` |
| `0x10001efec/eff0/eff4` | `mov w0,#0x3a`；`mov x1,#-0x1f00000000000000`；`bl String.append` | 追加 **`":"`**（0x3a，单字符小串编码 `0xE1<<56`） |
| `0x10001eff8..0x10001f004` | `ldr x0,[sp,#0x58]`（title.word0）；`ldur x19,[x29,#-0x48]`（title.word1）；`bl 0x10001e820` | **标题规范化** `normalize(title)` |
| `0x10001f010` | `bl String.append` | 键串 = **`"\(source.section):\(normalize(title))"`** |
| `0x10001f01c..0x10001f028` | `ldp x1,x2,[sp,#0x70]`；`add x0,sp,#0x70`；`ldr x20,[sp,#0x10]`；`bl 0x10042dbd8` | `x20 = x2 参数`（&seen）作 swiftself → **`seen.insert(key)`**，返回 `(inserted, memberAfterInsert)`，`inserted` 在 w0 |
| `0x10001f040` | `tbz w20,#0,0x10001ee28` | **inserted==false（键重复）→ 丢掉该元素**（`0x10001ee28..0x10001ee50` 一串 `swift_bridgeObjectRelease` 后继续下一轮） |
| `0x10001f044` | `b 0x10001f0e0` | inserted==true → 释放旧串后进入追加 |

**追加端（`0x10001f06c..0x10001f0c4`，与补证6 §6.2 的写点表对齐）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10001f070/074/07c` | `ldr x0,[sp,#0x30]`；`bl swift_isUniquelyReferenced_nonNull_native`；`tbz → 0x10001f100` | Array 写时拷贝；`0x10001f100..0x10001f118` 与 `0x10001f120..0x10001f138` 两处 `bl 0x100196628` = `[ENI]` 扩容 helper |
| `0x10001f0a8/0ac` | `ldur x9,[x29,#-0x48]`；**`stp x22, x9, [x8, #0x20]`** | 新元素 **title** = `(x22, title.word1)`，x22 于 `0x10001f078 ldr x22,[sp,#0x58]` 取的 **title.word0（未改）** |
| `0x10001f0b0/0b4` | `ldr x9,[sp,#0x50]`；**`stp x26, x9, [x8, #0x30]`** | 新元素 **path** = `(x26, [sp,#0x50])`；**未找到分支**=`item.path`（`0x10001f060 str x22,[sp,#0x50]`，未改）；**找到分支**=`source.readingPath`（`0x10001ef64`） |
| `0x10001f0b8` | **`stp x24, x25, [x8, #0x40]`** | 新元素 **fragment** = `(x24=[sp,#0x60], x25)`：未找到 → 原 fragment；找到且 path==readingPath → 原 fragment；找到且不等 → **`0x100016a10` 的结果** |
| `0x10001f0bc/0c0` | `ldr x9,[sp,#0x38]`；`str x9,[x8,#0x50]` | 新元素 **depth** = 原 depth（未改） |

### 2.3 fragment 变换函数 `0x100016a10`（size 0x110，67 条）—— 逐条

swiftself `x20` 在入口被 `0x100016a28 mov x22,x20` 保存；`0x100016a74 ldr x8,[x22,#0x20]` 读 **`EPUBPrintSource.member`**。x0/x1 = 输入 String（原 fragment），返回 (x0,x1) = 新 String。

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100016a34..a38` | `mov x19,#-0x2000000000000000`；`stp xzr,x19,[sp,#0x10]` | 在栈上建空 String（空串编码 word1 = `0xE000…`） |
| `0x100016a40/44` | `mov w0,#0x10`；`bl _StringGuts.grow`（`$ss11_StringGutsV4growyySiF`） | 预留 16 字节容量（要拼 14 字节前缀） |
| `0x100016a50..a70` | `mov x8,#0x696a; movk #0x676e,lsl16; movk #0x6579,lsl32; movk #0x732d,lsl48`；`mov x9,#0x756f; movk #0x6372,lsl16; movk #0x2d65,lsl32; movk #0xee00,lsl48`；`stp x8,x9,[sp,#0x10]` | 拼出小字符串 **`"jingye-source-"`**（14 字符：字节 `6a 69 6e 67 79 65 2d 73` + `6f 75 72 63 65 2d`，尾字节 `0xEE`=小串标志 `0xE0|14`） |
| `0x100016a74/78` | `ldr x8,[x22,#0x20]`；`str x8,[sp,#0x8]` | 取 `source.member` |
| `0x100016a7c..a90` | `_$sSiN` + `_$sSis23CustomStringConvertiblesWP` + `bl description` | `String(describing: member)` |
| `0x100016a9c` | `bl String.append`（swiftself x20=sp+0x10） | `"jingye-source-\(member)"` |
| `0x100016aa8/ab0` | `mov x1,x23`（原 fragment.word1）；`cbz x1, 0x100016ad4` | **原 fragment 为空（word1==0）→ 不加后缀**；`0x100016ad4 mov x21,#0`，x19 仍是 `0x100016a34` 放的空串标志字 `0xE000000000000000`，于是 `(x21,x19)` = 空 String |
| `0x100016ab4..ac8` | `mov w8,#0x2d`（`'-'`）；`w4 …`；`bl String.append` | 非空：先 `"-".append(原fragment)` |
| `0x100016ad8..af0` | `bl String.append` | 再 `result.append("-"+原fragment)` |
| `0x100016b04` | `ldp x0,x1,[sp,#0x10]` | 返回新 String |

**结论公式**：`fragment' = "jingye-source-\(source.member)" + (fragment.isEmpty ? "" : "-\(fragment)")`。

**佐证（打印 HTML 模板，cstring 原文）**：
- `0x1009aa2a0` `".jingye-print-v1-"`（17B）
- `0x1009aa2c0` `' style="margin:0!important;padding:0!important" data-jingye-print-member="'`（74B）
- `0x1009aa2f0` `'data-jingye-print-member="'`
- `0x1009aa310` `'" id="jingye-source-'`（20B）
- `0x1009aa390` `' data-jingye-print="'`
- `0x1009aa350` `'<!DOCTYPE html><html><head><meta charset="utf-8"/>'`

即打印 HTML 里每个源区块带 `id="jingye-source-<member>"`，区块内的 TOC 锚点带 `id="jingye-source-<member>-<原fragment>"` —— 与 `0x100016a10` 的拼接式逐字吻合。

### 2.4 去重键规范化 `0x10001e820`（size 0x5b8）

`0x10001e820(title) -> String`，**只用于 Set 去重键**，不写回 title。指令证据（`/tmp/txtr/r205_f1e820.txt`）：

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10001e8b4` | `bl 0x1000282d0` | 取一段常量串（正则） |
| `0x10001e8dc/8e0/8f4` | `mov w2,#0x400`；`x3=0;x4=0;w5=1`；`bl 0x100975650` | `replacingOccurrences(of:with:options:range:)`，`0x400` = `NSString.CompareOptions.regularExpression` |
| `0x10001e944 / 0x10001e9ac` | 同上（`w2=0`，非正则字面替换） | `0x10001e964..0x10001e968`：`mov x9,#0x6126; movk #0x706d,lsl16; movk #0x3b,lsl32` → 5 字节 `"&amp;"`，替换成 `mov w8,#0x26` = `"&"`（HTML 实体还原） |
| `0x10001e9cc/9e0` | `bl CharacterSet.whitespacesAndNewlines`；`bl trimmingCharacters(in:)` | 去首尾空白 |
| `0x10001ea28..0x10001ea74` | `bl String.Iterator.next`；`bl Character.isWhitespace`；`bl String.append(Character)` | 逐字符折叠连续空白 |
| `0x10001ea9c` 数据 | `adrp+add` → `0x1009aa3b0` = **`^(第[一二三四五六七八九十百零〇0-9]+章)`** | 另一条正则 |
| `0x10001eb1c` | `bl 0x10001c984`（size 0x2d0） | 用上面这条 `^(第…章)` 正则做匹配/截取 |
| 其余 `0x10001eba8 / 0x10001ec04 / 0x10001ec6c / 0x10001ed98` | 4 次 `replacingOccurrences` | 交替的实体/空白清理 |

（`0x10001c984` 内部细节未逐条读，见 §5 未证实 U4。**已证**的只是它在本函数里以 `0x1009aa3b0` 那条「第X章」正则参与标题规范化。）

### 2.5 调用链（R1 上层）

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100022c3c` | `ldr x20, [x8, #0x50]` | x20 = `[EbonNavigationItem]` 数组（x8 = `[x19,#0x160]`） |
| `0x100022c8c/90/94` | `ldr x8,[0x100b1d980]`（`__swiftEmptySetSingleton`）；`str x8,[x19,#0x280]` | 初始化 `self+0x280` 的 `Set<String>` |
| `0x100022c9c/a0` | `add x1,x19,#0x278`；`add x2,x19,#0x280` | x1 = &self.field[0x278]（`[EPUBPrintSource]`），x2 = &self.field[0x280]（`Set<String>`） |
| `0x100022ca4/ac/b0` | `mov x0,x20`；**`bl 0x10001edd8`**；`mov x24,x0` | 调用 R1 宿主函数；结果数组存 x24 |
| `0x1000096fc` / `0x100009ef4` | `bl 0x10001f17c` | 大函数 `0x10001f17c`（size 0x4048）的两个调用点（R1 的爷爷层） |

> 说明：`0x10001f17c` 全域只被 `0x1000096fc`/`0x100009ef4` 两处 `bl` 调用（全 `full.asm` 扫 `0x10001f17c`，`bl/b` 命中 2 条）。这两个调用点属哪条业务链（打印/导出/分享）**未逐条读**，见 §5 U1。

---

## 3. R2 `0x100070b14` —— 函数 `0x1000706f8` 完整语义（本轮硬结论）

### 3.0 结论先行

`0x1000706f8`（size 0x730，459 条）是 **Coordinator 的一个「滚动中／恢复位置时的锚点解析」回调**，不是 TOC 点击跳转本身。签名（Swift，x20 = swiftself）：

```
func onScrollTick(_ sender: UIScrollView) -> Void     // x0 = sender（猜：UIScrollView，见 §3.5 推断依据）
```

7 道门闸全过之后才做事：

```
guard !self.adjusting                                   // idx14  Bool
guard self.pendingRestore.<+0x28> == 1                  // idx8   pendingRestore 状态 tag
guard self.navigationID != nil                          // idx2   UUID?
guard self.size.height > 0                              // idx7   CGSize
let loc    = <0x100060ca4>(self.geometry, sender.contentOffset.y, geometry.start?, geometry.length?)
guard let slot = self.slots[loc.key]                    // idx5   Dictionary<Int, …>
guard slot.byte51 & 1 != 0
guard <0x100060838>(&self.scrollUpdates, 1, processInfo.systemUptime)   // idx22
... 然后：
let cur = <0x10006efc0>(sender)                         // 对 sender 做某操作
<弱引用 self.parent 取闭包并调用>                         // idx0
guard let items = parent.<+0x50> else { … }              // parent 的 [ENI] 数组
let target = parent.<+0x20>[loc.key]                    // 该 Int 索引处的元素（首字段 String）
// ↓ R2 命中点：在 items 里找 path == target 的第一条，把它整条追加到新数组
// 循环结束后：从新数组里抽出所有非 nil 的 fragment → [String] → 交给 0x10005bd4c
```

**「按 path 匹配」的后半段**：
- **匹配成功** → 把该 ENI **原样整条**（title/path/fragment/depth，见 `0x100070bd8..0x100070bec`）追加进新数组，再继续扫（**不 break**，继续找，全部命中的都收集）。
- **未命中** → `0x100070b54 tbz w0,#0, 0x100070ae0` 直接下一轮；扫完 → 0x100070c30 收尾。
- **收尾（无论找没找到）** → 新数组里逐元素取 **fragment（跳过 nil/空）** 组成 `[String]`（`0x100070c80..0x100070ccc`，元素步长 0x10 = String），然后调用 `0x10005bd4c(obj+0x18, fragments, fn=0x1000a0d4c, ctx{weak self, weak obj})`；`0x100070e14 b 0x1000709cc` **返回 void**。

### 3.1 逐段指令（`/tmp/txtr/r205_R2.txt` 完整 460 行）

**A. 开场：栈上 Optional<UUID> 临时区**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x10007071c` | `mov x19, x0` | x19 = 入参对象（见 §3.5） |
| `0x100070720..0x100070730` | `adrp x0,0x100b75a10; adrp x1,0x10097b4a0; bl 0x1000260c8` | 懒元数据：typeref `0x10097b4a0` = `Optional<Foundation.UUID>`（与 194 轮结论一致） |
| `0x100070734..0x100070758` | `ldur x8,[x0,#-8]; ldr x9,[x8,#0x40]; add x8,x9,#0xf; and …#~0xf; chkstk`；`mov x9,sp; sub x21,x9,x8; mov sp,x21` | 栈上开一个 UUID? 大小的槽（VWT[0x40] = size），x21 指向它 |
| `0x10007075c..0x100070764` | `ldr x8,[0x100b6dba0]; ldrb w8,[x20,x8]`；`tbnz w8,#0,0x1000709cc` | 槽 `0x100b6dba0` = 字段 **idx14 `adjusting: Bool`**（(0xba0−0xb30)/8=14）→ **`guard !adjusting`**，否则直接 return |
| `0x10007076c..0x100070780` | `ldr x8,[0x100b6db70]; add x8,x20,x8; ldr x8,[x8,#0x28]; cmp x8,#1; b.ne return` | 槽 `0x100b6db70` = 字段 **idx8 `pendingRestore`**（(0xb70−0xb30)/8=8）；读其 `+0x28`（状态 tag）**必须 == 1** |
| `0x100070784..0x1000707c0` | `ldr x24,[0x100b6db40]; add x0,x20,x24; bl swift_beginAccess; bl 0x100029c5c`（VWT[0x10] initWithCopy，x2=0x100b75a10、x3=0x10097b4a0） | 槽 `0x100b6db40` = 字段 **idx2 `navigationID: UUID`**，拷到栈槽 x21 |
| `0x1000707c4..0x1000707f8` | `bl 0x100972824`（`$s10Foundation4UUIDVMa`）；`ldur x8,[x0,#-8]; ldr x8,[x8,#0x30]`；`mov w1,#1; blr x8`（VWT[0x30] = `getEnumTagSinglePayload`）；`cmp w24,#1; b.eq return` | 取 Optional tag（VWT 槽 0x30），**==1（.none）→ return** ⇒ **`guard self.navigationID != nil`**；随后 `0x1000707ec..0x1000707f4 bl 0x100029a38`（VWT[0x08] destroy）析构临时区 |
| `0x100070800..0x100070814` | `ldr x8,[0x100b6db68]; add x8,x20,x8; ldr d0,[x8,#0x8]; fcmp d0,#0.0; b.le return` | 槽 idx7 = **`size: CGSize`**，取 **`size.height` > 0** 才继续 |
| `0x100070818..0x100070838` | `ldr x8,[0x100b6dbd0]; ldp x21,x22,[x8]; ldp d8,d9,[x8,#0x10]`；2×`swift_bridgeObjectRetain` | 槽 idx20 = **`geometry`**：`(String, Double, Double)` 布局 —— `(x21,x22)` = String、`d8,d9` = 两个 Double |
| `0x10007083c..0x100070848` | `ldr x1,[0x100b64728]`（sel `contentOffset`）；`mov x0,x19`；`bl objc_msgSend`；`fmov d0,d1` | **`x19` 是 UIScrollView**（或含 contentOffset 的视图），取 **`contentOffset.y`**（CGRect/CGPoint 返回在 d0,d1，取 d1） |
| `0x100070850..0x100070864` | `sub x8,x29,#0xb0`（sret）；`x0=x21,x1=x22`（geometry 串）；`d1=d8,d2=d9`；`bl 0x100060ca4` | 算出「当前位置」结构体，写到 `[x29-0xb0]`（0x30+ 字节，见 §3.2） |
| `0x100070868..0x100070874` | 2×`swift_bridgeObjectRelease` | 释放 geometry 串 |

**B. 字典槽查表 + 新近度门闸**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100070878..0x100070898` | `ldr x23,[0x100b6db58]`（槽 **idx5 `slots`**）；`swift_beginAccess(self.slots, w2=0x20)`；`ldr x22,[x20,x23]`；`ldr x8,[x22,#0x10]; cbz → 0x1000709bc` | `guard !self.slots.isEmpty` |
| `0x1000708a0..0x1000708c0` | `ldur x21,[x29,#-0xb0]`；`bl 0x10018c3f4`；`tbz w1,#0, → 0x1000709bc` | **x21 = 位置结构体的第 0 字（Int 键）**；`0x10018c3f4` = `Hasher._hash(seed:)` + `0x10018cae8` → **`Dictionary.index(forKey:)`**，返 `(x0=桶下标, w1=found)`；未命中 → 0x1000709bc 收尾 return |
| `0x1000708c4..0x1000708d0` | `ldr x8,[x22,#0x38]; ldr x20,[x8,x0,lsl #3]; bl swift_endAccess` | **x20 = `slots[key]` 的值对象**（值数组在 storage+0x38） |
| `0x1000708d4..0x1000708d8` | `ldrb w8,[x20,#0x51]; tbz w8,#0, 0x1000709c4` | 值对象 **byte@0x51 bit0** 必须为 1，否则收尾 return（与补证6 §7 的 `ldrb w8,[x20,#0x51]` 同一处） |
| `0x1000708dc..0x100070910` | `objc_opt_self(NSProcessInfo)`；`sel @0x100ab92d1 = "systemUptime"`；`fmov d8,d0` | **d8 = `NSProcessInfo.processInfo.systemUptime`**（单调时钟秒） |
| `0x100070914..0x100070950` | `ldr x20,[0x100b6dbe0]`（槽 **idx22 `scrollUpdates`**）；`add x0,x24,x20`；`d0=d8`；`w1=1`；`bl 0x100060838`（size 0x348）；`tbz w20,#0, 0x1000709f0` | `0x100060838(&self.scrollUpdates, 1, now) -> Bool`：**时间窗判定的门闸**（返回 false 就跳到 0x1000709f0 → 析构临时区，但**仍然继续**往下走，见 §3.3 注） |

**C. 通过后：调 `parent` 的闭包 + 进入 ENI 收集**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100070954..0x100070960` | `mov x0,x19; bl 0x10006efc0`（size 0x3cc） | 对 UIScrollView 做一次操作（**未逐条读**，见 §5 U2） |
| `0x100070964..0x1000709a8` | 槽 idx0 = **`parent`**（弱引用）：`swift_beginAccess(self.parent)`；`bl 0x100077fd0`（metadata 存取器，`adrp x1,0x100b6e230; x2=0x1009dc58; b 0x10002aad8`）；`ldrsw x8,[x0,#0x40]`；`ldp x19,x20,[x19+x8]`（={fn,ctx}）；`swift_retain(ctx)`；`x0=&temp`；**`blr x19`**；析构 temp；`swift_release(ctx)` | **从 `self.parent` 取出一对 `{函数指针, 上下文}` 并以 `&loc` 为参数调用**（= `parent?.someCallback(loc)`） |

**D. 在 `parent` 的两个数组里定位 + ENI 匹配循环（R2 命中点）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x1000709f8..0x100070a18` | 再取 self.slots（`swift_beginAccess`）；`ldr x20,[x19,x23]; ldr x8,[x20,#0x10]; cbz → 0x100070c24` | 第二次字典查表（同一 key） |
| `0x100070a20..0x100070a40` | `bl 0x10018c3f4`；`ldr x8,[x20,#0x38]; ldr x25,[x8,x0,lsl #3]; bl swift_endAccess` | **x25 = `slots[key]` 值对象**（保留给后面的弱引用） |
| `0x100070a44..0x100070a64` | 槽 idx0 `parent`；`add x19,x23,x8`；`swift_beginAccess`；`tbnz x21,#0x3f,brk` | 用 **x21（同一个 Int）** 作为数组下标 |
| `0x100070a68..0x100070a84` | `ldr x8,[x19,#0x20]; ldr x9,[x8,#0x10]; cmp x21,x9; b.hs brk`；`ldr x22,[x19,#0x50]; cbz → 0x100070d34`；`add x8,x8,x21,lsl #5`；`ldp x24,x20,[x8,#0x20]` | **`parent.<+0x20>` = 一个元素 0x20 字节的数组**（缓冲头 0x20，count@0x10）；取 `[x21]` 的 **首 16 字节 = 一个 String** → `(x24,x20)` = **本次要比对的 path** |
| `0x100070a88..0x100070ad0` | `ldr x19,[x22,#0x10]`（= `parent.<+0x50>` 的 count）；`swift_retain(x25)`；`stur x20`；`swift_bridgeObjectRetain` ×2；`mov x23,#0`；`neg x8,x19`；`__swiftEmptyArrayStorage` | 初始化循环：i=x23=0，`[x29-0x128] = -count`，`[x29-0x138] = 结果数组`（`__swiftEmptyArrayStorage`）；**`parent.<+0x50>` = `[EbookNavigationItem]`** |
| `0x100070ad4..0x100070ae8` | `add x28,x23,#1`；`lsl x8,x23,#6`；`sub x20,x8,x23,lsl #3`（= 0x38·i）；`ldr x8,[x29-0x128]; add x8,x8,x28; cmp x8,#1; b.eq 0x100070c30` | 步长 **0x38**（ENI）；`−count + (i+1) == 1` ⟺ **i == count → 跳出** |
| `0x100070af4..0x100070b08` | `mov x23,x28`；`ldr x8,[x22,#0x10]; sub x9,x28,#1; cmp x9,x8; b.hs brk`；`add x8,x22,x20` | 越界检查；x8 = 缓冲 + 0x38·i |
| `0x100070b0c` | `ldp x19, x26, [x8, #0x20]` | **ENI.title** |
| `0x100070b10` | `ldp x27, x25, [x8, #0x30]` | **ENI.path** → (x27,x25) |
| **`0x100070b14`** | **`ldr x21, [x8, #0x40]`** | **ENI.fragment.word0** → x21 |
| `0x100070b18/0b20` | `ldur q0,[x8,#0x48]`；`stur q0,[x8,#-0x100]`（存到 `[x29-0x120]`） | **fragment.word1 + ENI.depth**（16 B）暂存 |
| `0x100070b24..0x100070b34` | `cmp x27,x24`；`ccmp x25,x3,#0,eq`；`b.eq 0x100070b5c` | String.== 指针快路径：**`ENI.path == (x24,x20)`** |
| `0x100070b38..0x100070b54` | `add x28,x23,#1`；`add x20,x20,#0x38`；`mov x0,x27;x1=x25;x2=x24;w4=0`；`bl 0x100975ea8`；`tbz w0,#0,0x100070ae0` | 慢路径 `_stringCompareWithSmolCheck`；**不等 → 下一轮（0x100070ae0）** |
| `0x100070b58` | `b 0x100070b60` | **相等 → 命中** |
| `0x100070b5c` | `mov x27, x24`（快路径补一句 x27=x24） | 同义 |
| `0x100070b60..0x100070b7c` | `fmov x0,d0`（fragment.word0 从暂存 q0 取回）`bl swift_bridgeObjectRetain`；`x0=x26`(title.word1) retain；`x0=x25`(path.word1) retain | retain 3 个对象字，准备搬进新数组 |
| `0x100070b80..0x100070bac` | `ldur x20,[x8,#-0x100]`（结果数组）；`bl swift_isUniquelyReferenced_nonNull_native`；容量不足 → `x0=0;w2=1; bl 0x197ea4`（→ `0x100198b28` = **`[ENI]` 专用追加/扩容**） | Array COW + 扩容（与补证6 §7 一致） |
| `0x100070bb4..0x100070bf0` | `ldp x28,x8,[x20,#0x10]`（count/cap）；`str x9,[x20,#0x10]`；`mov w8,#0x38; madd x8,x28,x8,x20`；**`stp x19,x26,[x8,#0x20]`（title）**、**`stp x27,x25,[x8,#0x30]`（path）**、**`str x21,[x8,#0x40]`（fragment.word0）**、**`stur q0,[x8,#0x48]`（fragment.word1+depth）**；`b 0x100070ad4` | **把命中的 ENI 原样整条追加**（fragment 与 depth 均未改）；回到循环头继续扫 |

**E. 循环结束后的收尾（0x100070c30）—— 抽出 fragment 列表**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100070c30..0x100070c60` | `swift_bridgeObjectRelease(x22)`；release 暂存串；`ldur x0,[x29-0x138]`（结果数组）；`ldr x21,[x0,#0x10]`（count）；`x22 = __swiftEmptyArrayStorage`；`w24=0x38; x25=0x48` | 准备抽 fragment |
| `0x100070c64..0x100070c8c` | `madd x8,x20,x24,x25`（= 0x38·i+0x48 = `elem_i + 0x28`）；`ldr x23,[x0,x8]`；`cbz x23,0x100070c68` | **取 `ENI.fragment` 的对象字**；为 0（nil）→ 跳过该元素 |
| `0x100070c90..0x100070c94` | `add x8,x0,x9`；`ldur x26,[x8,#-0x40]` | 取 `fragment.word0` → x26 |
| `0x100070c98..0x100070ccc` | retain；`swift_isUniquelyReferenced`；`stp x26,x23,[x8,#0x20]`（步长 0x10）；扩容 `bl 0x1001961ec` | 把 fragment 追加进 **`[String]`**（元素 0x10） |
| `0x100070d1c..0x100070d30` | `bl swift_release`；取回 x25/x23；`b 0x100070d44` | 汇合点 |
| `0x100070d34..0x100070d40` | `swift_retain(x25)`；`x22 = __swiftEmptyArrayStorage` | `parent.<+0x50>` 为空（cbz）时的另一条路：fragments = 空数组 |

**F. 最后一哆嗦（0x100070d44）—— 两个弱引用装箱 + 调 `0x10005bd4c`**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100070d44..0x100070d50` | `ldr x8,[0x100b6db50]`（槽 **idx4 `anchorTracker`**）；`ldr x20,[x23,x8]`；`ldr x24,[x25,#0x18]` | 取 `self.anchorTracker`（x20 之后未再引用，疑为 ARC 保活/被优化掉的读）；**x24 = `slots[key]` 值对象的 `+0x18` 字段（对象）** |
| `0x100070d54..0x100070d7c` | `swift_allocObject(meta 0x100b1fd10, 0x18, 7)`；`swift_unknownObjectWeakInit(x0+0x10, self)` | 装箱 **weak(setf)** |
| `0x100070d78..0x100070da0` | `swift_allocObject(meta 0x100b1fd38, 0x18, 7)`；`swift_weakInit(x0+0x10, x25)` | 装箱 **weak(slots 值对象)** |
| `0x100070d9c..0x100070dd0` | `swift_allocObject(meta 0x100b20490, 0x20, 7)`；`stp x21,x19,[x0,#0x10]`；`objc_retain_x24`；2×`swift_retain` | 闭包上下文（0x20B）= `{weak(self), weak(slotValue)}`；`x2 = 0x1000a0d4c`（**partial-apply thunk**） |
| `0x100070dd8..0x100070de4` | `x0=x24`；`x1=x22`（**`[String]` fragments**）；`x3=x23`（ctx）；`bl 0x10005bd4c`（size 0x2c0） | **把 fragment 列表交给 `slotValue.<+0x18>` 对象的方法**（带完成回调） |
| `0x100070de8..0x100070e14` | 逐项 `swift_release` / `objc_release_x24` / `swift_bridgeObjectRelease(x22)`；`b 0x1000709cc` | 清理并 **return void** |

### 3.2 `0x100060ca4` 的产物（位置结构体）与「键」的含义

| 证据 | 说明 |
|---|---|
| `0x100070850 sub x8,x29,#0xb0`（sret）+ `x0,x1` = geometry 串 + `d0 = contentOffset.y` + `d1,d2` = geometry 的两个 Double | 输入：`(geometryString, scrollY, d_start?, d_len?)` |
| `0x1000708a0 ldur x21,[x29,#-0xb0]` 后直接当 `Dictionary<Int, …>` 的键 | **结构体第 0 字 = Int 键**（同时又是 `parent.<+0x20>` 数组的下标） |
| `0x1000709a8 bl 0x1000283a8` → `ldr x0,[x0,#0x28]; bl swift_bridgeObjectRelease` | 结构体 `+0x28` 是 String 对象字 ⇒ 结构体至少有 `+0x28` 的 String 字段 |

`0x100060ca4`（0x194）与 `0x100060838`（0x348）的内部未逐条读（见 §5 U2/U3）；**已证**的只是它们的调用契约与返回值用法。

### 3.3 一处流程细节（与「tbz 后仍继续」有关）

`0x100070950 tbz w20,#0,0x1000709f0` 走到 `0x1000709f0` 只做了一件事：`bl 0x1000283a8` **析构位置结构体**，随后顺着落到 `0x1000709f8`（与「通过」分支的 `0x1000709b8 b 0x1000709f8` 汇合）。也就是说 **`0x100060838` 的 Bool 返回值只决定「要不要走 0x100070954 那段（sender 操作 + parent 回调）」，不影响后面的 ENI 收集**。这一点从控制流直接读出（两条边都指向 0x1000709f8），不是推测。

### 3.4 三个闭包调用方（本轮补证：谁触发、返回哪）

三个小函数是 **Swift 闭包体（thunk）**，签名同构 `(x0 = 对象 A, x2 = 对象 B, x3 = 取消标志 Bool)`：

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100070e3c` | `mov x20, x3` | 取消标志 |
| `0x100070e44` / `0x100070e48` | `bl 0x100976a90`（`objc_retain_x2`）；`mov x19,x0` | 保留第 2 个对象（后面作 **x0 传给 0x1000706f8**，即 UIScrollView） |
| `0x100070e4c`..`0x100070e50` | `bl 0x100976aa8`（`objc_retain_x21`）；`str x0,[sp,#0x8]` | `[sp,#8]` = 第 1 个对象 → 即 **Coordinator（swiftself）** |
| `0x100070e54..0x100070e64` | `bl CACurrentMediaTime`；`ldr x8,[0x100b6dbe8]`（槽 **idx23 = `lastToolbarScrollMotion: Double`**）；`str d0,[x0,x8]` | **`self.lastToolbarScrollMotion = CACurrentMediaTime()`** |
| `0x100070e68` | `tbnz w20,#0, 0x100070e78` | 取消标志置位 → **跳过调用**，直接释放并返回 |
| `0x100070e6c..0x100070e74` | `mov x0,x19`；`ldr x20,[sp,#0x8]`；`bl 0x1000706f8` | 未取消 → `Coordinator.<方法>(scrollView)` |
| `0x100070e90` | `b 0x100976988`（`objc_release`，尾调用） | 释放后返回 void |

- `0x100070e94`（第二份）与 `0x100070ef8`（第三份）除**不检查取消标志**、**不写 `lastToolbarScrollMotion`** 外完全相同（`0x100070e94` 那份写时间戳，`0x100070ef8` 那份既不写时间戳也不判取消：`0x100070f1c mov x1,x0 / mov x0,x21 / bl 0x1000706f8`）。
- **返回**：三者都是以 `b objc_release` 收尾的 void 闭包，`0x1000706f8` 自身也只在 `0x1000709cc` 恢复寄存器后 `ret`（无返回值语义）。
- **触发语义（推断）**：`x3` 的 Bool = 取消位、且先写 `lastToolbarScrollMotion = CACurrentMediaTime()`，与 `0x100060838(&scrollUpdates, 1, systemUptime)` 的时间窗门闸配合，形态上是「**滚动/工具栏滚动后延迟或合帧触发的一次锚点解析**」。闭包投递给谁（DispatchWorkItem / CADisplayLink / 通知）未证，见 §5 U6。

### 3.5 入参 `x19` 的身份推断（标注为推断）

- `0x10007083c..0x100070848`：`objc_msgSend(x19, "contentOffset")` → x19 上能取 `contentOffset`（UIScrollView / 其子类，或任何暴露该属性的 ObjC 对象）。
- 五个调用点（补证6 §7）：三个小函数 + `0x100073054`/`0x100074194` 两处 `swift_unknownObjectWeakLoadStrong` 之后的 `mov x0,x21; bl 0x1000706f8`。
- **推断**：x19 = 触发本次检查的 `UIScrollView`（滚动视图）；`self`（x20）= Coordinator（EbookReader 的协调器，补证5/6 已定同一类）。
- `x21`（字典键）与 `parent.<+0x20>[x21]` 的下标**同一个 Int**，说明「一个槽/页索引」同时索引 `slots` 字典与 `parent` 的数组。

---

## 4. R3 `0x10009829c` 上层链（一句话 + 本轮新增一级）

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100099228` | `bl 0x1000980b8` | R3 宿主 `0x1000980b8`（size 0x4e4）唯一直接调用者，位于 `0x10009859c`（size 0xd58） |
| `0x10005ad24` | `bl 0x10009859c` | `0x10009859c` 的唯一调用者，位于 `0x10005acfc`（size 0x9c）—— **Swift async 续体（coroutine resume）**：`0x10005acf8 b 0x100977114`（`swift_task_switch`），`0x10005ad14 ldr x0,[x22,#0x118]`、`0x10005ad18 ldrb w1,[x22,#0x120]`、`0x10005ad1c add x8,x22,#0x10`（async 上下文）后调用 |
| 结论 | — | **R3 跑在一条 Swift async Task 链上**（`0x10005acfc` 续体 ← async 帧 `x22`；帧里 `+0x110/+0x118/+0x120` 是跨 await 保存的参数：一个对象、一个值、一个 Bool）。与 R2 的「同步滚动回调」不同源。异步任务本体（`swift_task_switch` 的 resume 函数 0x10005acfc 属于哪个 async 函数）**未证实**，见 §5 U5 |

---

## 5. 未证实 / 待验证（本轮）

| # | 项 | 现状 |
|---|---|---|
| **U1** | `0x10001f17c`（size 0x4048，R1 的爷爷函数）的业务身份 | 只证：其唯二调用点 `0x1000096fc` / `0x100009ef4`；内部对 self（x19）维护 `+0x278 [EPUBPrintSource]`、`+0x280 Set<String>`、`+0x328`、`+0x150/0x160/0x168/0x188/0xe0` 等字段。**「打印/导出 PDF」是从 `EPUBPrintSource` 类型名 + `jingye-print-*`/`jingye-source-*` HTML 模板串得出的强推断，未追到调用源头** |
| **U2** | `0x100060ca4`（0x194）内部 | 只证契约：入 `(geometryString, contentOffset.y, d1, d2) ->` 出 `[x29-0xb0]` 的结构体，其 `+0x00` 是 Int 键、`+0x28` 是 String 对象字（`0x1000709a8 bl 0x1000283a8` 释放 `[x0,#0x28]`）。**该 Int 键的物理含义（页索引？）未证** |
| **U3** | `0x100060838`（0x348）内部 | 只证契约：`(inout scrollUpdates, 1, systemUptime) -> Bool`，且其返回值**只**控制 0x100070954 那段走不走（两条边都汇合到 0x1000709f8） |
| **U4** | `0x10001c984`（0x2d0）内部 | 只证：被标题规范化 `0x10001e820` 在 `0x10001eb1c` 调用，且该函数引用正则串 `0x1009aa3b0` = `^(第[一二三四五六七八九十百零〇0-9]+章)`。**具体截取规则未逐条读** |
| **U5** | R3 的 async 任务本体 | 只证 `0x10005acfc` 是 `swift_task_switch` 续体、由 `0x10005ad24` 调 `0x10009859c`；**属于哪个 `async` 函数（async 函数指针记录）未证** |
| **U6** | `0x10005bd4c`（0x2c0，R2 末尾调用）/ `0x10006efc0`（0x3cc）/ `0x1000a0d4c` → `0x100070f4c`（0x174，闭包体）内部 | 只证调用契约：`0x10005bd4c(x0=slotValue+0x18 对象, x1=[String] fragments, x2=0x1000a0d4c(partial-apply thunk), x3=ctx{weak self, weak slotValue})`。`0x1000a0d4c` 体 = `ldp x2,x3,[x20,#0x10]; b 0x100070f4c`（把两个弱引用箱送去 0x100070f4c）。**这三者的内部未读** |
| **U7** | `parent`（Coordinator idx0）的类名与其 `+0x20` / `+0x50` 数组的元素类型 | 只证：`[parent+0x20]` 元素步长 0x20、首字段 String（`0x100070a80 add x8,x8,x21,lsl #5` + `ldp x24,x20,[x8,#0x20]`）；`[parent+0x50]` 元素步长 0x38 = `[ENI]`。**parent 的类名未定**（`0x10007098c ldrsw x8,[x0,#0x40]` 取自 `0x100077fd0 → 0x10002aad8`，metadata 常量 0x1009dc58 未解码） |
| **U8** | `0x1000706f8` 的门闸 idx 号换算复核 | 本轮按 `idx = (slot − 0x100b6db30)/8` 换算：0xba0→14 `adjusting`、0xb70→8 `pendingRestore`、0xb40→2 `navigationID`、0xb68→7 `size`、0xbd0→20 `geometry`、0xb58→5 `slots`、0xbb0? —、0xbe0→22 `scrollUpdates`、0xb50→4 `anchorTracker`、0xb30→0 `parent`、0xbe8→23 `lastToolbarScrollMotion`。**与补证6 §8 的 28 字段表逐项一致（可复算）**；`geometry` 的字段类型（`(String, Double, Double)`）来自 `ldp x21,x22,[x8]` + `ldp d8,d9,[x8,#0x10]` 的直接读法，未回到 fieldmd 核对类型串 |

**否证/更正（本轮）**：

1. **更正 补证6 §7 对 R1 的判读**：「ENI 数组的 map/copy 变换」只对了一半 —— R1 **不是**通用的 map/copy，而是**打印源专项的 path/fragment 重写 + 去重过滤**；它会把元素**丢弃**（`0x10001f040 tbz w20,#0`），也会**改写 path（→ `source.readingPath`）与 fragment**（`"jingye-source-<member>[-<fragment>]"`）。
2. 补证6 §9 未证实 1（「R1 变换规则未解」）**结案**：见 §2.2/§2.3。
3. 补证6 §9 未证实 2（「R2 完整语义未解」）**部分结案**：主流程已逐条到指令级（§3.1），残留的是 3 个被调函数的内部（U2/U3/U6）。
4. 补证6 §7 对 R2 的描述「取 `[x20+slot 0xb40]` 的值见证 → `0x100972824` UUID 元数据 → 协议见证返回 id 与 1 比较」本轮**细化更正**：`0xb40` 是 **idx2 `navigationID` 字段偏移**（不是「值见证槽」）；`0x100972824` 是 `$s10Foundation4UUIDVMa`（UUID 元数据访问器）；随后的 `ldr x8,[x0,#-8]; ldr x8,[x8,#0x30]; blr x8` 是 **VWT[0x30] = `getEnumTagSinglePayload`**，`w1 = 1` 是 `Optional<UUID>` 的 extraInhabitants 数 → 语义是 **`guard navigationID != nil`**，不是「协议见证」。
5. 补证6 §7 把 `0x1000706f8` 描述为「`0x100070894` 取 `[x20,slot 0xb58]`（[ENI] 数组缓冲）」——**更正**：`0xb58` 是 idx5 **`slots`（Dictionary<Int,…>）**；真正的 `[ENI]` 数组来自 **`parent`（idx0，弱引用，槽 0xb30）的 `+0x50` 字段**（`0x100070a78 ldr x22,[x19,#0x50]`）。原报告把 `0x1000708c8 ldr x20,[x8,x0,lsl#3]` 读成「求下标」的产物，实际是 **字典值数组取值**。

---

## 6. 本轮脚本与产物

| 路径 | 作用 |
|---|---|
| `/tmp/txtr/r205_R1.txt` | `0x10001edd8` 全函数 232 条带注反汇编（adrp/GOT/bl 名） |
| `/tmp/txtr/r205_R2.txt` | `0x1000706f8` 全函数 459 条带注反汇编 |
| `/tmp/txtr/r205_f16a10.txt` | `0x100016a10`（fragment 变换）67 条 |
| `/tmp/txtr/r205_f1e820.txt` | `0x10001e820`（标题规范化）366 条 |
| `/tmp/txtr/r205_pred.txt` | `0x10042dbd8`（`Set<String>.insert`）83 条 |
| `/tmp/txtr/r205_strref.py` | 函数体内 `adrp+add` / GOT 引用扫描（复算用） |

**下一步建议**：① 读 `0x10005bd4c`（0x2c0）+ `0x100070f4c`（0x174）把 R2 结尾的「fragments → 结论」闭合（U6）；② 定 `parent` 类名（U7）后可反查 `[parent+0x20]` 的元素类型；③ R3 走 async 链，若要追 TOC 跳转的最终落点，建议从 `0x10009859c` 的字段访问（`0x100098278 ldr x8,[x8,#0x20]`）反查 self 类型，再找该 async 函数的 async 函数指针记录。
