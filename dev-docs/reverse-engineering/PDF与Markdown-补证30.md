# PDF 与 Markdown 补证 30（第 307 轮）

> 轮次：307。承接 `PDF与Markdown-补证29.md`（第 289 轮）§3「未证实」6 条，逐条攻。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；推断标「推断」并写依据；矛盾入 §2；未证实入 §3。函数边界一律取 `r176_fstarts.json`。
> 成稿：闭合 **4** 条、半闭合 **2** 条、更正 **3** 条、未证实 **4** 条。

---

## 0. 结论速览

| 289 §3 条目 | 本轮结论 | 强度 |
|---|---|---|
| ① `EPUBPrintSource.length == 0` 除零保护 | **函数内无任何守卫**（确证）；后果已逐指令算出：`pos > start` ⇒ `(Double(orig)+1)/count`，`pos == start` ⇒ **NaN**（`fcsel` 链已核）；**上游 JSON 解码是否放行 length==0 仍未证** | 半闭合 |
| ② `hit.isEmpty` / 兜底 element[0] | **闭合**：整段就是 `sorted.last(where: { $0.start <= pos }) ?? sorted.first`。无匹配 ⇒ 回落 element[0]；count==0 才 nil。两条路径共用同一算式尾（`0x1000253d0`），且 `0x1000253c0 cbz x8` 正是 `Optional.first == nil` 的判空 ⇒ 非优化副作用 | 闭合 |
| ③ `0x10018a4b0` / `0x10019b728` 语义 | **闭合**：前者 = `UInt8 → 语言代码串`（跳表 256 槽、35 个 case 块 + `raw 0 → "system"`）；后者 = `String → UInt8`（`Foundation.Locale.Language` 解析，`.languageCode.identifier` 比对表，**默认 0x24 = 未识别哨兵**）；`0x10018aafc` = 语言选择器（详见 §1.4） | 闭合 |
| ④ `EbookBookmark` 4 字段偏移 | **半闭合**：已取到 `swift_initStructMetadata` 站点的 4 个字段 TypeLayout（2 个常量直读 + 2 个 Foundation 类型 VWT 尾在 dyld cache），按 Swift `performBasicLayout` 推出 `[0, 0x10, 0x58, 0x68]`、size=stride=0x70；运行期实值不可读（见 §3） | 半闭合 |
| ⑤ `Optional<EbookPublication>` nil 位型 | **闭合**：`tag = min_u64(*(u64*)(p+8), 0xFFFFFFFF)+1`；nil ⟺ tag≠0，**规范 nil = `*(u64*)(p+8) == 0`**；store 见证对 tag==1 正是 `str (tag-1)=0 → [x0,#8]`。**不是「富余位全 1」** | 闭合 |
| ⑥ `0x100018508` 错误通道 x21 | **闭合**：`x21` = Swift arm64 **swifterror** 寄存器。调用方 `mov x21,#0` 清错、被调方 3 处 `mov x19,x21 / mov x21,x19` 透传、返回后 `cbnz x21` 判错 | 闭合 |

附带新证（不属 6 条但同一批数据里读出）：`EPUBPrintSource` md `0x100b1edc8` 的 FOV `[0,0x10,0x18,0x20,0x28,0x30,0x40,0x48]`；`EbookPublication` md `0x100b1e6a8` 的 FOV `[0,0x10,0x20,0x28,0x29,0x30,0x40,0x50,0x58,0x68,0x78,0x88]`；`EbookReadingState` md `0x100b1f2c0` 的 FOV `[0,0x10,0x58]`（三者把 §1.1/§1.2 里出现的 `+0x88 / +0x40 / +0x48 / +0x10 / +0x58` 全部钉死）；**`FieldOffsetVectorOffset` 的基准 = md+8**（= `md + 8 + 4*FOVOffset`），本轮两个描述符（值都是 2）实测 FOV 都在 `md+0x10`，可解释 289 记的「md+0x10+4*i」公式。

---

## 1. 闭合 / 半闭合项

### 1.1 【闭合 289 §3-⑥】`0x100018508` 的 x21 = Swift swifterror 寄存器

**结论**：`0x100025374 bl 0x100018508` 之后 `0x100025378 cbnz x21` 读的不是「被调方随手写坏的 callee-saved 寄存器」，而是 Swift 在 arm64 上约定的 **swifterror 寄存器 x21**（错误通道）。依据分两层：

**(a) 调用方（0x1000251e0 内，`/tmp/txtr/r304_ann.py 0x1000252d0 0x100025468`）**

```
100025368  bl        0x100977048        ; swift_retain   (对排好序的临时数组)
10002536c  add       x0, sp, #0x60      ; &Array（by-value 传参）
100025370  mov       x21, #0x0          ; ★ 清 swifterror = "尚无错误"
100025374  bl        0x100018508        ; sort(by:)
100025378  cbnz      x21, 0x100025454   ; ★ 非 0 ⇒ 抛过异常
10002537c  mov       x0, x20
100025380  bl        0x100977030        ; swift_release
...
100025454  mov       x0, x21            ; 错误对象
100025458  bl        0x100976e14        ; swift_errorRelease
10002545c  ldr       x0, [sp, #0x60]
100025460  bl        0x100977030        ; swift_release
100025464  brk       #0x1              ; 进入不可达陷阱（该闭包本不该抛）
```

**(b) 被调方（0x100018508，size 0x17c，`/tmp/txtr/r307_18508.txt`，94 条）——「透传」形态**

```
100018520  mov       x19, x21          ; ★ 入口：把外来 swifterror 存进 x19
...
10001864c  mov       x21, x19          ; ★ 调用前：装回 x21
100018650  bl        0x1000197bc        ; _stableSort / merge 递归体（size 0x43c）
100018654  mov       x19, x21          ; ★ 返回后：把内层写的错误接回 x19
...
100018668  mov       x21, x19          ; ★ 出口：写回 x21 交给调用方
10001866c  ldp       x29, x30, [sp, #0xa0]
```

