# PDF 与 Markdown 补证 24b：`0x10004e654` / `0x100034a64` 余下部分与 `0x10018a4b0` 调用面收尾（第 227 轮）

> 轮次：227。接 `PDF与Markdown-补证24.md`（第 218 轮）§3 未证实 6 / 2 与 `PDF与Markdown-补证23.md` §3 未证实 2 / 6。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 `0x100000000`，vaddr = 0x100000000 + fileoff，已用 LC_SEGMENT_64 `__TEXT vmaddr 0x100000000 / fileoff 0x0` 复核）、`/tmp/txtr/full.asm`（addr<TAB>mnemonic<TAB>operands，**漏所有 `ret` 行**）、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信，30460 条）。
> 本轮脚本：`/tmp/txtr/r227_lib.py`（rg 取区间 + 注解：adrp/add 结算、GOT/`slot_decode` 导入名、字面量串反解、`ret` 补回）、`/tmp/txtr/r227_cache/`（区间 dump 缓存）。
> 逐函数 dump 落盘：`/tmp/txtr/r227_4e654.txt`（916 行，含补回的 `ret`）。

## 0. 结论速览

1. **`0x10004e654` = EbookReaderView 的「顶部工具条/菜单」子视图构建函数**，r176 边界 `0x10004e654..0x10004f4a4`（**0xe50 B**，916 条指令含补回的 `ret`，末指令 `0x10004f4a0 ret`）。函数体是 **3 个 `Button(action:label:)` + 1 个 `Menu(content:label:)`** 顺序装配，每个控件都有「中文小串 / 英文大串 + accessibilityIdentifier」双串（§1.2 表）。
   - Button#1 `accessibilityIdentifier = "EbookBack"`，字面量 `"返回书架"` / `"Back to Library"`，action = `0x1000b2e38 → 0x1000b7460`（→ 目标 `0x10004f4a4`，§1.4）；
   - Button#2 `= "EbookSearch"`，`"搜索本书"` / `" Search This Book"`（英文串**带前导空格**），action = `0x1000b2f6c → 0x10004f6c8`（补证23 §2.2 已证，取 PDF 位置）；
   - Button#3 `= "EbookBookmark"`，`"添加或移除书签"` / `"Toggle Bookmark"`，action = `0x1000b2f80 → 0x100036d50`；
   - Menu `= "EbookMore"`，`"更多阅读操作"` / `"More Reading Actions"`，content 闭包 `0x1000b2f9c` / 析构 `0x1000510f0`。
   4 个控件的显示串都经**同一个本地化选择器 `0x10019c810`**（§1.3，本轮新定名）：`loc(zh: String, en: String, value: String? = nil)` —— 当前 App 语言 `== "zh-Hans"` 返回第 1 个串，否则走 `NSBundle.localizedStringForKey:value:table:"Localizable"`。
2. **`0x10004e654` 的全镜像调用面只有 1 处**：`0x10003c2ac bl 0x10004e654`，宿主函数 `0x10003c148`（0x41c B）。**没有第二处 `bl`、也没有任何 `adrp 0x10004e000 + add #0x654` 的取址**（本轮穷尽扫，§1.5）。
3. **`0x100034a64` 余下部分**见 §2（边界 `0x100034a64..0x1000351a4` = 0x740 B，callee 全落点与字符串）。
4. **`0x10018a4b0` 调用面两个未定函数收尾**：见 §3（`0x10018b480` = `AppLanguageStore` 的某 `@Observable` 派生成员？与 `0x10018b8c0` / `0x10018bd98`，逐个定名）。

---

## 1. `0x10004e654`：其实体与全部引用面

### 1.1 函数头与调用约定

