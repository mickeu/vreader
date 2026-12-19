# PDF 与 Markdown 补证 32（第 326 轮）

> 轮次：326。主攻 `PDF与Markdown-补证31.md`（316）§3「未证实」①：**`printSources` 的生产者**。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；推断标「推断」并写依据；矛盾入「更正」节；未证实入「未证实」节。函数边界一律取 `r176_fstarts.json`。
> 成稿：**闭合 1 条（316 §3-①，本轮主攻）**、半闭合 1 条（`length==0` 来源）、**更正 3 条（含 1 条重大工具坑）**、未证实 5 条。

---

## 0. 结论速览

| 条目 | 结论 | 强度 |
|---|---|---|
| 316 §3-①「谁构造 `printSources`」 | **闭合**：生产者 = **`0x10001f17c`**（0x4048 B，唯一）。它在「重排式（`fixedLayout == false`）且 `sections.count >= 3`」的分支里，用 stride **0x50** 现场构造 `Array<EPUBPrintSource>`（8 个字段逐条落位，见 §1.4），再把**新数组**写进返回的 `EbookPublication` 的 **`+0x88`**（五步链见 §1.5）。唯一调用者是 **`0x1000083b0`**（`<dir>/publication-v1` 的「读 JSON → decode → 重建 → encode → 写回」函数），调用点 `0x1000096fc`、`0x100009ef4` | 闭合 |
| 316 §3-① 的「`length == 0` 可达性」 | **半闭合**：生产者算 `length = max(String.count, 1) / 总字数`——分子被 `csinc` 钳到 **≥1**（`0x100021f8c/0x100021f90`），**该路径产不出 0.0**；但分母 `d8 = scvtf(x26)`（总字数）若为 0 会得 `+inf/NaN`（`JSONEncoder` 遇非有限数会抛错 → 不会落盘）。⇒ 磁盘上的 `length:0` 只能来自**外部内容制作端**或手工改 JSON | 半闭合 |
| 消费者 `0x1000251e0` | **已逐指令还原**（§1.6）：`printSources.filter{ section == 入参.section }` → `sort(by:)` → 倒序找最后一个 `start <= 进度` → `(进度-start)/length` 钳位 [0,1] | 闭合 |
| 工具链 | **更正（重大）**：`r304_ann.py` 与本轮实测——**跨 4KB 页的范围会静默丢掉中间整页**（§2-1）。本轮新写 `r326_dump.py` 修正；316 之前凡是跨页用 `r304_ann` 出的大函数 dump 都需要复核 | 更正 |

---

## 1. 正文（316 §3-① 闭合）

### 1.1 三个类型的字段槽（本轮直接读元数据字节，不再靠推算）

**`EbookPublication` md = `0x100b1e6a8`**（`0x100b1e6a8` 处 8 字节 = `00 02 00 00 00 00 00 00 | 20 73 9d 00 00 00 70 00`：kind `0x200`(Struct) + 描述符指针（chained fixup 低 32 位）`0x009d7320` → `0x1009d7320` = 316 §1.1.1 的 `EbookPublication` 描述符，互证成立）。`FOV` 起 `md+0x10`，12 槽：

```
100b1e6b8: 00 00 00 00 10 00 00 00 20 00 00 00 28 00 00 00   ← #0..#3
100b1e6c8: 29 00 00 00 30 00 00 00 40 00 00 00 50 00 00 00   ← #4..#7
100b1e6d8: 58 00 00 00 68 00 00 00 78 00 00 00 88 00 00 00   ← #8..#11
```
| # | 字段 | 槽 | # | 字段 | 槽 |
|---|---|---|---|---|---|
| 0 | title | 0x00 | 6 | navigationVersion | 0x40 |
| 1 | author | 0x10 | 7 | navigation | 0x50 |
| 2 | sections | 0x20 | 8 | coverPath | 0x58 |
| 3 | fixedLayout | 0x28 | 9 | coverVersion | 0x68 |
| 4 | rightToLeft | 0x29 | 10 | printCompatibilityVersion | 0x78 |
| 5 | readerStyleVersion | 0x30 | 11 | **printSources** | **0x88** |

`0x88 + 8 = 0x90` = 316 §1.1 的 SIZE/STRIDE 0x90（`Optional<Array<T>>` 单指针）⇒ 自洽。

