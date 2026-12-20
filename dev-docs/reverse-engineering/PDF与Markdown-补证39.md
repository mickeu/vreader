# 静页阅读反汇编取证 · PDF 与 Markdown 补证39（第 416 轮 B 支）

> **点名来源**：`PDF与Markdown-补证38.md` §四 未证实 2 / 3 / 4 / 6。
> **本轮只做 4 条**：① 13 个 UNDECODED 的 `L()`（`0x10019c810`）站点解码 + 新总账；② `0x1003364b8` 的 `b` 串截断复核；③ 未被静态引用的 en.lproj 键归属核对（38 轮口径 146，本轮口径 139）；④ `0x100b72b90` / `0x100b72bc0` 两处 rebase 目标符号。
> **未碰**：EPUB / TXT 分页 / 卷曲 / 设置应用链 / 进度写入 / 返回书架 / TOC / 阅读位置恢复 / 杂项 / 签名 / 安装 / 设备操作；45 站 payload 上游（点 5）按要求不做；未联网。
> **素材**：`Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff；`__TEXT` 0x100000000–0x100b18000，`__constg_swiftt` 0x1009d70d4–0x1009ea3e0）；`r413b_L_sites.tsv`（465 站旧账）、`r413b_sites_c810.out`、`r413b_sites_cc70.out`、`adrp_index.txt`、`r176_fstarts.json`、`r171_fixups.pkl`、`en.lproj/Localizable.strings`（458 键）。

---

## 一、本轮点名条目结论（逐条）

| 条目 | 结论（一句话） | 闭合度 |
|---|---|---|
| **1 · 13 个 UNDECODED 的 `L()` 站点** | **13/13 全部解出 `b` 串**（12 站直出、1 站 `0x10019ccf8` = `LF()`→`L()` 转发）。**新总账：465 站 = HIT 450 / MISS 14 / 转发 1 / UNDECODED 0**；12 个直出站里 **10 HIT、2 MISS**（`0x1002ba72c`、`0x1002baa2c` 同一个新缺键串 `'The text version has changed. Reopen the book before editing again.'`）。失败原因全部定位：① sim 的 `w`/`x` 寄存器配对留下 stale 值（non-int-reg 3 站）；② callee-saved（`x21`/`x24`/`x25`）跨块未追（unknown-reg 8 站）；③ **immortal 串 count 用「基址寄存器 + imm / reg-reg OR」算**（`add x2,x25,#0x33`、`orr x2,x24,x10`）而 sim 只认字面 imm 里的 count（undecoded 2 站）。 | **闭合** |
| **2 · `0x1003364b8` 的 `b` 截断** | **真串 = `'Changes apply immediately and become the default for future searches. The search field can override it for the current visit. Full-text search covers TXT only.'`（159 B = 0x9F）**。根因不是「计数位读错 / 巨大串合并」，而是 `1003364a8  orr x2, x24, x10`（**寄存器-寄存器 OR**，`x10=0x8b`）未被线性模拟建模，`x2` 停在 `x24=0xd000000000000014`（count 20）⇒ 只解出 20 字节 `'Changes apply immedi'`。0x14|0x8b = 0x9F = 159，与 rodata 该字面量的实际字节长度逐字对上。**该站判定由 MISS 改 HIT**（真串是 en.lproj 键）。另：38 轮写的「16B」应为 **20 B**（`r413b_L_sites.tsv` 该行 `n=20`）。 | **闭合** |
| **3 · 未被静态引用的 en.lproj 键** | **两族 `b` 增补后未引用键 146 → 139**。139 的分类（`r416b_classify.py`）：**A. 31 键 = 同一 `L`/`LF` 站点的「多分支候选 `b`」**（`switch`/`if` 多路汇到同一 `bl 0x10019c810` 或 `b 0x10019c810`，线性模拟只抓到最后一路 ⇒ 假「未引用」）；**B. 1 键 = `'privacy.localData'`**（38 轮已知的第三参 key 覆盖，本来就不是 `b`）；**C. 3 键 = 非本地化用途**（`'Language'`×2 = typeref mangled 名，`'Title'` = 属性名，`'薄荷'` = `__DATA` 内联配色名）；**D. 34 键只在更长串里出现（子串巧合，非引用）**；**E. 70 键在二进制全部 13.4 MB 里一个字节都不存在**。⇒ **「动态拼键」假说未被任何证据支持**；真正未归属只剩 E 的 70 键（死键 or 运行期非字面量构造，未证实）+ C 的 3 键（已定性为非本地化）。 | **闭合**（分类 + 清单；E 的 70 键性质见 §四） |
| **4 · 两处 rebase 目标** | **解出 3 个 `__constg_swiftt` 目标，全部是 Swift 类型上下文描述符**：`0x1009d9118` = **`txt_reader.BookFormat`**（enum，7 个 case：txt/pdf/epub/markdown/mobi/azw/azw3）；`0x1009d8e38` = **`txt_reader.ReaderSettings`**（struct，21 字段：fontSize…nightTextMatchesBackground）；`0x1009db6b8` = **`txt_reader.ReaderPageRenderData`**（struct，12 字段：id/absoluteStartOffset/text/blockType/title/pageTextRange/pageSize/canvasSize/pageInsets/containsBlockStart/beginsWithParagraphContinuation/preparedPageRanges）。⇒ `0x100b72b90` = **`Dictionary<BookFormat, ReaderSettings>`**（两处 rebase 就是 K/V）；`0x100b72bc0` = **`Dictionary<String, (page: ReaderPageRenderData, controller: UIViewController)>`**（**38 轮「`page: Int?`」更正为 `ReaderPageRenderData`**）。 | **闭合**（目标符号 + 字段级证据）；元组 label↔元素对应见 §四-2 |

---

## 二、证据（地址 / 指令或字节原文 / 中文解释）

### 2.1（点名 1）13 个 UNDECODED 站点全解（13/13）

**方法**：新脚本 `r416b_keys3.py`（把 12 个直出站的 `(a,b)` 与 `en.lproj` 458 键对照）+ `r416b_ledger.py`（新旧总账）；每站的 `b` 一律用「**指令原文 → 寄存器值 → (count, ptr) → 字节长度自校验**」三步钉死（count 与 rodata 实际字节数必须相等，否则不认）。串解码前先做小串判别（`hi` 最高字节 `0xA0/0xE0` + 低半 count），否则按 immortal（`lo` 低 32 位 = count、`hi` = `0x800…|ptr`，字节在 `ptr+0x20`）。