内层 `0x1000197bc` 同样以 `1000197dc mov x19, x21` 起手（`r304_ann.py 0x1000197bc 0x100019840` 实读）。**「入口存 x19 / 出口写回 x21」正是 swifterror 参数透传的标准形态**：错误既不进 x0 也不进 x1。

**(c) 与 289 的差别**：289 说「这与 Swift 常规『throw 用 x0』不同」——**更正**：Swift 在 arm64 上抛错用的是专用 swifterror 寄存器 x21（不是 x0）；本二进制内另有独立互证（296 轮已记录 `0x1001f2f40 = (UIImage) -> (String, swifterror x21)`）。因此 `0x100018508` 的「错误通道」并非异常形态，而是标准 ABI。

---

### 1.2 【闭合 289 §3-②】`0x1000251e0` 的「找不到匹配」语义 = `?? hit.first`

**结论**：该函数尾部（`0x100025384..0x1000253d8`）逐指令复原为

```swift
let sorted = hit.sorted { $0.member < $1.member }        // 0x100025368..0x100025374
guard let el = sorted.last(where: { $0.start <= pos }) ?? sorted.first else { return nil }  // 0x100025384..0x1000253cc
// 共用算式尾 0x1000253d0：d10 = el.length，d11 = el.originalSection
```

**依据（倒扫 + 回落 + 判空 三段）**

```
100025384  ldr       x0, [sp, #0x60]     ; sorted 数组缓冲
100025388  ldr       x8, [x0, #0x10]     ; count
10002538c  mov       w9, #0x50           ; 元素 stride（= EPUBPrintSource stride 0x50）
100025390  madd      x9, x8, x9, x0      ; x9 = buf + count*0x50
100025394  add       x11, x9, #0x68      ; x11 = &(one-past-end).start + 0x50 的偏置形态
100025398  add       x10, x8, #0x1       ; 计数器 = count+1
10002539c  subs      x10, x10, #0x1      ; ★ 倒扫循环头：递减
1000253a0  b.eq      0x1000253c0         ; ★ 扫完 count 个都没命中 ⇒ 回落分支
1000253a4  sub       x9, x11, #0x50
1000253a8  ldur      d9, [x11, #-0x58]   ; d9 = sorted[i].start（i 从 count-1 往下）
1000253ac  fcmp      d9, d8              ;   vs pos（d8）
1000253b0  mov       x11, x9
1000253b4  b.hi      0x10002539c         ; start > pos ⇒ 继续往前扫（= last(where:)）
1000253b8  sub       x8, x9, #0x38       ; 命中：x8 = &el.originalSection
1000253bc  b         0x1000253d0
1000253c0  cbz       x8, 0x100025418     ; ★ count==0 ⇒ return nil（w1=1）
1000253c4  add       x8, x0, #0x30       ; ★ 回落 element[0].originalSection（buf+0x20+0x10）
1000253c8  ldr       d9, [x0, #0x60]     ; ★ element[0].start（buf+0x20+0x40）
1000253cc  add       x9, x0, #0x68       ; ★ element[0].length（buf+0x20+0x48）
1000253d0  ldr       d10, [x9]           ; 共用算式尾
1000253d4  ldr       d11, [x8]
```

**为什么判「源码本意、非优化副作用」**

1. 循环次数**恰好 = count**（`x10 = count+1`，先 `subs` 再判 `b.eq`），即标准 `last(where:)` 的倒扫；`b.hi`（`start > pos` 继续）等价 `start <= pos` 命中。
2. 回落分支与命中共用**同一个算式尾**（`0x1000253d0` 之后），说明两条路径产出同一类型的元素 —— 与 `?? first` 的语义吻合（`last(where:)` 返回 `Element?`，`??` 提供 `first`）。
3. `0x1000253c0 cbz x8` 只在 `count == 0` 时跳走：这正是 `Optional<Element>.first == nil`（空数组）的那一次判空，`returns nil`（`0x10002541c mov x0,#0; 0x100025420 mov w1,#1`）。若是优化器凭空造的「取第 0 个」，没必要再判 count==0。
4. `start` 阈值单调（已按 `.member` 排序只保证 member 单调，不保证 start 单调，所以这里是线性倒扫而非二分 —— 代码确实都是线性扫，无 `cmp`-based 二分骨架）⇒ 语义上是「取最后一个 start<=pos 的元素」。

**语义后果（可直接实现）**：`pos < sorted[0].start` 时**不返回 nil**，而是用 `sorted[0]` 计算进度（进度被夹到 `sorted[0]` 那一段的起点）；只有数组为空才返回 nil。这与 289 §3-② 的「两种语义不同」一致，现给出裁定：**是 `?? first` 的源码构造，不是不可达分支**。

---

### 1.3 【闭合 289 §3-⑤】`Optional<EbookPublication>` 的 nil 位型 = `*(u64*)(p+0x08) == 0`

**证据链三步**（VWT = `0x100b1e640`，md = `0x100b1e6a8`，SIZE=STRIDE=0x90，flags `0x02030007`，extraInhabitants `0x7fffffff`）：

**(a) `getEnumTagSinglePayload` 见证 = `0x10002669c`（0x48 B，VWT+0x30）**