**`EPUBPrintSource` md = `0x100b1edc8`**（`00 02 00 00 … 20 76 9d 00 …, 0x50`、FOV 起 `+0x10`）：

```
path 0x00 | originalSection 0x10 | section 0x18 | member 0x20
count 0x28 | readingPath 0x30 | start 0x40 | length 0x48      stride 0x50
```

**`EbookReadingState` md = `0x100b1f2c0`**：`printCompatibilityVersion 0x00 | location 0x10 | bookmarks 0x58`（复核 316 §1.4，一致）。

### 1.2 生产者定位：三条独立证据都指向 `0x10001f17c`

**证据 A — 打印版式模板串只被它引用**。`r326_xrefr.py`（区间式 adrp 折叠反查）在 `0x1009aa290..0x1009aa3c0` 只命中 **一个函数 = `0x10001f17c`**（外加 `0x10001e820` 引用 `0x1009aa3b0` 的章号正则 `^(第[一二三四五六七八九十百零〇0-9]+章)`，那是另一件事）：

```
100021820  add x8, x8, #0x2a0   → 0x1009aa2a0  '.jingye-print-v1-'
100021830  add x8, x8, #0x330   → 0x1009aa330  ' data-jingye-print-footer="'
10002183c  add x9, x9, #0x2c0   → 0x1009aa2c0  ' style="margin:0!important;padding:0!important" data-jingye-print-member="'
100021850  add x8, x8, #0x310   → 0x1009aa310  '" id="jingye-source-'
100021858  add x9, x9, #0x350   → 0x1009aa350  '<!DOCTYPE html><html><head><meta charset="utf-8"/>'
10002186c  add x8, x8, #0x390   → 0x1009aa390  ' data-jingye-print="'
```
同函数 `0x10001f6ac..0x10001f6ec` 还引用 5 条正则串（`r326_xrefr.py 0x1009aa190 0x1009aa270` 实测，5 条命中全在 `fn=0x10001f17c`）：

```
10001f6ac  add x8, x8, #0x1c0   → 0x1009aa1c0  '<head\b[^>]*>(.*?)</head>'
10001f6b4  add x9, x9, #0x1e0   → 0x1009aa1e0  '<body\b[^>]*>(.*?)</body>'
10001f6c8  add x8, x8, #0x200   → 0x1009aa200  '<h[12]\b[^>]*>(.*?)</h[12]>'
10001f6d0  add x9, x9, #0x220   → 0x1009aa220  '<p\b[^>]*>(.*?)</p>'
10001f6ec  add x8, x8, #0x240   → 0x1009aa240  '<link\b[^>]*href=["\']([^"\']+)["\']'
```
⇒ 它在**读 EPUB 的 xhtml、抽正文片段、拼一份带 `data-jingye-print*` 标记的版式 HTML**。这与 `printSources`（打印页 ↔ 阅读进度映射表）的语义完全对口。
（附带事实：`0x1009aa190 'ter-events:none}\n</style></head><body>'` 只是 **`0x1009a9de0` 起一条 1004 字节 HTML/CSS 模板串**的尾部片段，该模板被 `0x10001f17c` 用别的方式取用/或另有引用者，本轮未追；不作为结论。）

**证据 B — 只有它按 stride 0x50 写满 `EPUBPrintSource` 的 8 个字段**（= 元数据 FOV 逐条对位）。见 §1.4。
（口径限定：本轮没做「全二进制 stride 0x50 穷举」，所以「唯一」是指——**在当前证据面内（引用 jingye 模板串的唯一函数 + 持有 `EPUBPrintSource` 布局的唯一构造点 + 唯一写 `publication+0x88` 的生成路径），无第二个候选**。）

**证据 C — 新数组只被它写入返回值的 `+0x88`**。全函数只有 3 条指令碰 `#0x88]`（`0x10001f3f8 ldr x13,[x22,#0x88]` 读入参、`0x10001f60c str x8,[x9,#0x88]` 写返回值、`0x100022c40 ldr x8,[x8,#0x88]` 再读入参），而写入值来自 §1.5 的五步链。

### 1.3 `0x10001f17c` 的签名与两条出口