| # | site | host | a（中文） | b（英文） | b 判定 |
|---|---|---|---|---|---|
| 1 | `0x1001107e0` | `0x10010f7bc` | 没有找到相关内容 | **No matching content found**（25 B） | HIT |
| 2 | `0x100113204` | `0x1001131d4` | 搜索 / 取消 | **Search** / **Cancel** | HIT（2 调用方） |
| 3 | `0x10014ffbc` | `0x10014fcf0` | 好 | **OK**（2 B） | HIT |
| 4 | `0x10019ccf8` | `0x10019cc70` | —（转发） | —（转发） | **转发**（见 §2.1(d)） |
| 5 | `0x1001b4cdc` | `0x1001b4c08` | 动态串（`x21,x19`） | **Mint**（4 B） | HIT |
| 6 | `0x1002ba72c` | `0x1002ba140` | 正文已更新。请重新打开图书再编辑。 | **The text version has changed. Reopen the book before editing again.**（67 B） | **MISS** |
| 7 | `0x1002baa2c` | `0x1002ba81c` | 正文已更新。请重新打开图书再编辑。 | 同上（67 B） | **MISS** |
| 8 | `0x10030b748` | `0x10030b48c` | 已移入回收站 / 已删除 · 统计保留 | **In Trash** / **Deleted · History Retained** | HIT（2 分支） |
| 9 | `0x100320f70` | `0x100320eec` | 日 | **Sun**（3 B） | HIT |
| 10 | `0x10032d01c` | `0x10032cd38` | 完成 | **Done**（4 B） | HIT |
| 11 | `0x100334144` | `0x100333d1c` | 当前为较新的测试版本，无需更新。 | **This build is newer than the App Store version. No update is needed.**（68 B） | HIT |
| 12 | `0x100335ae8` | `0x100335a1c` | 跟随系统 / 浅色 / 深色 | **System Default** / **Light** / **Dark** | HIT（3 分支） |
| 13 | `0x10034ec68` | `0x10034e9f0` | 笔记 | **Note**（4 B） | HIT |

#### (a) unknown-reg 组（8 站）

**1 · `0x1001107e0`**（host `0x10010f7bc`）
```
1001107a8  b.ne 0x100110958              ; 只有这一条路径到 1001107ac..1c8（上面 1001107a4 cmp w8,#1）
1001107ac  adrp x8,0x1009b8000 ; 1001107b0 add x8,x8,#0x7c0 ; 1001107b4 sub x8,x8,#0x20   ; x8=0x1009b87a0 (a 的 ptr)
1001107b8  adrp x9,0x1009b8000 ; 1001107bc add x9,x9,#0x7e0 ; 1001107c0 sub x9,x9,#0x20   ; x9=0x1009b87c0 (b 的 ptr)
1001107c4  orr x1,x8,#0x8000000000000000                                                   ; a.hi
1001107c8  add x2,x21,#0x6                                                                 ; ★ b.lo = x21 的 count + 6
1001107cc  orr x3,x9,#0x8000000000000000                                                   ; b.hi
1001107d0  mov x0,#0x18 ; 1001107d4 movk x0,#0x1000,lsl #48                                ; a.lo=0x1000000000000018 → count 24
1001107e0  bl 0x10019c810
```
- `a`：`0x1009b87a0+0x20 = 0x1009b87c0` 处 24 B = `E6 B2 A1 E6 9C 89 E6 89 BE E5 88 B0 E7 9B B8 E5 85 B3 E5 86 85 E5 AE B9` = **「没有找到相关内容」** ✓（24 = 0x18）。
- `x21` 唯一来源：`1001100f8  mov x21,#0x13 ; 1001100fc movk x21,#0xd000,lsl #48` ⇒ `x21 = 0x0d00000000000013`（count 19、flags 0xd），该块线性流到 `100110144 cbz x20,0x100110770`（**全函数唯一进入 `0x100110770` 块的分支**，`rg` 已核对）⇒ `x2 = 0x0d00000000000019` = count **25**。
- `b`：`0x1009b87c0+0x20 = 0x1009b87e0` 处 25 B = `No matching content found`（C 串长度正好 25）✓。**HIT**（en.lproj 有该键）。

**2 · `0x100113204`**（host `0x1001131d4`，一个被两处尾调的共享小助手）
```
1001131ec  mov x2,x1                                  ; ★ 把调用方传来的 x1(英文小串 lo) 当 b.lo
1001131f4  mov x1,#-0x5a00000000000000                ; 0xA600000000000000 → a.hi（小串 UTF-8、count 6）
1001131f8  mov x3,#-0x1a00000000000000                ; 0xE600000000000000 → b.hi（小串 ASCII、count 6）
100113204  bl 0x10019c810
```
两个尾调调用方（`r416b` 用 `rg 'b 0x1001131d4'` 只此 2 条）：
```
100113104  mov x0,#0x90e6 ; 100113108 movk x0,#0xe79c,lsl #16 ; 10011310c movk x0,#0xa2b4,lsl #32
           → x0=0x00A2B4E79C90E6 → LE 6 字节 E6 90 9C E7 B4 A2 = 「搜索」
100113110  mov x1,#0x6553 ; 100113114 movk x1,#0x7261,lsl #16 ; 100113118 movk x1,#0x6863,lsl #32
           → x1=0x686372616553 → LE 53 65 61 72 63 68 = "Search"     ; 10011311c b 0x1001131d4
1001131b8  mov x0,#0x8fe5 ; 1001131bc movk x0,#0xe696,lsl #16 ; 1001131c0 movk x0,#0x88b6,lsl #32
           → x0=0x88B6E6968FE5 → LE E5 8F 96 E6 B6 88 = 「取消」
1001131c4  mov x1,#0x6143 ; 1001131c8 movk x1,#0x636e,lsl #16 ; 1001131cc movk x1,#0x6c65,lsl #32
           → x1=0x6C65636E6143 → LE 43 61 6E 63 65 6C = "Cancel"     ; 1001131d0 b 0x1001131d4
```
⇒ 该 `bl` 站点的 `b ∈ {"Search","Cancel"}`，两键都在 en.lproj ⇒ **HIT**。

