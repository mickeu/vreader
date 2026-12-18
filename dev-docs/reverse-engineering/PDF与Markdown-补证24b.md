# PDF 与 Markdown 补证 24b：`0x10004e654` / `0x100034a64` 余下部分与 `0x10018a4b0` 调用面收尾（第 227 轮）

> 轮次：227。接 `PDF与Markdown-补证24.md`（第 218 轮）§3 未证实 6 / 2 与 `PDF与Markdown-补证23.md` §3 未证实 2 / 6。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 `0x100000000`，vaddr = 0x100000000 + fileoff，已用 LC_SEGMENT_64 `__TEXT vmaddr 0x100000000 / fileoff 0x0` 复核）、`/tmp/txtr/full.asm`（addr<TAB>mnemonic<TAB>operands，**漏所有 `ret` 行**）、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信，30460 条）。
> 本轮脚本：`/tmp/txtr/r227_lib.py`（rg 取区间 + 注解：adrp/add 结算、GOT/`slot_decode` 导入名、字面量串反解、`ret` 补回）、`/tmp/txtr/r227_cache/`（区间 dump 缓存）。
> 逐函数 dump 落盘：`/tmp/txtr/r227_4e654.txt`（916 行，含补回的 `ret`）。

## 0. 结论速览

1. **`0x10004e654` = EbookReaderView 的「顶部工具条/菜单」子视图构建函数**，r176 边界 `0x10004e654..0x10004f4a4`（**0xe50 B**，916 条指令含补回的 `ret`，末指令 `0x10004f4a0 ret`）。函数体是 **3 个 `Button(action:label:)` + 1 个 `Menu(content:label:)`** 顺序装配，每个控件都有「中文小串 / 英文大串 + accessibilityIdentifier」双串（§1.2 表）。
   - Button#1 `accessibilityIdentifier = "EbookBack"`，字面量 `"返回书架"` / `"Back to Library"`，action = `0x1000b2e38 → 0x1000b7460`（→ 目标 `0x10004f4a4`，§1.4）；
   - Button#2 `= "EbookSearch"`，`"搜索本书"` / `"Search This Book"`（英文串 count 记 0x10 = 16，第 16 字节是 `\0`，见 §1.2 注），action = `0x1000b2f6c → 0x10004f6c8`（补证23 §2.2 已证，取 PDF 位置）；
   - Button#3 `= "EbookBookmark"`，`"添加或移除书签"` / `"Toggle Bookmark"`，action = `0x1000b2f80 → 0x100036d50`；
   - Menu `= "EbookMore"`，`"更多阅读操作"` / `"More Reading Actions"`，content 闭包 `0x1000b2f9c` / 析构 `0x1000510f0`。
   4 个控件的显示串都经**同一个本地化选择器 `0x10019c810`**（§1.3，本轮新定名）：`loc(zh: String, en: String, value: String? = nil)` —— 当前 App 语言 `== "zh-Hans"` 返回第 1 个串，否则走 `NSBundle.localizedStringForKey:value:table:"Localizable"`。