`r176_fstarts.json`：`0x10001f17c .. 0x1000231c4`（**0x4048 B，4113 条**）。
- `10001f17c str d8,[sp,#-0x60]!` … `10001f19c sub sp,sp,#0x5c0` / `10001f1a0 mov x19,sp`（x19 = 帧基，符合「x19 常是 mov x19,sp」）
- `10001f1a8 str x1,[x19,#0x130]` / `10001f1ac mov x22,x0` / `10001f1b0 str x8,[x19,#0x108]` ⇒ 用 x8 收间接返回（大结构体），**返回类型就是一个 `EbookPublication`**（§1.5 的 `str …, [x9, #0x88]` 为证）。
- 用 `0x1009750ec $sScTss5NeverORszABRs_rlE17checkCancellationyyKFZ` ⇒ **async**；用 `objc_msgSend`（7 次）/ `_bridgeToObjectiveC`（6 次）/ `String.write(to:atomically:encoding:)`（`0x1009756b0`）⇒ 有「写临时 HTML + ObjC（WebView 侧）量测」的动作。

**入口分叉（决定是否重算 printSources）**：

```
10001f3c0  ldr   x14, [x22, #0x20]        ; x14 = publication.sections
10001f3f8  ldr   x13, [x22, #0x88]        ; x13 = publication.printSources（原值）
10001f404  ldrb  w9, [x22, #0x28]         ; fixedLayout（Bool，槽 0x28）
10001f408  tbnz  w9, #0x0, 0x10001f41c    ; fixedLayout==true ⇒ 走「原样保留」出口
10001f410  ldr   x9, [x14, #0x10]         ; sections.count（Array 的 count 在 +0x10）
10001f414  cmp   x9, #0x3
10001f418  b.hs  0x10001f650              ; ★ 重排式 且 sections.count >= 3 ⇒ 进「生成」块
10001f41c  …                              ; 否则落到「保留」出口
```

- **保留出口（0x10001f41c）**：把整份 publication 拷到栈 `x19+0x4c0`（`10001f420 ldp q0,q1,[x0]` … `10001f488`），printSources 由 `x13` 经
  `10001f4e8 mov x28,x13` → `10001f514 mov x11,x28` → `10001f534 str x11,[x19,#0x1b0]` → 最后 `10001f608 ldr x8,[x19,#0x1b0]` / `10001f60c str x8,[x9,#0x88]`
  **原样带出**（不修改）。
- **生成块（0x10001f650 起，直到 0x100023180）**：读 xhtml → 拼版式 HTML → 量测 → 造 `printSources`（§1.4）→ 把新数组写进栈副本的 `+0x88`（§1.5）。

### 1.4 元素构造点：两处，8 个字段逐条对位（闭合证据 B）

**第一处 `0x100021998..0x1000219e8`**（快路径 append）：

```
1000219a8  ldr  x3, [x19, #0xe0]              ; x3 = 目标数组（Swift Array 堆对象）
1000219ac  ldp  x26, x8, [x3, #0x10]          ; x26 = count，x8 = capacity/2 域
1000219b4  cmp  x26, x8, lsr #1
1000219b8  b.hs 0x100022a38                   ; 容量不足 → 慢慢路径（同 0x100022a18 分支）
1000219bc  str  x20, [x3, #0x10]              ; count+1
1000219c0  mov  w8, #0x50
1000219c4  madd x8, x26, x8, x3               ; x8 = 数组基址 + index*0x50
1000219cc  stp  x24, x9, [x8, #0x20]          ; 元素+0x00（path，16B String；元素基址=x8+0x20）
1000219d0  stp  x22, x25, [x8, #0x30]         ; 元素+0x10 originalSection / +0x18 section
1000219d4  ldr  q0, [x19, #0x190]
1000219d8  str  q0, [x8, #0x40]               ; 元素+0x20 member / +0x28 count
1000219dc  stp  x24, x9, [x8, #0x50]          ; 元素+0x30 readingPath（16B String）
1000219e0  ldr  q0, [x19, #0x170]
1000219e4  str  q0, [x8, #0x60]               ; 元素+0x40 start / +0x48 length
```
**第二处 `0x100021fa0..0x100021ffc`**（同一循环的另一分支，用 Double 运算结果填 start/length）：