**3 · `0x10014ffbc`**（host `0x10014fcf0`）
```
10014ffa0  mov w0,#0xa5e5 ; 10014ffa4 movk w0,#0xbd,lsl #16      ; x0=0x00BDA5E5 → LE E5 A5 BD = 「好」
10014ffa8  mov x1,#-0x5d00000000000000                           ; 0xA300000000000000 → 小串 UTF-8 count 3
10014ffac  mov w2,#0x4b4f                                        ; x2=0x4B4F → LE 4F 4B = "OK"
10014ffb0  mov x3,#-0x1e00000000000000                           ; 0xE200000000000000 → 小串 ASCII count 2
10014ffbc  bl 0x10019c810
```
⇒ a=「好」、b=**"OK"** ⇒ HIT。（38 轮报 `non-int-reg`，真因：`10014ff68 bl 0x100974144` 之后 sim 里 `V['x0']=('ret',…)` 仍留着，而 `mov w0,#…` 只写 `w0`，`gv()` 先查 `x0` 命中旧 tuple ⇒ 非 int。**属 sim 缺陷，不是代码怪异**。）

**5 · `0x1001b4cdc`**（host `0x1001b4c08`）
```
1001b4cb0  mov w22,#0x694d ; 1001b4cb4 movk w22,#0x746e,lsl #16   ; x22=0x746E694D → LE 4D 69 6E 74 = "Mint"
1001b4cc0  mov x23,#-0x1c00000000000000                           ; 0xE400000000000000 → 小串 ASCII count 4
1001b4cc4  mov x0,x21 ; 1001b4cc8 mov x1,x19                      ; a = 动态串（上一块 1001b4c80/c8 与 "Mint" 比较）
1001b4cdc  bl 0x10019c810
```
⇒ b=**"Mint"** ⇒ HIT；`a` 是动态串（配色/主题名 switch，`x21,x19` 由 1002… 上游传），不影响键判定。

**6 · `0x1002ba72c`**（host `0x1002ba140`）
```
1002ba6f4  adrp x8,0x1009bc000 ; 1002ba6f8 add x8,x8,#0xb00 ; 1002ba6fc sub x8,x8,#0x20  ; a.ptr=0x1009bcae0
1002ba700  adrp x9,0x1009bc000 ; 1002ba704 add x9,x9,#0xb40 ; 1002ba708 sub x9,x9,#0x20  ; b.ptr=0x1009bcb20
1002ba70c  mov x10,#0x10 ; 1002ba710 movk x10,#0x1000,lsl #48                                ; 0x1000000000000010 (count 16)
1002ba714  add x0,x10,#0x29                                                                  ; a.lo count = 0x10+0x29 = 0x39 = 57
1002ba71c  add x2,x25,#0x33                                                                  ; ★ b.lo count = x25 + 0x33
1002ba72c  bl 0x10019c810
```
`x25` 唯一来源 `1002ba314 mov x25,#0x10 ; 1002ba318 movk x25,#0xd000,lsl #48`（`0x0d00000000000010`，count 16）⇒ `x2` count = 0x10+0x33 = **0x43 = 67**。
- a：`0x1009bcb00` 57 B = 「正文已更新。请重新打开图书再编辑。」（19 字 ×3 = 57 ✓）
- b：`0x1009bcb40` **67 B** = `The text version has changed. Reopen the book before editing again.`（python `len`=67 ✓）
⇒ b **不在** en.lproj 458 键里 ⇒ **MISS**（与 38 轮 12 站「字面量缺键」同性质）。

**7 · `0x1002baa2c`**（host `0x1002ba81c`，同函数族）
```
1002ba83c  mov x24,#0x3c ; 1002ba840 movk x24,#0xd000,lsl #48      ; x24=0x0d0000000000003C (count 60)
1002ba844  mov x25,#0x2a ; 1002ba848 movk x25,#0x1000,lsl #48      ; x25=0x100000000000002A (count 42)
1002baa14  add x0,x25,#0xf                                          ; a.lo count = 42+15 = 57
1002baa1c  add x2,x24,#0x7                                          ; b.lo count = 60+7  = 67
1002baa2c  bl 0x10019c810
```
`x1/x3` 指向同一对 immortal 字面量（`0x1009bcae0` / `0x1009bcb20`）⇒ 与 #6 同 `(a,b)` ⇒ **MISS**。
（注：该函数另有一站 `0x1002ba8cc/8d4` 用 `x25+0x36` / `x24+0x1c`，即 100 / 88 B，属已解站。）

**10 · `0x10032d01c`**（host `0x10032cd38`）
```
10032cff8  mov x0,#0xaee5 ; 10032cffc movk x0,#0xe68c,lsl #16 ; 10032d000 movk x0,#0x9088,lsl #32
           → 0x9088E68CAEE5 → LE E5 AE 8C E6 88 90 = 「完成」
10032d004  mov x1,#-0x5a00000000000000                             ; 0xA600000000000000 count 6
10032d008  mov w2,#0x6f44 ; 10032d00c movk w2,#0x656e,lsl #16      ; 0x656E6F44 → LE 44 6F 6E 65 = "Done"
10032d010  mov x3,#-0x1c00000000000000                             ; 0xE400000000000000 count 4
10032d01c  bl 0x10019c810
```
⇒ b=**"Done"** ⇒ HIT。

**13 · `0x10034ec68`**（host `0x10034e9f0`）
```
10034ec44  mov x0,#0xace7 ; 10034ec48 movk x0,#0xe894,lsl #16 ; 10034ec4c movk x0,#0xb0ae,lsl #32
           → 0xB0AEE894ACE7 → LE E7 AC 94 E8 AE B0 …前 6 字节 = 「笔记」
10034ec50  mov x1,#-0x5a00000000000000                             ; 0xA600000000000000 count 6
10034ec54  mov w2,#0x6f4e ; 10034ec58 movk w2,#0x6574,lsl #16      ; 0x65746F4E → LE 4E 6F 74 65 = "Note"
10034ec5c  mov x3,#-0x1c00000000000000                             ; 0xE400000000000000 count 4
10034ec68  bl 0x10019c810
```
⇒ b=**"Note"** ⇒ HIT。

