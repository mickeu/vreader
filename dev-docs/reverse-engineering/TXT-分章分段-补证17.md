# 静页阅读（txt-reader 1.2.10）TXT 分章分段 补证 17 — `TextBlock.type` 消费点专项

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，未加壳，VA = 0x100000000 + fileoff）。
> 本轮范围：只解 `/tmp/tb_flow.txt` 列的 13 个 type 读取点（OFF / BYTE / CMP 三类标注共 13 行，落在 **5 个函数**）。
> 全部结论均给指令原文与地址；推断一律标注「推断」。补证 16 已闭合的 `BlockType` descriptor、`TextBlock` typeref 结论不再重复，仅在需要时引用。

---

## 0. 结论先行

### 0.1 13 个 type 读取点的归属（一表看清）

| # | 读取点地址 | 指令原文 | 所属函数 | 分支形态 | type=0(chapter) 后果 | type=1(autoBlock) 后果 |
|---|---|---|---|---|---|---|
| 1 | `0x1001ae58c` | `ldrsw x8, [x0, #0x28]` | `0x1001ae56c`（显示标题 outlined 块） | 取字段偏移 | 同下 | 同下 |
| 2 | `0x1001ae590` | `ldrb w8, [x20, x8]` | 同上 | 读 1 字节 tag | 同下 | 同下 |
| 3 | `0x1001ae594` | `cmp w8, #0x1`（+`0x1001ae598 b.ne 0x1001ae5ac`） | 同上 | `==1` / `!=1` | 返回 `title` 原文（不编号、不本地化） | `title=="正文"` → 本地化("正文"/"Text")；否则 `String(format: 本地化("第 %@ 章"/"Chapter %@"), String(index+1))` |
| 4 | `0x100219b20` | `ldrsw x8, [x10, #0x28]` | `0x100219a30`（段记录构造 + 变更比较） | 取字段偏移 | 同下 | 同下 |
| 5 | `0x100219b24` | `ldrb w8, [x27, x8]` | 同上 | 读 tag | 同下 | 同下 |
| 6 | `0x100219b28` | `cmp w8, #0x1`（+`0x100219b2c b.ne 0x100219b74`） | 同上 | `==1` / `!=1` | 段记录 `isChapter=1` | 段记录 `isChapter=0` |
| 7 | `0x10023ede0` | `ldrsw x8, [x10, #0x28]` | `0x10023ed0c`（scroll 项位标志 + 摘要构造） | 取字段偏移 | 同下 | 同下 |
| 8 | `0x10023ede4` | `ldrb w8, [x25, x8]` | 同上 | 读 tag | 同下 | 同下 |
| 9 | `0x10023ede8` | `cmp w8, #0x1`（+`0x10023edec b.ne 0x10023ee34`） | 同上 | `==1` / `!=1` | 段记录 `isChapter=1` → 项标志 bit0=1 | 段记录 `isChapter=0` → 项标志 bit0=0 |
| 10 | `0x100377484` | `ldrsw x8, [x8, #0x28]` | `0x100377354`（ReaderView：过滤出 chapter 块） | 取字段偏移 | 同下 | 同下 |
| 11 | `0x100377488` | `ldrb w8, [x23, x8]`（+`0x10037748c tbz w8,#0,0x1003774dc`） | 同上 | `bit0` 判 0/1 | 保留并搬进新数组 | 丢弃（销毁临时副本后 continue） |
| 12 | `0x1003880d8` | `ldrsw x8, [x8, #0x28]` | `0x100387f78`（ReaderView：当前选中块的 type） | 取字段偏移 | 同下 | 同下 |
| 13 | `0x1003880dc` | `ldrb w20, [x21, x8]` | 同上 | 原值返回（无 cmp） | 返回 0 | 返回 1 |

**一句话总结**：这 13 点里 **没有任何一处对 type 做「错误分支」**。type 只被三种方式使用：
1) `type == 1`（cmp #1）→ 决定**标题生成策略**（点 3）、**段记录 isChapter 标记**（点 6、点 9）；
2) `type & 1`（tbz bit0）→ 决定**是否被过滤掉**（点 11）；
3) 原值读出直接返回（点 13），越界时回落 0。
type=0/1 之外没有任何 trap、断言或 error 分支（唯一 `brk` 是 `index+1` 整型溢出保护，与 type 无关）。

### 0.2 5 个函数的语义与调用者（限一跳）

| 函数 | 语义（事实 + 推断） | 直接调用者（1 跳） |
|---|---|---|
| `0x1001ae56c` | `TextBlock` 的**显示标题**生成块；outlined（不自设 x20，17 个调用点都在 `bl` 前把 x20 指向一个 TextBlock 值），返回 Swift `String`（x0/x1） | 17 个 `bl` 点，分布在 9 个函数（详见 §3.1.6） |
| `0x100219a30` | 把 `[TextBlock]` 折成 0x18-stride 段记录 `{startOffset, endOffset, isChapter}`，并与传入的旧数组做 `==`；相等才继续构建 `scroll-item-…`/`scroll-block-…` 键项数组，不等返回 nil | `0x10021a9f4`（函数 `0x10021a898`） |
| `0x10023ed0c` | 以 `[TextBlock]` 段数组 + 0x30-stride 项数组，产出 4 word/条 的整数记录数组（含 3 个位标志）与一个由记录字节构造的 `String`，返回 `(段数组, String)` | `0x10021aacc`（函数 `0x10021a898`，与上同一函数） |
| `0x100377354` | `ReaderView` 的方法：从 SwiftUI `State` 取 `[TextBlock]`，**只保留 type==0(chapter)** 的块，返回新数组 | `0x100375038`（函数 `0x100373cc0`，ReaderView 内的大 body） |
| `0x100387f78` | `ReaderView` 的方法：返回 `blocks[selectedIndex].type`（`UInt8`），索引越界回落 0 | `0x1003849cc`（函数 `0x1003845e4`，ReaderView 内 body） |

---

## 1. 静态事实基座（本轮新确认，后续各点引用）

### 1.1 `TextBlock` 的 9 个字段（本轮补齐全部字段名）

`TextBlock` nominal descriptor = `0x1009d8ecc`（flags=`0x10051`，name 相对指针 → ASCII `TextBlock`），其 access function 相对指针解析为 `0x1001bdce0`，field descriptor 相对指针解析为 `0x100aa5114`：

```
0x1009d8ecc: 51 00 01 00 94 e3 ff ff 74 7c fa ff 08 4e 7e ff 38 c2 0c 00
             ^flags    ^parent    +0x8 -> 0x100980b48 "TextBlock"
                                  +0xc -> 0x1001bdce0（metadata accessor）
                                  +0x10-> 0x100aa5114（field descriptor）
```

field descriptor 头 `24 82 fc ff 00 00 00 00 00 00 0c 00 09 00 00 00`：kind=0(struct)、recordSize=0x0c、numFields=9。9 条记录逐条解码（name 相对指针 target，`type` 为 typeref 目标）：

| index | 字段名 | 槽位地址 `metadata+0x10+4*index` | typeref 目标 | 本轮用途 |
|---|---|---|---|---|
| 0 | `id` | `+0x10` | 0x1009eaae4 | — |
| 1 | `bookId` | `+0x14` | 0x1009eaae4 | — |
| 2 | **`title`** | **`+0x18`** | 0x1009ea5de | 点 1-3 的返回串、点 3 的 `"正文"` 比较对象 |
| 3 | **`startOffset`** | **`+0x1c`** | 0x1009ea59c | §3.2 段记录第一字段 |
| 4 | **`endOffset`** | **`+0x20`** | 0x1009ea59c | §3.2 段记录第二字段 |
| 5 | **`index`** | **`+0x24`** | 0x1009ea59c | 点 3 的 `index+1`；§3.3 记录第一字 |
| 6 | **`type`** | **`+0x28`** | 0x100a14584 → `BlockType` | 本轮全部 13 点 |
| 7 | `chapterStartOffset` | `+0x2c` | 0x100a5cf2c | — |
| 8 | `continuesParagraph` | `+0x30` | 0x100a5ce28 | — |

结论：**field offset 槽 = `metadata + 0x10 + 4*index`**，本轮 13 点的基址全部符合该公式（`+0x28` = index 6 = `type`，`+0x18` = index 2 = `title`，`+0x24` = index 5 = `index`，`ldpsw [meta,#0x1c]` 同时取 index 3/4 = `startOffset/endOffset`）。

### 1.2 `0x1001bdce0` = `TextBlock` metadata accessor（本轮复核）