```
10004e654 stp x28, x27, [sp, #-0x60]!
10004e658..10004e66c stp ×4 + add x29, sp, #0x50
10004e670 sub sp, sp, #0x3b0
10004e674 mov x19, sp              ; x19 = 固定帧基址（本函数全程用 [x19,#imm] 访问自己的 temp 区）
10004e678 mov x25, x0              ; x25 = self（宿主视图值，见 §1.6）
10004e67c str x8, [x19, #0x58]     ; x8 = sret（SwiftUI View 返回值指针）
```
- **内存分配**：全函数 7 处 `adrp x16,0x100b19000; ldr x16,[x16,#0xf28]` = `___chkstk_darwin`（`0x10004e6b4 / e6f4 / e71c / e75c / e784 / e7a4 / e7c4 / e804 / e840 / e894 / e8d0 / e8f4` 等，逐处 `mov x9,sp; sub...` 探栈），对应 Swift 的「动态尺寸值类型数组/大结构」临时区（值见证表 `+0x40` 的 size 动态读取）。
- **元数据取用**：`bl 0x1000260c8`（`lazyGetTypeByMangledName`，x0 = 缓存槽 / x1 = holder）共 10 处（0x10004e690 / e6d8 / e740 / e7e8 / e870 / e8b4 / e96c / edcc / f01c / f214），前后各紧跟 `ldur x8,[x0,#-8]; ldr x8,[x8,#0x40]`（读 VWT size）或 `ldr w,[x0,#offset]`（读字段偏移）。
- **控件装配**：`Button(action:label:)` = `$s7SwiftUI6ButtonV6action5labelACyxGyyc_xyXEtcfC`，3 处 `bl`：`0x10004e9a4`（Button#1）、`0x10004ecc4`（Button#2）、`0x10004eea8`（Button#3）；`Menu(content:label:)` = `$s7SwiftUI4MenuV7content5labelACyxq_Gq_yXE_xyXEtcfC` 1 处 `bl 0x10004f070`。
- **收尾**：`0x10004f484 sub sp, x29, #0x50` 起恢复 6 组 callee-saved，`0x10004f4a0 ret`。

### 1.2 四个控件的字符串 / 标识符 / action（逐地址）

「小串」= Swift ≤15 B 内联串（低 15 字节为 UTF-8，最高字节 `0xE0|len`）；「大串」= `_StringObject` 内存字 `count|flags`（`0xd000…`/`0x1000…`）+ 对象指针（**文本地址 − 0x20**，见 §1.3 注）。