2. **`0x10004e654` 的全镜像调用面只有 1 处**：`0x10003c2ac bl 0x10004e654`，宿主函数 `0x10003c148`（0x41c B）。**没有第二处 `bl`、也没有任何 `adrp 0x10004e000 + add #0x654` 的取址**（本轮穷尽扫，§1.5）。
3. **`0x10004e654` 的 x0 是 `Book`（不是 EbookReaderView）**：`0x10004eac8 bl 0x1001bf3b0` = **`Book` 元数据访问器**（描述符 `0x1009d8f2c`：flags 0x10051 → kind 17 Struct、名串 `0x100980ba0 = "Book"`、FieldDescriptor `0x100aa4f58` 27 字段），`0x10004eacc ldrsw x8,[x0,#0x14]` 取字段偏移、`0x10004ead0 add x8,x25,x8` → `ldp x9,x0,[x8]` 读 16 B String → `Text.init<S: StringProtocol>`（§1.6）。
4. **`0x10004e654` 的直接上层 `0x10003c148`（0x41c B）** 是工具条的「容器/安全区」包装：`0x10003c2ac` 调本函数后依次 `EdgeInsets(.horizontal, 22)`（`0x10003c2b8 fmov d0,#22.0`）、`UIDevice.currentDevice.userInterfaceIdiom == 1`（`0x10003c2ec..0x10003c31c`，选择器 `0x100ab629e "currentDevice"` / `0x100ab99ec "userInterfaceIdiom"`）时 top padding 24 否则 10（`0x10003c320 fmov d0,#10.0; fmov d1,#24.0; fcsel d0,d1,d0,eq`）、`Divider()`（`0x10003c4cc`）、`SafeAreaRegions.all`（`0x10003c450`）。再往上的链路：`0x10003c148 ← 0x10003bae4 ← 0x100039344 ← 0x100038e10 ← 0x100044534 ← 0x100045968 ← 0x10004a2c8 ← 0x10005bcf8`（§1.5）。
5. **`0x10004e654` 的 Button#1「返回书架」动作闭合**：`0x1000b2e38 → 0x1000b7460(metadata-dependent) → 0x10004f4a4`（0xe8 B），末步 `0x10004f560 bl $s7SwiftUI13DismissActionV14callAsFunctionyyF` ⇒ **调 SwiftUI `dismiss()` 关闭阅读视图**，之前跑 4 个清理函数 + 一个可选闭包（§1.4）。
6. **`0x100034a64` 余下部分**（§2）：边界 `0x100034a64..0x1000351a4` = **0x740 B / 464 条指令**（末 `0x1000351a0 ret`）；callee 30 项全落点（含 `GeometryProxy.size`、`State.wrappedValue.getter`×3、`Binding.wrappedValue.getter`×2、`Color.black`、`Color.opacity`、`accessibilityIdentifier`、`accessibilityHidden`）；**唯一内联字面量 = `accessibilityIdentifier("EbookPDF")`**（`0x100034fc4..0x100034fec`）；**5 个闭包字段槽**（动态字段偏移自 `[x10+0x24/0x30/0x34/0x38/0x3c]`）分别写入 `0x1000b66fc(→0x1000351a4 写 _pdfLocationProvider)`、`0x1000aef58(→0x1000c6690→0x10004dcc4)`、`0x1000b6708(→0x100035248)`、`0x1000b671c(→0x100035a90)`、`0x1000b6730(→0x100035e34)`；**无任何 `bl` 直达它的调用方**，唯一取址 thunk 是 `0x1000b6510`（`x1=EbookReaderView MA, x2=0x100034a64, b 0x1000c2e50`），被 `0x1000323f0`（宿主函数 `0x1000312f8`，0x3250 B）写进枚举 payload（`swift_storeEnumTagMultiPayload`）。
7. **`0x10018a4b0` 调用面：12 个函数（不是 13），19 处 `bl`**（§3.0 表）。两个此前**从未定名**的函数本轮收尾：
   - **`0x10018aafc`（0x1e0 B）= 有效语言码解析器**：`selection.rawValue != "system"` 直接返回它；等于 `"system"` 时遍历 `_preferredLanguages`（buffer count@+0x10、元素@+0x20 步长 16）逐个 `0x10019b728`（`Locale(identifier:)` 拆 languageCode/script/region）转 `AppLanguage`，取**第一个命中**的 `rawValue`；一个都没命中返回 **`"en"`**（`0x10018aca8..0x10018acb4`）。
   - **`0x10018bd98`（0x4cc B）= 全局初始化器**（`swift_once(0x100b6a938, 0x10018bd98)`，`0x10019caf0` 装填）：用 36 项跳转表 `0x10018c264` 复原每个 tag 的 rawValue，跳过 `"system"`，对每个语言用 `Bundle.main.path(forResource: rawValue, ofType: "lproj")` + `Bundle(path:)` 造 `NSBundle`，最后 `0x10018c220 str x8,[x9,#0xa70]` 写入全局 **`0x100b72a70` = `[String: Bundle]`**，供 `0x10019c810` 查表。
   另两个（补证22b 只给了半句的）也补齐：**`0x10018b8c0` = `layoutDirection` getter**（有效语言码 `"ar"`/`"he"` → `.rightToLeft`，其余/未知 → `.leftToRight`）；**`0x10018b480` = `selection` setter 的 `withMutation` 闭包体**（`strb` 写字段 + Observation `access` + `UserDefaults.standard.set(rawValue, forKey: "app.interfaceLanguage")`，键串 `0x1009b9630`），唯一调用者链 `0x10018b264 → 0x10019cb94 → 0x10018b480`。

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
| Button#2 | `0x10004ecc4` | 内联：`x0=0x9ce6a2b4e79c90e6`→`e6 90 9c e7 b4 a2 e6 9c`，`x1=0xac00a6b9e4ac`→`ac e4 b9 a6 00 00 00 ac`＝ **「搜索本书」**（12 B） | 大串：`adrp x8,0x1009b2000; add x8,x8,#0xc00`（=0x1009b2c00 `"Search This Book"`）→ `0x10004ecd0 sub x8,x8,#0x20` → `0x10004ecf0 orr x3,x8,#0x8000000000000000`；`x2=0xd000000000000010`（count 0x10 = 16，flags 0xd 含 ASCII 位）＝ **"Search This Book"**（15 字符；第 16 字节 = `0x00`，见下注） | label 串 `0x10004ecd4..0x10004ed04 bl 0x10019c810`；identifier `0x10004ed54..0x10004ed7c`：`x0=0x6165536b6f6f6245`→`"EbookSea"`，`x1=0xeb00000000686372`→`"rch"`+`0xEB`（`0xE0|11`）＝ **"EbookSearch"** |
| Button#3 | `0x10004eea8` | 大串：`0x10004eeb4 add x8,x8,#0xc20`（`0x1009b2c20`）→ `0x10004eeb8 sub x8,x8,#0x20` → `0x10004eee8 orr x1,x8,#0x8000000000000000`；`x0=0x1000000000000015`（count 0x15 = 21）＝ **「添加或移除书签」**（21 B） | 内联：`x2=0x4220656c67676f54`→`"Toggle B"`，`x3=0xef6b72616d6b6f6f`→`"ookmark"`+`0xEF`＝**"Toggle Bookmark"**（15 B） | label 串 `0x10004eebc..0x10004eef4 bl 0x10019c810`；identifier `0x10004ef48..0x10004ef78`：`x0=0x6f6f426b6f6f6245`→`"EbookBoo"`，`x1=0xed0000006b72616d`→`"mark"`+`0xED`（`0xE0|13`）＝ **"EbookBookmark"** |
| Menu | `0x10004f070` | 大串：`0x10004f07c add x8,x8,#0xc40`（`0x1009b2c40`）→ `0x10004f080 sub #0x20`；`x0=0x1000000000000012`（count 0x12 = 18）＝ **「更多阅读操作」** | 大串：`0x10004f088 add x9,x9,#0xc60`（`0x1009b2c60`）→ `0x10004f08c sub #0x20`；`x2=0xd000000000000010` + `0x10004f09c orr x2,x2,#0x4` → `0xd000000000000014`（count 0x14 = 20）＝ **"More Reading Actions"** | label 串 `0x10004f0ac..0x10004f0b4 bl 0x10019c810`；identifier `0x10004f12c..0x10004f154`：`x0=0x726f4d6b6f6f6245`→`"EbookMor"`，`x1=0xe900000000000065`→`"e"`+`0xE9`＝ **"EbookMore"** |

（原始字节复核：`0x1009b2c00 "Search This Book"`、`0x1009b2c20 "添加或移除书签"`、`0x1009b2c40 "更多阅读操作"`、`0x1009b2c60 "More Reading Actions"`、`0x1009b2c80 "Mark as Finished"`、`0x1009b2ca0 "Mark as Unfinished"` —— 后两串**不在** `0x10004e654` 内被引用（本轮在函数 dump 内无 `0x1009b2c80/ca0` 的 adrp/add），属 Menu 的 content 子视图 `0x1000b2f9c` 那个闭包函数域。）

**Button#2 英文串的字节注（实事求是）**：`0x1009b2c00` 起 16 字节原文 = `53 65 61 72 63 68 20 54 68 69 73 20 42 6f 6f 6b` = `"Search This Book"`（15 字符，**无前导空格**），而 `x2` 的 count 为 `0x10` = 16 ⇒ 被切出的 16 字节含第 16 字节 `0x00`（`0x1009b2c0f`）。其余三个大串/小串的 count 与可见字节数逐一相符（`"添加或移除书签"` 21 B / count 0x15；`"更多阅读操作"` 18 B / count 0x12；`"More Reading Actions"` 20 B / count 0x14；`"Back to Library"` 15 B / 0xEF；`"Toggle Bookmark"` 15 B / 0xEF）⇒ **只有这一条 count 比可见字符多 1**。可能是源码里写成了带转义 NUL 的字面量、或该字面量在 `__cstring` 里与下一条对齐所致；本条只陈述字节事实，不作因果推断（见 §5 未证实 9）。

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