```
10002669c  cbz       w1, 0x1000266bc        ; w1(numExtraInhabitants)==0 ⇒ 恒 return 0（无富余位路径）
1000266a0  tbnz      w1, #0x1f, 0x1000266c8 ; w1 带 bit31 ⇒ 走「额外 tag 字节」路径（读 +0x90）
1000266a4  ldr       x8, [x0, #0x8]         ; ★ 读 payload+0x08（= title._object）
1000266a8  mov       w9, #-0x1              ; 0xFFFFFFFF
1000266ac  cmp       x8, x9
1000266b0  csel      x8, x8, x9, lo         ; x8 = min_u64(x8, 0xFFFFFFFF)
1000266b4  add       w0, w8, #0x1           ; ★ tag = min(...) + 1（w0 截 32 位）
1000266bc  mov       w8, #-0x1
1000266c0  add       w0, w8, #0x1           ; return 0
1000266c8  ldrb      w8, [x0, #0x90]        ; 通用分支：读 size 处的 tag 字节（本例用不到）
```

⇒ `tag == 0`（= payload 分支，非 nil）⟺ `*(u64*)(p+8) >= 0xFFFFFFFF`；`tag == 1` ⟺ `*(u64*)(p+8) == 0`。
`0x100029538`（0x18 B）就是 (a) 主干的**特化克隆**（斜体 4 条指令逐条同形）：

```
100029538  ldr       x8, [x0, #0x8]
10002953c  mov       w9, #-0x1
100029540  cmp       x8, x9
100029544  csel      x8, x8, x9, lo
100029548  add       w0, w8, #0x1
```

**(b) `storeEnumTagSinglePayload` 见证 = `0x1000266e4`（0x64 B，VWT+0x38）**

```
1000266e4  tbnz      w1, #0x1f, 0x1000266f4   ; tag 带 bit31 ⇒ 走整块清零路径
1000266e8  tbnz      w2, #0x1f, 0x100026734   ; numExtraInhabitants 带 bit31 ⇒ strb wzr,[x0,#0x90]
1000266ec  cbnz      w1, 0x10002673c          ; ★ tag != 0 ⇒ 写富余位
1000266f4  and       w8, w1, #0x7fffffff
1000266f8  str       xzr, [x0, #0x88]         ; 清零 0x00..0x90
1000266fc  movi.16b  v0, #0x0
100026700..10002671c  stur q0,[x0,#0x78..#0x8]
100026720  str       x8, [x0]                 ; 把 tag 写进 payload 首字（另一路径）
...
10002673c  sub       w8, w1, #0x1             ; ★ tag-1
100026740  str       x8, [x0, #0x8]           ; ★ tag==1 ⇒ 写 0 到 +0x08
```

⇒ **规范 nil 写入 = `*(u64*)(p+8) = 0`**（只动这一个字，不碰其它字段）。

**(c) 为什么 `_object == 0` 是「合法空位」而不是「空串的值」**：String 的 `_object` 对值类型永不落 0 —— 小串（≤15 字节）把 `0xE0|len` 判别半字节放在最高字节（289 §2-6 已证：`"system"=0xE600000000000000`、`"en"=0xE200000000000000`、`"zh-Hans"=0xE700000000000000`；**空小串 = 0xE000000000000000 而非 0**），大串是非空堆指针。所以 `0` 只可能是「Optional 借用的富余值」。extraInhabitants `0x7fffffff`（2³¹−1）与此一致。

**裁定**：nil 的位型是 **`+0x08` 处 8 字节全 0**（等价 `title._object == null`），不是「富余位全 1 的模式」。289 §3-⑤ 的疑问闭合。

**附带更正 289 §1.5 的表述**：该见证**确实含**「读 size 处 tag 字节」的分支（`0x1000266c8 ldrb w8,[x0,#0x90]`），只是只对 `numExtraInhabitants` bit31 置位的调用生效；`Optional<EbookPublication>` 走的是富余位路径，故「Optional 与 payload 同尺寸 0x90、不靠 tag 字节」的结论仍成立（SIZE=STRIDE=0x90，与 `0x10020fb30 add x1,x19,#0xa0` / `0x10020fb3c ldr x8,[x19,#0xc0]` 的 `+0x20=sections` 自洽）。

---

### 1.4 【闭合 289 §3-③】`0x10018a4b0` = UInt8→语言代码串；`0x10019b728` = String→UInt8（默认 0x24）

#### (a) `0x10018a4b0`（0x1f4 B）：跳表派发的「枚举 rawValue → 语言代码」

```
10018a4b0  mov       x8, x0
10018a4b4  mov       x1, #-0x1a00000000000000   ; x1 = 0xE600000000000000（smol len=6）
10018a4b8  mov       x0, #0x7973
10018a4bc  movk      x0, #0x7473, lsl #16
10018a4c0  movk      x0, #0x6d65, lsl #32       ; x0 = "system"（6 字节内联）
10018a4c4  and       x8, x8, #0xff              ; ★ 取入参低字节
10018a4c8  adrp      x9, 0x10097f000
10018a4cc  add       x9, x9, #0xbb0             ; 跳表 @ 0x10097fbb0（256 字节，一字节一项）
10018a4d0  adr       x10, 0x10018a4e0           ; 跳表基址（ADR 自解 = 0x10018a4e0）
10018a4d4  ldrb      w11, [x9, x8]
10018a4d8  add       x10, x10, x11, lsl #2      ; target = base + 4*entry
10018a4dc  br        x10
```