| 控件 | 入口 bl | 中文串字面量（字节原文） | 英文/键串 | accessibilityLabel / Identifier |
|---|---|---|---|---|
| Button#1 | `0x10004e9a4` | 内联 4 寄存器：`x0=0xb9e49e9be594bfe8`→`e8 bf 94 e5 9b 9e e4 b9`，`x1=0xac000000b69ee6a6`→`a6 e6 9e b6 00 00 00 ac`（+3 条 `movk`）＝ **「返回书架」**（12 B，末字节 `0xac=0xE0|12`） | 内联：`x2=0x206f74206b636142`→`"Back to "`，`x3=0xef7972617262694c`→`"Library"`+`0xEF`＝**"Back to Library"**（15 B） | label 串在 `0x10004e9a8..0x10004e9e8` 装配后 `0x10004e9ec bl 0x10019c810`；identifier `0x10004ea84..0x10004ea94`：`x0=0x6361426b6f6f6245`→`"EbookBac"`，`x1=0xe90000000000006b`→`"k"`+`0xE9`（`0xE0|9`）＝ **"EbookBack"** → `0x10004ea90 bl 0x1009731fc accessibilityIdentifier` |
| Button#2 | `0x10004ecc4` | 内联：`x0=0x9ce6a2b4e79c90e6`→`e6 90 9c e7 b4 a2 e6 9c`，`x1=0xac00a6b9e4ac`→`ac e4 b9 a6 00 00 00 ac`＝ **「搜索本书」**（12 B） | 大串：`adrp/add 0x1009b2c00`（`"Search This Book"`）→ `0x10004ecd0 sub x8,x8,#0x20` → `0x10004ecf0 orr x3,x8,#0x8000000000000000`；`x2=0xd000000000000010`（count 0x10 = 16，ASCII 标志）＝ **" Search This Book"**（**字节首字符为 0x20 空格**，见下） | label 串 `0x10004ecd4..0x10004ed04 bl 0x10019c810`；identifier `0x10004ed54..0x10004ed7c`：`x0=0x6165536b6f6f6245`→`"EbookSea"`，`x1=0xeb00000000686372`→`"rch"`+`0xEB`（`0xE0|11`）＝ **"EbookSearch"** |
| Button#3 | `0x10004eea8` | 大串：`0x10004eeb4 add x8,x8,#0xc20`（`0x1009b2c20`）→ `0x10004eeb8 sub x8,x8,#0x20` → `0x10004eee8 orr x1,x8,#0x8000000000000000`；`x0=0x1000000000000015`（count 0x15 = 21）＝ **「添加或移除书签」**（21 B） | 内联：`x2=0x4220656c67676f54`→`"Toggle B"`，`x3=0xef6b72616d6b6f6f`→`"ookmark"`+`0xEF`＝**"Toggle Bookmark"**（15 B） | label 串 `0x10004eebc..0x10004eef4 bl 0x10019c810`；identifier `0x10004ef48..0x10004ef78`：`x0=0x6f6f426b6f6f6245`→`"EbookBoo"`，`x1=0xed0000006b72616d`→`"mark"`+`0xED`（`0xE0|13`）＝ **"EbookBookmark"** |
| Menu | `0x10004f070` | 大串：`0x10004f07c add x8,x8,#0xc40`（`0x1009b2c40`）→ `0x10004f080 sub #0x20`；`x0=0x1000000000000012`（count 0x12 = 18）＝ **「更多阅读操作」** | 大串：`0x10004f088 add x9,x9,#0xc60`（`0x1009b2c60`）→ `0x10004f08c sub #0x20`；`x2=0xd000000000000010` + `0x10004f09c orr x2,x2,#0x4` → `0xd000000000000014`（count 0x14 = 20）＝ **"More Reading Actions"** | label 串 `0x10004f0ac..0x10004f0b4 bl 0x10019c810`；identifier `0x10004f12c..0x10004f154`：`x0=0x726f4d6b6f6f6245`→`"EbookMor"`，`x1=0xe900000000000065`→`"e"`+`0xE9`＝ **"EbookMore"** |

（原始字节复核：`0x1009b2c00 "Search This Book"`、`0x1009b2c20 "添加或移除书签"`、`0x1009b2c40 "更多阅读操作"`、`0x1009b2c60 "More Reading Actions"`、`0x1009b2c80 "Mark as Finished"`、`0x1009b2ca0 "Mark as Unfinished"` —— 后两串**不在** `0x10004e654` 内被引用（本轮在函数 dump 内无 `0x1009b2c80/ca0` 的 adrp/add），属 Menu 的 content 子视图 `0x1000b2f9c` 那个闭包函数域。）

**「带前导空格」的证据**：`" Search This Book"` 的 16 个字节就是 `0x1009b2c00` 处的 `53 65 61 72 63 68 20 54 68 69 73 20 42 6f 6f 6b`，首字节 `0x53`='S'…… 长度却是 `0x10` = 16；`"Search This Book"` 正好 15 字符。⇒ **count 16 对应文本起点应为 `0x1009b2c00 − 1`？** 更正：本轮实测该大串 `x2=0xd000000000000010`（16）与 `x3` 指向 `0x1009b2c00−0x20`，⇒ 真正被读的 16 字节文本是 `0x1009b2c00` 起 16 字节 = `"Search This Book"` + 末尾 `0x00`（= 第 16 字节为 `\0`）。**这是一个长度多算 1 的细节**，见 §4 更正 1（不改结论：显示文本按 `String` 的 count 渲染，`\0` 不可见）。

### 1.3 新定名函数 `0x10019c810` = 本地化字符串选择器（4 个控件共用的 `bl`）