**Button#1 的「返回书架」最终落点（本轮加证）**：`0x1000b2e38` 把 `0x10004f4a4` 交给 `0x1000b7460`（0x3c B）：
```
1000b746c mov x19, x0            ; 0x10004f4a4
1000b7470 mov x0, #0x0 ; bl 0x1000a1a40
1000b7478 ldur x8,[x0,#-0x8] ; ldrb w8,[x8,#0x50] ; add x9,x8,#0x10 ; bic x8,x9,x8
1000b7488 add x0, x20, x8        ; swiftself → EbookReaderView
1000b748c blr x19                ; 调 0x10004f4a4
```
`0x10004f4a4`（**0xe8 B**，58 条指令）逐段：
```
10004f4c0 bl $s7SwiftUI13DismissActionVMa   ; 取 SwiftUI.DismissAction 元数据
10004f4f4 bl 0x10002f768  (0xf8)
10004f4f8 bl 0x10004c534  (0x400)
10004f4fc bl 0x100049a6c  (0x36c)
10004f500 bl 0x10004de58  (0x7fc)
10004f508 bl 0x1000a1a40 ; ldrsw x8,[x0,#0x30] ; add x8,x20,x8 ; ldr x22,[x8]
10004f518 cbz x22, 0x10004f54c       ; ★ 可选闭包（字段偏移 #0x30 → 12）空则跳过
10004f528 blr x22                    ; 有闭包则先调（首次进入的钩子）
10004f558 bl 0x10043a530  (0x2c)
10004f560 bl $s7SwiftUI13DismissActionV14callAsFunctionyyF   ; ★★ dismiss()：关闭当前阅读视图
```
⇒ **Button#1「返回书架」= 调 `SwiftUI.DismissAction.callAsFunction()`（即 `dismiss()`）把阅读视图关掉**，之前先跑 4 个本地清理函数与一个可选闭包。这一条把「返回书架」控件的动作链闭合到 SwiftUI 的 dismiss。

### 1.5 全镜像引用面（穷尽）

| 方式 | 命中 | 位置 |
|---|---|---|
| 直接 `bl` | **1 处** | `0x10003c2ac bl 0x10004e654`，宿主函数 `0x10003c148`（0x41c B） |
| `adrp x*,0x10004e000` + `add …,#0x654`（取函数指针） | **0 处** | `rg -A3 'adrp\s+x\d+, 0x10004e000'` 全量扫，无一命中 `#0x654` |
| `adrp+ldr` GOT 槽 | 0 处（无 import） | — |

⇒ `0x10004e654` **只被 `0x10003c148` 直接调用**，不是闭包/函数指针表项。

**上层链（`r227_chain.py` 逐级 `bl` 反查，逐级都只有 1 个调用点）**：
```
0x10004e654 (0xe50)  ← 0x10003c2ac in 0x10003c148 (0x41c)
0x10003c148 (0x41c)  ← 0x10003bd40 in 0x10003bae4 (0x664)
0x10003bae4 (0x664)  ← 0x10003a490 in 0x100039344 (0x1aa4)
0x100039344 (0x1aa4) ← 0x100038ea8 in 0x100038e10 (0x534)
0x100038e10 (0x534)  ← 0x100044808 in 0x100044534 (0xa3c)
0x100044534 (0xa3c)  ← 0x100045bec in 0x100045968 (0x9f8)
0x100045968 (0x9f8)  ← 0x10004a7b4 in 0x10004a2c8 (0x16bc)
0x10004a2c8 (0x16bc) ← 0x10005bcf8 in 0x10005bcf8 (0x4, 尾跳 thunk)
```
`0x10003c148` 的内部证据（工具条容器）：`0x10003c2ac bl 0x10004e654` → `0x10003c2b0/0x10003c2bc` `EdgeInsets(.horizontal, 22)`；`0x10003c2e4 ldr x0,[0x100b65fb8]`（`_OBJC_CLASS_$_UIDevice`）+ `0x10003c2e8 objc_opt_self` + `0x10003c2f4 ldr x1,[0x100b646a8]`（`"currentDevice"`）+ `0x10003c30c ldr x1,[0x100b646b0]`（`"userInterfaceIdiom"`）+ `0x10003c31c cmp x27,#0x1` + `0x10003c320 fmov d0,#10.0; fmov d1,#24.0` + `0x10003c328 fcsel d0,d1,d0,eq`（iPad 24 / iPhone 10）；`0x10003c374` `Edge.bottom`、`0x10003c450 SafeAreaRegions.all`、`0x10003c458 Alignment.center`、`0x10003c4cc Divider()`；`0x10003c400 bl 0x10002f860`（0x150 B，返回 Bool，两分支各自 `swift_once` 取一个静态值——很可能是两种底色/材质的 `ShapeStyle`，本轮未定名，见 §5 未证实 11）。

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

### 2.1 边界与收尾

- r176 边界 `0x100034a64 .. 0x1000351a4`，**0x740 B**，464 条指令（含补回的 `ret`）；末指令 `0x1000351a0 ret`，6 组 callee-saved + `d8/d9` 恢复在 `0x100035180..0x10003519c`。
- 序言：`0x100034a64 stp x28,x27,[sp,#-0x60]!` … `0x100034aa0 bl 0x1000a1a40`（取 `EbookReaderView` 元数据，x0=0；`0x100034aa0` 是本函数第一次跨函数调用）。
- 结果写入 `x8`（sret，SwiftUI View 值）。

### 2.2 callee 全落点（按首次出现排序；同一目标只列首处）

