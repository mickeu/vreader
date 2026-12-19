# 静页阅读反汇编取证 · PDF 与 Markdown 补证35（第 381 轮）

> 轮次：381。承接 `PDF与Markdown-补证34.md`（365）§四「未证实」1–5 中的 4 条（§四.3 UUID/Date VWT 需 lldb，本轮不碰）。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 函数边界只用 `r176_fstarts.json`；dump 用 `r326_dump.py <lo> <hi> [out]`；反查用 `r371_who.py` / `r373_adrldr.py` / `r369_callgraph.py` / `r370_adrpx.json`。
> 口径：每条结论「地址 + 指令/字节原文 + 中文解释」；分「闭合 / 强推断 / 未证实」；旧报告修正进「更正」节。
> 本轮点名 4 条：①`Set<T>`/0x78B Hashable 结构 T 的类型名；②`0x1000083b0` 的 x0 语义；③`0x10019cb94` withMutation 调用方链；④`0x10018a6a4` 语言本族语名映射器全表。

---

## 〇、方法（开工 5 分钟落草稿，随后逐节 file_edit）

1. **素材与规则**：先读 `PDF与Markdown-补证34.md`（§四 未证实 1–5、§五 脚本）与 `任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」。取用的既有规则：
   - `__swift5_typeref`：`0x01`=Context/Direct（rel32 → 本镜像描述符）、`0x02`=Context/Indirect（rel32 → GOT 槽）、`0x07`=关联一致性访问函数、`0x09`=metadata 访问函数、`0xFF`=对齐填充；rel32 基准 = **该 rel32 字段自身地址**。
   - FieldRecord 12 B 起于 `fd+16` = `[flags u32][MangledTypeName rel32][FieldName rel32]`；`FieldRecordFlags`：`0x1` IsIndirectCase、`0x2` IsVar、`0x4` IsArtificial。
   - 小字符串（smol）：判别半字节 `0xE`=ASCII / `0xA`=非 ASCII（高字节低半字节 = 字节计数）；内容 = LE8(w0) 接 LE7(w1)。
   - `swift_getTypeByMangledNameInContext2` 记录 8 B = `[i32 rel][u32 len]`，rel 基准 = rec 自身。
   - VWT 布局：`+0x40` size / `+0x48` stride / `+0x50` flags u32 / `+0x54` extraInhabitants。
2. **禁用工具**：r261 / r197_dump2 / r214_fast / r251_typeref（本机 OOM 或卡死），本轮未使用。
3. **落盘纪律**：本文件在开工 5 分钟内落标题+方法，随后每节结论即时 `file_edit` 追加。

---

## 一、结论汇总

| 条目（补证34 §四） | 本轮结论 | 强度 |
|---|---|---|
| 1. `Set<T>` / 0x78 B Hashable 结构 T 的类型名 | **闭合（含前提更正）**：不是 `Set<T>`。容器 = **`Dictionary<Int, Document>`**（`0x10019f3e0` 内 `swift_getTypeByMangledNameInContext2(record 0x100980480 → 串 0x100a13f08) = _DictionaryStorage<Int, Document>`，空路径返回 `__swiftEmptyDictionarySingleton`）；0x78 B 的「元素」= 结构 **`Document`**（desc `0x1009d7768`、metadata `0x100b1f368`、VWT `0x100b1f300`、size=stride=**120**、8 字段 FOV `[0,8,0x28,0x38,0x48,0x58,0x68,0x70]`，`+0x68 = paragraphs: Array<String>`）。哈希的是 `Int` 键（`0x10018c3f4` 的 `[x20,#0x28]` 是 `_DictionaryStorage._seed`） | 闭合 |
| 2. `0x1000083b0` 的 x0 语义 | **闭合**：x0 = **书文件 URL**。入参落栈 `0x100008510` → `0x100008620/624/630` 送 `0x10001be70`（`URL.resourceValues(forKeys:)`+`isRegularFile`+`fileSize≥1` 守卫）；PDF 分支 `0x10000879c bl 0x10001c350` → `[[PDFDocument alloc] initWithURL:]`。缓存路径 = `<x0 父目录>/publication-v1/publication.json`（`publication-v1` 是 movz/movk 小串，`publication.json` = cstring `0x1009a98c0`） | 闭合 |
| 3. `0x10019cb94` withMutation 调用方链 | **闭合**：`0x10019cb94`（0x1c B，`… 800a40f9 81624039 37baff97 … c0035fd6`）= 闭包 fn，唯一引用点是 `0x10018b348 adrp x2,0x10019c000 / add x2,x2,#0xb94`（在 `0x10018b264` `selection` setter 内），`r369_callgraph callers 0x10019cb94`=0、数据槽=0；其唯一 callee `0x10018b480` 的写点 = `0x10018b49c strb w1,[x0,#0x10]`（**`AppLanguageStore+0x10` = `selection` 字节**，与补证34 W1/W2/W3 同一字节），随后 `access(_:keyPath:)` + `[NSUserDefaults standardUserDefaults] setObject:… forKey:@"app.interfaceLanguage"`。**withMutation = Observation 的写事务包装（willSet/didSet 通知）**，只在「新旧语言码字符串不等」分支进入 | 闭合 |
| 4. `0x10018a6a4` 语言本族语名映射器 | **闭合**：256×u16 表 `0x10097fbd4` **只有 36 项有效**（0x00..0x23），全 36 槽本族语名解出（`0x00` 跟随系统/System Default（`bl 0x10019c810`）、`0x01` 简体中文（裸 `ret`，用入口预置）、`0x02` English、`0x03` 繁體中文、…、`0x21` Українська、`0x22` Eesti、`0x23` Latviešu）；`0x24..0xff` 表项指到函数外/块中段（如 0x2e→`0x1001a67e4`），非 case 数据 | 闭合 |

**一句话**：本轮把补证34 §四 中不需要 lldb 的 4 条全部钉死（4/4 闭合），其中 1 条推翻了旧前提（`Set<T>` → `Dictionary<Int,Document>` + `Document`），另有 7 条更正、4 条未证实（1 条遗留 + 3 条新增低优先）。

---

## 二、逐条证据

### 2.1（点名 1 / 补证34 §四-1）0x78 B 「Set<T> 元素」的真身 = **`Document`（desc `0x1009d7768`）**，容器是 **`Dictionary<Int, Document>`**（闭合，含 1 条前提更正）

**结论先行**：`0x1001c2ed0` 不是 `Set<T>.insert`，而是 **`Dictionary<Int, Document>` 的插入/下标写**（键 `Int` 走哈希、值 `Document` 走 0x78 步长的值区）。那个 0x78 B 的「Hashable 结构 T」就是本地结构 **`Document`**（8 字段）。它 **不需要 Hashable**（哈希的是 `Int` 键）。

#### (a) 容器类型直接来自代码里的 mangled 记录：`_DictionaryStorage<Int, Document>`

`0x10001f678  str x0,[x19,#0xd8]` 的 x0 来自 `0x10001f674 bl 0x10019f3e0`，其 x0 在 `0x10001f664/0x10001f668` 被设为 GOT `0x100b1d970`（fixup: bind `__swiftEmptyArrayStorage`）。函数 `0x10019f3e0..0x10019f590` 内部：

```
10019f400  ldr  x19, [x0, #0x10]        ; 空数组 count = 0
10019f404  cbz  x19, 0x10019f560        ; ★ 空 → 直接返回
10019f40c  adrp x0, 0x100b72000
10019f410  add  x0, x0, #0xd00          ; 缓存槽 0x100b72d00
10019f414  adrp x1, 0x100980000
10019f418  add  x1, x1, #0x480          ; ★ record 0x100980480
10019f41c  bl   0x1000260c8             ; swift_getTypeByMangledNameInContext2
...
10019f560  adrp x20, 0x100b1d000
10019f564  ldr  x20, [x20, #0x978]      ; GOT 0x100b1d978 = bind __swiftEmptyDictionarySingleton
10019f568  mov  x0, x20                 ; ★ 空路径返回空字典单例
```

record `0x100980480` 解码（`r381a_tref.py` 同款 `{i32 rel, u32 len}`）：

| 项 | 值 |
|---|---|
| record | `0x100980480`（`__const`） |
| rel / len | `0x93a88` / `14` |
| mangled 串地址 | `0x100a13f08`（`__swift5_typeref`） |
| 原始字节 | `02 af 94 10 00 79 53 69 02 97 a3 10 00 47` |
| 解码 | `<_$ss18_DictionaryStorageCMn>ySi<DESC@1009d7768:Document>G` |
| 语义 | **`_DictionaryStorage<Int, Document>`**（`Si`=Int，`<DESC@1009d7768>`=Document） |

⇒ 帧槽 `[x19,#0xd8]` 是 **`Dictionary<Int, Document>`** 的存储对象（空时 = `__swiftEmptyDictionarySingleton`）。

#### (b) `0x1001c2ed0` 的字段访问与 `_DictionaryStorage` 布局逐项吻合（键区 8 B / 值区 0x78 步长）

```
1001c2ef4  ldr  x20, [x20]            ; 字典存储对象
1001c2ef8  mov  x0, x1                ; x1 = 键（Int）
1001c2efc  bl   0x10018c3f4           ; → x0 = 哈希, w1 = 是否已存在（见 (c)）
1001c2f00  ldr  x8, [x20, #0x10]      ; _count
1001c2f04  mvn  w9, w1 ; and x9,x9,#0x1 ; adds x8,x8,x9   ; newCount = count + !found
1001c2f18  ldr  x9, [x20, #0x18]      ; _capacity（低位带 flags）
...
1001c2fa0  lsr  x9, x0, #6 ... ldr x11,[x9,#0x40]       ; ★ 位图就在对象 +0x40
1001c2fb0  ldr  x11, [x9, #0x40] ; orr x10,x11,x10 ; str x10,[x9,#0x40]   ; 置位 bucket
1001c2fbc  ldr  x9, [x8, #0x30]       ; ★ 键区（Int，每项 8 B）
1001c2fc0  str  x21, [x9, x0, lsl #3] ; keys[bucket] = 键（x21 = x1 = Int 键）
1001c2fc4  ldr  x9, [x8, #0x38]       ; ★ 值区
1001c2fc8  mov  w10, #0x78
1001c2fcc  madd x9, x0, x10, x9       ; &values[bucket]（stride 0x78）
1001c2fd0  ldp  q0,q1,[x19] ; …       ; ★ 从 *x19 拷 0x78 B 到 values[bucket]
1001c2f80  mov  w9, #0x78
1001c2f84  madd x1, x0, x9, x8        ; 命中路径：&values[oldBucket]
1001c2f9c  b    0x1001d68e8           ; 尾部调用：把新值写进旧槽
```

⇒ `+0x30` 键区（8 B/项）、`+0x38` 值区（**0x78 B/项**）、`+0x40` 位图、`+0x10` count、`+0x18` capacity —— 正是 `Dictionary._Variant._NativeDictionary`（`_DictionaryStorage`）的布局。补证33/34 把它当 `Set<T>`（因为 `Set` 与 `Dictionary` 的 `_Variant` 生成码同形）**是误判**。

#### (c) 哈希助手 `0x10018c3f4` 只有 48 B：哈希的是 **Int 键**，不是元素

```
10018c400  mov  x19, x0              ; x19 = 键
10018c404  ldr  x0, [x20, #0x28]     ; ★ x20 = swiftself = 字典存储对象，+0x28 = _seed
10018c408  mov  x1, x19
10018c40c  bl   0x100976010          ; Hasher._hash(seed:_:)（stubmap: _$ss6HasherV5_hash4seed_S2i_s6UInt64VtFZ）
10018c410  mov  x1, x0               ; x1 = 哈希（Hasher 哈希值）
10018c414  mov  x0, x19              ; x0 = 键
10018c420  b    0x10018cae8          ; 探针：返回 (x0 = 桶号, w1 = 是否命中)
10018cae8  (108 B)
10018caec  add  x9, x20, #0x40       ; 位图
10018caf0  ldrb w10, [x20, #0x20]    ; _scale
10018cafc  bic  x0, x1, x10          ; 桶号
10018cb18  ldr  x11, [x20, #0x30]    ; 键区
10018cb1c  ldr  x12, [x11, x0, lsl #3]
10018cb20  cmp  x12, x8              ; ★ 与「键」比较（不是与元素指针）
10018cb24  cset w1, eq               ; w1 = 命中
```

（补证34 说这两个函数「只对元素内部字段做操作」不准确：`ldr x0,[x20,#0x28]` 是**字典存储的 `_seed`**，`x1` 送进去的是**键**。）

#### (d) 0x78 B 结构的身份：`Document`（desc `0x1009d7768`，metadata `0x100b1f368`，VWT `0x100b1f300`，size = stride = **120 = 0x78**）

- 静态元数据定位：`__swift5_types` 入口 `0x100ac51b0` → 描述符 `0x1009d7768`；fixup 表里 `0x100b1f370` rebase → `0x1009d7768` ⇒ metadata `M = 0x100b1f368`；`M-8 = 0x20000000b1f300` → VWT `0x100b1f300`，`+0x40 size = 120`、`+0x48 stride = 120`、`+0x50 flags = 0x02030007`、`+0x54 xi = 0x7fffffff`。
- 字段表（`r376_scanfmd.py dump 0x1009d7768`；FieldDescriptor `0x100aa23e4`，numFields 8）+ **FOV（`M+0x10` 起 8 个 u32）**：

| # | 字段名 | 类型（mangled） | FOV 偏移 | 构造点（`0x10001ff90..0x100020000`）落槽指令 |
|---|---|---|---|---|
| 0 | `index` | `Si`（Int） | `0x00` | `10001ff90 str x26,[x19,#0x330]` |
| 1 | `section` | `<DESC@1009d7658:EbookSection>`（0x20：`path`/`title` 两个 String，均为 `IsVar` 0x2 标志） | `0x08` | `10001ff94 str x22,[x19,#0x338]` + `10001ff98 str x25,[x19,#0x340]`（path，2 字）+ `10001ff9c ldr x8,[x19,#0x190]`/`10001ffa0 str x8,[x19,#0x348]` + `10001ffa4 str x23,[x19,#0x350]`（title，2 字） |
| 2 | `head` | `SS`（String） | `0x28` | `10001ffa8 str x24,[x19,#0x358]` + `10001ffac str x27,[x19,#0x360]` |
| 3 | `body` | `SS` | `0x38` | `10001ffb0 ldr x8,[x19,#0x28]`→`str x8,[x19,#0x368]` + `10001ffb8 str x20,[x19,#0x370]` |
| 4 | `bodyAttributes` | `SS` | `0x48` | `10001ffbc ldp x8,x9,[x19,#0x78]`→`str x9,[x19,#0x378]` + `str x8,[x19,#0x380]` |
| 5 | `heading` | `SS` | `0x58` | `10001ffc8 ldr x8,[x19,#0x20]`→`str x8,[x19,#0x388]` + `10001ffd0 ldr x8,[x19,#0x40]`→`str x8,[x19,#0x390]` |
| 6 | `paragraphs` | **`SaySSG`（Array<String>）** | **`0x68`** | `10001ffd8 ldr x8,[x19,#0x58]`→`str x8,[x19,#0x398]` |
| 7 | `styles` | `SaySSG` | `0x70` | `10001ffe0 str x0,[x19,#0x3a0]`（x0 ← `10001ff8c bl 0x10001c984`） |

FOV 原文（metadata 字）：`w2=0x0000000800000000` → `[0,8]`；`w3=0x3800000028` → `[0x28,0x38]`；`w4=0x5800000048` → `[0x48,0x58]`；`w5=0x7000000068` → `[0x68,0x70]`。**8 个偏移与上表 8 个落槽地址一一对应，0x68=Array<String> 与补证34 已证事实吻合。**

#### (e) 插入点与元数据校验

```
10001ffe4  ldr  x20, [x19, #0xd8]        ; Dictionary<Int,Document> 存储
10001ffe8  mov  x0, x20
10001ffec  bl   0x100977000              ; ★ stubmap: _swift_isUniquelyReferenced_nonNull_native
10001fff0  mov  x2, x0                   ; x2 = isUnique（COW 判定）
10001fff4  str  x20, [x19, #0x4c0]
10001fff8  add  x0, x19, #0x330          ; x0 = &Document 临时（0x78 B）
10001fffc  add  x20, x19, #0x4c0         ; x20 = &字典（inout）
100020000  mov  x1, x26                  ; ★ x1 = 键（Int，与 Document.index 同一寄存器）
100020004  bl   0x1001c2ed0              ; 插入/下标写
```

更正补证34 §2.1(c)2 的「x2 = `0x100977000(Set)`」：`0x100977000` 是 **`_swift_isUniquelyReferenced_nonNull_native`**（见上），不是 Set 元数据；Set 元数据在那次调用里根本不存在。

#### (f) 对「T 类型名静态不可证」的裁定（更正）

- 补证34 §四-1 的「未证实」**撤销**：T 名 = `Document`，且**不需要** typeref 反查——它由 (a) 的 `_DictionaryStorage<Int, Document>` mangled 串 + (d) 的 FOV 8 槽完全钉死。
- 补证34 §2.1(a)(b) 的「无元数据引用」事实仍然成立，但结论要改：因为**根本不存在「Set<T> 的 T」**，元素摆位走的是值见证（`0x1001c2ed0` 内部 `ldp q0,q1,[x19]` 直接按 0x78 B 拷贝）；哈希由 `Int` 键完成。
- 本轮否定的备选：全镜像 `Shy`（Set）mangled 串共 83 处，其中能解到本地描述符的 7 处为 `Set<MainTab>`/`Set<FormatSpecification>`/`Set<TagName>`/`Set<AttributeKey>`/`Set<CSSPropertyName>`/`Set<Protocol>`（另有 `Set<UUID>`×3、`Set<AnyURL>`、`Set<FileExtension>`、`Set<ByteSlice>`×2、`Set<SelectorQueryKey>`、`Set<UInt64>`、`Set<FormatSpecification>`）——**没有任何 `Set<Document>`**。这是「非 Set」的负证据（扫描点：`__swift5_typeref` 全段 + `__const`，命中地址 0x100a0cbd2 / 0x100a0cd60 / 0x100a8dae6 / 0x100a8ff5e / 0x100a8ff70 / 0x100a8ff84 / 0x100a8ffb8 为 `01` 直指描述符的 7 条）。

### 2.2（点名 2 / 补证34 §四-2）`0x1000083b0` 的 x0 = **书文件 URL**（闭合）

**结论：x0 是书**文件** URL（regular file），不是目录 URL。** 三条互不依赖的静态证据：

#### (a) 入参落栈 → 传给「常规文件校验器」：`URLResourceValues.isRegularFile` + `.fileSize`

```
1000083d8  mov  x28, x1                ; x1 = 格式字节（0=TXT 1=PDF 2=EPUB 3=MD 4=MOBI 5=AZW3，见 (c)）
1000083dc  mov  x23, x0                ; ★ 入参 URL 存 x23
...
100008510  str  x23, [x19, #0xb8]      ; ★ 入参 URL 落栈帧 0xb8（x19 = sp）
...
100008620  ldr  x24, [x19, #0xb8]      ; ★ 取回入参 URL
100008624  mov  x0, x24
100008628  mov  x1, x28                ; 格式字节
100008630  bl   0x10001be70            ; ★ 校验器（0x4e0 B）
```

`0x10001be70`（`r369_blprof.py 0x10001be70`）内部：

```
10001bfbc  bl   0x10097238c            ; Foundation.URL.resourceValues(forKeys:)（throws）
10001bffc  bl   0x1009721f4            ; URLResourceValues.isRegularFile  → Bool? 于 w0
10001c000  and  w8, w0, #0xff
10001c004  cmp  w8, #0x2               ; 2 = Optional.none（Swift 里 Bool? 的 0/1/2 打包）
10001c00c  b.eq 0x10001c020            ; nil → 走 error 分支
10001c010  tbz  w0, #0x0, 0x10001c020  ; ★ false → 走 error 分支（0x10001c038 swift_allocError）
10001c018  bl   0x100972224            ; URLResourceValues.fileSize → Int? 于 x0/w1
10001c01c  tbz  w1, #0x0, 0x10001c098
10001c09c  cmp  x0, #0x1               ; fileSize >= 1 才继续
10001c0a4  b.lt 0x10001c110            ; <1 → error
```

中文解释：`0x10001be70(url, format)` 是一个「文件必须先是一个**常规文件**、且 `fileSize >= 1`」的守卫。目录 URL 的 `isRegularFile` 为 false（`0x10001c010` 直接跳 error），因此 **x0 必为文件 URL**。

#### (b) PDF 分支把同一个 x0 直接喂给 `PDFDocument initWithURL:`

```
1000086a0  adrp x8, 0x100b6b000
1000086a4  ldrb w8, [x8, #0x1d9]       ; ★ 全局格式字节 0x100b6c1d9
1000086a8  cmp  w8, #0x2
1000086ac  b.le 0x1000086e4            ; ≤2 → 走 0/1/2 分支（含 PDF 分支）
1000086e4  cbz  w8, 0x1000088d8        ; 0 → TXT 分支
1000086e8  cmp  w8, #0x1
1000086ec  b.ne 0x1000088e8
1000086d8  mov  x0, #-0x1d00000000000000   ; 0xE300000000000000（3 字符小串）→ release
1000086dc  bl   0x100976d00            ; swift_bridgeObjectRelease
1000086e0  b    0x100008794            ; ★ 格式 == 1(PDF) 直接落到 PDF 元数据读取
...
100008794  mov  x0, x24                ; x24 = 入参 URL（(a) 的 0x100008620）
10000879c  bl   0x10001c350            ; ★ PDF 元数据读取
```

`0x10001c350`（0x13c B）里的 ObjC 证据（`r171_fixups.pkl` 解 GOT/selref）：

| 站点 | 槽 | 解出 |
|---|---|---|
| `10001c374 adrp x8,0x100b65000 / 10001c378 ldr x0,[x8,#0xf58]` | `0x100b65f58` | bind `_OBJC_CLASS_$_PDFDocument` |
| `10001c390 ldr x1,[x8,#0x588]` → `10001c39c objc_msgSend` | `0x100b64588` | sel `initWithURL:`（靠 `10001c384 bl 0x1009723c8 URL._bridgeToObjectiveC` 的 NSURL 作 x2） |
| `10001c3b0 ldr x1,[x8,#0x590]` | `0x100b64590` | sel `isEncrypted` |
| `10001c424 ldr x1,[x8,#0x598]` | `0x100b64598` | sel `pageCount`（`10001c430 cmp x0,#0x1 ; b.lt` 判页数 ≥1） |

⇒ 该分支调用 `[[PDFDocument alloc] initWithURL: <x0 as NSURL>]`。`PDFDocument` 只接受**文件** URL。同类判定在 `0x100008790`（`tbz w23,#0x0,0x100008800`）另有一份：把格式名与 `"PDF"` 比，相等则同样落 `0x100008794`。

#### (c) 路径字面量：目录名 `publication-v1`（smol 立即数）+ 文件名 `publication.json`（常量串）

```
100008804  mov  x20, x24               ; 保存 URL
100008808  bl   0x100972434            ; URL.deletingLastPathComponent()  → 父目录
10000880c  mov  x0, #0x7570            ; 0x74616369626c7570 → 字节 LE "publicat"
100008810  movk x0, #0x6c62, lsl #16   ; "bl"
100008814  movk x0, #0x6369, lsl #32   ; "ic"
100008818  movk x0, #0x7461, lsl #48   ; "at"
10000881c  mov  x1, #0x6f69            ; 0xee0031762d6e6f69 → 低 7 字节 "ion-v1"，高字节 0xEE = 小串 ASCII flag|len 14
100008820  movk x1, #0x2d6e, lsl #16   ; "n-"
100008824  movk x1, #0x3176, lsl #32   ; "v1"
100008828  movk x1, #0xee00, lsl #48   ; len 14
100008834  mov  w2, #0x1               ; isDirectory = true
10000883c  bl   0x1009723ec            ; appendingPathComponent("publication-v1", isDirectory:true)
...
100008858  adrp x8, 0x1009a9000
10000885c  add  x8, x8, #0x8c0         ; 0x1009a98c0 = "publication.json"（16 B，cstring 表命中）
100008860  sub  x8, x8, #0x20          ; → 字符串对象 0x1009a98a0，正文在对象 +0x20（377 规则）
10000886c  mov  x0, #0x10 ; movk x0,#0xd000,lsl #48   ; 大串头：len 0x10 = 16
100008878  bl   0x1009723f8            ; appendingPathComponent("publication.json")
```

⇒ 缓存路径 = **`<x0 的父目录>/publication-v1/publication.json`**；随后 `0x100008b14 bl 0x100972518 Data(contentsOf:)` 读、3 次 `0x1009725fc Data.write(to:)`（`0x10000999c / 0x100009cc0 / 0x10000a0f4`）写、`JSONDecoder/JSONEncoder`（`0x100008c54/c68/c94`、`0x10000982c/9840/988c`）编解码。

#### (d) 与补证34 的差异（定性不变，强度升级）

- 补证34 §2.2 的「强推断」依据只是「先 `deletingLastPathComponent` 再建目录」的反证法。本轮拿到**直接证据**：x0 被送进 `isRegularFile`+`fileSize` 守卫（(a)）并被送进 `PDFDocument initWithURL:`（(b)）⇒ **闭合为「书文件 URL」**。
- 缓存目录名 `publication-v1` **不是** cstring 表里的串（`B.find(b'publication-v1')` 无命中），是 `movz/movk` 拼出来的 14 字符小串（(c) 的立即数逐字可验）；`publication.json` 则是常量串 `0x1009a98c0`。
- 补证34 §四-2 的残线（设备侧样本）不再是必需项（降级为「可选旁证」，见 §四）。

### 2.3（点名 3 / 补证34 §四-5）`0x10019cb94` 的 withMutation 调用方链：闭包唯一被 `adrp+add` 取址，改的是 `AppLanguageStore+0x10`（`selection` 字节）—— 闭合

#### (a) `0x10019cb94` 全文（r176 边界 `0x10019cb94..0x10019cbb0`，0x1c B，字节原文 `fd7bbfa9 fd030091 800a40f9 81624039 37baff97 fd7bc1a8 c0035fd6`）

```
10019cb94  stp  x29, x30, [sp, #-0x10]!
10019cb98  mov  x29, sp
10019cb9c  ldr  x0, [x20, #0x10]        ; ★ 闭包箱 +0x10 = 捕获的 self（AppLanguageStore）
10019cba0  ldrb w1, [x20, #0x18]        ; ★ 闭包箱 +0x18 = 捕获的新枚举字节
10019cba4  bl   0x10018b480             ; ★ 唯一 bl 调用者（见 (b)）
10019cba8  ldp  x29, x30, [sp], #0x10
10019cbac  ret                          ; raw c0 03 5f d6（full.asm 漏行，按字节回补）
```

```
$ python3 r369_callgraph.py callers 0x10019cb94   → 0 条（它不是被 bl 调用的普通函数）
$ python3 r371_who.py 0x10019cb94
  == 0x10019cb94
    数据槽(rebase→本地址): 0
      code 0x10018348 ... → 实为 0x10018b348 add 直接   fn 0x10018b264
$ python3 r373_adrldr.py 0x10019cb94              → hits=0（无 adrp+ldr 取址）
$ python3 r369_callgraph.py callers 0x10018b480   → 1 条：0x10019cba4 in fn 0x10019cb94
```

⇒ **`0x10019cb94` 在全世界只有一个引用点**：`0x10018b348 adrp x2,0x10019c000 / 0x10018b34c add x2,x2,#0xb94`（在 `selection` setter `0x10018b264` 内），作为 **thick closure 的 fn 指针**（x2）传给 `0x10018b368 bl 0x100972b3c`。没有任何其它代码或数据槽引用它；`0x10018b480` 也只被这个闭包体调用。

#### (b) 调用方 = `selection` setter `0x10018b264`（0x21c B），闭包上下文在 `0x10018b30c/0x10018b310` 构造

```
10018b264  stp x24,x23,[sp,#-0x40]! …
10018b27c  mov  x19, x20                ; x19 = self（swiftself）；x20 兼作自省寄存器
10018b280  mov  x20, x0                 ; x20 = 新值（AppLanguage 枚举字节）
10018b284  ldrb w0, [x19, #0x10]        ; 旧字节
10018b288  bl   0x10018a4b0             ; 旧 raw → 语言码小串
10018b294  mov  x0, x20
10018b298  bl   0x10018a4b0             ; 新 raw → 语言码小串
10018b2a8  cmp  x0, x2
10018b2ac  ccmp x22, x1, #0x0, eq
10018b2b0  b.eq 0x10018b37c             ; 两个字相同 ⇒ 视为等
10018b2c0  bl   0x100975ea8             ; _stringCompareWithSmolCheck(lhs,rhs,expecting:0=.equal)
10018b2c4  mov  x23, x0                 ; w23 = (新旧语言码字符串相等)
...
10018b2d8  tbnz w23, #0x0, 0x10018b38c  ; ★ 相等 → 直接写 + 持久化（不走 withMutation）
10018b2dc  …                             ; ★ 不相等 → withMutation 路线
10018b2e4  bl   0x100976e98             ; swift_getKeyPath(0x10097fda8) = \AppLanguageStore.selection
10018b2f0  mov  w9, #0x19
10018b2f8  ldr  x16, [x16] ; 10018b2fc blr x16   ; __chkstk_darwin（GOT 0x100b19f28）
10018b304  sub  x21, x8, #0x20          ; ★ 只开 0x20 B 闭包箱（[hdr 0x10][self 8][byte 1]）
10018b30c  stur x19, [x8, #-0x10]       ; ★ box+0x10 = self
10018b310  sturb w20, [x8, #-0x8]       ; ★ box+0x18 = 新值字节
10018b338  bl   0x100026200             ; swift_getWitnessTable(cache 0x100b7f1a0, Ma 0x10018baf4, Mc 0x10097fd88)
10018b348  adrp x2, 0x10019c000
10018b34c  add  x2, x2, #0xb94          ; ★ x2 = 闭包 fn = 0x10019cb94
10018b350  sub  x0, x29, #0x38          ; x0 = &self 临时
10018b354  add  x4, x8, #0x8            ; （静态 keypath 的 type metadata）
10018b358  add  x20, x19, x20           ; &self._$observationRegistrar（ivar 偏移槽 0x100b72a78）
10018b35c  mov  x1, x22                 ; x1 = keyPath
10018b360  mov  x3, x21                 ; x3 = 闭包上下文（上面那个 0x20 B 箱）
10018b368  bl   0x100972b3c             ; ★ Observation.ObservationRegistrar.withMutation(of:keyPath:_:)
10018b370  bl   0x100977030             ; swift_release(keyPath)
10018b378  b    0x10018b468             ; 收尾
```

`0x100972b3c` 符号（`r368_stubmap.json`）：
`_$s11Observation0A9RegistrarV12withMutation2of7keyPath_q0_x_s03KeyG0Cyxq_Gq0_yKXEtKAA10ObservableRzr1_lF`
= `Observation.ObservationRegistrar.withMutation<A: Observable, B>(of: A, keyPath: KeyPath<A,B>, _: () throws -> ()) rethrows`。

#### (c) 闭包体 `0x10018b480`（r176 边界 `0x10018b480..0x10018b590`，0x110 B）= 真正落盘的 mutate

```
10018b494  mov  x19, x21                ; x21 = 闭包自省（未用）
10018b498  mov  x23, x0                 ; x0 = self（闭包 0x10019cb9c 传进来）
10018b49c  strb w1, [x0, #0x10]         ; ★ W3：写 AppLanguageStore+0x10 = 新枚举字节
10018b4a4/4b4   objc_opt_self + objc_msgSend([NSUserDefaults …], sel 0x100b648f0)
                                        ; ★ sel 0x100b648f0 → "standardUserDefaults"
10018b4c4  add  x0, x0, #0xda8          ; 0x10097fda8 = \AppLanguageStore.selection 的 KeyPath 常量
10018b4cc  bl   0x100976e98             ; swift_getKeyPath
10018b4f8  bl   0x100026200             ; 同 (b) 的 Observable witness table
10018b50c  bl   0x100972b48             ; ★ Observation.ObservationRegistrar.access(_:keyPath:)
                                        ;   （stubmap: _$s11Observation0A9RegistrarV6access_7keyPath…）
10018b518  ldrb w0, [x23, #0x10]        ; 读回刚写的字节
10018b51c  bl   0x10018a4b0             ; → 语言码小串（"zh-Hans"/"en"…）
10018b524  bl   0x100974948             ; String._bridgeToObjectiveC → NSString
10018b534  adrp x8, 0x1009b9000
10018b538  add  x8, x8, #0x630          ; 0x1009b9630 = "app.interfaceLanguage"（21 B）
10018b53c  sub  x8, x8, #0x20           ; 字符串对象 0x1009b9610，正文在 +0x20
10018b544  mov  x0, #0x15 ; movk x0,#0xd000,lsl #48   ; 大串头 len 21
10018b54c  bl   0x100974948             ; → NSString 键
10018b558  ldr  x1, [x8, #0xf00]        ; 0x100b64f00 → sel "setObject:forKey:"
10018b568  bl   0x100976964             ; ★ [[NSUserDefaults standardUserDefaults] setObject:<lang> forKey:@"app.interfaceLanguage"]
```

等值分支 `0x10018b38c`（`tbnz w23,#0x0` 落点 / `b.eq 0x10018b37c` 也落到它）是上面这段的**内联副本**：

```
10018b38c  strb w20, [x19, #0x10]       ; ★ W2：同一个字节
10018b398/3a4/3ac  [NSUserDefaults standardUserDefaults] → Swift String（旧值读出，未使用）
10018b3f8/3fc  keyPath + access(_:keyPath:)   ; 同 0x10018b50c
10018b408  ldrb w0, [x19, #0x10] → 0x10018a4b0 → 0x100974948
10018b43c  bl 0x100974948（"app.interfaceLanguage"）
10018b458  bl 0x100976964               ; setObject:forKey:
```

#### (d) 结论：改的是哪个状态字段 / withMutation 的真实语义

| 问题 | 答案 | 证据 |
|---|---|---|
| 改哪个字段 | `AppLanguageStore` 的存储字节 **`+0x10`**（`AppLanguage` 枚举 rawValue，唯一实例槽 `0x100bd8c48`）。与补证34 §2.3 的 W2(`0x10018b38c`)/W3(`0x10018b49c`) 是同一个字节 | `0x10019cb9c ldr x0,[x20,#0x10]` → `0x10018b49c strb w1,[x0,#0x10]` |
| withMutation 语义 | Swift **Observation 框架的写事务包装**：`ObservationRegistrar.withMutation(of:keyPath:_:)` 在闭包前后发 `willSet`/`didSet` 变更通知（`Observable` 观察者、SwiftUI 依赖 `\.selection` 的视图）。闭包内部才是真正的「写字节 + `access(_:keyPath:)`（读侧追踪）+ 持久化 UserDefaults」。**不是**「批量写入/事务回滚」，也**不**改任何别的字段 | `0x100972b3c` 的 mangled 名 = `ObservationRegistrar.withMutation(of:keyPath:_:)`；闭包 0x10019cb94 → 0x10018b480 只有 `strb +0x10` 一个写点 |
| 何时走它 | **新旧语言码字符串不相等**时才走 `withMutation`（`0x10018b2d8 tbnz w23,#0x0,0x10018b38c`：相等跳到内联直写；`b.eq 0x10018b37c` 的「字面相等」也落到直写）。相等时虽然仍写字节 + `access` + `setObject`，但**不**经 withMutation（不通知观察者） | (b)(c) 的控制流 |
| 调用方链 | `selection` setter `0x10018b264` →(adrp+add 取闭包 fn)→ `0x100972b3c withMutation` →(回调)→ 闭包 `0x10019cb94` → `0x10018b480`。setter 的 3 个 `bl` 调用方不变：`0x10018b254`(fn 0x10018b240)、`0x10019cb20`(fn 0x10019cb0c)、`0x100337b14`(fn 0x100337a88) | `r369_callgraph.py callers 0x10018b264` = 3 条 |

（`0x10019cb94` 的闭包箱 0x20 B 与「box+0x10 首个捕获」规则一致：`0x10018b30c stur x19,[x8,#-0x10]` / `0x10018b310 sturb w20,[x8,#-0x8]`，x8 = sp，box = sp-0x20。）

### 2.4（点名 4 / 补证34 §四-4）`0x10018a6a4` 语言本族语名映射器：**只有 36 槽（0x00..0x23）**，全表解出（闭合）

#### (a) 派发结构（复核补证34 §2.4(b)）与入口预置

```
10018a6a8  mov  x1, #0xe6ad ; 10018a6ac movk x1,#0x8796,lsl16 ; 10018a6b0 movk x1,#0xac00,lsl48
           → x1 = 0xAC00_0000_8796_E6AD    （小串头 0xA|12，尾字节 0xAD 0xE6 0x96 0x87）
10018a6b4  mov  x0, #0xaee7 ; … movk 0xe480/lsl16, 0x93bd/lsl32, 0xb8e4/lsl48
           → x0 = 0xB8E4_93BD_E480_AEE7    （LE: e7 ae 80 e4 bd 93 e4 b8）
10018a6c8  adrp x9,0x10097f000 ; 10018a6cc add x9,x9,#0xbd4   ; 表 0x10097fbd4
10018a6d0  adr  x10, 0x10018a6e0                               ; 块基址
10018a6d4  ldrh w11,[x9, x8, lsl #1]                           ; 256×u16
10018a6d8  add  x10, x10, x11, lsl #2 ; 10018a6dc br x10
```
入口预置 (x0,x1) = **「简体中文」**（12 字节 UTF-8）。⇒ 任何直接 `ret` 的槽（表项指向块尾 `0x10018a758`）返回「简体中文」——这正是槽 `0x01`（zh-Hans）的情况。

#### (b) 三种落串形态（本轮解出，供实现）

| 形态 | 指令指纹 | 解码 |
|---|---|---|
| 小串 ASCII `0xE?` | `mov x1,#0xE?00000000000000` + `mov/movk x0` | count = x1 高字节低半字节；正文 = **LE8(x0) ++ LE7(x1)** 截断到 count（如 `0x10018a788` → x0=`Nederlan` + x1 低字节 `64 73` = `Nederlands`） |
| 小串 UTF-8 `0xA?` | `mov x1,#0xA?…`（或沿用入口 x1=`0xAC0000008796E6AD`）+ `mov/movk x0` | count = UTF-8 **字节数**；正文 = LE8(x0) ++ LE7(x1) 截断（`0x10018a8c0` 只写 x0，x1 沿用入口 → `繁體中文`；`0x10018a7a4` 用 `mov x8,#0x61/movk 0xa900` + `add x1,x8,#0x41` 拼头 → `ไทย`） |
| 大串（>7 字符 ASN.1 长串） | `adrp x8,0x1009b9000 / add x8,#0xNNN / sub x8,#0x20 / orr x1,x8,#0x8000000000000000` + `mov x0,#0x10 / movk x0,#0xd000,lsl48`（count） | 正文 = (x1 & 0x7FFF…) + **0x20**，长度 = x0 低 32 位（`Português (Brasil)` 19 B @`0x1009b96d0`、`Bahasa Indonesia` 16 B @`0x1009b9690`、`हिन्दी` 18 B @`0x1009b96b0`、`Ελληνικά` 16 B @`0x1009b9670`、`Українська` 20 B @`0x1009b9650`） |
| 本地化块（槽 `0x00`） | `0x10018a6e0` 设 4 个串 + `bl 0x10019c810` | x0/x1 = `跟随系统`（12 B UTF-8：e8b79f e99a8f e7b3bb e7bb9f）、x2/x3 = `System Default`（0xEE\|14）、x4=x5=0 ⇒「跟随系统 / System Default」双语文案 |

#### (c) 36 槽全表（`slot / u16 表项 / 块地址 / 本族语名`）

| slot | entry | 块 | 本族语名 | slot | entry | 块 | 本族语名 |
|---|---|---|---|---|---|---|---|
| 0x00 | 0 | `0x10018a6e0`（CALL `0x10019c810`） | **跟随系统 / System Default** | 0x12 | 179 | `0x10018a9ac` | Dansk |
| 0x01 | 30 | `0x10018a758`（裸 `ret`，用入口预置） | 简体中文 | 0x13 | 228 | `0x10018aa70` | Norsk bokmål |
| 0x02 | 108 | `0x10018a890` | English | 0x14 | 144 | `0x10018a920` | Suomi |
| 0x03 | 120 | `0x10018a8c0` | 繁體中文 | 0x15 | 157 | `0x10018a954` | Polski |
| 0x04 | 71 | `0x10018a7fc` | Español | 0x16 | 219 | `0x10018aa4c` | العربية |
| 0x05 | 149 | `0x10018a934` | Português (Brasil) | 0x17 | 237 | `0x10018aa94` | עברית |
| 0x06 | 171 | `0x10018a98c` | हिन्दी | 0x18 | 101 | `0x10018a874` | Čeština |
| 0x07 | 125 | `0x10018a8d4` | Bahasa Indonesia | 0x19 | 94 | `0x10018a858` | Ελληνικά |
| 0x08 | 193 | `0x10018a9e4` | 日本語 | 0x1a | 258 | `0x10018aae8` | Magyar |
| 0x09 | 86 | `0x10018a838` | 한국어 | 0x1b | 31 | `0x10018a75c` | Română |
| 0x0a | 184 | `0x10018a9c0` | Français | 0x1c | 244 | `0x10018aab0` | Slovenčina |
| 0x0b | 65 | `0x10018a7e4` | Deutsch | 0x1d | 252 | `0x10018aad0` | Hrvatski |
| 0x0c | 77 | `0x10018a814` | Русский | 0x1e | 201 | `0x10018aa04` | Slovenščina |
| 0x0d | 162 | `0x10018a968` | Tiếng Việt | 0x1f | 132 | `0x10018a8f0` | Türkçe |
| 0x0e | 49 | `0x10018a7a4` | ไทย | 0x20 | 210 | `0x10018aa28` | Bahasa Melayu |
| 0x0f | 114 | `0x10018a8a8` | Italiano | 0x21 | 57 | `0x10018a7c4` | Українська |
| 0x10 | 42 | `0x10018a788` | Nederlands | 0x22 | 37 | `0x10018a774` | Eesti |
| 0x11 | 138 | `0x10018a908` | Svenska | 0x23 | 22 | `0x10018a738` | Latviešu |

- **非空（有效）槽计数 = 36**（`0x00..0x23`），与 `0x10018a4b0` 的 36 项语言码表（补证34 §2.4(e)）**逐槽对位**，两表互为「raw → 语言码 / raw → 本族语名」：0x00 system / 0x01 zh-Hans=简体中文 / 0x02 en=English / 0x03 zh-Hant=繁體中文 / 0x04 es=Español / 0x05 pt-BR=Português (Brasil) / 0x06 hi=हिन्दी / 0x07 id=Bahasa Indonesia / 0x08 ja=日本語 / 0x09 ko=한국어 / 0x0a fr=Français / 0x0b de=Deutsch / 0x0c ru=Русский / 0x0d vi=Tiếng Việt / 0x0e th=ไทย / 0x0f it=Italiano / 0x10 nl=Nederlands / 0x11 sv=Svenska / 0x12 da=Dansk / 0x13 nb=Norsk bokmål / 0x14 fi=Suomi / 0x15 pl=Polski / 0x16 ar=العربية / 0x17 he=עברית / 0x18 cs=Čeština / 0x19 el=Ελληνικά / 0x1a hu=Magyar / 0x1b ro=Română / 0x1c sk=Slovenčina / 0x1d hr=Hrvatski / 0x1e sl=Slovenščina / 0x1f tr=Türkçe / 0x20 ms=Bahasa Melayu / 0x21 uk=Українська / 0x22 et=Eesti / 0x23 lv=Latviešu。（其中 0x10/0x11 的 `nl`/`sv` 由本表 Nederlands/Svenska 反推，补证34 的 fn1 表在该两行被截断未抄录。）
- **`0x24..0xff` 不是本表的 case**：`0x10018a6d4 ldrh w11,[x9,x8,lsl #1]` 读出的 u16 表项指向 `0x10018a6e0 + entry*4`，其中大量落在**函数体之外**（如 slot 0x2e entry=28737 → 0x1001a67e4；0x2f entry=19568 → 0x10019d8a0；0x30 → 0x1001a6064）或落在块中间（0x2a entry=24 → 0x10018a740 = `movk` 中段）。⇒ 该 u16 表**有效部分只有 72 B（0x10097fbd4..0x10097fc1b，36×2）**，其后 440 B 是节内其它数据；枚举 raw 值域 0..0x23 封闭（与 0x10018a4b0 同结论，补证34 已证 0x10019b6bc 的 `csel` 把 0x24 折成 0）。
- 说明：`r381a_lang.py` 打印「可解槽 256/256」是把越界块也硬解了；有效判据是**块地址必须落在 `0x10018a6e0..0x10018aafc` 且不得落在块中段**，按此筛后 = 36 槽（见 `r381a_lang.out` 的去重块表：36 个单槽块 + `0x10018a6e0` 默认块；其余 60+ 块的槽全部 ≥0x24）。

---

## 三、更正前轮

1. **更正 补证33 §三.1 / 补证34 §2.1 + §四-1（最重要）**：`0x1001c2ed0` **不是 `Set<T>.insert`**，是 **`Dictionary<Int, Document>` 的插入/下标写**；那个 0x78 B 的「Hashable 结构 T」= 本地结构 **`Document`**（desc `0x1009d7768`，metadata `0x100b1f368`，VWT `0x100b1f300`，size=stride=120，8 字段：`index`@0x00 `section:EbookSection`@0x08(0x20) `head`@0x28 `body`@0x38 `bodyAttributes`@0x48 `heading`@0x58 `paragraphs:[String]`@0x68 `styles:[String]`@0x70）。据：(a) `0x10019f3e0` 内 `swift_getTypeByMangledNameInContext2(record 0x100980480 → 0x100a13f08) = _DictionaryStorage<Int, Document>` 且空路径返回 `__swiftEmptyDictionarySingleton`（GOT `0x100b1d978`）；(b) `0x1001c2ed0` 的 `+0x30` 键区 8 B/项、`+0x38` 值区 0x78 步长、`+0x40` 位图；(c) Document 的 FOV `[0,8,0x28,0x38,0x48,0x58,0x68,0x70]` 与构造点 15 个 `str` 一对一对位。⇒ 「T 的类型名不可静态证」作废。
2. **更正 补证34 §2.1(c)2**：`0x100020004 bl 0x1001c2ed0` 的 **`x2` 不是「`0x100977000(Set)` 元数据」**——`0x100977000` = stub `_swift_isUniquelyReferenced_nonNull_native`（`r368_stubmap.json`），`0x10001ffec bl 0x100977000` → `0x10001fff0 mov x2,x0` ⇒ x2 = **COW 独占性 Bool**；形参是 `x0=&Document 临时`、`x1=Int 键`、`x2=isUnique`、`x20=&字典`。
3. **更正 补证34 §2.1(b)**：`0x10018c3f4`（48 B）里的 `ldr x0,[x20,#0x28]` **不是元素字段**，是 `_DictionaryStorage+0x28 = _seed`（`x20` = swiftself = 存储对象）；被 `Hasher._hash(seed:_:)`（stub `0x100976010`）哈希的是 **Int 键**（`x1 = 键`）。配套的 `0x10018cae8` 是桶探针：`+0x20 _scale`、`+0x30 键区`、`+0x40 位图`，`cmp x12,x8` 比较的是**键**。
4. **更正 补证34 §2.2(d) / §四-2「强推断」→ 闭合**：`0x1000083b0` 的 x0 是**书文件 URL**（常规文件）。新增直接证据：`0x100008620 ldr x24,[x19,#0xb8]`（= 入参 x0，`0x1000083dc mov x23,x0` / `0x100008510 str x23,[x19,#0xb8]`）→ `0x100008630 bl 0x10001be70`（`URL.resourceValues(forKeys:)` → `isRegularFile` 必须为 true、`fileSize ≥ 1`）；PDF 格式分支（全局 `0x100b6c1d9 == 1`）`0x100008794 mov x0,x24` → `0x10000879c bl 0x10001c350` → `[[PDFDocument alloc] initWithURL:]`（GOT `0x100b65f58` bind `_OBJC_CLASS_$_PDFDocument`；selref `0x100b64588/0x100b64590/0x100b64598` = `initWithURL:`/`isEncrypted`/`pageCount`）。
5. **补充 补证34 §2.2(b)**：目录名 `publication-v1` **不在 cstring 表**（`B.find(b'publication-v1')` 无命中），是 `0x10000880c..0x100008828` 的 4×`movz/movk`（x0=`0x74616369626c7570`=「publicat」、x1=`0xee0031762d6e6f69`=「ion-v1」+`0xEE`|14）拼出的小串；`publication.json` = cstring `0x1009a98c0`（字符串对象 `0x1009a98a0`，正文 +0x20）。
6. **更正 补证34 §2.3(d) 对 setter 分支的描述**：`0x10018b2d8 tbnz w23,#0x0,0x10018b38c` 的语义是「**新旧语言码字符串相等 → 直写**」（`b.eq 0x10018b37c` 的字面相等路径同样落到 `0x10018b38c`）；**不相等**才走 `withMutation`（`0x10018b2dc..0x10018b368`）。补证34 写成「若不同才…→ W2 落盘，并继续 withMutation」把方向说反了一半：W2 是**相等分支**的写点，`withMutation` 是**不等分支**。
7. **补充 补证34 §2.4(d)「邻函数身份」**：`0x10018a6a4` 的表**只有 36 项有效**（0x00..0x23，`0x10097fbd4..0x10097fc1b`），其余 220 个 u16 项指向界外/块中段（负证据：slot 0x2e→0x1001a67e4、0x2f→0x10019d8a0、0x30→0x1001a6064、0x2a→0x10018a740），不是 case 数据；入口预置 (x0,x1)=「简体中文」，slot 0x01 是裸 `ret` 走预置。

---

## 四、未证实

1. **（保留）`Foundation.UUID` / `Foundation.Date` 的 VWT size/stride/flags**：补证34 §2.5 的结论不变（dyld 导入符号 + 镜像内 96 个类型的静态元数据是 size=0 pattern）。本轮未碰，仍需设备 lldb。
2. **（新，低优先）`0x10019c810`（本地化助手）的语义**：`0x10018a6a4` 的 slot 0x00 用 `bl 0x10019c810(跟随系统, System Default, nil, nil)` 产出本族语名。已知它吃 2 个串 + 2 个 nil（弱符号/可变参形态），但**未读它的函数体**（不在本轮 4 条点名范围）。下一步：`python3 r326_dump.py 0x10019c810 0x10019c840` + `r369_blprof.py 0x10019c810`。
3. **（新）`0x1001c2ed0` 的键 = `Document.index`**：`0x100020000 mov x1,x26` 与 `0x10001ff90 str x26,[x19,#0x330]`（`Document.index` @+0x00）是同一寄存器；已核 `0x10001ff90..0x100020000` 区间**对 x26 无任何写点**（`/tmp/r381a_fn.txt` 全区间只有 `10001ff90 str x26,[x19,#0x330]` 与 `100020000 mov x1,x26` 两条提到 x26）⇒ 字典键 = `document.index`（本轮由强推断升为「已核」）。
4. **（降级为可选旁证）`0x1000083b0` x0 的设备侧路径样本**：本轮已静态闭合，设备样本只作交叉验证（可选）。

---

## 五、本轮新脚本清单（前缀 `r381a_`，均 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r381a_tref.py` | ★ 给定函数区间，把 `r370_adrpx.json` 的所有 adrp 折叠点按 **MangledName 记录 `{i32 rel, u32 len}`** 解码（rel 基准 = 记录自身），打印站点/记录/长度/串地址/是否可读，并在 `__swift5_typeref` 等节名上分类。用法 `python3 r381a_tref.py 0x10001f17c 0x1000231c4`。 |
| `r381a_lang.py` | ★ 解 `0x10018a6a4` 的 256×u16 跳表 `0x10097fbd4`（块基址 `0x10018a6e0`）：自带 `objdump -D -b binary -m aarch64`（ret 齐全），迷你解释器跑 `mov/movk/orr/add/sub/adrp/bl`，入口预置 (x0,x1)=简体中文，支持 0xE/0xA 小串（LE8(x0)++LE7(x1) 截断）、大串（`0x8000…` 标记 +对象 0x20）、以及 `bl 0x10019c810` 的参数快照。用法 `python3 r381a_lang.py [lo] [hi]`。 |
| `/tmp/r381a_lang.out` | `r381a_lang.py` 全表输出（36 槽 + 去重块表） |
| `/tmp/r381a_lang.asm` | `0x10018a6e0..0x10018aafc` objdump 反汇编（含 ret） |
| `/tmp/r381a_fn.txt` | `0x10001f17c..0x1000231c4` 全量 dump（4113 行；Document 构造点 / 记录点 / Set-Dict 调用） |

复算命令（关键 6 条）：
```
cd /tmp/txtr
python3 r381a_tref.py 0x10001f17c 0x1000231c4 | tail -20        # 13 条 mangled 记录（含 0x100980480 → _DictionaryStorage<Int,Document>）
python3 r376_scanfmd.py dump 0x1009d7768                        # Document 8 字段
python3 - <<'EOF'
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
W=[struct.unpack_from('<Q',B,0x100b1f368+8*i-BASE)[0] for i in range(6)]
print([hex(x) for x in W])      # FOV 打包在 W[2..5]：0,8,0x28,0x38,0x48,0x58,0x68,0x70
EOF
python3 r381a_lang.py 0 40                                      # 36 槽本族语名
python3 r371_who.py 0x10019cb94                                 # 唯一 adrp+add 引用（0x10018b348）
python3 r369_callgraph.py callers 0x10018b480                   # 唯一 bl 调用者 0x10019cba4
```

---

## 六、下轮可接残线

1. **`0x10019c810`（本地化助手）语义**：`0x10018a6a4` 槽 0x00 用 `bl 0x10019c810(跟随系统, System Default, nil, nil)`。下一步 `python3 r326_dump.py 0x10019c810 0x10019c840` + `python3 r369_blprof.py 0x10019c810`（一条命令即可，低优先）。
2. **`Document` 的构造方 = `0x10001f17c`（0x4058 B，HTML/打印流水线）**：本轮只解了 Document 的落槽段（`0x10001ff90..0x100020004`）。该函数还含 `<head>/<body>/<p>/<h1|2>/<link>` 正则（cstring `0x1009aa1c0..0x1009aa240`）、`jingye-print-v1` 打印样式（`0x1009aa2a0..0x1009aa390`）、`<dict>` 与 `Dictionary<Int,Document>` 累积（`0x100019f3e0` 族）。若要写「PDF/打印导出」专题，这是入口。
3. **`0x10018b264` 的「相等则跳 `0x10018b37c`」路径是否写 UserDefaults**：本轮已确认它落到 `0x10018b38c` 的直写分支（含 `setObject:forKey:`）；补证34 §六.4 的残线**可删**。
4. **`Foundation.UUID`/`Date` VWT**（补证34 §四.3）仍需设备 lldb，本环境无解。

---

*本轮成稿：开工 5 分钟落草稿，逐节 file_edit。4 条点名：**闭合 4/4**（① `Document` + `Dictionary<Int,Document>`；② x0=书文件 URL；③ `0x10019cb94` 闭包链与 withMutation 语义；④ 36 槽本族语名全表），7 条更正，未证实 4 条（其中 1 条是补证34 遗留、3 条新增低优先）。*