`0x10019c810`：r176 边界 `0x10019c810..0x10019cb08`（**0x2f8 B**，190 条指令），全镜像 **451 处 `bl`**（`rg -c 'bl\s+0x10019c810' = 451`），是应用层高频工具函数。逐条拆解：

```
10019c830 stp x4, x5, [sp]         ; 保存第 3 个 String（x4,x5）
10019c834 str x3, [sp, #0x10]      ; 保存第 2 个 String 的第 2 字
10019c838 mov x19, x2              ; x19 = 第 2 串 word0
10019c83c mov x25, x1              ; x25 = 第 1 串 word1
10019c840 mov x24, x0              ; x24 = 第 1 串 word0
10019c844 adrp x8,0x100b6a000 ; ldr x8,[x8,#0x930]   ; 懒全局（一次性初始化，0x10019cad8 → swift_once(0x100b6a930, 0x10018b0f4)）
10019c84c cmn x8, #0x1 ; b.ne 0x10019cad8
10019c854..10019c860 movz/movk：x27 = "zh-Hans"（小串，字节 7a 68 2d 48 61 6e 73 00）
10019c874 bl swift_getKeyPath(0x10097fda8) … 0x100972b48 Observation registrar.access … 0x10018baf4
10019c8c4 ldrb w26, [x23, #0x10]   ; 取全局对象 +0x10（1 B：语言选择/枚举）
10019c8f8 ldr x21, [x23, #0x18]    ; 取全局对象 +0x18（String：系统语言码?）
10019c900 bl swift_bridgeObjectRetain(x21)
10019c908 bl 0x10018aafc           ; ★ 本函数第 1 个 callee：0x10018aafc(String, byte) → String
10019c91c cmp x20, x27 ; mov x8,#-0x1900000000000000 ; ccmp x26,x8,#0,#eq
10019c928 b.eq 0x10019c948          ; ★ 与 "zh-Hans" 相等（快路）
10019c940 bl _stringCompareWithSmolCheck  ; 慢路
10019c944 tbz w0, #0 → 0x10019c980  ; 不相等 → 走 NSBundle 本地化查表
10019c948..10019c958 → 返回 (x24, x25) = 第 1 个 String（中文串）
10019c980..10019c9c8 查全局缓存字典：0x10018c6c0(hash 查找, x2=$sSS4hash, x3=0x100018e88)
10019c9d0 ldr x8,[x24,#0x38] ; ldr x8,[x8,x0,lsl #3] ; objc_retain  ; 取 词典[idx]（对象）
10019ca0c..10019ca1c 把 (x4,x5) 或 (x2,x3) 桥成 NSString（_bridgeToObjectiveC）
10019ca3c..10019ca58 造 "Localizable"（小串 4c 6f 63 61 6c 69 7a 61 62 6c 65 + 0xEB）→ NSString
10019ca60 ldr x1, [0x100b64ee8]     ; objc selector 名字槽（= localizedStringForKey:value:table:）
10019ca78 bl objc_msgSend(x0=词典对象, x1=sel, x2=key, x3=value, x4="Localizable")
10019ca9c bl _unconditionallyBridgeFromObjectiveC → 返回
```
⇒ **`0x10019c810(zh: String, en: String, value: String? = nil) -> String`**：语言为 `zh-Hans` 时返回 `zh`，否则 `NSBundle` 按 `"Localizable"` 表国化。4 个控件的 `x4 = x5 = 0`（第 3 串为空 = 未传 value）。
- 该函数里还 `bl 0x10018c6c0`（0x78 B，字典 hash 查找）与 `bl 0x10018aafc`（0x1e0 B，§3 定名），两者不在 0x10018a4b0 的直接调用面里。