| # | 地址 | 目标 | 名称/语义 |
|---|---|---|---|
| 1 | 0x100034aa0 | 0x1000a1a40 | `EbookReaderView` 元数据访问器 |
| 2 | 0x100034b08 | 0x1000260c8 | 惰性元数据（cache 0x100b6f820 / holder 0x10097c7f0） |
| 3 | 0x100034b38 | 0x100973094 | **`GeometryProxy.size`**（`$s7SwiftUI13GeometryProxyV4sizeSo6CGSizeVvg`） |
| 4 | 0x100034b7c | 0x1000260c8 | 惰性元数据（0x100b6eca0 / 0x10097bed0） |
| 5 | 0x100034b8c | 0x1009740e4 | `State.wrappedValue.getter`（第 1 次） |
| 6 | 0x100034b98 → 0x100034ba0 | 0x100028350 / 0x10002aa54 | 值赋值 / 旧值释放（VWT 派生的小工具） |
| 7 | 0x100034bac | 0x1000b66e8 | **类型元数据访问器**（cache 0x100b6faf0 / 描述符 0x1009d7e34） |
| 8 | 0x100034bcc / 0x100034bf4 | 0x1000260c8 ×2 | 另两个 State 的元数据（0x100b6e730/0x10097ba20、0x100b6e748/0x10097ba38） |
| 9 | 0x100034bd8 / 0x100034c00 | 0x1009740e4 ×2 | `State.wrappedValue.getter`（第 2、3 次 ⇒ 全函数共 3 次） |
| 10 | 0x100034c1c / 0x100034c54 | 0x100029670 / 0x10002962c | VWT copy / take |
| 11 | 0x100034c40 | 0x100976ca0 | `swift_allocObject`（闭包盒，size 0x7e8 槽） |
| 12 | 0x100034c6c | 0x100029a78 | 惰性 ObjC 类元数据（x1=0x100b707f0 / x2=0x100b65fc0） |
| 13 | 0x100034cd0 | 0x1000260c8 | 0x100b6e6f0 / 0x10097b9e0（Binding 的元数据） |
| 14 | 0x100034ce4 | 0x1009741d4 | **`Binding.wrappedValue.getter`**（第 1 次） |
| 15 | 0x100034cec | 0x1001a423c | 本地函数（0xdc B） |
| 16 | 0x100034cf8 / 0x100034d98 / 0x1000350c8 | 0x10009c7b8 ×3 | 本地函数（0x34 B，构造/拷贝小结构） |
| 17 | 0x100034d04 | 0x1009754f4 | `UIColor(_: SwiftUI.Color)` |
| 18 | 0x100034d58 | 0x1009741d4 | `Binding.wrappedValue.getter`（第 2 次 ⇒ 全函数共 2 次） |
| 19 | 0x100034d98 之后 | 0x100029670 / 0x10002962c / 0x100976ca0 ×5 | 四个闭包盒（0x100b21810 / 0x100b21838 / 0x100b21860 / 0x100b21888） |
| 20 | 0x100034fb8 | 0x1000b673c | **witness 懒取器**（0xb0 B：`swift_getWitnessTable` + `_$s7SwiftUI30_EnvironmentKeyWritingModifierVyxGAA04ViewF0AAMc`，缓存 0x100b6f828） |
| 21 | 0x100034fc0 | 0x100976ad8 | `objc_retain_x25` |
| 22 | 0x100034fec | 0x100973dc0 | `accessibilityIdentifier(_: String)` |
| 23 | 0x100035008 | 0x100974360 | `Alignment.center` |
| 24 | 0x100035014 | 0x100973fe8 | `Color.black` |
| 25 | 0x10003510c | 0x10097400c | `Color.opacity(_:)` |
| 26 | 0x100035118 / 0x10003515c | 0x100977030 | `swift_release` ×2 |
| 27 | 0x10003513c | 0x1000af284 | 本地函数（0x70 B） |
| 28 | 0x100035154 | 0x100973d30 | **`accessibilityHidden(_: Bool)`** |
| 29 | 0x100034f5c | 0x100976e98 | `swift_getKeyPath(0x10097c7a0)` |
| 30 | 0x100034f98 | 0x1009731b4 | `LayoutDirection` 元数据（初值取 `leftToRight`，`0x1000350f8/0x1000350fc` 走 VWT `+0x68` 的 init） |

（`0x1000260c8` 共 9 处、`0x100029a38`（VWT destroy）共 6 处、`0x100029998/0x100029c5c` 类 VWT 工具按上表归类；全部 `___chkstk_darwin` 探栈 8 处。）

### 2.3 五个「闭包字段」注入槽（动态字段偏移来自 `ldrsw x8,[x10,#off]`，不是立即数）

`x19` 是**捕获帧**（`mov x19, sp` 一类），`x26` 是正在构造的子视图结构体；`x10 = [x19,#0x40]` 是它的元数据，字段偏移从 `[x10+0x24..0x3c]` 读：

| 字段偏移读取 | 存入的 fn 指针 | ctx 源 | fn 的去向 |
|---|---|---|---|
| `ldrsw x8,[x10,#0x24]`（0x100034ecc） | `0x1000b66fc` | `[x19,#0x28]` | `adrp x2,0x100035000; add x2,#0x1a4; b 0x1000ac5a0` → **`0x1000351a4`（写 `_pdfLocationProvider`，补证23 §2.1）** |
| `ldrsw x8,[x10,#0x28]`（0x100034ee0） | 纯值 `[x19,#0x20]`（非闭包） | — | — |
| `ldrsw x8,[x10,#0x2c]`（0x100034eec） | 纯值 `[x19,#0x1c]` 的 1 B | — | — |
| `ldrsw x8,[x10,#0x30]`（0x100034ef8） | `0x1000aef58` | `[x19,#0x10]` | `adrp x0,0x1000c6000; add x0,#0x690; b 0x1000aef64` → `0x1000c6690(x0=0x1000c6690)` → `bl 0x10004dcc4`（0x194 B） |
| `ldrsw x8,[x10,#0x34]`（0x100034f10） | `0x1000b6708` | `[x19,#0x8]` | `x0=0x1000a1a40; x1=0x100035248; b 0x1000ae360` → **`0x100035248`（0x848 B）** |
| `ldrsw x8,[x10,#0x38]`（0x100034f28） | `0x1000b671c` | `[x19,#0x0]` | `x0=0x1000a1a40; x1=0x100035a90; b 0x1000ae360` → **`0x100035a90`（0x3a4 B）** |
| `ldrsw x8,[x10,#0x3c]`（0x100034f40） | `0x1000b6730` | `x24` | `adrp x2,0x100035000; add x2,#0xe34; b 0x1000ac5a0` → **`0x100035e34`（0xa0 B）** |

（对照补证23 §2.1 的 `ldrsw x8,[x10,#0x24]` 字段 index 5：本轮把同一段的前后 4 个槽也读了出来。）

### 2.4 字符串 / 字面量引用（全函数唯一一处内联串）

```
100034fc4 mov  x0, #0x6245            ; 'EB'
100034fc8 movk x0, #0x6f6f, lsl #16   ; 'oo'  → "Ebook"
100034fcc movk x0, #0x506b, lsl #32   ; 'kP'  → "EbookP"
100034fd0 movk x0, #0x4644, lsl #48   ; 'DF'  → "EbookPDF"
100034fdc mov  x1, #-0x1800000000000000   ; 0xE800000000000000 = 0xE0|8 = 长度 8
100034fec bl   0x100973dc0            ; accessibilityIdentifier("EbookPDF")
```
⇒ **`0x100034a64` 构造的视图 `accessibilityIdentifier = "EbookPDF"`**（与 §1.2 的 `"EbookBack" / "EbookSearch" / "EbookBookmark" / "EbookMore"` 同一命名词表 ⇒ 都是 `Ebook*` 系列标识符）。

### 2.5 被谁调用（穷尽）