```
100021fa4  ldp  x22, x8, [x3, #0x10]          ; x22 = count
100021fc8  str  x26, [x3, #0x10]              ; count+1
100021fcc  mov  w8, #0x50
100021fd0  madd x8, x22, x8, x3
100021fd8  stp  x10, x9, [x8, #0x20]          ; path（16B）
100021fe0  stp  x25, x9, [x8, #0x30]          ; originalSection / section
100021fe8  stp  x22, x9, [x8, #0x40]          ; member / count
100021ff4  stp  x10, x9, [x8, #0x50]          ; readingPath（16B）
100021ffc  stp  d0, d1, [x8, #0x60]           ; ★ start = d0, length = d1
```
`x3` 的 count 在 `+0x10`、元素区在 `+0x20`（`madd` 后 `+0x20` 起写）= Swift `Array` 布局；`str x3,[x19,#0xe0]`（`1000219e8`/`100022000`）就是这数组唯一存放的槽。

**⇒ `Array<EPUBPrintSource>` 的 stride 0x50、8 字段顺序 = 元数据 FOV 逐条吻合（§1.1）。**

### 1.5 新数组 → 返回值 `+0x88` 的五步链（闭合证据 C）

```
100022df0  ldr  x26, [x19, #0xe0]        ; ① 新造的 Array<EPUBPrintSource>
100022df4  str  x26, [x19, #0x548]       ; ② 写进栈副本 publication 的 +0x88（0x4c0+0x88）
…          （copy/destroy + release 若干，100022dfc..100022e28）
100022e30  ldr  x11, [x19, #0x548]       ; ③ 取回
100022e50  stp  x11, x8, [x19, #0x1b0]   ; ④ 落到返回暂存槽 0x1b0
100022e7c  b    0x1000204c8              ;    → 1000204c8 ldr x26,[x19,#0x4c0] / 1000204cc / 1000204d0 b 0x10001f538
1000204d0  b    0x10001f538              ;    → 10001f538..10001f5a8
10001f608  ldr  x8, [x19, #0x1b0]        ; ⑤
10001f60c  str  x8, [x9, #0x88]          ; ★ 返回值 EbookPublication.printSources = 新数组
```
（x9 在 `10001f5b0 ldr x9,[x19,#0x108]` 处取到入口保存的间接返回指针，`10001f5b4 stp x26,x27,[x9]`… 一路按 0x90 布局写满，`10001f60c` 是最后一个字段。）

### 1.6 `length` 的公式与「length == 0」的裁定（半闭合）

```
100021f5c  mov x0, x27; bl 0x100976d18            ; 取/retain 某 String（[x19,#0x500]/[x19,#0x508]）
100021f74  bl 0x100974c00                         ; $sSS5countSivg = String.count
100021f78  mov x25, x0                            ; x25 = 该段字符数
100021f8c  cmp x25, #0x1
100021f90  csinc x27, x25, xzr, gt                ; ★ x27 = (x25 > 1) ? x25 : 1   = max(字符数,1)
100021fb4  ldr x20, [x19, #0xb8]                  ; 累计字符偏移
100021fb8  scvtf d0, x20                          ; d0 = (double)起始偏移
100021fc0  fdiv  d0, d0, d8                       ; start  = 起始偏移 / 总字数
100021fc4  ucvtf d1, x27                          ; d1 = (double)max(字符数,1)
100021ff8  fdiv  d1, d1, d8                       ; length = max(字符数,1) / 总字数
100021cf8  scvtf d8, x26                          ; d8 = (double)x26 = 总字数
```
- **事实**：`length` 的分子经 `csinc` 钳到 **≥ 1**，`start` 分母 `d8` 与 `length` 同分母 ⇒ **生产者算出的 `length` 恒 > 0**（只要 `d8` 非 0）。
- **事实**：若 `x26 == 0`（总字数 0）⇒ `d8 = 0.0`，`fdiv` 得 `+inf`/`NaN`；`JSONEncoder` 对非有限浮点会抛 `EncodingError`（Foundation 行为）⇒ 该情形写不出合法 JSON。
- **裁定**：**本二进制内没有任何路径能写出 `"length":0`**。磁盘上出现 `length:0` 只能是外部内容制作端（或手工改 JSON）产生；而 decode 侧无过滤（316 §1.1.3 已证），所以「解出 `length == 0.0`」在解码侧是可达的，只是**本 app 自己不会写**。