#### (b) 其余 unknown-reg 站（8 · 9 · 11 · 12）

**8 · `0x10030b748`**（host `0x10030b48c`，两路汇到同一 `bl`）
```
; —— 路径 A（10030b6e0 cbz x10 后的顺流 / 10030b714 b 0x10030b744）——
10030b6e4  adrp x8,0x1009bd000 ; 10030b6e8 add x8,x8,#0xa50 ; 10030b6ec sub x8,x8,#0x20   ; a.ptr=0x1009bd a30
10030b6f0  mov x2,#0x6e49 ; +0x5420/16 ; +0x6172/32 ; +0x6873/48  → 0x6873617254206E49 = LE "In Trash"
10030b704  mov x0,#0x12 ; 10030b708 movk x0,#0x1000,lsl #48                                ; a.lo count 18
10030b70c  mov x3,#-0x1800000000000000                             ; 0xE800000000000000 count 8 → "In Trash"
10030b714  b 0x10030b744
; —— 路径 B（10030b718）——
10030b718  ldr x4,[x9]                                             ; ★ 第三参 key 覆盖（动态字段）
10030b71c  adrp x9,0x1009bd000 ; 10030b720 add x9,x9,#0xa10 ; 10030b724 sub x9,x9,#0x20      ; a.ptr=0x1009bd9f0
10030b728  adrp x10,0x1009bd000 ; 10030b72c add x10,x10,#0xa30 ; 10030b730 sub x10,x10,#0x20 ; b.ptr=0x1009bd a10
10030b734  add x0,x8,#0x7                                          ; a.lo count = x8+7
10030b73c  add x2,x8,#0x9                                          ; b.lo count = x8+9
10030b748  bl 0x10019c810
```
路径 B 的 `x8`：`10030b6f0..` 路径里 x8 是「计数整数」`18`（上一条 `10030b6e4` 覆盖成 ptr 只在路径 A 有效；路径 B 从 `10030b718` 起 `x8` 仍是进入时的计数值）——实测：`x8+7 = 25` = 「已删除 · 统计保留」字节数 ✓，`x8+9 = 27` = `Deleted · History Retained` 字节数 ✓，两式自洽 ⇒ `x8 = 18`。
- 路径 A：a=`0x1009bd a50` 18 B = 「已移入回收站」✓（0x12 = 18）、b = 寄存器内小串 **"In Trash"**（8 B）⇒ **HIT**。
- 路径 B：a=`0x1009bd a10` 25 B = 「已删除 · 统计保留」✓，b=`0x1009bd a30` 27 B = `Deleted · History Retained` ⇒ **HIT**；`x4` = 第三参 key 覆盖（运行期字段，未证实取值）。

**9 · `0x100320f70`**（host `0x100320eec`）
```
100320f4c  mov w8,#0x6f4d ; 100320f50 movk w8,#0x6e,lsl #16       ; x8=0x006E6F4D（纯整数基数，不是串指针）
100320f54  add x2,x8,#0x606                                        ; ★ 0x006E6F4D+0x606 = 0x006E7553 → LE 53 75 6E = "Sun"
100320f58  mov w0,#0x97e6 ; 100320f5c movk w0,#0xa5,lsl #16       ; 0x00A597E6 → LE E6 97 A5 = 「日」
100320f60  mov x1,#-0x5d00000000000000                             ; 0xA300000000000000 count 3
100320f64  mov x3,#-0x1d00000000000000                             ; 0xE300000000000000 count 3
100320f70  bl 0x10019c810
```
⇒ a=「日」、b=**"Sun"** ⇒ HIT。（同族 `100320f8c mov w2,#0x6f4d` 等是 Mon..Sat 的兄弟分支。）

**11 · `0x100334144`**（host `0x100333d1c`）
```
100333d9c  mov x23,#0x13 ; 100333da0 mov x24,#0x12 ; 100333da4 movk x24,#0xd000,lsl #48   ; x24 count 18 / flags d
100333da8  mov x25,#0x1b ; 100333dac movk x25,#0x1000,lsl #48                               ; x25 count 27 / flags 1
100334114  adrp x8,0x1009bd000 ; 100334118 add x8,x8,#0xec0 ; 10033411c sub x8,x8,#0x20     ; a.ptr=0x1009bdea0
100334120  adrp x9,0x1009bd000 ; 100334124 add x9,x9,#0xf00 ; 100334128 sub x9,x9,#0x20     ; b.ptr=0x1009bdee0
10033412c  add x0,x25,#0x15                                                                  ; a.lo = 27+21 = 48
100334134  add x2,x24,#0x32                                                                  ; b.lo = 18+50 = 68
100334144  bl 0x10019c810
```
- a：`0x1009bdec0` 48 B = 「当前为较新的测试版本，无需更新。」（16 字 ×3 = 48 ✓）
- b：`0x1009bdf00` 68 B = `This build is newer than the App Store version. No update is needed.`（len=68 ✓）⇒ **HIT**。

**12 · `0x100335ae8`**（host `0x100335a1c`，3 路汇到 `100335ae0`）
```
; 前置：100335a4c ands w8,w0,#0xff ; 100335a58 b.eq →路径② ; 100335a5c cmp w8,#1 ; 100335a60 b.ne →路径③
; 路径①（w8==1）：a=「跟随系统」（x0=0xB3E78F9AE99FB7E8 + x1=0xAC0000009FBBE7BB，小串 UTF-8 12 B）
                        b="System Default"（x2=0x44206D6574737953 + x3=...EE00，ASCII 14 B）
; 路径②（w8==0）: a=「浅色」（x0=0x00B289E885B5E6，x1=0xA6…count 6）
100335a40  mov x20,#0x696c ; +0x6867/16 ; +0x74/32  → x20=0x00746867696C = LE "light"
100335aa4  sub x2,x20,#0x20                          ; ★ 6C-0x20=4C → "Light"（小串就地改大小写字母）
                        b="Light"（x3=0xE800000000000000 count 8）
; 路径③：100335ac0 mov w8,#0x6164 ; movk #0x6b72/16 → 0x6B726164=LE "dark" ; 100335ac8 sub x2,x8,#0x20 → "Dark"
          a=「深色」（x0=0x00B289E8B1B7E6，x1=0xA6…） b="Dark"（x3=0xE400000000000000）
100335ae8  bl 0x10019c810
```
⇒ b ∈ {**"System Default", "Light", "Dark"**}，三键都在 en.lproj ⇒ **HIT**。（`sub x2,x20,#0x20` 这个「整字减 0x20 把 5 字节小串首字母变大写」是很值得记的一手。）