| 方式 | 命中 | 说明 |
|---|---|---|
| 直接 `bl` | **0 处** | `rg 'bl\s+0x100034a64'` 无命中 |
| 函数指针取址 | **1 处** | thunk **`0x1000b6510`**（0x14 B）：`adrp x1,0x1000a1000; add x1,#0xa40`（=0x1000a1a40）→ `adrp x2,0x100034000; add x2,#0xa64`（=**0x100034a64**）→ `b 0x1000c2e50` |
| 该 thunk 的使用点 | **1 处** | `0x1000323f0 add x8, x8, #0x510`（x8 = 0x1000b6510），紧随 `0x1000323f8 stp x8, x20, [x25]` + `0x100032404 bl 0x100097709c swift_storeEnumTagMultiPayload` ⇒ 把「(0x1000b6510, 盒 0x1000323d4 的 allocObject)」作为**枚举 payload** 写进宿主视图的字段 |
| 宿主函数 | `0x1000312f8`（**0x3250 B**，本轮未展开） | `0x1000c2e50`（0x60 B）是「metadata-dependent function pointer」蹦床：`blr x1(=MA) → ldur [meta-8] → ldrb [desc+0x50] → (x+0x10)&~x → add x2,x20,x8 → br x3`，即把 `0x100034a64` 当 `EbookReaderView` 某方法调用 |

⇒ 结论：`0x100034a64` 是 `EbookReaderView`（0x1000312f8 那个巨型 body 体系）里的一个**分支子视图构建器**，返回值带 `accessibilityIdentifier("EbookPDF")`，且是**唯一**往 `_pdfLocationProvider` 注入 provider 的地方（补证23 §2.1 的字段 #48 写点唯一性再次成立）。

---

## 3. `0x10018a4b0` 调用面收尾定名

### 3.0 先把「13 函数」改正为 12（更正 补证23 §1.5）

本轮重扫：`rg '\bbl\s+0x10018a4b0\b' full.asm` = **19 处**，归并到 **12 个函数**（不是 13）。逐函数：

| 函数 | 大小 | bl 点（+函数内偏移） | 本轮定名 |
|---|---|---|---|
| 0x10018aafc | 0x1e0 | 0x10018ab2c(+0x30)、0x10018aca0(+0x1a4) | **【本轮】有效语言码解析器**（§3.1） |
| 0x10018acdc | 0x84 | 0x10018acf4、0x10018ad04 | `==`（补证24） |
| 0x10018ad60 | 0x60 | 0x10018ad84 | `hashValue`（补证24） |
| 0x10018adc0 | 0x40 | 0x10018add4 | `hash(into:)`（补证24） |
| 0x10018ae00 | 0x5c | 0x10018ae20 | `_rawHashValue(seed:)`（补证24） |
| 0x10018b08c | 0x28 | 0x10018b0a0 | `rawValue`/`id` 见证蹦床（补证24） |
| 0x10018b264 | 0x21c | 0x10018b288、0x10018b298、0x10018b40c | `selection` 的 setter（补证22b；见 §3.4） |
| 0x10018b480 | 0x110 | 0x10018b51c(+0x9c) | **【本轮】`selection` setter 的 `withMutation` 闭包体**（§3.4） |
| 0x10018b8c0 | 0x1d8 | 0x10018b9b8(+0xf8) | **【本轮】`AppLanguageStore.layoutDirection` getter**（§3.3） |
| 0x10018bd98 | 0x4cc | 0x10018c0c0(+0x328) | **【本轮】全局初始化器：`[String: Bundle]` 语言包表**（§3.2） |
| 0x100337548 | 0x540 | 0x100337794、0x1003378f0、0x100337900 | 语言选项 Button 行（补证24） |
| 0x100337c74 | 0x304 | 0x100337de8、0x100337df8 | 语言行内容（补证24） |

### 3.1 `0x10018aafc`（0x1e0 B）= 有效语言码解析器

**签名（寄存器级）**：`x0` = `_preferredLanguages` 的 **buffer 字**（`_ContiguousArrayStorage<String>` 指针，count 在 `+0x10`、元素从 `+0x20` 起每 16 B 一个 String）；`x1` = `AppLanguage`（1 B tag）。返回 String（x0/x1）。

逐条（关键段）：
```
10018ab1c..10018ab24 movz/movk x20 = "system"（0x6d6574737973：0x7973 0x7473 0x6d65）
10018ab28 mov  x0, x1
10018ab2c bl   0x10018a4b0              ; selection.rawValue
10018ab30 cmp  x0, x20 ; 10018ab38 cmp x1, #-0x1a00000000000000 ; b.ne 0x10018ab50
10018ab64 bl   _stringCompareWithSmolCheck   ; 慢路比较
10018ab7c tbz  w20, #0x0, 0x10018acb8    ; ★ 不等于 "system" ⇒ 直接返回 selection.rawValue（后面 0x10018acb8 的 (x0,x1) 就是 rawValue）
10018ab80 mov  x28, #0x0
10018ab84 ldr  x25, [x19, #0x10]         ; 数组 count
10018ab88 add  x26, x19, #0x28
10018ab90 ldr  x19, [0x100b1d970]        ; __swiftEmptyArrayStorage（收集 [UInt8]）
10018ab9c add  x20, x26, x28, lsl #4     ; 元素指针 = x19+0x20+16*i
10018aba0 cmp  x25, x28 ; b.eq 0x10018ac88   ; 循环结束判定
10018abb8 ldp  x23, x24, [x20, #-0x8]    ; 读一个 String
10018abcc bl   0x10019b728               ; ★ String → AppLanguage（见 §3.5），x0 = tag 或 0x24
10018abe8 cmp  w21, #0x24 ; b.eq 跳过    ; 0x24 = 未命中哨兵
10018ac14 strb w23, [x8, #0x20]          ; 命中 ⇒ 把 tag 追加进 [UInt8]
10018ac88 ldr  x8, [x19, #0x10] ; cbz x8, 0x10018aca8
10018ac90 ldrb w20, [x19, #0x20]         ; 取第一个命中的 tag
10018aca0 bl   0x10018a4b0               ; tag → rawValue（★ 第 2 处 bl）
10018aca8..10018acb4 空表 ⇒ x0=0x6e65('e','n'), x1=-0x1e00000000000000（0xE2 = 0xE0|2）⇒ 返回 "en"
```
**伪代码（可直接实现）**：
```swift
// txt_reader.AppLanguageStore 的私有/静态解析器（`_preferredLanguages` buffer + `_selection` tag 入参）
static func effectiveLanguageCode(_ preferredLanguages: [String], _ selection: AppLanguage) -> String {
    if selection.rawValue != "system" { return selection.rawValue }
    var tags: [UInt8] = []
    for s in preferredLanguages {
        if case let t = AppLanguage(localeIdentifier: s), t != nil { tags.append(t.tag) }  // 0x10019b728，未命中 = 0x24
    }
    if let first = tags.first { return AppLanguage(rawValue: first).rawValue }
    return "en"
}
```
调用方两处：`0x10018b8c0`（+0x10018b980，layoutDirection）与 `0x10019c810`（+0x10019c908，本地化选择器）—— 正是「系统语言 → 语言包/文字方向」的共同上游。