```
0x1001bdce0: adrp x1, 0x100b73000   ; 类型元数据缓存槽（+0x7d0）
0x1001bdce4: add  x1, x1, #0x7d0
0x1001bdce8: adrp x2, 0x1009d8000
0x1001bdcec: add  x2, x2, #0xecc   ; = 0x1009d8ecc = TextBlock descriptor
0x1001bdcf0: b    0x10002aad8      ; 缓存槽[0] 非空直接返回，否则 swift_getTypeByMangledNameInContext2
```

调用方一律 `mov x0, #0`（非泛型，mangled name = 0）后 `bl 0x1001bdce0`。因此本轮凡 `ldrsw x?, [x?, #0x28]` 的基址若来自 0x1001bdce0 的返回值（或经 `stur/ldur [x29,#-…]` 溢出后重载），即等价于读 `TextBlock.type` 的字段偏移槽。

### 1.3 两个被反复调用的辅助函数（本轮解析）

| 函数 | 证据 | 语义 |
|---|---|---|
| `0x10019c810` | 汇编尾部 `objc_msgSend(x0=接收者, [0x100b64ee8], x2, x3, x4)`；`[0x100b64ee8]` 经 chained-fixup rebase 解析为 `0x100ab73fd` → C 串 **`localizedStringForKey:value:table:`**；且先构造 NSString `Localizable`（`0x10019ca3c` 起 `"Localiza"`+`"ble"`，count=0xEB=11） | **本地化查表**：`Bundle.localizedString(forKey:value:table:)` 型；语言标识 == `"zh-Hans"` 时**短路直接返回 key**（`0x10019c948`）；语言标识来自一个 `@Observable` 对象的属性（`swift_getKeyPath` + `Observation.Registrar.access`，`0x10019c8b8/0x10019c8ec`），若等于 `"system"` 则替换为系统语言标识（`0x10018aafc` 内与常量 `"system"` 比较） |
| `0x10019cc70` | 尾部 `bl $sSS10FoundationE6format6locale9arguments…`（`String(format:locale:arguments:)`，`0x10019ce10`）；入口先调 `0x10019c810` 本地化格式串 | **本地化格式串 + 格式化**：`String(format: L(key, value), locale:, arguments:)` |

---

## 2. 三处 `"chapter"/"autoBlock"` 字符串比较的还原（点 3、6、9、11 共用）

本文档多处出现如下形态（例 `0x1001ae5ac`–`0x1001ae5e8`）：

```asm
0x1001ae5ac: mov  x0, #0x6863          ; x0 = 0x0072_6574_7061_6863 → 小串 "chapter"（7 字符）
0x1001ae5b0: movk x0, #0x7061, lsl #16
0x1001ae5b4: movk x0, #0x6574, lsl #32
0x1001ae5b8: movk x0, #0x72,   lsl #48
0x1001ae5bc: mov  x2, #0x7561          ; x2 = 0x636f_6c42_6f74_7561 → "autoBloc"
0x1001ae5c0: movk x2, #0x6f74, lsl #16
0x1001ae5c4: movk x2, #0x6c42, lsl #32
0x1001ae5c8: movk x2, #0x636f, lsl #48
0x1001ae5cc: mov  x1, #-0x1900000000000000   ; = 0xE700000000000000 → word1：计数 0xE0|7
0x1001ae5d0: mov  x3, #0x6b            ; x3 = 0xE900_0000_0000_006b → 尾字节 'k' + 计数 9
0x1001ae5d4: movk x3, #0xe900, lsl #48
0x1001ae5d8: mov  w4, #0x0
0x1001ae5dc: bl   0x100975ea8          ; _stringCompareWithSmolCheck(_:_:expecting:)
```

- `0x100975ea8` 的 GOT 名字（stubmap）：`$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF`。
- 两个操作数分别是编译器常量化的 `"chapter"` 与 `"autoBlock"`（Swift 小串编码：word0 = 前 8 字节，word1 高字节 `0xE0|len` 存长度）。二者常量不等，**比较结果恒 false**；因为 `_stringCompareWithSmolCheck` 是外部调用，LLVM 不做折叠，故运行时仍执行该调用。
- 语义：编译器把 `type == .chapter`（或 `!=`）沿用了枚举 case 名的字符串比较；对本工程的 `BlockType`（仅 2 个无 payload case，见补证 16）而言，`w?=1` ⇔ `type==0(chapter)`、`w?=0` ⇔ `type==1(autoBlock)`。
- 判定依据：`0x100219b64 mov x25,x0` 后 `0x100219bb4 and w9,w25,#0x1` → `strb w9,[x8,#0x30]`，即把比较结果直接当 `Bool isChapter` 用；`!=1` 那一支是硬编码 `mov w25,#1`。

---

## 3. 逐点解剖

### 3.1 点 1-3：函数 `0x1001ae56c` —— `TextBlock` 显示标题（outlined 块）

#### 3.1.1 函数整体

- 始末：`0x1001ae56c`–`0x1001ae74c`（共 121 条指令，末尾 `brk #0x1` 为溢出保护）。
- **x20 由调用者提供**：函数体内**没有任何指令写 x20**，却在 `0x1001ae590` 用 `ldrb w8,[x20,x8]`、在 `0x1001ae600`/`0x1001ae69c` 用 `add x8,x20,x8` 取字段。复核 17 个调用点（§3.1.6）在 `bl` 前**全部**执行了 `mov x20, <&TextBlock>`（或 `ldur x20, [...]`）。→ 「outlined 块」为**推断**（依据：x20 未在体内写入 + 17 个调用点一律预置），事实部分为：x20 必须指向一个 `TextBlock` 值。
- 返回值：Swift `String`（x0=word0, x1=word1），由 `0x1001ae734/0x1001ae738` 两个出口统一 `ret`。

#### 3.1.2 三个读取点

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x1001ae584` | `bl 0x1001bdce0` | 取 `TextBlock` metadata（`mov x0,#0` 在前）。 |
| `0x1001ae588` | `mov x19, x0` | metadata 缓存到 x19（后续 `[x19,#0x18]`/`[x19,#0x24]` 复用）。 |
| **`0x1001ae58c`** | **`ldrsw x8, [x0, #0x28]`** | **点 1**：读 `type` 的字段偏移（index 6 → `0x10+4*6`）。 |
| **`0x1001ae590`** | **`ldrb w8, [x20, x8]`** | **点 2**：以 1 字节读 `TextBlock.type` 的 tag。 |
| **`0x1001ae594`** | **`cmp w8, #0x1`** | **点 3**：与 `0x1`（= `autoBlock`）比较。 |
| `0x1001ae598` | `b.ne 0x1001ae5ac` | 不等（`type==0`，chapter）→ 走 0x1001ae5ac。 |

#### 3.1.3 分支一：`type == 1`（autoBlock），`0x1001ae59c`–`0x1001ae5a8`

```asm
0x1001ae59c: mov  x0, #0x6b
0x1001ae5a0: movk x0, #0xe900, lsl #48   ; x0 = 0xE900_0000_0000_006B = "autoBlock" 的 word1（尾字节 'k'，计数 9）
0x1001ae5a4: bl   0x100976d00             ; swift_bridgeObjectRelease
0x1001ae5a8: b    0x1001ae5f0             ; → "正文"/"第 N 章" 逻辑
```

中文解释：此处没有任何比较——`"autoBlock" == "autoBlock"` 已被常量折叠为 true，编译器只留下被丢弃临时串的 `release`，然后**直接跳到 0x1001ae5f0**。即 `type==1` 时**不返回 `title`**，而是进入下一段的标题合成逻辑。

#### 3.1.4 分支二：`type != 1`（= 0，chapter），`0x1001ae5ac`–`0x1001ae654`

```asm
0x1001ae5ac..0x1001ae5d8: 构造 "chapter"（x0/x1）与 "autoBlock"（x2/x3），w4=0
0x1001ae5dc: bl   0x100975ea8            ; _stringCompareWithSmolCheck → 恒 false
0x1001ae5e0: mov  x21, x0                ; 保存 Bool
0x1001ae5e4: mov  x0, #-0x1900000000000000   ; = 0xE700000000000000 = "chapter" 的 word1
0x1001ae5e8: bl   0x100976d00            ; 释放 "chapter" 临时串
0x1001ae5ec: tbz  w21, #0x0, 0x1001ae654 ; bit0==0（比较为 false）→ 0x1001ae654
```

`0x1001ae654`–`0x1001ae668`（`title` 直返出口）：

```asm
0x1001ae654: ldrsw x8, [x19, #0x18]      ; index 2 = title 的字段偏移
0x1001ae658: add   x8, x20, x8
0x1001ae65c: ldp   x19, x0, [x8]         ; x19=title.word0，x0=title.word1
0x1001ae660: bl    0x100976d18           ; swift_bridgeObjectRetain(title.word1)
0x1001ae664: mov   x1, x0
0x1001ae668: b     0x1001ae734            ; mov x0,x19 → ret  (返回 title 原文)
```