### 1.7 上游：唯一调用者 `0x1000083b0` = `<dir>/publication-v1` 的「读-改-写」

- **调用点**：`rg 'bl\t0x10001f17c' full.asm` 只有 2 处，均在 `0x1000083b0` 内：`0x1000096fc`、`0x100009ef4`。
  `1000096e8 add x8,x19,#0x720`（返回缓冲）/ `1000096ec add x0,x19,#0x8d0`（&publication）/ `1000096f0 ldr x26,[x19,#0xa8]` → `1000096f4 mov x1,x26` / `1000096fc bl 0x10001f17c`。
- **`0x1000083b0`（0x2044 B）自身做的事**：

```
100008808  bl 0x100972434            ; URL.deletingLastPathComponent
10000880c  mov x0,#0x7570 ; movk #0x6c62,lsl16 ; movk #0x6369,lsl32 ; movk #0x7461,lsl48   ⇒ "publicat"
10000881c  mov x1,#0x6f69 ; movk #0x2d6e,lsl16 ; movk #0x3176,lsl32 ; movk #0xee00,lsl48   ⇒ "ion-v1" + 0xE0|14（计数 14）
10000883c  bl 0x1009723ec            ; URL.appendingPathComponent("publication-v1", isDirectory:true)
100008b14  bl 0x100972518            ; Data(contentsOf:)
100008c68  bl 0x100971de0            ; JSONDecoder.init()
100008c7c  adrp x0,0x100b1e000 ; add x0,x0,#0x6a8   ⇒ x0 = 0x100b1e6a8 = EbookPublication md
100008c94  bl 0x100971dd4            ; JSONDecoder.decode(EbookPublication.self, from:)
100008c9c  cbz x21, 0x100008cdc      ; 成功 → 继续；失败 → 0x100008ca0 swift_errorRelease … 0x100008cc0 b 0x1000090a0（错误出口，返回 nil）
100008cc4..100008e20                 ; 同函数内的格式名归类：'TXT'(0x100008de8) / 'EPUB'(0x100008df8) / 'MOBI'(0x100008e08) / 'PDF'(0x100008e58) / 'AZW3' 与 'AZW'(0x100008e1c / 0x100008ccc)
1000096fc  bl 0x10001f17c            ; ★ 重算 printSources（重建整份 publication）
100009898  add x1,x1,#0x6a8          ; 0x100b1e6a8（EbookPublication md，编码用）
1000098a8  bl 0x100971e1c            ; JSONEncoder.encode<T>(_:)
100008b?…  10000a0f4  bl 0x1009725fc ; Data.write(to:options:1)（原子写回）
```
- **`0x1000083b0` 的调用者**：`0x1000081c0`、`0x100008370`（都在 `0x1000080f8`/`0x100008358` 这两个同族函数里，另一处 `0x100029428` = witness thunk `0x100029408`）。
- 结论形态：**`printSources` 是「打开书时按需重算的缓存字段」**——落在 `publication-v1`（同目录 JSON）里；日常来源有两条：① 外部内容端写好，`JSONDecoder` 直接读；② 本 app 在满足 §1.3 条件时用 `0x10001f17c` 重算并写回。

### 1.8 消费者 `0x1000251e0` 语义复核（316 未还原的部分）