### 3.2 `0x10018bd98`（0x4cc B）= 全局初始化器：`[String: Bundle]`（`xx.lproj`）语言包表

**它由 `swift_once` 触发**（`0x10019caf0..0x10019cb04`：`adrp x0,0x100b6a000; add x0,#0x938; adrp x1,0x10018b000; add x1,#0xd98; bl swift_once`），所以它**不是** `AppLanguageStore` 的成员方法，而是 Swift 的「全局惰性初始化函数」。同族另一个是 `0x10018b0f4`（初始化 0x100b6a930，被 0x10019cad8 的 swift_once 用）。

逐段：
1. `0x10018bdb8..10018bde4`：`x19 = __swiftEmptyArrayStorage`（收集 `[(String, Bundle)]`，元素 24 B）；`x23 = 0x100b6af20`（= 静态 `allCases` 数组 − 8，使 `[x23+0x28+i]` 命中 `0x100b6af48+i` = 第 i 个 tag 字节）；`x24 = "zh-Hans"`（默认值，0x73006e61482d687a）；`x25 = 0x10018c264`（**36 项 4 B 相对跳转表**）。
2. `0x10018bdf0..10018bdf8`：`add x22,#1; cmp x22,#0x24; b.eq 0x10018c058` ⇒ **36 次循环**，tag 取 `ldrb w26,[x8,#0x28]`（0x10018be00），`ldrsw x9,[x25,x26,lsl #2]; add x8,(adr 0x10018be0c); br x8`。
3. 每个 case 把 `(x0,x1)` 设成**该 case 的 rawValue 小串**（如 `mov w0,#0x6e65` + `0xE2` = `"en"`、`0x766c` = `"lv"`、`0x6f72` = `"ro"`、`0x7465` = `"et"`、`0x6c6e` = `"nl"`、`0x6874` = `"th"`、`0x6b75` = `"uk"`、`0x6564` = `"de"`、`0x7365` = `"es"`、`0x7266` = `"fr"`、`0x616a` = `"ja"`、`0x6c73` = `"sl"`、`0x736d` = `"ms"`、`0x7261` = `"ar"`、`0x626e` = `"nb"`、`0x6568` = `"he"`、`0x6b73` = `"sk"`、`0x7268` = `"hr"`、`0x7568` = `"hu"`、`0x6c70` = `"pl"`、`0x6976` = `"vi"`、`0x6968` = `"hi"`、`0x6164` = `"da"`、`0x746e`/`0x746e`… 等，与补证23 §1.3 的 rawValue 表逐条同源），再在 `0x10018bfc0..10018bfd8` 用 `_stringCompareWithSmolCheck(code, "system")` 过滤，`tbnz w21,#0 → 0x10018bdf0`（等于 "system" 的 tag 0 被跳过）。
4. `0x10018c058`：若收集表非空 →
```
10018c060 objc_opt_self(NSUserDefaults? no: _OBJC_CLASS_$_NSBundle 0x100b65f88)
10018c0a0 ldr x1,[0x100b64618] ; bl objc_msgSend   → sel "mainBundle"（0x100ab7469）
10018c0c0 bl 0x10018a4b0                            ; ★ tag → rawValue（本函数的唯一 bl）
10018c0cc bl _bridgeToObjectiveC                    ; rawValue → NSString
10018c0dc..10018c0e8 造 "lproj"（0x706c 0x6f72 0x6a + 0xE5）
10018c0f8 ldr x1,[0x100b64ef0] ; bl objc_msgSend   → sel "pathForResource:ofType:"（0x100ab7bb3）
10018c130 objc_allocWithZone(NSBundle) ; sel "initWithPath:"（0x100ab6cb0）
10018c08c stp x23, x24, [x8, #0x20] ; str x25,[x8,#0x30]   ; 追加 (rawValue, Bundle) 到 24 B 元素表
```
5. `0x10018c1bc..10018c220`：`DictionaryStorage.allocate(capacity:)` + `0x10019b2f4`（字典合并）→ **`0x10018c220 str x8, [x9, #0xa70]`，即写全局 `0x100b72a70`**（`[String: Bundle]`）。若收集表为空则写 `__swiftEmptyDictionarySingleton`（0x10018c1e8..0x10018c1ec）。

**语义**：`static let languageBundles: [String: Bundle] = { for lang in AppLanguage.allCases where lang.rawValue != "system" { if let p = Bundle.main.path(forResource: lang.rawValue, ofType: "lproj"), let b = Bundle(path: p) { out[lang.rawValue] = b } } }()`。
⇒ 与 `0x10019c810` 的消费端完全对上（`0x10019c990 ldr x24,[0x100b72a70]` → `0x10018c6c0` 按语言码查字典 → `objc_msgSend(..., localizedStringForKey:value:table:)`）。

### 3.3 `0x10018b8c0`（0x1d8 B）= `AppLanguageStore.layoutDirection` getter

```
10018b8e4..10018b8ec swift_getKeyPath(0x10097fda8)  ; \.selection
10018b918 bl 0x100026200(0x100b7f1a0, 0x10018baf4, 0x10097fd88)   ; Observation 见证表
10018b930 bl 0x100972b48 (ObservationRegistrar.access)
10018b93c ldrb w22, [x21, #0x10]     ; _selection
10018b940..10018b948 swift_getKeyPath(0x10097fdd0)  ; \.preferredLanguages
10018b964 bl 0x100972b48 (access, 第 2 次)
10018b970 ldr  x20, [x21, #0x18]     ; _preferredLanguages.buffer
10018b97c mov  x1, x22
10018b980 bl   0x10018aafc           ; ★ 有效语言码
10018b99c bl   0x10019b6bc           ; String → AppLanguage tag（未命中 0x24）
10018b9a4 cmp  w8, #0x24 ; b.ne 0x10018b9b8
10018b9ac..10018b9b4 未命中 ⇒ LayoutDirection.leftToRight（0x100b1ae78）
10018b9b8 bl   0x10018a4b0           ; ★ tag → rawValue
10018b9c0 mov  w8, #0x7261 ; cmp x0, x8 … "ar"  → 0x10018ba0c rightToLeft（0x100b1ae80）
10018ba54 mov  w8, #0x6568 ; cmp x22, x8 … "he" → 0x10018ba0c rightToLeft
否则 → 0x10018b9ac leftToRight
10018ba1c bl 0x1009731b4 (LayoutDirection 元数据) ; blr x8([meta-8]+0x68) 初始化返回结构
```
**伪代码**：
```swift
public var layoutDirection: SwiftUI.LayoutDirection {
    let code = Self.effectiveLanguageCode(_preferredLanguages, _selection)
    guard let lang = AppLanguage(rawValue: code) else { return .leftToRight }   // 0x10019b6bc 未命中 0x24
    return (lang.rawValue == "ar" || lang.rawValue == "he") ? .rightToLeft : .leftToRight
}
```
（`0x10018b8c0` 的两次 `access`、两把 KeyPath、同一个 `0x100026200` 见证表，与 补证22b §4.2 的「同时观察两个字段的方法」同一对象；本轮给出了返回值语义与 `"ar"/"he"` 常量。）