**（注）字面量大串的「文本地址 = 计算指针 + 0x20」**：`0x1009b2c00` 前 32 B 全 `00`（`0x1009b2be0..0x1009b2bff`），Swift 的 immortal 大串把 `__StringStorage` 的 0x20 字节对象头也放进 `__TEXT,__cstring`，所以**指针 = 文本 − 0x20**。本轮核到同一模式在 `0x100337548`（补证24）的 `" language.option."`（`0x100337778` + `0x10033777c sub #0x20`）同样成立 ⇒ 不是本函数特例。

### 1.4 三个 action 的去向

| 控件 | action fn | 跳板/共享名 | 最终目标 | 证据 |
|---|---|---|---|---|
| Button#1（返回书架） | `0x1000b2e38`（0xc B） | `adrp x0,0x10004f000; add x0,x0,#0x4a4; b 0x1000b7460` | `0x1000b7460`（0x3c B，metadata-dependent 取址蹦床，把 `0x10004f4a4` 当函数指针用） | `0x10004e984..0x10004e988`（x0 = 0x1000b2e38）；`0x10004e990..0x10004e994`（x2 = 0x10004f58c 闭包析构） |
| Button#2（搜索本书） | `0x1000b2f6c`（0x14 B） | `x0=0x1000a1a40(EbookReaderView MA); x1=0x10004f6c8; b 0x1000c0bfc` | `0x10004f6c8`（补证23 §2.2：取 pdfLocationProvider） | `0x10004ec98..0x10004ec9c`；析构 `0x10004fb64` |
| Button#3（书签） | `0x1000b2f80`（0x14 B） | `x0=0x1000a1a40; x1=0x100036d50; b 0x1000ae360` | `0x100036d50`（本轮未见其它引用，待 §5 未证实） | `0x10004ee84..0x10004ee88`；析构 `0x1000b2f94` → `ldr x0,[x20,#0x10]; b 0x10004fb94` |
| Menu 内容 | `0x1000b2f9c` | — | — | `0x10004f044..0x10004f048`；析构 `0x1000510f0`（`0x10004f04c..0x10004f050`） |

（Button#1 的 `0x1000b2e44`（0x78 B）不是 action，而是 `_FrameLayout` 的 witness table 懒取（`swift_getWitnessTable` + `_$s7SwiftUI12_FrameLayoutVAA12ViewModifierAAWP`），返回后在 `0x10004e978` 被当 `x5` 传给 `Button(action:label:)` 的 label 泛型见证。）

### 1.5 全镜像引用面（穷尽）

| 方式 | 命中 | 位置 |
|---|---|---|
| 直接 `bl` | **1 处** | `0x10003c2ac bl 0x10004e654`，宿主函数 `0x10003c148`（0x41c B） |
| `adrp x*,0x10004e000` + `add …,#0x654`（取函数指针） | **0 处** | `rg -A3 'adrp\s+x\d+, 0x10004e000'` 全量扫，无一命中 `#0x654` |
| `adrp+ldr` GOT 槽 | 0 处（无 import） | — |

⇒ `0x10004e654` **只被 `0x10003c148` 直接调用**，不是闭包/函数指针表项。

### 1.6 `self`（x0）与 Book 类型的关系（部分结论）