**后果（type==0 / chapter）**：返回 `TextBlock.title` 原文（仅 retain），**不做本地化、不加章节编号、不读 `index`**。

#### 3.1.5 分支三（type==1 的落点）：`0x1001ae5f0`–`0x1001ae74c`

**(a) `title == "正文"` 判定**（`0x1001ae5f0`–`0x1001ae62c`）

```asm
0x1001ae5f0: mov  x2, #0xade6
0x1001ae5f4: movk x2, #0xe6a3, lsl #16
0x1001ae5f8: movk x2, #0x8796, lsl #32   ; x2 = 0x0000_8796_E6A3_ADE6 → 字节 E6 AD A3 E6 96 87 = UTF-8 "正文"
0x1001ae5fc: ldrsw x8, [x19, #0x18]      ; title 字段偏移
0x1001ae600: add   x8, x20, x8
0x1001ae604: ldp   x21, x22, [x8]        ; x21/x22 = title (word0/word1)
0x1001ae608: cmp   x21, x2               ; 先比 word0
0x1001ae60c: mov   x8, #-0x5a00000000000000  ; = 0xA600000000000000（小串 word1：计数 6）
0x1001ae610: ccmp  x22, x8, #0x0, eq     ; 再比 word1
0x1001ae614: b.eq  0x1001ae630           ; 相等 → 走本地化
0x1001ae618..0x1001ae628: 回退调用 _stringCompareWithSmolCheck(title, "正文")
0x1001ae62c: tbz   w0, #0x0, 0x1001ae66c ; 不等 → 走 "第 %@ 章" 格式串
```

**(b) 相等出口**（`0x1001ae630`–`0x1001ae650`）：

```asm
0x1001ae630: mov x0, x21 ; mov x1, x22        ; 实参1 = title（此时必等于 "正文"）
0x1001ae638: mov w2, #0x6554 ; movk w2, #0x7478, lsl #16   ; 0x74786554 = "Text" 的 4 字节
0x1001ae640: mov x3, #-0x1c00000000000000      ; 0xE400000000000000（计数 4）
0x1001ae644: mov x4, #0 ; mov x5, #0
0x1001ae64c: bl  0x10019c810                  ; L(key="正文", value="Text")
0x1001ae650: b   0x1001ae738                  ; 直接返回该 String
```

即：`type==1 && title=="正文"` → 返回**本地化后的 "正文"**（zh-Hans 短路返回 `"正文"`；其它语言以 `localizedStringForKey:value:table:` 查 `Localizable`，缺省值 `"Text"`）。

**(c) 不等出口**（`0x1001ae66c`–`0x1001ae72c`，`"第 %@ 章"` 合成）：

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x1001ae66c`–`0x1001ae67c` | `adrp x0,0x100b6e000`/`add x0,x0,#0x2e0`；`adrp x1,0x10097d000`/`add x1,x1,#0x3c0`；`bl 0x1000260c8` | 惰性取某个类型元数据（`CVarArg` 存在容器所需的类型；具体类型名未验证）。 |
| `0x1001ae680`–`0x1001ae688` | `mov w1,#0x48`；`mov w2,#0x7`；`bl 0x100976ca0` | `swift_allocObject(0x48, align 7)` → 分配 48+24=72 字节。 |
| `0x1001ae68c`–`0x1001ae694` | `adrp x8,0x100979000`；`ldr q0,[x8,#0x200]`；`str q0,[x0,#0x10]` | 写入常量 `{1, 2}`（`0x100979200` 处 16 字节）→ 数组 count=1、capacity|flags=2。 |
| `0x1001ae698`–`0x1001ae6a4` | `ldrsw x8,[x19,#0x24]`；`ldr x8,[x20,x8]`；`adds x8,x8,#1`；`b.vs 0x1001ae74c` | 读 **index（index 5）** 并 `+1`；溢出则 `brk #0x1`（**唯一 trap，与 type 无关**）。 |
| `0x1001ae6a8`–`0x1001ae6c4` | `str x8,[sp,#0x8]`；`x0=[0x100b1cc78]`；`x1=[0x100b1ccc8]`；`add x20,sp,#0x8`；`bl 0x100975ddc` | 用 `CustomStringConvertible.description` witness thunk 把 `index+1` 转成 `String`。 |
| `0x1001ae6c8`–`0x1001ae6e4` | `mov x19,x0`/`mov x20,x1`；`str x8,[x21,#0x38]`；`bl 0x1001755e8`；`str x0,[x21,#0x40]`；`stp x19,x20,[x21,#0x20]` | 把该 `String`（16 字节缓冲）与 metadata(0x100b1c938)、witness（`0x1001755e8` = `swift_getWitnessTable` 缓存）写入对象 → 构成 `any CVarArg` 存在体（40 字节元素）+ 1 元素数组。 |
| `0x1001ae6e8`–`0x1001ae704` | `x0=0xE720402520ACACE7`；`x2=0x2072657470616843` | 解出 **`"第 %@ 章"`**（字节 `E7 AC AC 20 25 40 20 E7 AB A0`）与 **`"Chapter %@"`**（`"Chapter "` + `25 40`）。 |
| `0x1001ae708`–`0x1001ae714` | `x1=0xAA0000000000A0AB`；`x3=0xEA00000000004025` | 两串的 word1（计数 10、10）。 |
| `0x1001ae718`–`0x1001ae71c` | `mov x4, x21`；`bl 0x10019cc70` | `String(format: L("第 %@ 章","Chapter %@"), locale:, arguments:[String(index+1)])`。 |
| `0x1001ae720`–`0x1001ae738` | `mov x19,x0`/`mov x20,x1`；释放 x21；`mov x0,x19`/`mov x1,x20`；`ret` | 返回合成串。 |

**后果（type==1 / autoBlock）**：
- `title == "正文"` → 返回 `L("正文","Text")` 本地化串；
- 否则 → 返回 `String(format: L("第 %@ 章","Chapter %@"), String(index+1))`，即 **`index` 字段 +1 变成"第 N 章"**，`title` 本身被忽略。

#### 3.1.6 调用者（1 跳，17 个 `bl`，9 个函数）

获取全部 `bl 0x1001ae56c` 的结果：`rg "\bbl\s+0x1001ae56c\b" full.asm` → 17 条；按函数起始表（fstarts）归并：

| 调用点 | 所在函数 | 函数体量 | `bl` 之前的关键动作（x20 来源） |
|---|---|---|---|
| `0x100223758` | `0x100223398` | 1384 | `0x100223700 mov x0,x20` 后 `getEnumTagSinglePayload(_,1,meta)`；`0x100223758` 为 `w0!=1` 支（x20 = `Optional<TextBlock>` 缓冲）。兄弟支 `0x100223714`→ `L("正文","Text")`。 |
| `0x1002b7c3c` | `0x1002b7980` | 1828 | `0x1002b7c38 mov x20,x27`（TextBlock 副本）；兄弟支 `0x1002b7c2c`→ `L("正文","Text")`。 |
| `0x1002d5da4` | `0x1002d5934` | 1408 | `0x1002d5da0 mov x20,x21`；进入前 `0x1002d5d8c` 用 `"chapter"` word1（`0xE700…`）做字符串比较并 `tbz`。 |
| `0x10035e5e8` | `0x10035db80` | 3952 | `0x10035e5e4 mov x20,x22`；兄弟支 `0x10035e5d4`→ `L("正文","Text")`。 |
| `0x1003772e0` | `0x10037718c` | 456 | `0x1003772dc mov x20,x19`（`0x100029670` 已把元素 copy 到 x19）。此函数= **ReaderView 当前块显示标题**：索引在界内→本块标题，否则 `0x100377328`→ `L("正文","Text")`。 |
| `0x100384dd8` | `0x1003845e4` | 2308 | `0x100384dd4 mov x20,x26`。 |
| `0x100384dfc` | 同上 | 2308 | `0x100384df8 mov x20,x22`（另一条 Optional 支）。 |
| `0x1003855ac` | `0x100384ee8` | 5700 | `0x1003855a8 mov x20,x27`。 |
| `0x100385864` | 同上 | 5700 | `0x100385860 mov x20,x27`。 |
| `0x100385c24` | 同上 | 5700 | `0x100385c20 mov x20,x21`。 |
| `0x100385fdc` | 同上 | 5700 | `0x100385fd8 mov x20,x21`。 |
| `0x100386008` | 同上 | 5700 | `0x100386004 mov x20,x27`。 |
| `0x100386054` | 同上 | 5700 | `0x100386050 mov x20,x27`。 |
| `0x1003862c8` | 同上 | 5700 | `0x1003862c4 mov x20,x27`。 |
| `0x10038639c` | 同上 | 5700 | `0x100386398 mov x20,x28`。 |
| `0x100392470` | `0x100391a2c` | 3784 | `0x10039246c ldur x20,[x29,#-0xb8]`；前一条 `0x100392468 cbnz x22` 为 Optional 非空判。 |
| `0x1003b96bc` | `0x1003b9678` | 400 | 紧跟 `0x1003b96a4 ldrsw x8,[x0,#0x24]; ldr x8,[x20,x8]; adds x22,x8,#1`（先算 `index+1`）→ 再取标题；结果与 `index+1` 一起写入视图结构（`0x1003b97b0 stp x22,x0,[x19]` / `0x1003b97b4 stp x1,xzr,[x19,#0x10]`）。 |