### 3.4 `0x10018b480`（0x110 B）= `selection` setter 的 `withMutation` 闭包体

```
10018b49c strb w1, [x0, #0x10]           ; ★ _selection = newValue（x0=store, w1=tag）
10018b4a0..10018b4bc objc_opt_self(NSUserDefaults) + sel "standardUserDefaults"（0x100ab90e6）
10018b4c4..10018b4cc swift_getKeyPath(0x10097fda8)  ; \.selection
10018b4f8 bl 0x100026200(0x100b7f1a0, 0x10018baf4, 0x10097fd88)
10018b50c bl 0x100972b48                  ; ObservationRegistrar.access
10018b518 ldrb w0, [x23, #0x10]
10018b51c bl 0x10018a4b0                  ; ★ rawValue（本函数唯一 bl）
10018b524 bl _bridgeToObjectiveC
10018b534..10018b540 造 key "app.interfaceLanguage"（0x1009b9630，count 0x15 = 21，大串指针 −0x20）
10018b554..10018b568 objc_msgSend(defaults, sel "setObject:forKey:"（0x100ab8c97）, rawValue, "app.interfaceLanguage")
```
唯一调用者：**`0x10019cb94`**（0x1c B：`ldr x0,[x20,#0x10]; ldrb w1,[x20,#0x18]; bl 0x10018b480`），而 `0x10019cb94` 由 **`0x10018b264`** 在 `0x10018b348..0x10018b368` 作为 `ObservationRegistrar.withMutation(of:keyPath:_:)`（`0x100972b3c`）的闭包实参传入；`0x10018b264` 自己先比较「旧 rawValue == 新 rawValue」（`0x10018b2b0 b.eq 0x10018b37c` / `0x10018b2d8 tbnz w23,#0,0x10018b38c`），**相等时走 0x10018b38c 的重复写+重复持久化，不等时走 withMutation → 0x10019cb94 → 0x10018b480**。
⇒ 定名（细化 补证22b §4.2 的「selection 的 setter 另一条目（直接落字段版）」）：**`0x10018b480` = `AppLanguageStore.selection` 的写入体（`_selection = newValue` + Observation `access` + `UserDefaults.standard.set(rawValue, forKey: "app.interfaceLanguage")`）**；持久化键 **`app.interfaceLanguage`** 是本轮新证据（字符串 `0x1009b9630`）。

### 3.5 附带：`0x10019b728`（0x10e8 B）= `AppLanguage(localeIdentifier:)`

它是 `0x10018aafc` 的循环体 callee，**返回 tag 字节或 0x24 哨兵**。头段证据：`0x10019b7d4 bl $s10Foundation6LocaleV8LanguageVMa`、`0x10019b8ac bl $s10Foundation6LocaleV10identifierACSS_tcfC`、`0x10019b8b8 bl Locale.language`、`0x10019b8c4 bl Locale.Language.languageCode`、`0x10019b940 bl LanguageCode.identifier`、`0x10019b9c4 bl Locale.Language.script`、`0x10019ba24 bl Locale.Language.region`、`0x10019ba84 bl Script.identifier`、`0x10019bb28 bl Region.identifier`、`0x10019bacc/_stringCompareWithSmolCheck` 与 `0x10019bba4 bl 0x100189590`（0xa4 B）等 ⇒ 用 Foundation 的 `Locale(identifier:)` 拆出 **languageCode / script / region** 再映射到 36 个 case（如 `zh`+`Hans`→ simplifiedChinese、`pt`+`BR`→ brazilianPortuguese、`nb`→ norwegianBokmal）；落空返回 `0x24`。（本函数不在 `0x10018a4b0` 直接调用面内，但与 `0x10018a4b0` 同一枚举，作为 §3.1 的依赖记录。）

---

## 4. 更正

1. **更正 补证23 §1.5 的「13 函数」**：`bl 0x10018a4b0` 实际归并到 **12 个函数**（§3.0 表；19 处 bl）。补证23 的表本身只有 12 行，其文字「13 函数」是计数笔误。
2. **更正 补证24 §0 第 2 条 / 补证23 §1.4**：`0x10004e654` 的 x0 **不是** `EbookReaderView`——它按 **`Book`** 的字段偏移取值（`0x10004eac8 bl 0x1001bf3b0` = `Book` 元数据访问器 → `0x10004eacc ldrsw x8,[x0,#0x14]` → `0x10004ead0 add x8,x25,x8` → `ldp x9,x0,[x8]` 读 16 B String 交给 `Text.init<S: StringProtocol>`）。函数内另有 `0x10004e81c bl 0x1000a1a40`（EbookReaderView 元数据）只用于值见证/尺寸计算。⇒ §1.1 的「x0 = 宿主视图值」改为「x0 = `Book` 值（或指向 Book 的指针），x8 = View sret 缓冲」。
3. **更正本轮 §1.0 草稿里对 Button#2 英文串的写法**（初稿曾写 `" Search This Book"`，带前导空格）：字节实证 `0x1009b2c00` 起是 `53 65 61 ...`（首字节为 `'S'`），**无前导空格**，正解是 `"Search This Book"`，只是 `_countAndFlagsBits` 记 16（第 16 字节 `\0`）。补证23/24 原文未写过「前导空格」，此处不属于对旧报告的更正。
4. **补充 补证22b §2.6 的两行**（`0x10018b480` / `0x10018b8c0`）：前者已给出 `strb` 之后的持久化键 `app.interfaceLanguage` 与唯一调用者链（0x10018b264 → 0x10019cb94 → 0x10018b480）；后者已给出返回值语义（`"ar"/"he"` → `.rightToLeft`，未知语言 → `.leftToRight`）。
5. **补充 补证24 §1.3 的 `0x10019c810`**：它是「zh-Hans 直返 / 否则 NSBundle 查表」的本地化选择器，且**依赖全局 `0x100b72a70`（`[String: Bundle]`，由 `0x10018bd98` 一次性建表）与 `0x10018aafc`**（§3.1/§3.2）。另 `0x10019cc70`（0x20c B，补证22b §2.6 提到但未定名）也在此链条上（`0x10019ccf8 bl 0x10019c810`、`0x10019cdb8 bl 0x10018aafc`、`0x10019cdd8 bl Locale(identifier:)`）⇒ 它是「本地化 + Locale 构造」的包装函数（本轮未展开，见 §5）。

---

## 5. 未证实 / 待验证