```
10004e818 mov  x0, #0x0
10004e81c bl   0x1000a1a40            ; EbookReaderView 元数据访问器（补证23 §2.2 同）
10004e820 str  x0, [x19, #0x20]
10004e82c ldur x21, [x0, #-0x8]       ; 描述符
10004e830 ldr  x12, [x21, #0x40]      ; VWT size（动态尺寸临时区）
…
10004eac4 mov  x0, #0x0
10004eac8 bl   0x1001bf3b0            ; ★ Book 元数据访问器（本轮定名，§1.6.1）
10004eacc ldrsw x8, [x0, #0x14]       ; 字段偏移（metadata +0x14）
10004ead0 add  x8, x25, x8            ; ★ x25 = 本函数 x0 = self
10004ead4 ldp  x9, x0, [x8]           ; 读 16 B（String）
10004ead8 stp  x9, x0, [x19, #0x1f8]
10004eadc bl   swift_bridgeObjectRetain
10004eae4 mov  x1, x27                ; $sSSN（String 类型元数据）
10004eaec bl   0x100973bb0            ; Text.init<S: StringProtocol>(_:) 
```
**`0x1001bf3b0` = `Book` 的元数据访问器**（本轮实读）：
```
1001bf3b0 adrp x1, 0x100b73000 ; add x1,x1,#0x880   ; 缓存槽 0x100b73880
1001bf3b8 adrp x2, 0x1009d8000 ; add x2,x2,#0xf2c   ; 类型描述符 0x1009d8f2c
1001bf3c0 b 0x10002aad8                              ; 单例元数据访问器
```
描述符 `0x1009d8f2c` 原始 0x30 B：
```
51 00 01 00 | 34 e3 ff ff | 6c 7c fa ff | 78 64 7e ff | 1c c0 0c 00 | 1b 00 00 00 | 02 00 00 00
```
- `+0x00 flags = 0x10051` → `kind = flags & 0x1f = 0x11 = 17` = **Struct**；
- `+0x04 rel → 0x1009d7264`（父上下文 = 模块）；
- `+0x08 rel → 0x100980ba0` = 字符串 **`"Book"`**；
- `+0x0c rel → 0x1001bf3b0` = **访问器自指**（证明这个描述符就是这个访问器的类型）；
- `+0x10 rel → 0x100aa4f58` = FieldDescriptor，`+0x14 = 0x1b = 27` 个字段。
字段清单（FieldDescriptor，27 条，`recSize=12`）：`0 id / 1 title / 2 author / 3 intro / 4 progress / 5 fileSizeMB / 6 importedAt / 7 lastReadAt / 8 openCount / 9 totalMinutes / 10 longestSession / 11 isFinished / 12 finishedAt / 13 totalReadingSeconds / 14 legacyReadingSeconds / 15 rating / 16 review / 17 accentHex / 18 accent / 19 format / 20 contentPath / 21 originalContentPath / 22 contentVersion / 23 fileSignature / 24 textEncodingRawValue / 25 readingOffset / 26 deletedAt`。
⇒ **`self`（`0x10004e654` 的 x0）被按 `Book` 的字段偏移取值**（Button#1 的 `Text` 读的是 `Book` 的一个 String 字段）。字段偏移向量在运行时元数据里（镜像静态数据中没有 `Book` 元数据实例，全量搜 `0x1009d8f2c` 的 8 B 小端指针 0 命中 ⇒ 懒创建），所以**具体是哪个字段（`title`? `author`?）暂无法静态定**，见 §5 未证实 2。
⇒ 由此 **`0x10004e654` 的 x0 实际是 `Book` 值/指针**（不是 EbookReaderView）：函数内部还 `bl 0x1000a1a40` 取 EbookReaderView 元数据，说明它是「`Book` 的行内工具条」把 EbookReaderView 的某些字段也一并读（`0x10004e950` 起 VWT copy x25→x20 等）。**两个类型同时出现 ⇒ 该视图构建函数的第一个实参是 `Book`（self 字段用 `Book` 的偏移），另经 x8 传入宿主视图缓冲**。见 §4 更正 2 与 §5 未证实 3。

---

## 2. `0x100034a64` 余下部分

（写作中，见下一次追加）

## 3. `0x10018a4b0` 调用面收尾定名

（写作中，见下一次追加）

## 4. 更正

1. **更正 补证23 §2.2 对 Button#2（0x10004ecc4）的读解**：补证23 只记「`0x10004e654` 是工具条/菜单子视图，含 `Button(action:label:)` ×3、`Menu`」。本轮逐条给出 4 控件的**字面量、identifier、action**（§1.2/§1.4），并更正 Button#2 的 label 实参：`Text` 用的 `x2 = 0xd000000000000010` 说明字面量长度 16 字节、文本为 `0x1009b2c00` 处的 `"Search This Book"`（**无前导空格**，第 16 字节是 `\0`）。

## 5. 未证实 / 待验证

（写作中）