- 每个 case 块 = `mov x1,#0xE0|len` + `mov/movk x0`（内联字符）+ `ret`（`ret` 行被 full.asm 漏掉，原始字 `0xd65f03c0`：`0x10018a4f4/500/50c/.../6a0` 共 **35 个 ret**）。例：`10018a4e0 mov x1,#-0x19…`(=0xE7…) + `0x687a/0x482d/0x6e61/0x73` = **"zh-Hans"**；`10018a588`+`10018a58c mov w0,#0x6e65` = **"en"**；`10018a5a0..` = **"zh-Hant"**。
- **raw 0 = "system"**：跳表 `table[0] = 8` ⇒ target = `0x10018a500`，而 `0x10018a500` 是一条**裸 `ret`**，于是直接返回入口预置的 `x0/x1` = "system"。这是「`case .system: return "system"`」被 LLVM 用「指向 ret」实现的形态。
- 跳表一致性抽查（`/tmp/txtr/r307_langtbl.py` 解 256 槽）：`table[1]=0` → 0x10018a4e0 = "zh-Hans"；`table[2]=42` → 0x10018a588 = "en"；`table[3]=48` → 0x10018a5a0 = "zh-Hant"；`table[4]=27` → 0x10018a54c+550 = "es"；与 (b) 的逆向表 raw 值互相对上（raw 1/2/3/4 ↔ zh-Hans / en / zh-Hant / es）。
- 121 个槽值为 0（指向 0x10018a4e0 = "zh-Hans"），是**未使用槽**（该枚举的有效 raw 只有 0..0x24 附近的一段，逐值已被表里非零槽覆盖）；对合法 raw 不产生影响，但 `raw 0x24` 落在这个「未使用填充」区（⇒ 映射结果 = "zh-Hans"，属 don't-care，见下）。

#### (b) `0x10019b728`（0x10e8 B，1081 条，落盘 `/tmp/txtr/r307_19b728.txt`）：String → 枚举 rawValue，默认 0x24

```
10019b744  sub       sp, sp, #0x40
10019b750..10019b76c  adrp/add x0=0x100b72b78, x1=0x10097fe20 → bl 0x1000260c8   ; 取类型元数据
10019b764  ldur      x8, [x0, #-0x8]
10019b768  ldr       x9, [x8, #0x40]                                              ; VWT.Size（动态栈分配）
10019b7d4  bl        0x100972920  ; $s10Foundation6LocaleV8LanguageVMa            ; ★ Foundation.Locale.Language
...
10019b940  bl        0x100972854  ; $s10Foundation6LocaleV12LanguageCodeV10identifierSSvg ; .languageCode.identifier
10019b95c  mov       w8, #0x687a            ; "zh"
10019b960  cmp       x23, x8                 ; 比内联字符
10019b968  mov       x8, #-0x1e00000000000000  ; 0xE200000000000000（len 2）
10019b96c  cmp       x20, x8
10019b984  ... bl 0x100975ea8             ; __stringCompareWithSmolCheck（大串路径）
10019ba78  mov       w26, #0x6148 ; movk w26,#0x736e, lsl #16  ; "Hans"（4 字节）
10019b9c4  bl        0x100972914  ; Locale.Language.script → 判 .script == "Hans" / "Hant"
10019b92c  mov       w0, #0x24             ; ★★ 全部不命中时的默认返回 = 0x24
10019b930  b         0x10019bcf4           ; 汇合出口
```

命中即 `mov w0,#raw; b 0x10019bcf4`，逐个可读（`rg 'mov\s+w0, #0x' r307_19b728.txt`）：
`"Hans"→1`(0x10019baf0)、`"en"→2`(0x10019bc2c)、`"Hant"→3`(0x10019bcf0)、`"es"→4`(0x10019bca8)、`"pt"→5`(0x10019bd60)、`"hi"→6`(0x10019bdb4)、`"id"→7`(0x10019be20)、`"ja"→8`(0x10019bea4)、`"ko"→9`(0x10019bef8)、`"fr"→0xa`(0x10019bf4c)、`"de"→0xb`(0x10019bfa0)、`"ru"→0xc`(0x10019bff4)、`"vi"→0xd`(0x10019c048)、`"th"→0xe`(0x10019c09c)、`"it"→0xf`(0x10019c0f0)、`"nl"→0x10`(0x10019c144)、`"sv"→0x11`(0x10019c198)、`"da"→0x12`(0x10019c1ec)、`"nb"→…`(0x10019c20c 起继续)…

⇒ **`0x24` = 该映射函数的默认返回值 = 「语言不在支持表内 / 无法识别」哨兵**（不是 ASCII '$' 的语义，纯 rawValue 数值 36）。

#### (c) `0x10018aafc`（0x1e0 B）全解 = 「决定要显示的语言代码」

```
10018ab18  mov       x19, x0              ; arg0 = Array<String> 缓冲（count@+0x10，元素@+0x20，stride 0x10）
10018ab1c..24  x20 = "system"（0x6d65_7473_7973）
10018ab28  mov       x0, x1
10018ab2c  bl        0x10018a4b0          ; (a) 用「设置里的 raw 字节」查代码
10018ab30/34  cmp x0,"system" ; b.ne
10018ab38/3c  cmp x1,0xE6… ; b.ne
10018ab44  bl        swift_bridgeObjectRelease      ; == "system" ⇒ 走候选列表
10018ab50..64  bl    0x100975ea8          ; 否则与 "system" 再比一次（大串路径）
10018ab7c  tbz       w20, #0x0, 0x10018acb8   ; ★ 不相等 ⇒ 直接返回 (a) 的结果
10018ab80  mov       x28, #0x0            ; i = 0
10018ab84  ldr       x25, [x19, #0x10]    ; count
10018ab88  add       x26, x19, #0x28      ; 元素 buffer+0x20 → 用 [-0x8] 前偏 8 读 String 两字
10018ab8c  ldr       x19, __swiftEmptyArrayStorage   ; 结果 [UInt8]
10018ab9c  （循环头）x20 = x26 + (x28<<4)
10018aba0  cmp x25, x28 ; b.eq 0x10018ac88   ; 扫完
10018aba8  cmp x28, x25 ; b.hs brk          ; 越界检查
10018abb8  ldp       x23, x24, [x20, #-0x8] ; 取 candidates[i]（(countAndFlags, object)）
10018abc0  bl        swift_bridgeObjectRetain
10018abcc  bl        0x10019b728          ; (b) String → raw 字节
10018abd4  and       w21, w0, #0xff
10018abd8  bl        swift_bridgeObjectRelease
10018abe8  cmp       w21, #0x24
10018abec  b.eq      0x10018aba0          ; ★★ ==0x24（未识别）⇒ 跳过，不收集
10018abf0..10018ac14  （唯一引用性检查后）strb w23, [x8, #0x20]   ; 收集该字节
10018ac88  ldr       x8, [x19, #0x10] ; cbz → 0x10018aca8
10018ac90  ldrb      w20, [x19, #0x20]    ; ★ 取收集结果的第一个字节
10018ac9c  bl        0x10018a4b0          ; (a) 字节 → 代码串
10018aca8  bl        swift_bridgeObjectRelease
10018acb0  mov       x1, #-0x1e00000000000000
10018acb4  mov       w0, #0x6e65          ; ★ 收集为空 ⇒ 返回 "en"
10018acb8  （出口 / 直接返回 (a)）
```