结论：17 个调用点**全部**是「把某个 `TextBlock`（或 `Optional<TextBlock>` 的载荷）放进 x20 → 取它的显示标题」；其中 4 处的兄弟分支直接回退 `L("正文","Text")`。这些调用点所在的函数（`0x100223398`/`0x1002b7980`/`0x1002d5934`/`0x10035db80`/`0x10037718c`/`0x1003845e4`/`0x100384ee8`/`0x100391a2c`/`0x1003b9678`）都是视图/行渲染路径（`0x1003d7444` = `ReaderView` metadata、`0x10024ac00` = `BookPage` metadata 在 `0x1003845e4`、`0x100373cc0` 内被调用）。

---

### 3.2 点 4-6：函数 `0x100219a30` —— 段记录构造 + 变更比较 + scroll 键项

#### 3.2.1 函数整体

- 始末：`0x100219a30`–`0x100219f6c`（336 条指令）。
- 入参（由调用者 `0x10021a898` 装配）：`x0` = `[TextBlock]` 数组存储体；`x1` = 一个 `Int`（调用点 `0x10021a9dc` `bl $sSS9UTF16ViewV5countSivg` 得出 = 文本 UTF-16 长度）；`x2` = 一个 0x18-stride 元素数组（后面做 `==`）；`x3`,`x4` = 传给 `0x1001d5b50` 的两个实参（未证实）。
- 骨架：
  1. `0x100219a64`–`0x100219af4` 取 `TextBlock` metadata、按 VWT `size`（`[vwt+0x40]`，`0x100219a74`）/`stride`（`[vwt+0x48]`）在栈上开出临时 `TextBlock` 区 x27；
  2. 循环 `0x100219b00`–`0x100219bcc`：逐个把数组元素 copy 到 x27（`0x100029670` = VWT[2] `initializeWithCopy`，`0x100219b0c`），读 `startOffset/endOffset`（`0x100219b14 ldpsw x8,x9,[x10,#0x1c]`），**读 type（点 4-6）**，把 `{start, end, isChapter}` 追加到新数组 x20（stride 0x18，`0x100219ba8 mov w8,#0x18` / `madd`）；
  3. `0x100219c00`–`0x100219c18`：`bl 0x10018a12c(x0=arg2, x1=新数组)` → 数组 `==`（该函数逐元素比 2 个 word + 1 字节、stride 0x18）；`tbz w19,#0x0,0x100219f30` → **不相等就 return 0（nil）**；
  4. `0x100219c1c` 起：相等才继续，把一批 `(blockIndex, from, to, kind)` 4 字记录做校验并生成键串，写入 stride 0x30 的项数组；
  5. `0x100219f34` 起返回 x0（项数组）。

#### 3.2.2 三个读取点

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100219a68` | `bl 0x1001bdce0` | 取 `TextBlock` metadata（`0x100219a64 mov x0,#0`）。 |
| `0x100219a6c` | `stur x0, [x29, #-0x70]` | metadata 溢出到栈槽 `x29-0x70`。 |
| `0x100219b0c` | `bl 0x100029670` | `initializeWithCopy(dest=x27, src=x19)`：把第 i 个元素拷进栈上临时 `TextBlock`。 |
| `0x100219b10` | `ldur x10, [x29, #-0x70]` | 取回 metadata（下面三点都用 x10）。 |
| `0x100219b14` | `ldpsw x8, x9, [x10, #0x1c]` | 同时取 index 3/4 = `startOffset`/`endOffset` 的字段偏移。 |
| `0x100219b18`/`0x100219b1c` | `ldr x21, [x27, x8]` / `ldr x22, [x27, x9]` | 读 `startOffset`（x21）、`endOffset`（x22）。 |
| **`0x100219b20`** | **`ldrsw x8, [x10, #0x28]`** | **点 4**：读 `type` 的字段偏移。 |
| **`0x100219b24`** | **`ldrb w8, [x27, x8]`** | **点 5**：从临时副本读 `type` tag（1 字节）。 |
| **`0x100219b28`** | **`cmp w8, #0x1`** | **点 6**：与 1（`autoBlock`）比较。 |
| `0x100219b2c` | `b.ne 0x100219b74` | 不等 → 0x100219b74；相等 → 顺序落到 0x100219b30。 |

#### 3.2.3 分支走向

```asm
; type == 1（autoBlock）
0x100219b30..0x100219b60: 构造 "autoBlock"（x0/x1）与 "chapter"（x2/x3），bl _stringCompareWithSmolCheck → 恒 false
0x100219b64: mov  x25, x0              ; w25 = 0（不是 chapter）
0x100219b68: mov  x0, #0x6b ; movk x0, #0xe900, lsl #48   ; "autoBlock" word1
0x100219b70: b    0x100219b7c
; type != 1（chapter）
0x100219b74: mov  w25, #0x1            ; w25 = 1（是 chapter）
0x100219b78: mov  x0, #-0x1900000000000000               ; "chapter" word1
0x100219b7c: bl   0x100976d00          ; 释放被丢弃的字面量临时串
0x100219b80: mov  x0, x27 ; mov x1, x28 ; bl 0x1000295f0  ; destroy(临时副本)
0x100219b90: stur x20, [x29, #-0x60]
0x100219b94: ldp  x28, x8, [x20, #0x10]   ; 新数组 count / capacity|flags
0x100219b98: add  x23, x28, #0x1
0x100219b9c: cmp  x28, x8, lsr #1         ; 容量检查（不够 → 0x100219bd4 扩容 0x10019829c）
0x100219ba4: str  x23, [x20, #0x10]       ; count++
0x100219ba8: mov  w8, #0x18
0x100219bac: madd x8, x28, x8, x20        ; 元素地址 = base + 0x18*i
0x100219bb0: stp  x21, x22, [x8, #0x20]   ; 写 startOffset / endOffset
0x100219bb4: and  w9, w25, #0x1
0x100219bb8: strb w9, [x8, #0x30]         ; 写 isChapter 字节（元素 +0x10）
```

**后果**：
- `type == 0(chapter)` → 段记录第 3 字段 `isChapter = 1`；
- `type == 1(autoBlock)` → 段记录第 3 字段 `isChapter = 0`；
- 两者都照常写 `startOffset`/`endOffset`，**没有错误分支、没有跳过**；type 只影响那一个字节。

#### 3.2.4 后续（type 标记的下游）

- `0x100219c00`–`0x100219c18`：`bl 0x10018a12c`（段数组 `==`）→ `mov x19,x0` → `bl 0x100976d00`(释放新数组) → `tbz w19,#0x0,0x100219f30`。→ **与 arg2 不等时直接 return 0（nil）**，整个函数等于「段数组没变才继续」。
- `0x100219c94` 起的记录循环，每条记录 4 个字（`x14 = 记录区基址`）：

| 字 | 读取指令 | 校验 | 含义（依校验条件反推） |
|---|---|---|---|
| word0 | `0x100219cd4 ldr x24,[x14,x9,lsl #3]` | `tbnz x24,#0x3f` / `cmp x24,x23; b.ge 0x100219f20` | 块下标（必须 `0 ≤ w0 < 块数`） |
| word1 | `0x100219cf0 ldr x23,[x14,x11,lsl #3]` | `cmp x23,x28; b.lt`；`cmp x23,[块.startOffset]; b.lt` | 起始偏移（≥ 上一条的 to，且 ≥ 该块 `startOffset`） |
| word2 | `0x100219d30 ldr x28,[x14,x10,lsl #3]` | `cmp x28,x23; b.lt`；`cmp [块.endOffset],x28; b.lt`；`cmp x28,x22(arg1); b.gt` | 结束偏移（≤ `endOffset`、≤ 文本长度） |
| word3 | `0x100219ce4 ldr x25,[x14,x13,lsl #3]` | `cmp x25,#0x7; b.gt 0x100219efc` | 种类码 0..7；`tbnz w25,#0x2,0x100219e28` 决定前缀 |

  任一校验失败 → `0x100219efc` → 释放并 `return nil`（`0x100219f30 mov x0,#0`）。