```
100025208  ldr x8, [x1, #0x88]          ; publication.printSources
10002520c  cbz x8, 0x10002541c          ; nil ⇒ 退出
100025210  ldr x22, [x8, #0x10]         ; count
100025218  mov x19, x0                  ; x0 = 带 section 的「阅读位置」结构（+0x0 = section）
10002521c  ldrb w9, [x0, #0x18]         ; 枚举 tag
100025220  cmp  w9, #0x1 ; ldr x9,[x19,#0x8] / ldr x9,[x19,#0x10]   ; 两 case 取不同偏移的 Double
100025234  mov x10,#0x7ff0000000000000  ; NaN 掩码；fcsel 链把 d8 钳进 [0,1] ⇒ d8 = 本章进度
100025274  mov w25, #0x50               ; stride 0x50
1000252a8  ldr x10, [sp, #0x78]         ; 元素+0x18 = section
1000252ac  ldr x11, [x19]               ; 入参+0x0 = 当前 section
1000252b0  cmp x10, x11 ; b.eq 0x1000252cc   ; ★ filter{ section == 当前 section }
1000252d4  bl 0x1000298f8               ; outlined copy（EPUBPrintSource）
1000252fc  bl 0x100197ee4               ; Array<EPUBPrintSource> 慢路径 append（316 §1.1.4）
100025374  bl 0x100018508               ; Array<EPUBPrintSource>.sort(by:)
1000253a8  ldur d9, [x11, #-0x58]       ; 取元素 start（+0x40）
1000253ac  fcmp d9, d8 ; b.hi 0x10002539c    ; 倒序找最后一个 start <= 进度
1000253e0  fsub d0, d8, d9 ; fdiv d0, d0, d10 ; (进度-start)/length（+0x48）
1000253ec  fcmp d0,#1 ; fcsel d1,d1,d0,gt ; fcmp d0,#0 ; fcsel d0,xzr,d1,ls  ; 钳位 [0,1]
```
⇒ `printSources` = **「同 section 内、按 `start` 升序的归一化区间表」**，`0x1000251e0` 用它把「本章进度」插值成「打印页进度」。

---

## 2. 更正

1. **【重大工具坑】`r304_ann.py` 跨 4KB 页范围会静默丢中间整页**（与 `r260_dump.py` 同族坑）。
   机理：`r304_ann.py` 只对 `LO` 与 `HI-1` 各取 6 位十六进制前缀（`PREFS`），而 6 位前缀 = 一个 **4KB 页块**。范围横跨 ≥3 个页块时，**中间页块整页丢失**。
   实测（本轮）：`python3 r304_ann.py 0x10001f17c 0x1000231c4` 只输出 **1041 行**，正确应为 **4113 行**（gap 实测 `0x10001fffc → 0x100023000`，漏 12292 字节 = 3 个页块）；而这 3 个页块里正好藏着 `0x100020004 bl 0x1001c2ed0`、`0x10002044c str x20,[x19,#0x548]`、`0x100021820..0x10002186c` 全部 6 条 jingye 模板串引用 —— **本轮答案差点被这个坑埋掉**。
   反例实测：`python3 r304_ann.py 0x10001f17c 0x100020100` 输出 **992 行**（范围本身只有 225 条），说明 `HI` 那个前缀是整页全收、不做数值过滤 ⇒ 该脚本输出**行数既可能少也可能多**，不能用「输出行数 ≈ (hi-lo)/4」自检。
   修法：本轮新写 **`r326_dump.py <lo> <hi>`**（按 `[lo,hi)` 覆盖的每个 4KB 页生成前缀、再按数值精确过滤，stderr 打印 `lines/expect`）。**建议：316 及以前凡是"跨页"用 r304_ann 得出的函数体结论都应复跑一遍**（本轮的 `0x10001f17c` 就是典型：只 dump 前 1041 行会误判"没有生成逻辑"）。
2. **补正 316 §1.1.4 的判据**：316 用「`bl 0x100197ee4` 只有 2 个调用点」推「不能据此断定无人生产」——现在可以给出确切原因：**生产者的 append 走的是内联快路径**（`0x1000219a8..0x1000219c4`，`swift_isUniquelyReferenced_nonNull_native` + 容量判断后 `str/madd` 直写），**容量不足时才跳 `0x100022a38`/`0x100022a18`**，而**这两处并不是 `0x100197ee4`**（是另一套 append 慢路径代码，未逐条读完，见 §3-2）。所以「thunk 调用点少」与「无人生产」之间没有任何蕴含关系，本轮实证了这一点。
3. **补正 316 §0 ④ / §1.4 的「键 0 走 encodeIfPresent<Int?>」表述之外的新增事实**：`EbookReadingState` 的字段槽本轮复核 = `0x00 / 0x10 / 0x58`（与 316 一致，无需改）。不改判，仅作交叉校验记录。

---

## 3. 未证实 / 待验证