**功能伪代码（可直接实现）**

```swift
/// arg0: 候选语言串列表（来自文档/系统的语言标签数组）；arg1: 用户设置的语言枚举 raw 字节
func resolveLanguageCode(_ candidates: [String], _ setting: UInt8) -> String {
  let c = languageCode(setting)          // 0x10018a4b0：raw→代码串；raw 0 → "system"
  if c != "system" { return c }          // 0x10018ab30/0x10018ab7c
  var picked: [UInt8] = []
  for s in candidates {
    let b = languageRawValue(s)           // 0x10019b728：Locale.Language 解析 + 比对表；默认 0x24
    if b == 0x24 { continue }             // 0x10018abe8（未识别 ⇒ 跳过）
    picked.append(b)
  }
  guard let first = picked.first else { return "en" }   // 0x10018ac88/0x10018acb0
  return languageCode(first)
}
```

⇒ 289 §3-③ 的两个疑问一次闭合：**"system" = 「跟随系统/未指定」的枚举 rawValue 0 的代码串**；**0x24 = 「语言未识别」哨兵，扫描候选时被丢弃**。19 处 `bl 0x10018a4b0`（其中 2 处在本族内）+ 8+ 处 `bl 0x10018aafc`（0x1001187d8 / 0x10018b980 / 0x10019c908 / 0x10019cdb8 / 0x100255328 / 0x100304328 / 0x100306adc / 0x1003139b4 …）说明这是全局的「语言代码解析」公用件。

---

### 1.5 【半闭合 289 §3-①】`EPUBPrintSource.length == 0`：函数内无守卫（确证），后果已逐指令定死

**结论 A（事实）**：`0x1000251e0` 全函数（0x288 B，161 条，落盘 `/tmp/txtr/r307_251e0.txt`）对 `d10 = el.length` **没有任何 `fcmp`/`cbz` 守卫**。全函数 `fcmp` 只有 5 处：`0x100025250` / `0x100025258`（`chapterFraction` 归一化的钳位段）、`0x1000253ac`（倒扫 `start > pos`）、`0x1000253ec`（`fdiv` 后 `min 1`）、`0x1000253f4`（`max 0`）。`d10` 只被 `0x1000253d0 ldr d10,[x9]` 装载后直接进 `0x1000253e4 fdiv`，中间无任何判零。

**结论 B（后果，逐指令算死）**

```
1000253d0  ldr       d10, [x9]            ; el.length
1000253d4  ldr       d11, [x8]            ; el.originalSection（Int，稍后 scvtf）
1000253dc  mov       w1, #0x0             ; 返回「非 nil」
1000253e0  fsub      d0, d8, d9           ; numerator = pos - el.start
1000253e4  fdiv      d0, d0, d10          ; ★ 唯一的除
1000253e8  fmov      d1, #1.0
1000253ec  fcmp      d0, d1
1000253f0  fcsel     d1, d1, d0, gt       ; gt ⇒ 1.0，否则 d0
1000253f4  fcmp      d0, #0.0
1000253f8  fmov      d0, xzr              ; (先 fcmp 再 fmov：比较的是旧 d0)
1000253fc  fcsel     d0, d0, d1, ls       ; ls ⇒ 0.0，否则 d1
100025400  scvtf     d1, d11              ; Double(originalSection)（有符号）
100025404  fadd      d0, d0, d1
100025408  ucvtf     d1, x22              ; Double(printSources.count)（无符号）
10002540c  fdiv      d0, d0, d1
100025410  fmov      x0, d0
100025414  b         0x100025424          ; 返回 (x0 = Double 位型, w1 = 0)
```

- `pos > start`、`length == 0` ⇒ `d0 = +Inf`；`fcmp +Inf,1.0` 给 `N=0,Z=0,C=1,V=0` ⇒ `gt`（`Z==0 && N==V`）成立 ⇒ `d1 = 1.0`；`fcmp +Inf,0.0` 给 `C=1` ⇒ `ls`（`C==0||Z==1`）为假 ⇒ 取 `1.0` ⇒ **返回 `(Double(originalSection) + 1.0) / Double(count)`**（等于把该段视为读完）。
- `pos == start` 且 `length == 0` ⇒ `0.0/0.0 = NaN`；`fcmp NaN,1.0` 给 `C=1,V=1` ⇒ `gt` 假 ⇒ `d1 = NaN`；`fcmp NaN,0.0` 给 `C=1` ⇒ `ls` 假 ⇒ `d0 = NaN` ⇒ **返回 NaN（w1=0，即「非 nil 的 NaN」）**。
- `-Inf` 只在回落分支（取 `element[0]`）且 `length == 0` 且 `pos < start` 时出现：`fcmp -Inf,1.0` 的 `gt` 假、`fcmp -Inf,0.0` 的 `ls` 真 ⇒ 钳到 `0.0` ⇒ 返回 `Double(originalSection)/count`。这是 `ls` 分支唯一的实际用途；正常「命中」分支因 `start <= pos` 恒有分子 ≥ 0。