- 键串构造（两串都先 `_StringGuts.grow`，再逐段 `String.append`，`0x100974c60` = `$sSS6appendyySSF`）：
  - `w25` 的 bit2 == 0 → `0x100219d7c`–`0x100219d98` 拼出 **`"scroll-item-"`**（`0x692d6c6c6f726373` + `0xEC00…2D6D6574`），随后依次 append `word0`、`"-"`、`word1`、`"-"`、`word2`（`0x100219dbc`/`0x100219ddc`/`0x100219df0`/`0x100219dfc`/`0x100219e10` 的 `description` witness + append）。
  - `w25` 的 bit2 == 1 → `0x100219e28`–`0x100219e48` 拼出 **`"scroll-block-"`**（`…622d…` + `0xED00…2D6B636F`），后续同样 append 三个整数。
- 项入表（stride 0x30，元素基址 `x0+0x20`）：

```asm
0x100219e94: str  x19, [x0, #0x10]        ; count++
0x100219e98: mov  w9, #0x30
0x100219e9c: madd x9, x26, x9, x0
0x100219ea0: stp  x20, x22, [x9, #0x20]   ; 键 String（word0/word1）
0x100219ea4: stp  x24, x23, [x9, #0x30]   ; word0(块下标)、word1(起始)
0x100219ea8: str  x28, [x9, #0x40]        ; word2(结束)
0x100219eac: mov  w10, #0x1
0x100219eb0: bic  w10, w10, w25           ; = !isChapter → autoBlock 时 1
0x100219eb4: strb w10, [x9, #0x48]        ; 元素 +0x28
0x100219eb8: ubfx w10, w25, #0x1, #0x1    ; = (w25>>1)&1 → 恒 0
0x100219ebc: strb w10, [x9, #0x49]        ; 元素 +0x29
```

**type 的最终落点**：元素 +0x28 = `? 1 : 0`（`1` 表示 autoBlock，`0` 表示 chapter）；元素 +0x29 恒 0。

#### 3.2.5 调用者（1 跳）

`0x10021a9f4`，函数 `0x10021a898`（724 字节）。该调用点前：

```asm
0x10021a9d8: ldp x0, x1, [x8]           ; self 内某 String（ivar 偏移 [0x100b75468]）
0x10021a9dc: bl  $sSS9UTF16ViewV5countSivg  ; → x0 = UTF-16 长度
0x10021a9e0: mov x1, x0
0x10021a9e4: mov x0, x23                ; arg0 = [TextBlock] 数组
0x10021a9e8: mov x2, x20
0x10021a9ec: mov x3, x26 ; mov x4, x28
0x10021a9f4: bl  0x100219a30
0x10021a9f8: mov x24, x0
```

同一函数还以 `0x100976964`（`objc_msgSend`）对 x26 发送 **`lock`/`unlock`**（`[0x100b64560]`/`[0x100b64568]` 两个 rebase 槽解出的 C 串 `lock`/`unlock`）→ 该函数是「加锁 → 计算 → 解锁」的缓存刷新路径（推断）。

---

### 3.3 点 7-9：函数 `0x10023ed0c` —— 段数组复算 + 位标志 + 摘要串

#### 3.3.1 函数整体

- 始末：`0x10023ed0c`–`0x10023f13c`（269 条指令）。
- 入参：`x0` = 0x30-stride 项数组（上一节 `0x100219a30` 的输出格式）；`x1` = `[TextBlock]` 数组。
- 骨架与 `0x100219a30` 前半**同构**（同样的 `initializeWithCopy` 循环 + 同样的 0x18-stride 段记录），随后遍历 `x0` 的项，把 4 个 word 与一个位标志字压进整数数组，最后 `0x1001d5970` 把该整数数组变成 `String`。返回 `(x0 = 段数组, x1/x2 = String)`（`0x10023f104`–`0x10023f12c`）。