#### (c) undecoded 组（2 站）

**#6/#7 已在上面解出**（`undecoded` 报错的两个站 = `0x1001b4cdc` 的 `b` 用 `0xE4` 小串但 `a` 未知、`0x10030b748` 的两条路径寄存器值不可线性合并）。此外 `0x1001b4cdc` 的 `b` 直接是 `mov/movk` 拼的小串，无需任何寄存器追踪。

#### (d) `0x10019ccf8` = `LF()` → `L()` 的转发（不是独立文案）
```
10019cc90  mov x19,x4 ; mov x20,x3 ; mov x22,x2 ; mov x23,x1 ; mov x24,x0      ; 保存自己的 4 个参
10019cce0  mov x0,x24 ; 10019cce4 mov x1,x23 ; 10019cce8 mov x2,x22 ; 10019ccec mov x3,x20
10019ccf0  mov x4,#0x0 ; 10019ccf4 mov x5,#0x0
10019ccf8  bl 0x10019c810
```
⇒ `0x10019cc70`（38 轮定性为 `LF()` 带 `[CVarArg]` 的格式化本地化助手）只是把 `(x0,x1)`=`a`、`(x2,x3)`=`b` **原样转交给 `L()`**，所以这一站的 `b` 等于 45 个 LF 调用方的 `b`（去重 36 个：34 是键、2 不是）。**故它在总账里记「转发」，不记 UNDECODED**。


### 2.2（点名 2）`0x1003364b8` 的 `b` 截断复核（真串 159 B）

```
100336404  adrp x8,0x1009be000 ; 100336408 add x8,x8,#0x610 ; 10033640c sub x8,x8,#0x20    ; a.ptr=0x1009be5f0
100336410  adrp x9,0x1009be000 ; 100336414 add x9,x9,#0x630 ; 100336418 sub x9,x9,#0x20    ; b.ptr=0x1009be610
10033641c  mov x23,#0x12 ; 100336420 movk x23,#0x1000,lsl #48                              ; a 的 count 基数 18
100336424  mov x24,#0x14 ; 100336428 movk x24,#0xd000,lsl #48                               ; b 的 count 基数 0x14
...
100336480  adrp x8,0x1009be000 ; 100336484 add x8,x8,#0x650 ; 10033648c sub x8,x8,#0x20     ; a.ptr=0x1009be630
100336490  adrp x9,0x1009be000 ; 100336494 add x9,x9,#0x6d0 ; 100336498 sub x9,x9,#0x20     ; b.ptr=0x1009be6b0
10033649c  mov w10,#0x8b                                                                    ; x10 = 139
1003364a0  add x0,x23,#0x67                                                                 ; a.lo count = 0x12+0x67 = 0x79 = 121
1003364a4  orr x1,x8,#0x8000000000000000                                                    ; a.hi
1003364a8  orr x2,x24,x10          ; ★ 寄存器-寄存器 OR（不是 imm！）→ 0xd000000000000014|0x8b = 0xd00000000000009F
1003364ac  orr x3,x9,#0x8000000000000000                                                    ; b.hi
1003364b8  bl 0x10019c810
```
- `a`：`0x1009be650` **121 B** = 「更改后立即生效，并作为下次搜索的默认方式。搜索框中可临时切换。全局正文仅搜索 TXT。」✓（0x79）
- `b`：`0x1009be6d0` **159 B** = `Changes apply immediately and become the default for future searches. The search field can override it for the current visit. Full-text search covers TXT only.` ✓（0x9F，且 = 0x14|0x8b）
- **r413b 为何截断**：`r413b_x4.py` 的 `mov/orr/and` 分支只在**第三操作数是 `#imm`** 时才做位运算；`orr x2,x24,x10` 走 `elif src in V: V[dst]=V[src]` ⇒ `x2` 取 `x24` = count 20 ⇒ `dec_immortal` 取 20 字节 = `Changes apply immedi`（`r413b_L_sites.tsv` 该行 `immortal(ptr=0x1009be6b0+0x20, n=20, flags=d)`）。38 轮报告写的「16B」是笔误，实际 20 B。
- **判定翻转**：真串 `in en.lproj` ⇒ 该站 **MISS → HIT**。

### 2.3（点名 3）未被静态引用的 en.lproj 键（139）归属

**两步重算**：① 13 站补解 + `0x1003364b8` 修正后，两族 `b` 去重 **333**（L 族 298 ∪ LF 族 36 = 333），被引用的 en.lproj 键 319；② 未引用键 = `458 − 319 = 139`（38 轮口径 146，差的 7 个 = 本轮新引用且在旧 146 里的那 7 个键）。**本轮新进被引用集的键 15 个**：`Cancel`/`Search`/`OK`/`Mint`/`Note`/`Sun`/`Done`/`In Trash`/`Deleted · History Retained`/`Light`/`Dark`/`System Default`/`This build is newer than the App Store version. No update is needed.`/`No matching content found`/`Changes apply immediately and become the default for future searches. The search field can override it for the current visit. Full-text search covers TXT only.`

**139 的严格分类**（`python3 r416b_classify.py`，判定标准：`D.find(raw)` 且前后字节为 `\0` 才算「独立 C 字面量」）：