1. **`0x10004e654` 读的 `Book` 字段是哪一个**：`ldrsw x8,[x0,#0x14]` 是 `Book` 元数据的第 1 个字段偏移（或第 2 个，取决于 Swift 结构体元数据头部长度），`Book` 元数据是运行时懒建的（全量搜 `0x1009d8f2c` 小端指针 0 命中）⇒ 静态无法读出偏移值，**不能**断定是 `title` 还是 `id`。待验证：在设备上 dump `Book` 元数据字段偏移向量（或找 `self.<field>` 的写入点）。
2. **`x0` 是 `Book` 值本体还是 `Book*`**：函数里既 `bl 0x1001bf3b0`（Book MA）又 `bl 0x1000a1a40`（EbookReaderView MA），两套元数据都用；本轮只证「字段偏移取自 Book」，未证 x0 的实参是内联 `Book` 拷贝还是指针 ⇒ 具体签名（`Book` / `inout Book` / `Book` 的一部分 in EbookReaderView）待验证。
3. **`0x100035248`（0x848 B）/ `0x100035a90`（0x3a4 B）/ `0x100035e34`（0xa0 B）/ `0x1000c6690→0x10004dcc4`（0x194 B）四个闭包目标的业务语义**：本轮只给出「它们被写进 `0x100034a64` 子视图的 4 个动态字段槽」（§2.3）。其中 `0x100035e34` 可读到 `swift_getKeyPath`+`State.wrappedValue.setter(0x1009740f0)`+`0x1000a1a40` 偏移 `#0x6c` ⇒ 形态是「写一个 State」，但写哪个字段、写什么值未读；其余三个未展开。
4. **`0x1000312f8`（0x3250 B，宿主 body）里 `0x1000b6510` 那个枚举 payload 的枚举类型与分支条件**：只读到 `0x1000323f0..0x100032404`（取 0x1000b6510、`stp` 写盒、`swift_storeEnumTagMultiPayload`），未解该枚举描述符。
5. **`0x10018bd98` 的 `[String: Bundle]` 字典类型元数据 holder `0x10097fdf8`** 未解成可读类型串（只从 `swift_bridgeObjectRetain` + `DictionaryStorage.allocate` + `0x10019b2f4` 判定为「String 键 → 对象」的 Swift Dictionary，键=`rawValue`、值=`NSBundle`）。
6. **`0x10018aafc` 的 Swift 源级参数形态**：x0 是「数组 buffer 字」而非 `Array` 值（16 B）整体入参，说明该函数在源码层可能是静态函数被编译器特化、或第一个形参不是 `[String]` 而是数组的 `_ContiguousArrayStorage`；未在 Swift ABI 层二次证明。
7. **`0x10019cc70`（0x20c B）** 归属与语义（补证22b §2.6 提到「未展开」）：本轮只见到它 `bl 0x10019c810`、`0x10018aafc`、`Locale(identifier:)`。
8. **`0x10018b264` 相等分支的「重复写 + 重复持久化」是否真实冗余**（0x10018b37c→0x10018b38c）：本轮按指令直读描述，未确认编译器是否把 `didSet` 拆成了这两条路。
9. **Button#2 英文大串 count 比可见字符多 1**（§1.2 注）：`x2=0xd000000000000010` = 16 而 `0x1009b2c00` 处可见 15 字符，第 16 字节是 `\0`。可能是字面量本身含 NUL 或切取长度取自对齐后的槽；**未**证明原因，也**未**验证运行时 `Text`/`localizedStringForKey:` 是否会因此多显示一个不可见字符。
10. **Button#3「添加或移除书签」的 action 目标 `0x100036d50`**（经 `0x1000b2f80 → 0x1000ae360`）本轮未读函数体（不在两项主攻范围内），只说清跳板链。同理 Menu 的 content 闭包 `0x1000b2f9c` / 析构 `0x1000510f0`、Button#1 的 4 个清理函数（`0x10002f768 / 0x10004c534 / 0x100049a6c / 0x10004de58`）与 `0x10043a530` 只给地址未定性。
11. **`0x10003c148` 里 `0x10003c400 bl 0x10002f860`（0x150 B）返回的 Bool 及其两个 `swift_once` 静态值（`0x100bd8cb8` / `0x100bd8c58`，初始化函数 `0x10019eba4` / `0x10019e288`）** 未定名；从用法（分支后取静态值参与 `safeArea/overlay` 的 modifier 链）推断是两种外观（如浅/深底的 ShapeStyle 或材质的 `Color`），但**未读** `0x10002f860` 本体，不作结论。
12. **`0x100034a64` 的 4 个非 provider 闭包目标**已在 §5.3 列出，均未读业务语义（`0x100035248` / `0x100035a90` / `0x100035e34` / `0x1000c6690→0x10004dcc4`）。
13. **`0x10018bd98` 的字典元素类型 holder `0x10097fdf8`** 未反解成 mangled 类型串（只由 `swift_bridgeObjectRetain`+`DictionaryStorage.allocate`+`0x10019b2f4` 推为 `[String: Bundle]`）。

---

## 6. 本轮脚本与复算

- `/tmp/txtr/r227_lib.py`：`rows(lo,hi)`（rg 取 `full.asm` 区间 + `/tmp/txtr/r227_cache/*.pkl` 缓存）、`annot(ls)`（adrp/add 结算到地址、`slot_decode` 解 GOT 导入名、字面量串反解、`ret` 由二进制 `0xd65f03c0` 补回）、`fn_of/nm`（`r176_fstarts.json` 归并）。
- `/tmp/txtr/r227_chain.py`：`bl` 反向调用链（`0x10004e654 ← 0x10003c148 ← 0x10003bae4 ← 0x100039344 ← 0x100038e10 ← 0x100044534 ← 0x100045968 ← 0x10004a2c8 ← 0x10005bcf8`）。
- `/tmp/txtr/r227_jtbd98.py`：解 `0x10018bd98` 的 36 项跳转表 `0x10018c264`（tag → rawValue 小串）。
- `/tmp/txtr/r227_4e654.txt`（916 行）、`r227_3c148.txt`（263 行）、`r227_34a64.txt`（464 行）、`r227_10018aafc.txt`、`r227_10018bd98.txt`、`r227_10018b8c0.txt`、`r227_10018b480.txt`、`r227_10018b264.txt`、`r227_10019b728.txt`：逐函数 dump。
- 复算要点：`rg -c 'bl\s+0x10018a4b0\b' full.asm` = 19；`rg 'bl\s+0x10004e654\b'` = 1（0x10003c2ac）；`rg 'bl\s+0x100034a64\b'` = 0，`adrp+add` 取址 1 处（0x1000b6518/0x1000b651c）；`rg -c 'bl\s+0x10019c810\b'` = 451。