#### 3.3.2 三个读取点

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x10023ed38` | `bl 0x1001bdce0` | 取 `TextBlock` metadata。 |
| `0x10023ed3c` | `stur x0, [x29, #-0xb0]` | metadata 溢出到 `x29-0xb0`。 |
| `0x10023edcc` | `bl 0x100029670` | `initializeWithCopy(dest=x25, src=x27)`：把 `arg1[i]` 拷进栈上临时区 x25。 |
| `0x10023edd0` | `ldur x10, [x29, #-0xb0]` | 取回 metadata。 |
| `0x10023edd4` | `ldpsw x8, x9, [x10, #0x1c]` | 取 `startOffset`/`endOffset` 字段偏移。 |
| `0x10023edd8`/`0x10023eddc` | `ldr x23, [x25, x8]` / `ldr x19, [x25, x9]` | 读 `startOffset`（x23）/ `endOffset`（x19）。 |
| **`0x10023ede0`** | **`ldrsw x8, [x10, #0x28]`** | **点 7**：读 `type` 字段偏移。 |
| **`0x10023ede4`** | **`ldrb w8, [x25, x8]`** | **点 8**：读 `type` tag。 |
| **`0x10023ede8`** | **`cmp w8, #0x1`** | **点 9**：与 1 比较。 |
| `0x10023edec` | `b.ne 0x10023ee34` | 不等 → 0x10023ee34（`mov w21,#1`）。 |

#### 3.3.3 分支走向与后果

`0x10023edf0`–`0x10023ee3c` 与 §3.2.3 完全同构（`_stringCompareWithSmolCheck("autoBlock","chapter")` 恒 false；`type==1 → w21=0`、`type!=1 → w21=1`），随后：

```asm
0x10023ee6c: madd x8, x28, x8, x20      ; 段记录地址（stride 0x18）
0x10023ee70: stp  x23, x19, [x8, #0x20] ; startOffset / endOffset
0x10023ee74: and  w9, w21, #0x1
0x10023ee78: strb w9, [x8, #0x30]       ; isChapter
```

**后果**：与 §3.2 相同——`type==0 → isChapter=1`，`type==1 → isChapter=0`；无错误分支。

#### 3.3.4 第二半：读回项标志并合成位标志字

项元素布局（由 `0x100219a30` 写入）：`+0x00` 键 `String`(16B)、`+0x10` word0(块下标)、`+0x18` word1(起始)、`+0x20` word2(结束)、`+0x28` 字节 A、`+0x29` 字节 B。
`0x10023ed0c` 用 `x27 = x20+0x49` 为游标、stride 0x30 读回（`0x10023f0c8 add x27,x27,#0x30`）：

```asm
0x10023ef10: ldur x22, [x27, #-0x29]   ; 元素+0x00 键 word0
0x10023ef14: ldur x21, [x27, #-0x21]   ; 元素+0x08 键 word1
0x10023ef1c: ldurb w20, [x27, #-0x1]   ; 元素+0x28 = A（= !isChapter）
0x10023ef18: ldrb w25, [x27]           ; 元素+0x29 = B（恒 0）
0x10023ef20: ldur x24, [x27, #-0x9]    ; 元素+0x20 word2
0x10023ef24: ldur q0, [x27, #-0x19]    ; 元素+0x10 word0/word1
```

再构造一个 4-word 记录对象（`0x10023ef3c` 取类型、`0x10023ef44 bl 0x100976fa0` = `swift_initStackObject`，`0x10023ef4c`–`0x10023ef60` 写 +0x10 常量、+0x20 两个 word、+0x30 word2），然后按 **A** 与 **B** 算标志：

```asm
0x10023ef64: tbz  w20, #0x0, 0x10023efcc   ; A==0（chapter）→ 0x10023efcc
; A==1（autoBlock）
0x10023ef68..0x10023ef98: 比较 "autoBlock" vs "chapter"（恒 false）；retain 键串；释放 "autoBlock" 临时串
0x10023efb4: tbnz w24, #0x0, 0x10023efdc   ; 恒不跳（结果为 false）
0x10023efb8: mov  x8, #0x0 ; mov x24, #0x0 ; mov x20, #0x0
0x10023efc4: cbnz w25, 0x10023efe4         ; B!=0 → x24=2, x20=0
0x10023efc8: b    0x10023eff8
; A==0（chapter）
0x10023efcc: mov  x0, x21 ; bl swift_bridgeObjectRetain ; 释放 "chapter" 临时串
0x10023efdc: tbz  w25, #0x0, 0x10023eff0   ; B==0 → x24=0, w20=1
0x10023efe0: mov  w8, #0x1
0x10023efe4: mov  w24, #0x2 ; mov x20, x8 ; b 0x10023eff8
0x10023eff0: mov  x24, #0x0 ; mov w20, #0x1
```

位标志字的最终拼装：

```asm
0x10023eff8..0x10023f014: 构造 "scroll-block-"（word0=0x622d6c6c6f726373，word1=0xED00…2D6B636F，计数 13）
0x10023f018: mov  x2, x22 ; mov x3, x21        ; 键 String
0x10023f020: bl   $sSS9hasPrefixySbSSF          ; key.hasPrefix("scroll-block-")
0x10023f024: tst  w0, #0x1 ; mov w8, #0x4 ; csel x8, x8, xzr, ne
0x10023f030: orr  x9, x20, x24
0x10023f034: orr  x8, x9, x8
0x10023f038: str  x8, [x28, #0x38]              ; 记录 +0x38 = 位标志字
```

**位标志字 = `bit0 | bit1 | bit2`**：
- `bit0 = 1` ⇔ A==0 ⇔ 该块 `type==0(chapter)`（**type==1 时 bit0=0**）；
- `bit1 = 1` ⇔ B==1（B 由 `0x100219a30` 恒写 0，故此位在本数据流中恒 0，但本函数仍按字段读取）；
- `bit2 = 1` ⇔ 键串以 `"scroll-block-"` 开头（即 word3 的 bit2 为 1）。

随后 4 个 word 被追加到一个 8 字节元素的整数数组（`0x10023f044`–`0x10023f0c8`：`adds x20,x21,#4` 一次加 4、`add x8,x23,x9,lsl #3`、`0x10023f0a0 ldp q0,q1,[x19]` / `0x10023f0a8 stp q0,q1,[x8,#0x20]`），循环结束后：

```asm
0x10023f0e4: mov x0, x20 ; bl 0x100976d00        ; 释放 arg0
0x10023f0ec: mov x0, x23 ; bl 0x1001d5970        ; → (x0,x1) = String
0x10023f104: ldur x0, [x29, #-0xd8]              ; 段数组
0x10023f108: mov x1, x19 ; mov x2, x21
0x10023f12c: ret
```

`0x1001d5970` 内部把该整数数组（count × 8 字节）搬一份，然后 `0x1001d5a58 bl 0x1001f18ac(ptr, end)`。**`0x1001f18ac` 已确认是「按 (start,end) 字节区间构造 Swift String」**：

```
0x1001f18ac: cbz  x0, 0x1001f18bc          ; 空 → 空串（word1 = 0xC000000000000000）
0x1001f18b0: subs x8, x1, x0               ; 长度
0x1001f18b4: b.ne 0x1001f18c4
0x1001f18cc: cmp  x8, #0xe                 ; ≤15 → 小串（0x1001f1700 内 memcpy，count 放 word1 高字节）
0x1001f18d4: cmp  x8, #0x7fffffff          ; 大串 0x1001f182c / 巨型 0x1001f17b4
```

→ 该返回值是把 4-word 记录的**原始字节**当 UTF-8 文本成串（`0x1001f1700` 里直接 `memcpy`，不做 UTF-8 校验）。业务含义（是否当作缓存 key/指纹）**未证实**，但机制已闭合。

#### 3.3.5 调用者（1 跳）

`0x10021aacc`，函数 `0x10021a898`（与 §3.2.5 同一函数）：

```asm
0x10021aac4: mov x0, x24        ; x24 = 0x100219a30 返回的项数组
0x10021aac8: mov x1, x23        ; x23 = [TextBlock] 数组
0x10021aacc: bl  0x10023ed0c    ; → x0=段数组, x1/x2=String
0x10021aad0: mov x23, x0 ; mov x19, x26 ; mov x26, x1 ; mov x28, x2
0x10021ab0c: bl  0x100218d4c    ; (x0=段数组, x1/x2=String, x3/x4="scroll", x5=…, x6=…)
0x10021ab28: bl  0x1000295f0    ; destroy
```

即：`0x100219a30`（段数组 + scroll 键项）→ `0x10023ed0c`（段数组 + 位标志记录 + 摘要串）→ `0x100218d4c`（消费方）。`0x100218d4c` 本轮未展开。

---

### 3.4 点 10-11：函数 `0x100377354` —— `ReaderView`：只保留 type==0(chapter) 的块

#### 3.4.1 函数整体

- 始末：`0x100377354`–`0x1003775d0`（160 条指令）。`self` 在 x20。
- `0x1003773cc bl 0x1003d7444` → **`ReaderView` metadata**（本轮解码 descriptor `0x1009db8fc`，name = `ReaderView`）→ 说明这是 `ReaderView` 的方法。
- 数据源：`0x1003773d0 ldrsw x8,[x0,#0x100]` → `0x1003773d4 add x8,x20,x8` → `ldp x9,x8,[x8]` → 一个 SwiftUI `State`；`0x100377404 bl 0x1009740e4`（`$s7SwiftUI5StateV12wrappedValuexvg`）取 `wrappedValue` → x24 = `[TextBlock]` 数组存储体（`0x10037740c ldr x8,[x24,#0x10]` = 元素个数）。
- 输出：`x20` 初始为 `[0x100b1d970]`（空数组单例，`0x10037741c`–`0x100377420`），逐个「搬运」保留下来的元素，末尾 `0x1003775ac mov x0,x20; ret`。

#### 3.4.2 两个读取点

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100377378` | `bl 0x1001bdce0` | 取 `TextBlock` metadata。 |
| `0x10037737c` | `stur x0, [x29, #-0x70]` | metadata 溢出到 `x29-0x70`。 |
| `0x10037747c` | `bl 0x100029670` | `initializeWithCopy(dest=x23, src=元素地址)`：把第 i 个块拷进栈上临时区 x23。 |
| `0x100377480` | `ldur x8, [x29, #-0x70]` | 取回 metadata（**基址与目的都用 x8**）。 |
| **`0x100377484`** | **`ldrsw x8, [x8, #0x28]`** | **点 10**：读 `type` 字段偏移。 |
| **`0x100377488`** | **`ldrb w8, [x23, x8]`** | **点 11**：读 `type` tag。 |
| `0x10037748c` | `tbz w8, #0x0, 0x1003774dc` | **不是 cmp**：按 bit0 分支。bit0==0（=0 chapter）→ 0x1003774dc；bit0==1（=1 autoBlock）→ 顺序落到 0x100377490。 |

#### 3.4.3 分支走向与后果

**type == 0（chapter）→ 0x1003774dc → 保留**

```asm
0x1003774dc: mov  x0, #-0x1900000000000000   ; "chapter" word1（被丢弃的字面量）
0x1003774e0: bl   0x100976d00                ; release
0x1003774e4: mov  x0, x23                    ; 临时副本
0x1003774e8: mov  x1, x22 ; mov x2, x25
0x1003774f0: bl   0x10002962c                ; VWT[4] initializeWithTake(dest=x22, src=x23)
0x1003774f4: mov  x0, x20 ; bl 0x100977000   ; swift_isUniquelyReferenced_nonNull_native
0x100377504..0x100377518: 不足则 bl 0x100198490（扩容，x20 更新）
0x100377520: ldp  x22, x8, [x20, #0x10]      ; count / capacity|flags
0x100377530: str  x28, [x20, #0x10]          ; count++
0x100377534: add  x8, x20, x19               ; 元素区基址
0x100377538: madd x1, x22, x26, x8           ; 新元素地址 = base + count*stride
0x100377540: mov  x0, x22 ; mov x2, x25
0x100377548: bl   0x10002962c                ; initializeWithTake(dest=新元素, src=临时)
0x10037754c: b    0x100377440                ; 下一轮
```

**type == 1（autoBlock）→ 跳过**

```asm
0x100377490..0x1003774c0: 构造 "autoBlock"（x0/x1）与 "chapter"（x2/x3）→ _stringCompareWithSmolCheck（恒 false）
0x1003774c4: mov  x28, x0                    ; = 0
0x1003774c8..0x1003774d0: 释放 "autoBlock" 临时串
0x1003774d4: tbz  w28, #0x0, 0x100377434     ; false → 0x100377434
0x100377434: mov  x0, x23 ; mov x1, x25
0x10037743c: bl   0x1000295f0                ; destroy(临时副本)
0x100377440: add  x27, x27, #0x1             ; i++
0x100377444..0x10037744c: 与 count 比较，b.eq 结束
```

**后果**：
- `type == 0(chapter)` → **保留**（`initializeWithTake` 搬进输出数组，count++）；
- `type == 1(autoBlock)` → **丢弃**（销毁临时副本后 `continue`，不写输出数组）；
- 无错误分支；`tbz w8,#0x0` 只看 bit0，因此若出现 >1 的 type 也会被当作「非 chapter」丢弃。

#### 3.4.4 调用者（1 跳）

`0x100375038`，函数 `0x100373cc0`（8916 字节，`ReaderView` 内的大 body；函数内 `0x100373de8 bl 0x10024ac00`（`BookPage` metadata）、`0x1003741dc/0x100375fb0 bl 0x1003d7444`（`ReaderView` metadata））：

```asm
0x100375038: bl  0x100377354
0x10037503c: str x0, [x19, #0x1a0]      ; 过滤后的 chapter 数组 → 视图结构 +0x1a0
```

同函数在 `0x100374fe4` 还调了 `0x10037718c`（= 当前块显示标题）并存入 `[x19,#0x1c8]`/`[x19,#0x1b0]`。→ 「chapter 列表」与「当前块标题」是同一视图结构里并列的两个字段（推断：供目录/标题栏使用）。

---

### 3.5 点 12-13：函数 `0x100387f78` —— `ReaderView`：当前选中块的 `type`（UInt8）

#### 3.5.1 函数整体

- 始末：`0x100387f78`–`0x100388114`（104 条指令）。`self` 在 x20（`0x100387f98 mov x23,x20`）。
- `0x100387fd8 bl 0x1003d7444` → `ReaderView` metadata → 也是 `ReaderView` 的方法。
- 取两个 SwiftUI `State`（均在 `ReaderView` 实例内）：
  - `[meta+0x100]` → `wrappedValue` → `[TextBlock]` 数组，`0x100388018 ldr x19,[x0,#0x10]` = 元素个数；
  - `[meta+0x10c]` → `wrappedValue` → 选中下标（`Int`）。
- 越界保护：`0x100388058 tbnz x8,#0x3f,0x1003880ec`（负数）、`0x10038805c cmp x8,x19; 0x100388060 b.ge 0x1003880ec`（≥ count）→ 两处都跳到 `0x1003880ec mov x0,x20; ret`，而 w20 在 `0x100388050 mov w20,#0x0` 已是 0。
- 正常路径：再次 `State.wrappedValue` 取数组 → 边界检查（`0x100388098 cmp x19,x8; b.hs 0x100388114`）→ `0x1003880c8 bl 0x100029670`（`initializeWithCopy` 拷到临时区 x21）→ 读 type。

#### 3.5.2 两个读取点

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100387fa0` | `bl 0x1001bdce0` | 取 `TextBlock` metadata。 |
| `0x100387fa4` | `stur x0, [x29, #-0x70]` | metadata 溢出到 `x29-0x70`。 |
| `0x1003880c8` | `bl 0x100029670` | `initializeWithCopy(dest=x21, src=blocks[idx])`。 |
| `0x1003880d4` | `ldur x8, [x29, #-0x70]` | 取回 metadata。 |
| **`0x1003880d8`** | **`ldrsw x8, [x8, #0x28]`** | **点 12**：读 `type` 字段偏移。 |
| **`0x1003880dc`** | **`ldrb w20, [x21, x8]`** | **点 13**：读 `type` tag 到 w20。 |
| `0x1003880e0`–`0x1003880e8` | `mov x0,x21; mov x1,x22; bl 0x1000295f0` | destroy(临时副本)。 |
| `0x1003880ec` | `mov x0, x20` ; `ret` | **直接返回 type 原值（UInt8）**。 |

#### 3.5.3 后果

- **没有 cmp**：函数把 `TextBlock.type` 的原始字节原样返回；`type==0` 返回 0，`type==1` 返回 1，其它值（若存在）也会原样返回。
- 索引非法（负数或 ≥ count）时返回 **0**（等价于 `chapter`）——这是本函数唯一「回落」路径，与 type 字段本身无关。

#### 3.5.4 调用者（1 跳）

`0x1003849cc`，函数 `0x1003845e4`（2308 字节，`ReaderView` 内 body；函数内 `0x1003846ec bl 0x10024ac00`（`BookPage` metadata）、`0x100384778 bl 0x1003d7444`（`ReaderView` metadata））：

```asm
0x1003849c0: bl 0x10036ea24              ; → (x27,x28) 另一对值
0x1003849cc: bl 0x100387f78              ; → w0 = 当前块 type
0x1003849d0: mov x21, x0
0x1003849d4: bl 0x10037718c              ; → (x0,x1) = 当前块显示标题（见 §3.1.6）
0x1003849e8: and w9, w21, #0x1           ; type & 1 → Bool
0x100384a00: strb w9, [x19, #0x28]       ; 存进返回结构 +0x28（真值 = autoBlock）
0x100384a04: stp x0, x1, [x19, #0x30]    ; 标题 String 存 +0x30
```

即：同一份返回结构里同时带「当前块标题」与「`type & 1` 布尔」——**type 在此被当作 Bool（是否 autoBlock）使用**（观测事实）。

---

## 4. 交叉结论（本轮 13 点汇总）

1. **读法统一**：`ldrsw xN,[meta,#0x28]` 取字段偏移 + `ldrb wN,[obj,xN]` 读 1 字节 tag，基址均由 `0x1001bdce0`（`TextBlock` metadata accessor）而来；与补证 16 的 `BlockType` 单字节 tag 结论一致（无一处按 2 字节或 4 字节读）。
2. **判法只有三种**：`cmp w?,#1`（点 3/6/9）、`tbz w?,#0`（点 11）、原值返回（点 13）。**没有 `cmp #0` 的显式分支**——`cmp #1` 的两支即隐含 chapter/autoBlock。
3. **没有 type 相关的错误分支/断言/trap**。所有 `brk #0x1` 都是 Swift 的整型溢出/边界保护（如 `0x1001ae6a4 b.vs 0x1001ae74c` 保护 `index+1`、`0x100219c28 cbnz x9`、`0x100219f54..` 等），与 type 取值无关。
4. **type 的三项业务后果**（均有指令依据）：
   - **显示标题**：`type==0` → `title` 原文；`type==1` → `"正文"` 本地化 或 `"第 N 章"`（N = `index+1`）（§3.1）。
   - **段记录标记**：`type==0` → `isChapter=1`；`type==1` → `isChapter=0`（§3.2、§3.3）。
   - **过滤**：`ReaderView` 的 chapter 列表**只收 type==0**（§3.4）。
   - 另有一处把 `type & 1` 当 Bool 存进视图结构（§3.5）。
5. **`type` 不参与任何文本重建/偏移计算**：段记录的 `startOffset`/`endOffset`（index 3/4）与 `index`（index 5）都是独立字段，type 只影响上述标记。

---

## 附录 A：清单外补漏——另有 7 处 `TextBlock.type` 读点（已确认 metadata 来源）

**怎么发现的。** 对 `full.asm` 全量扫「`ldrsw x?, [x?, #0x28]` 之后 6 条指令内出现 `ldrb w?, [x?, x?]`」的形态，共 50 处；再逐一看其基址是否来自 `0x1001bdce0`（`TextBlock` metadata accessor）或伴随 `ldpsw x8,x9,[xN,#0x1c]`（同时取 `startOffset/endOffset` 偏移，同一 idiom）。除本轮 13 点外，**另有 7 处**：

| # | 地址 | 指令原文 | 所在函数 | metadata 证据（指令） | 读后后果 |
|---|---|---|---|---|---|
| A1 | `0x1002d5d3c` | `ldrsw x8,[x24,#0x28]`；`ldrb w8,[x21,x8]`；`cmp w8,#0x1`（`0x1002d5d44`） | `0x1002d5934` | `0x1002d5960 bl 0x1001bdce0` → `0x1002d5964 mov x24,x0`，至该点 `x24` 无重写 | 与点 3/6/9 完全同形：`type==1` 与 `type!=1` 两支（分支体本轮未解） |
| A2 | `0x100384c88` | `ldrsw x8,[x26,#0x28]`；`ldrb w21,[x22,x8]` | `0x1003845e4` | `0x100384640 bl 0x1001bdce0` → `0x100384648 stur x0,[x8,#-0x100]`（x8=x29-0x58）；`0x100384b7c sub x8,x29,#0x58`；`0x100384b80 ldur x26,[x8,#-0x100]`；紧接 `0x100384b84 ldpsw x8,x9,[x26,#0x1c]` | 读入 w21（后续用途本轮未解） |
| A3 | `0x1003854a8` | `ldrsw x8,[x21,#0x28]`；`ldrb w8,[x27,x8]`；`str w8,[x19,#0x60]` | `0x100384ee8` | `0x1003853b0 ldr x21,[x19,#0x8]`；`0x1003853b4 ldpsw x8,x9,[x21,#0x1c]`（x21 = 存放于视图结构 +0x8 的 metadata） | type 原值写入视图结构 +0x60 |
| A4 | `0x100385760` | 同形（`str w8,[x19,#0x50]`） | `0x100384ee8` | 同上（`0x10038566c ldp x21,x27,[x19,#0x8]`） | 写入 +0x50 |
| A5 | `0x100385b30` | 同形（`str w8,[x19,#0x48]`） | `0x100384ee8` | 同上（`0x100385af8 ldr x21,[x19,#0x8]`） | 写入 +0x48 |
| A6 | `0x100385eec` | 同形（`str w8,[x19,#0x60]`，`ldrb w8,[x28,x8]`） | `0x100384ee8` | 同上（`0x100385eb4 ldr x21,[x19,#0x8]`） | 写入 +0x60 |
| A7 | `0x100392380` | `ldrsw x8,[x19,#0x28]`；`ldrb w8,[x22,x8]`；`stur w8,[x9,#-0x100]` | `0x100391a2c` | `0x10039233c mov x0,x22`；`mov w1,#1`；`ldur x19,[x29,#-0x78]`；`mov x2,x19`；`blr x25`（= `getEnumTagSinglePayload(_,1,meta)`，`0x100392348`）；`cmp w0,#1` → x19 必是 `TextBlock` metadata，x22 是 `Optional<TextBlock>` 缓冲 | type 写入栈槽（同函数 `0x100392470` 又调 `0x1001ae56c`） |

**漏检原因（可用于修工具）**：`tb_flow.py` 在 `bl` 之后执行 `for k in list(tags): if k!=0: tags.pop(k)`，即把「metadata 指针保存在 x19/x21/x24/x26 等 callee-saved 寄存器」或「经 `stur/ldur [x29,#-…]` 栈槽保存后跨调用重载」的标签全部丢掉，因此只在「metadata 与 `ldrsw` 之间无任何 `bl`」时能命中。A1–A7 全部是跨 `bl` 的情形。

**结论**：`TextBlock.type` 的实际读点数 ≥ 20（13 + 7），本轮只对 13 点做完语义；A1–A7 只确认了「读的是 `TextBlock.type`」及「读到哪去」，分支后果留待下一轮。

---

## 本轮闭合

1. **13 个读取点全部解完**（§3.1–§3.5）：每点给了地址、指令原文、中文解释、`cmp`/`tbz` 后的两条去向、以及 `type==0(chapter)` 与 `type==1(autoBlock)` 各自的后果。
2. **5 个函数的语义与 1 跳调用者**全部给出：
   - `0x1001ae56c`（显示标题，outlined，x20 由调用者给）← 17 个 `bl` / 9 个函数（逐点列出 §3.1.6）；
   - `0x100219a30` ← `0x10021a9f4`（函数 `0x10021a898`）；
   - `0x10023ed0c` ← `0x10021aacc`（同一函数 `0x10021a898`）；
   - `0x100377354` ← `0x100375038`（函数 `0x100373cc0`，`ReaderView` 大 body，结果存 `[x19,#0x1a0]`）；
   - `0x100387f78` ← `0x1003849cc`（函数 `0x1003845e4`，`ReaderView` body，`type&1` 存 `[x19,#0x28]`）。
3. **`TextBlock` 9 个字段名与偏移槽全部解出**（§1.1），本轮 13 点用到的 `+0x28`(type)、`+0x18`(title)、`+0x24`(index)、`+0x1c/+0x20`(startOffset/endOffset) 全部对齐。
4. **`0x1001bdce0` = `TextBlock` metadata accessor** 复核（descriptor `0x1009d8ecc` 的 `+0xc` 相对指针恰为 `0x1001bdce0`、`+0x10` 恰为 field descriptor `0x100aa5114`）。
5. **三处 `"chapter"/"autoBlock"` 字符串比较的机制**闭合（§2）：Swift 小串编码常量 + `_stringCompareWithSmolCheck`，结果恒 false，用来实现「`type==.chapter`」布尔。
6. **四个业务常量逐字节解码**：`"正文"`（`E6 AD A3 E6 96 87`，count 6）、`"Text"`、`"第 %@ 章"`（`E7 AC AC 20 25 40 20 E7 AB A0`，count 10）、`"Chapter %@"`（count 10）；以及 `"Localizable"`(count 11)、`"zh-Hans"`(count 7)、`"system"`(count 6)、`"scroll-item-"`(12)、`"scroll-block-"`(13)。
7. **`0x10019c810` 与 `0x10019cc70` 的语义**闭合（§1.3）：前者 `localizedStringForKey:value:table:`（selector 由 `[0x100b64ee8]` → `0x100ab73fd` 的 C 串直接证明），`zh-Hans` 短路返回 key；后者 = 本地化格式串 + `String(format:locale:arguments:)`。
8. **`0x100377354` 的过滤语义**、**`0x100387f78` 的越界回落 0**、**`0x100219a30` 的「段数组不等即返回 nil」** 均为直接读数（指令级证据）。
9. **清单外补漏 7 点**（附录 A），并给出 `tb_flow.py` 的漏检原因。

---

## 本轮未证实及已查范围

1. **`0x10021a898` 的 arg2/arg3/arg4 业务身份**（`x20/x26/x28` 由 `0x1002178b4` 写出；`0x1002178b4` 3036 字节未展开）。已查：调用点 `0x10021a970`–`0x10021a9f4`、`0x10021a9b8 ldur x20,[x29,#-0x68]`。仅能确认 arg2 被当作「上一次的 0x18-stride 段数组」做 `==`（`0x10018a12c` 逐元素比 2 word + 1 byte、stride 0x18）。
2. **`0x1001d5b50(x0=arg3, x1=arg4, x2=4*max+4)` 的作用**：只读到它按 `x1` 高位分派（`0x1001d5b50 lsr x8,x1,#62`）并返回带哈希表计数（`[x0+0x10]`、`0x100219c48 tst x21,#0x3` / `lsr x1,x21,#2`）的对象，疑为字典/哈希表构造——**未证实**，未展开函数体（816 字节）。
3. **`0x10023ed0c` 第三返回值（由记录字节构造的 String）的业务用途**：机制已闭合（`0x1001d5970` → `0x1001f18ac` 按 (ptr,end) 成串，`0x1001f1700` 内 `memcpy`），但**谁消费**未证实。已查范围：调用点 `0x10021aacc`–`0x10021ab10`（只把它作为 `(x1,x2)` 传入 `0x100218d4c`）。
4. **`0x100218d4c`（1884 字节）如何消费 `(段数组, String, "scroll")`**：本轮未展开。
5. **`"scroll-item-…"`/`"scroll-block-…"` 键串的去向**（是否 SwiftUI `ForEach(id:)`/`scrollTo` 锚点）：只闭合到「被构造并存入 0x30-stride 项数组（元素 +0x00）」，未追到使用点。已查范围：`0x100219a30` 全函数 + 其调用者 `0x10021a898` 全函数。
6. **4 字记录（blockIndex, from, to, kind）的数据来源**：`x14 = 0x100219c84 ldur x8,[x29,#-0x78]; add x14,x8,#0x20`（`0x1001d5b50` 返回对象的元素区），记录由外部传入，未追到生成者。
7. **`kind`(word3, 0..7) 除 bit2 之外的位语义**：只确认 `>7` 时函数放弃返回 nil（`0x100219cec b.gt 0x100219efc`）、`tbnz w25,#0x2` 选前缀。
8. **附录 A 的 A1–A7 分支后果**：只确认「读的是 `TextBlock.type`」与「读到哪个寄存器/字段」，两条分支各自做什么未解（A1 与点 3/6/9 同形，最可能是同一 `isChapter` 计算；A2–A6 把 type 原值写进视图结构字段，下游未追）。
9. **`0x1001ae56c` 是否确为 LLVM outliner 产物（OUTLINED_FUNCTION）**：事实是「体内不写 x20 + 17 个调用点全部预置 x20」；「outlined」属推断。
10. **`0x10019c810` 读取的语言设置对象**：只知是某 `@Observable` 的 `String` 属性（+ 两个 keypath 常量 `0x10097fda8`/`0x10097fdd0`）与一个 byte 属性（`ldrb w26,[x23,#0x10]`），未追到类型名（`0x100026200` 的 descriptor 未解名）。
11. **`0x1001ae674`–`0x1001ae67c` 传入 `0x1000260c8` 的那对 (0x100b6e2e0, 0x10097d3c0) 类型名**（`CVarArg` 存在容器所需）未解。
12. **本轮未重新全量枚举 type 读点**：13 点来自上一轮 `tb_flow.py`；本轮用「`ldrsw #0x28` + `ldrb`」形态复核发现了 7 处漏点（附录 A），说明该启发式**仍可能漏**「基址与被读对象都跨多次 `bl`」的情形。已查范围：`full.asm` 全量（101,917,686 字节）、`fstarts.txt`（30,460 个函数起点）、`tbfuncs.asm`（86 个相关函数）、`stubmap.json`（1,860 个 stub 名）。