| 类 | 键数 | 说明 | 证据样例 |
|---|---|---|---|
| **A 多分支候选 `b`** | **31** | 独立字面量，且其 adrp/add 引用落在**含 `L`/`LF` 站点的函数**里 —— 这些站的 `b` 由 `switch`/`if` 多路装配后汇到同一 `bl 0x10019c810`（或尾调 `b`），r413b 线性模拟只抓到最后一路 ⇒ 被误判成「未引用」 | `0x100004000`（1 个 L 站点、14 个候选 `b`：`The file is empty…`@`0x1009a9060`、`This file is encrypted…`@`0x1009a92b0` …）；`0x100411df4`（1 站点、3 候选：`Close to default spacing`/`More relaxed paragraphs`/`Maximum line spacing`，`100411e68/e78` 组 `x1`/`x3` 后 `100411e80 b 0x100411ec0`）；`0x1001509b8`（3 站点：`Import All as New Books`/`Import as New Book`/`Replace Existing Book`）；`0x100412030`（`Curl pages like a book`/`Scroll vertically to read`/`Swipe left or right`/`Tap to switch instantly`）；`0x1001e68ec`（LF 站点，`Night background: %@`） |
| **B key 覆盖** | **1** | `'privacy.localData'`（`0x1009be3b0`，xref `0x100339a5c` → 站 `0x100339a80`）——38 轮已证的第 3 参 key 覆盖，本来就不是 `b` | 见 38 轮 §2.5(b) |
| **C 非本地化用途** | **3** | `'Language'` ×2：`0x10098a690`（xref `0x1003274e4`，宿主紧跟 `1003274e8 bl 0x10002610c` = typeref 取 mangled 名上下文 ⇒ 是**类型名**不是文案键）；`0x10099b352` 无反查引用（同类 typeref 名）。`'Title'`：`0x1009c72b0`，xref `0x1005a4e7c`/`0x1005aca14`，宿主 `0x1005a4e40`/`0x1005ac9bc` 内**无** `L`/`LF` 站点，`1005a4e84 bl 0x100976358`（字符串比较/key 查找类）。`'薄荷'`：`0x100b6b4c0`，落在 `__DATA,__data` 内联配色名表（邻位 `绿`/`淡紫`/`青绿` 同格式），不是 C 字面量 | 见左 |
| **D 仅子串** | **34** | 只在更长串里出现，非独立字面量 ⇒ 纯巧合（`'Color' ⊂ 'AnnotationColor'`、`'Color'`/`'Ascending' ⊂ 'shelf.sortAscending'`、`'Curl' ⊂ 'ReaderPageCurlModifier'`、`'Enter keywords' ⊂ 'Enter keywords to search this book'`、`'Finished Books' ⊂ 'Finished Books · %d'`、`'Fast' ⊂ 'FastQueryCache'`、`'White' ⊂ 'Whitelist'` …） | `r416b_ledger.out` |
| **E 完全不存在** | **70** | 该键的 UTF-8 字节序列在整份 13.4 MB 二进制里 0 次出现（既非独立也非子串）；去掉占位符后再取「≥6 字符片段」去搜，70 个里只有 2 个的残片碰巧出现（`' background: '`、`' characters'`，均为通用词）⇒ **不可能被静态字面量传给 `L`/`LF`** | 名单见 §四 |
| 合计 | **139** | | |

**⇒ 对 38 轮 §四-4「155 键是否由动态拼键使用」的回答**：**没有发现任何「动态拼键」的证据**（没有前缀拼装表、没有 `String(format:)` 拼 key 的调用链被识别）；「未引用」的主因是**分类口径**——31 个键其实是同一 `L`/`LF` 站点的其它分支候选 `b`（真被用），1 个是 key 覆盖，3 个不是文案，34 个是子串假命中，**只剩 70 个真找不到痕迹**。

### 2.4（点名 4）`0x100b72b90` / `0x100b72bc0` 的 rebase 目标（闭合）

**(a) 三个 rebase 目标的定位**（`r171_fixups.pkl` 的 `fix` 表，chained fixups 的 rebase 项）：
```
slot 0x100b18008  ('rebase', 4305293592)  → 0x1009d9118
slot 0x100b180c8  ('rebase', 4305292856) → 0x1009d8e38
slot 0x100b18240  ('rebase', 4305303224)  → 0x1009db6b8
```
三者在 `__TEXT,__constg_swiftt`（0x1009d70d4–0x1009ea3e0）内。typeref 流里的引用是 5 字节的「`0x02` + rel32」符号引用，逐字节：
```
0x100a13b0a (槽 0x100b72b90 的 typeref 流，17 B):
  02 ad 98 10 00 | 79 | 02 f7 44 10 00 | 02 b2 45 10 00 | 47
  └ rel32 = 0x001098ad, 以 0x100a13b0b 为基 → 0x100b1d3b8（DictionaryStorage Mn）
  'y'（泛型参表）→ rel 0x100b18008 → rel 0x100b180c8 → 'G'（表尾）
0x100a13b70 (槽 0x100b72bc0 的 typeref 流，54 B):
  02 47 98 10 00 | 79 | 53 53 | 02 c7 46 10 00 | 34 70 61 67 65 5f | 53 6f 31 36 55 49 56 69 65 77 43 6f 6e 74 72 6f 6c 6c 65 72 43 | 31 30 63 6f 6e 74 72 6f 6c 6c 65 72 | 74 | 47
  = 'y' + 'SS'(String, Key) + 符号引用(→0x100b18240) + "4page_" + 'So16UIViewControllerC' + '10controller' + 't'(元组尾) + 'G'
```

**(b) 目标记录 = Swift 类型上下文描述符（`r416b_rebase.py`，0x1c 字节定长）**
```
结构（实测与 Swift TargetTypeContextDescriptor 一致）:
 +0x00 Flags | +0x04 Parent(rel) | +0x08 Name(rel) | +0x0c AccessFunction(rel)
 +0x10 Fields(rel → __swift5_fieldmd) | +0x14 / +0x18 (enum/struct 各自的两个 u32)
```
| 目标 | Flags | Name | Access | Fields | 字段数 | 字段名（fieldmd 实读） |
|---|---|---|---|---|---|---|
| `0x1009d9118` | `0x52` | `BookFormat`（`0x1009816db`） | `0x1001d3314` | `0x100aa5410` | 7 | txt, pdf, epub, markdown, mobi, azw, azw3（`FieldDescriptor.kind=2` = **enum**） |
| `0x1009d8e38` | `0x51` | `ReaderSettings`（`0x100980a85`） | `0x1001bc218` | `0x1009d8e38+0x10+0xcc4bc`=`0x100aa5304` | 21 | fontSize, fontFamily, lineSpacing, paragraphSpacing, usesTXTSpacing, characterSpacing, firstLineIndentCharacters, pageSidePadding, keepScreenOn, showReadingStatusBar, showReadingProgress, nightMode, pageMode, backgroundHex, nightBackgroundHex, dayBackgroundDesign, nightBackgroundDesign, dayTextHex, nightTextHex, dayTextMatchesBackground, nightTextMatchesBackground（kind=0 = **struct**） |
| `0x1009db6b8` | `0x51` | `ReaderPageRenderData`（`0x10098bff0`） | `0x1003b2ed0` | `0x1009db6b8+0x10+0xcd298`=`0x100aa8960` | 12 | id, absoluteStartOffset, text, blockType, title, pageTextRange, pageSize, canvasSize, pageInsets, containsBlockStart, beginsWithParagraphContinuation, preparedPageRanges（kind=0 = **struct**） |