**结论 C（未做，见 §3-1）**：`length == 0` 是否**可达**取决于 `printSources` 的写入方（JSON 解码 `EbookPublication.printSources`）是否校验；本轮未定位到该校验，保留为未证实。

---

### 1.6 【半闭合 289 §3-④】`EbookBookmark` 的 4 个字段偏移

**已取到的事实**

1. 描述符 `0x1009d7830`（struct，flags `0x00010051`）：`+0x08` → `0x10097aa48` "EbookBookmark"、`+0x0c` → `0x10002aac4`（metadata accessor）、`+0x10` → Fields `0x100aa25c0`（4 条：`id`/`location`/`label`/`createdAt`，类型串依次为 UUID / EbookLocation / String / Date）、`+0x14` NumFields=4、`+0x18` FOVOffset=2。
2. 因 flags `0x00010051`（TypeContextDescriptorFlags bit16 = MetadataInitialization = 1 = Singleton），描述符尾部初始化记录：`+0x1c` → `0x100b6d8d8`（缓存槽）、`+0x20` → `0x100b6d8f8`（**md 模板**，word0=`0x200` Struct kind，FOV 目前全 0）、`+0x24` → `0x10002b3f8`（**初始化函数**）。
3. 初始化函数 `0x10002b3f8` 即 `swift_initStructMetadata` 站点，**4 个字段的 TypeLayout 已全部定位**：

```
10002b40c  mov       w0, #0x13f ; bl 0x100972824  ; Foundation.UUID 元数据（import，dyld）
10002b41c  ldur      x8, [x0, #-0x8]              ; UUID 的 VWT
10002b428  add       x8, x8, #0x40                ; → VWT+0x40 = TypeLayout{size,stride,flags,extra}
10002b42c  stp       x8, x9, [sp]                 ; fieldTypes[0] = UUID VWT+0x40
10002b438  str       x8, [sp, #0x10]              ; fieldTypes[2] = TypeLayout 常量 0x10097aa70（String）
10002b43c  mov       w0, #0x13f ; bl 0x1009727c4  ; Foundation.Date 元数据（import，dyld）
10002b450  add       x8, x8, #0x40
10002b454  str       x8, [sp, #0x18]              ; fieldTypes[3] = Date VWT+0x40
10002b458  mov       x3, sp
10002b45c  add       x4, x19, #0x10               ; ★ fieldOffsets 目标 = md + 0x10
10002b460  mov       x0, x19                      ; md
10002b464  mov       w1, #0x100                   ; StructLayoutFlags
10002b468  mov       w2, #0x4                     ; numFields
10002b46c  bl        0x100976fb8                  ; swift_initStructMetadata
```

4. 两个**可直接读**的 TypeLayout 常量（布局 `u64 size / u64 stride / u32 flags / u32 extra`，已用 EbookLocation 的 VWT 交叉验证同构）：
   - `0x10097aa58`（field1 = `EbookLocation`）：`{0x41, 0x48, 0x02030007, 0x7ffffffe}` —— 与 `EbookLocation` VWT `0x100b1e790` 的 `+0x40..+0x54` 逐字相同 ✓
   - `0x10097aa70`（field2 = `label: String`）：`{0x10, 0x10, 0x00010007, 0x7fffffff}`
5. 同一 struct 的 `destroy` 见证 `0x10002aea8` 证明字段序与「按 FOV 索引取偏移」形态：

```
10002aed8  ldrsw     x8, [x19, #0x14]   ; md+0x14 = FOV[1] → location 偏移
10002aedc  add       x8, x20, x8
10002aee0  ldr       x0, [x8, #0x28]    ; location+0x28 = EbookLocation 的 String 字段 → release
10002aee8  ldrsw     x8, [x19, #0x18]   ; md+0x18 = FOV[2] → label 偏移
10002aeec  add       x8, x20, x8
10002aef0  ldr       x0, [x8, #0x8]     ; label._object → release
10002aef8  ldrsw     x19, [x19, #0x1c]  ; md+0x1c = FOV[3] → createdAt 偏移
10002af10  add       x0, x20, x19
10002af1c  br        x2                 ; Date.destroy
```

（`0x10002aebc..0x10002aed4` 先调 `UUID.destroy`（VWT+0x08），`0x10002aefc..0x10002af1c` 调 `Date.destroy` ⇒ **字段 0 = UUID、字段 3 = Date**，与 FieldDescriptor 名字序 id/location/label/createdAt 一一对应。）

**按 Swift `performBasicLayout`（非 resilient struct，字段按声明序、各自对齐上取整）推导**：

| # | 字段 | 类型 | size / align | 偏移 |
|---|---|---|---|---|
| 0 | `id` | `Foundation.UUID` | 16 / ≤16（值类型 uuid_t 16 字节） | **0x00** |
| 1 | `location` | `EbookLocation` | 0x41 / 8（TypeLayout `0x41`、stride `0x48`、flags align=7） | **0x10** |
| 2 | `label` | `String` | 0x10 / 8 | align_up(0x10+0x41)=**0x58** |
| 3 | `createdAt` | `Foundation.Date` | 8 / 8 | 0x58+0x10=**0x68** |

⇒ **FOV = `[0x00, 0x10, 0x58, 0x68]`，size = stride = 0x70**。
注：offset 1 与 UUID 的**对齐**无关（UUID size 固定 16 ⇒ 下一字段起点 ≥ 0x10，且 0x10 已是 8 的倍数），故 0 / 0x10 / 0x58 三个值只依赖「UUID 16 字节 + EbookLocation 0x41」；**只有 offset 3（0x68）与总尺寸 0x70 依赖 Date = 8 字节**（该 VWT 在 dyld shared cache 内，本镜像读不到 ⇒ §3-2）。

---

## 2. 更正