1. **生成块里「量测」用什么 ObjC 类**：`0x10001f17c` 有 7 次 `objc_msgSend`、`String.write(to:atomically:encoding:)` 1 次、`URLResourceValues.fileSize` 1 次，明显是「写临时 HTML → 交给某 WebView 量测 → 读回」。但**具体类名未证**（`objc_opt_self` 的目标落在 dyld/ObjC 元数据，需在设备侧或 dyld shared cache 才能确认是 `WKWebView`）。已证事实只到「有 ObjC 调用 + 临时文件写入」。
2. **`0x100022a18` / `0x100022a38` 的慢路径 append 是什么**：本轮只确认 `0x1000219b8 b.hs 0x100022a38` 与 `0x1000219fc tbz w0,#0x0,0x100022a18` 两个出口地址，**未逐条读完这两块**（它们不是 `0x100197ee4`，也不是 `0x100198d94`）。要闭合「容量不足时走谁」需再读 `0x100022a18..0x100022c00`。
3. **`0x10001f17c` 的 0x78 步长数组是什么**：`1000204d4 ldr x25,[x19,#0x1b0]` / `100020500 mov w8,#0x78` / `100020504 madd x8,x23,x8,x27` 表明同函数里还遍历一个 **stride 0x78** 的数组（不是 `EPUBPrintSource` 的 0x50，也不是 `EbookSection`——`EbookSection` 的布局本轮未查）。这是「打印页 → section 归属」的中间表，命名与字段未证。
4. **`0x1000083b0` 的入参语义**：已证它对 `x0`（一个 URL）做 `deletingLastPathComponent().appendingPathComponent("publication-v1", true)`，但 `x0` 到底是「书的目录 URL 下的某个文件」还是别的，未追到最外层调用者（`0x1000080f8`/`0x100008358`）的参数传递链。
5. **316 §3-②③④⑤ 四条原封不动**（本轮没动）：语言枚举写入点、跳表 0x25..0xff 非零槽、`Foundation.UUID/Date` VWT。

---

## 4. 脚本与复算（前缀 `r326_`，`/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r326_scan.py` | 单遍扫 full.asm：`bl 0x100026748`（EbookPublication 访问器）站点、adrp 折叠到 md `0x100b1e6a8` 的站点、所有 `str/strb/stp … #0x88]` 站点，按 r176_fstarts 归宿主函数 |
| `r326_xrefr.py <lo> <hi> …` | ★ 区间式 xref（adrp+add / adrp+ldr 折叠结果落在 `[lo,hi)`）：定位 jingye 模板串引用者 = `0x10001f17c` |
| `r326_dump.py <lo> <hi>` | ★ 修 `r304_ann.py` 跨页丢页坑的区间 dump（按每个 4KB 页生成前缀 + 数值过滤，stderr 打 `lines/expect`） |
| `r326_scan_13090.txt` | `r326_scan.py` 输出（md 折叠 13 站点 / 0x88 存储 3343 站点） |
| `r326_83b0.txt` | `0x1000083b0` 全量（1040 行，单页块内，未受丢页坑影响） |
| `r326_1f17c_full.txt` | `0x10001f17c..0x1000231c4` 全量 **4113 行**（用 r326_dump.py） |

复算：

```
cd /tmp/txtr
# ① 字段槽
python3 - <<'EOF'
import struct
B=0x100000000; f=open('Payload/txt-reader.app/txt-reader','rb')
def rb(a,n): f.seek(a-B); return f.read(n)
for i in range(12):
    print(i, hex(struct.unpack_from('<I', rb(0x100b1e6a8+0x10+4*i,4),0)[0]))
EOF
# ② 模板串 → 函数
python3 r326_xrefr.py 0x1009aa290 0x1009aa3c0        # 7 条命中全在 fn=10001f17c
# ③ 生产者全量（务必用 r326_dump，不要用 r304_ann）
python3 r326_dump.py 0x10001f17c 0x1000231c4 > r326_1f17c_full.txt
rg -n 'mov\tw8, #0x50|madd\tx8, x(26|22), x8, x3|#0x88\]|#0xe0\]' r326_1f17c_full.txt
rg -n '0x10001f17c' r326_83b0.txt      # 两个调用点 0x1000096fc / 0x100009ef4
# ④ 调用者
rg -N '\bbl\t0x1000083b0\b' full.asm   # 1000081c0 / 100008370 / 100029428
rg -N '\bbl\t0x10001f17c\b' full.asm   # 1000096fc / 100009ef4
```