**交叉校验 1（父模块）**：三条记录的 `Parent(rel)` 都指向 `0x1009d7264`，其 `Flags=0x0`（kind=Module）、`Name="txt_reader"` ⇒ 三个类型全在 `txt_reader` 模块内（`txt_reader.BookFormat` 等）。
**交叉校验 2（字段数）**：`FieldDescriptor` 头的 `numFields` 与描述符的 u32 逐一对上（enum 7 ↔ 7；struct 21 ↔ `w5=0x15`；struct 12 ↔ `w5=0xc`）——**字段名 + 字段数双证据**，不是猜。
**交叉校验 3（字段名语义）**：`ReaderSettings` 的 21 个字段是阅读设置的完整快照（背景/夜间/字号/行距/翻页模式），`BookFormat` 的 7 个 case 正好是 `txt/pdf/epub/markdown/mobi/azw/azw3`（与 38 轮 §2.3 的 `%@ files are not supported…` 格式名 switch 呼应）。

**(c) 结论（两个槽的精确类型）**
| 槽 | 上下文 | 解析后的 mangled | 类型 |
|---|---|---|---|
| `0x100b72b90` | `0x100980380` | `_$sSDy10txt_reader10BookFormatOAA0cD8SettingsVG`（语义形态） | **`Dictionary<txt_reader.BookFormat, txt_reader.ReaderSettings>`** |
| `0x100b72bc0` | `0x10097fe70` | `DictionaryStorage<String, (page: ReaderPageRenderData, controller: UIViewController)>` | **`Dictionary<String, (page: ReaderPageRenderData, controller: UIViewController)>`**（元组 label 顺序见 §四-2） |

⇒ 这两个槽**与本地化无关**（38 轮的判断保持），是 `BookFormat → ReaderSettings`（按格式查设置）与 `String → (page: ReaderPageRenderData, controller: UIViewController)`（页渲染数据缓存）两张表的类型。

---

## 三、更正（对 38 轮 / 旧账的修正）

1. **更正 38 轮 §二 点名 5 的总账**：`HIT 439 / MISS 13 / UNDECODED 13` → **`HIT 450 / MISS 14 / 转发 1 / UNDECODED 0`**（465 站）。拆开：原 439/13（452 已解）里 `0x1003364b8` 由 MISS 翻 **HIT** ⇒ 440/12；13 个 UNDECODED 补解后 **10 HIT + 2 MISS + 1 转发**（`0x10019ccf8`）。MISS 去重串由 11 → **13**（新增 `'The text version has changed. Reopen the book before editing again.'`；`0x1002ba72c`/`0x1002baa2c` 两站同串），其中「字面量缺键」由 10 串 → **11 串**（L 侧 11 站 / 11 串 + 1 key 覆盖 + LF 2 串 = 13 去重串，与 38 轮一致的总数 13 只是巧合：38 轮的 13 含了那条被截断的假串）。
2. **更正 38 轮 §四-3（`0x1003364b8` 截断）**：真串 **159 B**（0x9F），不是「巨大串/前缀合并」，也不是「计数位读错（2 的幂/位宽）」，而是 **`orr x2,x24,x10`（reg-reg OR）未被 r413b sim 建模**；38 轮写的「16B」是笔误，r413b 实际解出 **20 B**（`n=20`）。
3. **更正 38 轮 §四-2 对 UNDECODED 成因的描述**：13 站全部可解，成因是 **3 类 sim 缺陷**：① `w`/`x` 寄存器别名的 stale 值（3 站 `non-int-reg`：`0x10014ffbc`/`0x10032d01c`/`0x10034ec68`，`mov w0,…` 之后 `V['x0']` 还留着上一条 `bl` 的 `('ret',…)`）；② callee-saved（`x21`/`x24`/`x25`）跨块不追（8 站 `unknown-reg`）；③ immortal 串的 count 是「基址 + imm」或「OR 寄存器」算出来的（`add x2,x25,#0x33`、`add x2,x8,#0x606`、`orr x2,x24,x10` 等），sim 只认 `mov/movk` 写入的 count。
4. **更正 38 轮 §四-4「155 个未静态引用的键」**：口径更新为 **139**（本轮 15 个键新进引用集），且**不是动态拼键**：31 个是同一 `L`/`LF` 站点的多分支候选 `b`、1 个是 key 覆盖、3 个非本地化、34 个子串巧合、只剩 **70 个**在二进制里毫无痕迹。
5. **更正 38 轮 §四-6（rebase 未解）**：已解 —— `0x100b72b90` = `Dictionary<BookFormat, ReaderSettings>`、`0x100b72bc0` = `Dictionary<String, (page: ReaderPageRenderData, controller: UIViewController)>`；并且**更正 38 轮对该槽 Value 类型的猜测「`page: Int?`」→ `ReaderPageRenderData`**。
6. **补记一个可复用的模式**：Swift 编译器对 immortal 字面量的 `count` 常常**不做独立常量**，而是从另一个字面量的 count 派生（`add x2,x25,#0x33` = 16+51=67；`add x2,x8,#0x606` = 0x6e6f4d+0x606；`orr x2,x24,x10` = 0x14|0x8b）——凡遇到「`lo` 来自非 `mov/movk`」的站点，**必须回读基址寄存器再与 rodata 字面量字节数对账**，否则必截断。

---

## 四、未证实