1. **更正 289 §3-③ 对 `0x10018a4b0` 入参的描述**（原文：「前者被 `0x10018aafc` 两次调用（入参分别是一个串 / 一个字节）」）。
   实测：**两次调用传的都是「字节」**，没有一次传串：
   - `0x10018ab28 mov x0, x1; 0x10018ab2c bl 0x10018a4b0` —— 传 `0x10018aafc` 自己的**第 2 个参数**（语言设置 rawValue，寄存器 x1）；
   - `0x10018ac90 ldrb w20, [x19, #0x20]; 0x10018ac9c mov x0, x20; 0x10018aca0 bl 0x10018a4b0` —— 传收集数组的**第一个字节**。
   函数体 `10018a4c4 and x8, x8, #0xff` 也只取低字节。被传来传去的「串」是它的**返回值**（(x0,x1) = String 两字）。
2. **更正 289 §3-⑥ 对错误通道的解释**（原文：「这与 Swift 常规『throw 用 x0』不同……原因未证实」）。
   实测：`x21` 是 Swift arm64 ABI 的 **swifterror** 寄存器，抛错约定就写在 x21（0 = 无错）；`0x100018508`/`0x1000197bc` 的 `mov x19,x21` → `mov x21,x19` 是标准透传形态。不是异常形态，也无需设备侧验证。
3. **补正 289 §1.5 / §2-④「`0x10002669c` 与 `0x100029538` 同形」的范围**：同形只是**主干 5 条**（`ldr x8,[x0,#8] / mov w9,#-1 / cmp / csel lo / add w0,w8,#1`）。`0x10002669c` 还多两条分支：`cbz w1,…`（numExtraInhabitants==0 ⇒ return 0）与 `tbnz w1,#0x1f,…`（⇒ 读 `+0x90` 的额外 tag 字节：`0x1000266c8 ldrb w8,[x0,#0x90]`）。不影响「Optional 用富余位、不靠 tag 字节」的结论，但不能当完全相同的函数引用。
4. **补充元数据锚定公式**：`FieldOffsetVectorOffset`（描述符 +0x18）是「相对 md+8 的字数」——本轮三个结构（EbookPublication / EbookReadingState / EbookBookmark 描述符该值均为 2）实测 FOV 都在 `md+0x10`，即 **FOV = md + 8 + 4*FOVOffset**。289/任务书的「md+0x10+4*i」是 FOVOffset=2 的特例。

---

## 3. 未证实 / 待验证

1. **`EPUBPrintSource.length == 0` 的可达性**（承 §1.5 结论 C）：`printSources` 的写入方是 JSON 解码（键串簇 `title`@0x100a92a1f … `printSources`@0x100a92aca，来自 FieldDescriptor `0x100aa1fbc`；`EPUBPrintSource` 的 8 个键在 FieldDescriptor `0x100aa21a4`：`path`@0x100a92b2e、`originalSection`@0x100a92b39、`section`@0x100a929d6、`member`@0x100a92b49、`count`@0x100a92b50、`readingPath`@0x100a92b56、`start`@0x100a92b62、`length`@0x100a92ae7）。**未证实**：既未证明有 `length > 0` 过滤，也未证明无过滤。下一步：从 `EbookPublication` 合成 `Decodable.init(from:)`（引用该键串簇的代码）入手核 `length` 的解码后处理。
2. **`EbookBookmark` 的 offset 3 与总尺寸**（承 §1.6）：要 `Foundation.UUID`/`Foundation.Date` 的 VWT（`0x100972824` / `0x1009727c4` 是 import stub，元数据在 dyld shared cache）才能把 size/align 定死。**不可静态证（需 dyld shared cache）**，理由：调用点取的是 `md[-8]+0x40` 的运行期值（`0x10002b41c ldur x8,[x0,#-8]` + `0x10002b428 add x8,x8,#0x40`），镜像内无对应常量；`0x68/0x70` 属**推断**（依据 `Date` = 单个 `Double` 字段）。
3. **`0x10018a4b0` 跳表 121 个零槽的语义**：这些槽（含 `raw 0x24`）都指向 `0x10018a4e0`（"zh-Hans" 块）。已确证：**有效 raw 0x01..0x23 的槽全部非零且与 `0x10019b728` 逆向表一致**（raw1→zh-Hans、raw2→en、raw3→zh-Hant、raw4→es…），`raw 0` 槽 → 裸 `ret`（"system"）。零槽是 unused 填充（don't-care）：**未证实**的是「是否另有调用路径把 0x24 直接喂给 `0x10018a4b0`」——`0x10018aafc` 内已过滤（`0x10018abe8`），其余 17 个 `bl 0x10018a4b0` 调用点未逐个核。
4. **`0x10019b728` 的完整 raw 表**：本轮读到 raw 1..0x12 一带（含 `"in"` 与 `"id"` 双别名），未逐条解完 0x10e8 字节的全部 case。**未证实**：raw 0x13..0x23 与语言串的完整对应。

---

## 4. 脚本与复算

### 4.1 本轮落盘（`/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r307_langtbl.py` | ★ 新：解 `0x10018a4b0` 的 256 槽跳表（`0x10097fbb0`）→ case 块 → 内联 smol 串 |
| `r307_18508.txt` | `0x100018508..0x100018684`（94 条）= `sort(by:)` 特化（x21 swifterror 透传证据） |
| `r307_19b728.txt` | `0x10019b728..0x10019c810`（1081 条）★ `String → rawValue` 大比对链 |

### 4.2 复算命令