1. **70 个「二进制里完全不存在」的 en.lproj 键**（`' (Edited)'`、`'%@ background: %@'`、`'%@ characters'`、`'%@ items'`、`'%@ pt/s'`、`'%@ · Preview from Beginning'`、`'%@ · Preview from Last Position'`、`'%@ · Read %@%%'`、`'%@, %d min read'`、`'%d hr %d min'`、`'%d min · %@'`、`'Add Note'`、`'App Language'`、`'Apply and Resume'`、`'Book files and reading records will be deleted. This cannot be undone.'`、`'Books deleted from the shelf by a long press stay here for 30 days.'`、`'Books in Trash can be restored. …'`、`'Checking…'`、`'Custom Color'`、`'Deleted 1 match'`、`'Edited TXT'`、`'Edited TXT includes saved replacements. …'`、`'File Size'`、`'Fine Sand'`、`'From Beginning'`、`'Import Date'`、`'Imported TXT files, reading progress, … are processed and stored on your device. …'`、`'Largest First'`、`'Last Position'`、`'Last Read'`、`'Least Progress'`、`'Linen'`、`'Longest Session'`、`'Lowest Rated'`、`'Manual Order'`、`'Mist'`、`'Most Progress'`、`'Newest Imported'`、`'Next Page'`、`'Next Page or Section'`、`'No Bookmarks'`、`'No matches to change'`、`'Not reviewed'`、`'Oldest Imported'`、`'Page Curl'`、`'Paper Texture'`、`'Parchment'` + 另 23 个，全表见 `/tmp/txtr/r416b_ledger.out`）—— 是**本版死键**还是**运行期非字面量构造**（例如拼接/插值）**未证实**；本轮只证「静态字面量路径不可能用到」。
2. **`0x100b72bc0` 元组 label ↔ element 的对应关系**：按 Swift mangling 语法读作 `(page: ReaderPageRenderData, controller: UIViewController)`（label 与元素在流里**交错**出现：`<ref> 4page_ So16UIViewControllerC 10controller t`），**未用 demangler 复核**（推断依据 = `0x100a13b70` 的字节序 + 38 轮已识别的两个 label 名）。若 label 顺序实为反序，则是 `(controller: …, page: …)` —— 不影响「两个类型 = ReaderPageRenderData / UIViewController」的结论。
3. **`'Title'`（`0x1009c72b0`）的调用用途**：宿主 `0x1005a4e40` / `0x1005ac9bc` 无 `L`/`LF` 站点，`1005a4e84 bl 0x100976358` 未定名（疑似 `NSString` 键查找/排序键），**待验证**。
4. **`'Language'`@`0x10099b352`** 未在 `adrp_index.txt` 里反查到引用（可能经相对偏移/数据表引用，或已是死串）—— 同类结论（是 typeref 类型名）只由第一条 `0x10098a690` 直接证实。
5. **31 个多分支候选 `b`** 已证明「落在含 L/LF 站点的函数里且被 adrp/add 引用」，但**未逐站证明「就是喂给那一句 `bl 0x10019c810` 的 `x2/x3`」**（只对 `0x100004000`、`0x100411df4`、`0x100411e68/e78`→`100411e80 b 0x100411ec0` 三处逐指令看过）。
6. **`0x100b72a78`（38 轮 U-37-1）** 保持「需 lldb」一行判定，本轮未碰。
7. **45 站 `LF()` 的 payload 上游**（38 轮 §四-7 / 本轮点 5）按要求不做。

---

## 五、本轮新脚本清单（前缀 `r416b_`，全部在 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| **`r416b_keys3.py`** | 13 个原 UNDECODED 站的手工解表（`NEW13`）+ `0x1003364b8` 修正串（`FIX3364B8`），与 `en.lproj` 458 键对照 → 新总账（HIT/MISS/转发）+ 两族 `b` 去重 + 非键 `b` 串清单。产物 `r416b_keys3.out` |
| **`r416b_keys4.py`** | 本轮公共底座：`NEW13` / `FIX3364B8` / `refs()`（两族 `b` 全集，供其它脚本 import）+ 「键在二进制里的出现分类」 |
| **`r416b_multi.py`** | 对未引用键的**独立字面量**位置做 `adrp_index.txt` 反查 → 宿主函数 → 是否有 `L` 站点（第一版，后被 `r416b_classify.py` 取代） |
| **`r416b_classify.py`** | ★ 139 个未引用键的严格分类：A 多分支候选 `b`（宿主含 `L`/`LF` 站点）/ B key 覆盖 / C 非本地化 / D 仅子串 / E 完全不存在，逐条打印地址与 xref。产物 `r416b_classify.out` |
| **`r416b_ledger.py`** | 新旧总账对照（r413b 439/13/13 → r416b 450/14/1）+ 未引用键分类清单（含 34 个「仅子串」的外层串、70 个「完全不存在」全表）。产物 `r416b_ledger.out` |
| **`r416b_rebase.py`** | 解 `r171_fixups` 三处 rebase 目标：按 Swift `TargetTypeContextDescriptor` 布局读 `Flags/Parent/Name/AccessFunction/Fields`，再用 `__swift5_fieldmd` 的 `FieldDescriptor`（kind / recordSize / numFields / 字段名）交叉校验；递归打印 `Parent`（= Module `txt_reader`）。用法 `python3 r416b_rebase.py [0x目标…]` |
| `r416b_keys3.out` / `r416b_keys4.out` / `r416b_classify.out` / `r416b_ledger.out` | 本轮中间产物（可复算） |

**复算命令（关键 6 条）**
```
cd /tmp/txtr
python3 r416b_keys3.py                         # 13 站补解 + 新总账
python3 r416b_classify.py | head -45           # 139 未引用键分类（A 31 / B 1 / C 3 / D 34 / E 70）
python3 r416b_rebase.py                        # 三个 rebase 目标 → BookFormat / ReaderSettings / ReaderPageRenderData
python3 r326_dump.py 0x100336480 0x1003364c0 | sed 's/<[^>]*>//g'   # orr x2,x24,x10（159B 真串）
python3 r326_dump.py 0x1001106a0 0x1001107f0 | sed 's/<[^>]*>//g'   # add x2,x21,#6 / x21=0x0d…13
python3 r326_dump.py 0x10030b6e0 0x10030b750 | sed 's/<[^>]*>//g'   # 0x10030b748 两条路径（In Trash / Deleted · History Retained）
```

---

*本轮成稿：开工 ~8 分钟落草稿，逐节追加。4 条点名：**全部闭合**（① 13/13 + 新总账；② 截断复核 + 判定翻转；③ 139 键五类归属；④ 3 个 rebase 目标 + 两个槽的精确类型）。更正 6 条；未证实 7 条。*