```
cd /tmp/txtr
# ① U⑥ swifterror
python3 r260_dump.py 0x100018508 0x100018684 /tmp/txtr/r307_18508.txt
python3 r304_ann.py 0x1000252d0 0x100025468        # 0x100025370 mov x21,#0 / 0x100025378 cbnz x21
python3 r304_ann.py 0x1000197bc 0x100019840        # 内层同样 mov x19,x21
# ② U② 倒扫 + 回落
python3 r304_ann.py 0x1000252d0 0x100025468        # 0x100025384..0x1000253d4
# ③ U⑤ nil 位型
python3 r304_ann.py 0x10002669c 0x100026748        # get/store 双见证
python3 r304_ann.py 0x100029538 0x100029550        # 特化克隆
python3 - <<'EOF'
import struct
BIN=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
u32=lambda v: struct.unpack_from('<I',BIN,v-BASE)[0]
u64=lambda v: struct.unpack_from('<Q',BIN,v-BASE)[0]
vwt=0x100b1e640
print('SIZE',hex(u64(vwt+0x40)),'STRIDE',hex(u64(vwt+0x48)),
      'flags',hex(u32(vwt+0x50)),'extra',hex(u32(vwt+0x54)))
print('getTag',hex(u64(vwt+0x30)&0xffffffff),'storeTag',hex(u64(vwt+0x38)&0xffffffff))
for md in (0x100b1edc8,0x100b1e6a8,0x100b1f2c0,0x100b6d8f8):
    print(hex(md),'w0',hex(u32(md)),'FOV',[hex(u32(md+0x10+4*k)) for k in range(8)])
EOF
# ④ U③ 语言三件套
python3 r307_langtbl.py | head -60
python3 r260_dump.py 0x10019b728 0x10019c810 /tmp/txtr/r307_19b728.txt
rg -n 'mov\s+w0, #0x' /tmp/txtr/r307_19b728.txt | head -40
python3 r304_ann.py 0x10018aafc 0x10018acdc
python3 - <<'EOF'
import struct
BIN=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
w=lambda a: struct.unpack_from('<I',BIN,a-BASE)[0]
print('0x10018a4d0',hex(w(0x10018a4d0)))     # 0x1000008a → adr x10, 0x10018a4e0
print('rets',[hex(a) for a in range(0x10018a4e0,0x10018a6a4,4) if w(a)==0xd65f03c0])
t=[BIN[0x10097fbb0-BASE+i] for i in range(256)]
print('table[0..8]',t[:9],'零槽数',t.count(0))
EOF
# ⑤ U④ EbookBookmark 初始化函数与 TypeLayout
python3 r304_ann.py 0x10002b3f8 0x10002b480        # swift_initStructMetadata(md,0x100,4,fieldTypes,md+0x10)
python3 r304_ann.py 0x10002aea8 0x10002af60        # destroy 见证按 md+0x10+4i 取偏移
python3 r264_fields.py 0x1009d7830
python3 - <<'EOF'
import struct
BIN=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
u32=lambda v: struct.unpack_from('<I',BIN,v-BASE)[0]
for a,nm in ((0x10097aa58,'field1 EbookLocation'),(0x10097aa70,'field2 String')):
    print(nm,[hex(u32(a+4*k)) for k in range(6)])
def s32(v):
    x=u32(v); return x-(1<<32) if x>=1<<31 else x
desc=0x1009d7830
for k in range(0,0x28,4):
    print(' desc+%#04x -> %#x'%(k, desc+k+s32(desc+k)))
EOF
# ⑥ 调用面
rg -c 'bl\s+0x100018508\b' full.asm    # 1（仅 0x100025374）
rg -c 'bl\s+0x10018a4b0\b' full.asm    # 19
rg -n 'bl\s+0x10018aafc\b' full.asm    # 8+ 处（0x1001187d8 起）
```

### 4.3 坑位提醒（本轮新增）

- ⚠ **`0x10018a4b0` 的跳表要用原始 `ret` 定位 case 块**：`full.asm` 漏所有 `ret`，`r304_ann.py` 输出里各 case 块会「粘」在一起，必须用 `struct.unpack('<I')==0xd65f03c0` 找回块边界（本轮 35 个 ret）。
- ⚠ **跳表零槽不等于 default**：本函数 default（`raw 0`）是指向一条**裸 `ret`** 的槽（`table[0]=8 → 0x10018a500`），靠入口预置的 x0/x1 返回 "system"；而 121 个零槽指向首个 case 块（"zh-Hans"），是 unused 填充。
- ⚠ **VWT 指针是 chained-fixup 编码**（`0x1000000002b868` 这类 13 位十六进制值），取目标要 `& 0xffffffff` 再 `+0x100000000`（本轮 `md[-8]`、VWT+0x30、VWT+0x38 都这样读，后者原始字是 `0x500000000266e4`）。
- ⚠ `r304_ann.py` 的 `; = 0x100b1d010` 之类注释会把 `ldr x8,[x19,#0x10]` 的「值」误注成相邻 rebase 槽地址，以原始字节 + `r260_dump.py` 为准。

---

## 5. 收尾

- 本轮闭合 **4** 条（289 §3-②、③、⑤、⑥），半闭合 **2** 条（§3-①、④），更正 **4** 条（§2），未证实 **4** 条（§3）。
- 289 的 6 条未证实**全部有进展**：4 条闭合，2 条半闭合（剩余部分均写明「需 dyld shared cache」或「需定位 decoder」的理由与下一步）。
- 下一轮建议（按性价比）：
  1. **`EbookPublication` 合成的 `Decodable.init(from:)`**：把 `printSources` 解码后是否有 `length > 0` 过滤钉死（闭合 §1.5 结论 C）；键串簇地址已全部列出（§3-1）。
  2. **`0x10019b728` raw 值全表**（35 项）+ 其余 17 个 `bl 0x10018a4b0` 调用点，确认 `0x24` 是否可能进入 `0x10018a4b0`。
  3. **`Foundation.UUID` / `Foundation.Date` 的 VWT**（dyld shared cache）——拿到即可钉死 `EbookBookmark` size/align。
  4. 289 §4.4 遗留（`0x100017b38` 的 JSON 键名对齐、26 §3.5 等）仍在。

（全文完。所有结论可由 §4.2 命令在 `/tmp/txtr` 复算。）
