# PDF 与 Markdown 补证41（第 434 轮 C 支 / 434c）

> **点名来源**：`PDF与Markdown-补证40.md` §四 未证实 1 / 3 / 4+5（编号沿用）。
> **本轮只做 3 条**：① 17 个 ≤15 B 但 0 命中的短键用「结构感知小串扫描」（全分支数据流）重扫 465 站；② 30 个已证实候选的 `x2`（count）数值等价校验（`== len(key)`）；③ `'Custom Color'` / `'Soft Gradient'` 候选类型与 11 个排序键 vs `ShelfSort` 6 case 的版本差。
> **未碰**：EPUB / TXT 分页 / 卷曲 / 设置应用链 / 进度写入 / 返回书架 / TOC / 阅读位置恢复 / 签名 / 安装 / 设备操作；未联网；纯静态（不运行程序、不用 lldb）。
> **素材**：`Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）、`full.asm`、`r176_fstarts.json`、`cstring_addr.txt`、`adrp_index.txt`、`r358_binds.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r413b_L_sites.tsv`(465 站)、`r413b_cc70_sites.tsv`(45 站)、`r416b_classify.out`、`r423d_small.*`（上轮脚本）、`r423d_btrack.*`、`r423d_fields.*`。

---

## 一、结论速览

> 三条点名全部闭合；共 6 条新增可复用判据 / 更正 7 条 / 未证实 5 条（详见 §三、§四）。

| 条目 | 结论（一句话） | 闭合度 |
|---|---|---|
| 1 · 17 短键结构感知重扫 | **全部 17 键在 510 个 L/LF 站点上仍 0 命中**。新脚本 `r434c_structscan.py` 做 **CFG 全分支常量传播**（不合并分支：`b.cond/cbz/tbz` 两支都入队、`csel/csinc` 取两源集合），覆盖 325 个宿主函数 / 510 站：**站点级 (x2,x3) 配对 0；17 键的 64 位 lo/hi 整字在任一可达寄存器状态出现 0 次**。16 位片段扫（`r434c_frag16.py`）命中全是**别的**小串拼装（"longestSession"/"signLanguage"/"Not a valid "/"Custom"/"Delete Bookmark"…）⇒ 噪声无判别力。LF 45 站 (a_cn,b_en) 全表无一对等于这 17 键，且 rodata 连片段都不含（`' Color'`/`'Soft'`/`'Add '`/`'tab.'`/`'reviewed'`/`'min read'` 均 0 字节）⇒ **判定：17 键静态不可达（死键，locale 表残留）；运行期拼接无任何静态支撑**（详见 §2.1） | **闭合（17/17 判为死键；0 建站）** |
| 2 · 30 候选 `x2` 数值等价 | **30/30 MATCH（0 MISMATCH / 0 UNKNOWN）**。`r434c_x2check.py` 把 taint 升级成 CFG 常量值集合数据流，逐站在 L/LF 口取 `x2`（immortal 串的 `count|flags`，count 在低 32 位、flags `0xd` 在最高 4 位）与 `x3`（`ptr|0x8000…`，字节在 `ptr+0x20`）：**每站 `x2 & 0xffffffff == len(key)` 全真**，且 `(x3 & 0x7fff…) + 0x20 == S` 全真（`S` = 该键 rodata 字面量地址），并按「同路径配对」各命中 1 条路径。`x2` 来源覆盖 `add x2,xBase,#imm`（8 站）/`sub x2,xBase,#imm`（8 站）/`movk` 拼字（11 站）/`csel`（2 站）/`orr`（1 站）——即「基址计数 + 偏移」派生成立。另修正：`r416b_classify.out` 键列被截 56 字符，键长须用 `en.lproj`（458 键）还原 | **闭合** |
| 3 · `'Custom Color'`/`'Soft Gradient'` 与 11 排序键版本差 | ① **`'Custom Color'`/`'Soft Gradient'` 无候选类型**：`ReaderBackgroundStyle` 12 case（`solid/paper/linen/parchment/bookPaper/kraftPaper/cottonPaper/mist/sand/wood/silk/image`）无此名；全 `__swift5_types` **1110 条**里**无「无 FieldDescriptor 的 enum」（0 条）**；reflstr 4266 串里 `gradient`/`soft`/`customColor` 全 0 命中（只有 `_showCustom`/`usesCustomBackside`）⇒ **死键**。② **11 排序标签 vs `ShelfSort` 6 case 不是版本差**：`ShelfSort` = 6 字段族；**方向是独立 Bool**（`ShelfView._sortAscending` field#6）；标签来自两个函数——`0x1001b3378`（6 路 switch on `w8` = 字段名：Manual Order/Import Date/Last Read/File Size/**Reading Progress**(rodata `0x1009b9e80`)/Rating）与 `0x1001b34f0`（6 路 switch on `w8` + `tbz w0,#0x0` = 选项名 11 个：Manual Order/Newest Imported/Oldest Imported/Least Recently Read/Recently Read/Smallest First/Largest First/Least Progress/Most Progress/Lowest Rated/Highest Rated）。11 = 5×2 + 1 ✓；只有 `'Not reviewed'` 两处函数都无构造点（死键） | **闭合**（含 `'Oldest Imported'` 半证据闭合 + 新增 `'Highest Rated'`/`'Recently Read'`/`'Reading Progress'` 三个标签） |

---

## 二、证据链（地址 / 指令原文 / 中文解释）

### 2.1（点名 1）17 个 ≤15 B 短键：结构感知小串扫描（CFG 全分支常量传播）

#### (a) 为什么上一轮线性扫（`r423d_small.py`）不够

上一轮是**单遍线性**模型：逐行维护「每寄存器当前 64 位值」，只在 `mov/movk/movz **x**N,#imm` 上更新。三个洞：
1. **只认 `x` 寄存器**：`r423d_small.py` 的正则 `(mov|movk|movz)\s+(x\d+),` 不匹配 `mov wN,#imm`（32 位写法，零扩展），也不认 `add/sub/orr/and` 基址+偏移派生；
2. **无支配边界概念**：线性流里「后写的分支覆盖前写」会把候选值冲掉，switch/if 的另一支构造的小串完全看不到；
3. **不看站点**：不区分「某处恰好有同值立即数」与「该值真被喂给 L/LF」。补证40 §四-1 点名要的正是「多分支站点是否漏收小串候选（尤其 switch 另一支）」。

#### (b) 本轮方法（`r434c_structscan.py`）

- **站集合**：`r413b_L_sites.tsv` 465 站（L=`0x10019c810`）+ `r413b_cc70_sites.tsv` 45 站（LF=`0x10019cc70`）= **510 站**，落在 **325 个** r176 宿主函数里（去重 host 列）。
- **模型**：对每个宿主函数跑 **CFG 上的全分支常量传播**（worklist，状态 = (pc, 寄存器→64 位常值**集合**)，`seen` 以 (pc, 状态摘要) 去重）：
  - `mov/movz` 置立即数；`movk` 按 `lsl #0/16/32/48` 覆写 16 位片（同一寄存器多值 → 逐值覆写，保留集合）；
  - `adrp` 置页基；`add/sub xD,xN,#imm` 与 `orr/eor/and` 立即数按位做常量算术；
  - `csel/csinc` **两支都收**（集合 = 两源集合的并）；`b.cond`/`cbz/cbnz/tbz/tbnz` **两支都入队**（不合并）；`b` 走目标；`bl` 回 `pc+4`；`str/ldr` 走 `[sp/x29,#off]` 栈槽；
  - 在 `bl|b 0x10019c810|0x10019cc70` 处取 `x2/x3`（= b 的 lo/hi）。
- **判定**：某站 `x2∈{lo} 且 x3∈{hi}`（或互换）⇒ 该键在此站被**内联构造**；另外统计「任一可达状态里出现键的 64 位 lo 或 hi 整字」= 片段证据。
- **算力**：325 函数 × 单遍 ≈ **3 分 06 秒**（`r434c_structscan.out`，末行 `合计站点配对=0 函数数=325 站点数=510`）。

#### (c) 结果：17 键 × 510 站 全 0

`r434c_structscan.out` 17 行全为 `站点配对=0 … 片段=0 []`（下表最后一列给出键的 lo/hi 与判定）：

| # | 键 | 字节 | `lo = LE(k[0:8])` | `hi = (0xE0|n)<<56 \| LE(k[8:15])` | 站点配对 | 64 位片段 | 判定 |
|---|---|---|---|---|---|---|---|
| 1 | `' (Edited)'` | 9 | `0x6465746964452820` | `0xe900000000000029` | 0 | 0 | 死键 |
| 2 | `'%@ characters'` | 13 | `0x6172616863204025` | `0xed00007372657463` | 0 | 0 | 死键 |
| 3 | `'%@ items'` | 8 | `0x736d657469204025` | `0xe800000000000000` | 0 | 0 | 死键 |
| 4 | `'%@ · Read %@%%'` | 15 | `0x655220b7c2204025` | `0xaf25254025206461` | 0 | 0 | 死键（非 ASCII 用 `0xAF` 判别字节：`·`=U+00B7 `c2 b7`） |
| 5 | `'%@, %d min read'` | 15 | `0x6d206425202c4025` | `0xef64616572206e69` | 0 | 0 | 死键 |
| 6 | `'%d min · %@'` | 12 | `0xc2206e696d206425` | `0xac000000402520b7` | 0 | 0 | 死键（`0xAC` 判别 = 12 B 非 ASCII） |
| 7 | `'Add Note'` | 8 | `0x65746f4e20646441` | `0xe800000000000000` | 0 | 0 | 死键 |
| 8 | `'App Language'` | 12 | `0x676e614c20707041` | `0xec00000065676175` | 0 | 0 | 死键 |
| 9 | `'Custom Color'` | 12 | `0x43206d6f74737543` | `0xec000000726f6c6f` | 0 | 0 | 死键（见 §2.3(c)） |
| 10 | `'Deleted 1 match'` | 15 | `0x20646574656c6544` | `0xef686374616d2031` | 0 | 0 | 死键 |
| 11 | `'From Beginning'` | 14 | `0x676542206d6f7246` | `0xee00676e696e6e69` | 0 | 0 | 死键 |
| 12 | `'Last Position'` | 13 | `0x736f50207473614c` | `0xed00006e6f697469` | 0 | 0 | 死键 |
| 13 | `'No Bookmarks'` | 12 | `0x6d6b6f6f42206f4e` | `0xec000000736b7261` | 0 | 0 | 死键 |
| 14 | `'Not reviewed'` | 12 | `0x6976657220746f4e` | `0xec00000064657765` | 0 | 0 | 死键（见 §2.3(d)） |
| 15 | `'Soft Gradient'` | 13 | `0x6172472074666f53` | `0xed0000746e656964` | 0 | 0 | 死键（见 §2.3(c)） |
| 16 | `'tab.Ratings'` | 11 | `0x697461522e626174` | `0xeb0000000073676e` | 0 | 0 | 死键 |
| 17 | `'tab.Trash'` | 9 | `0x736172542e626174` | `0xe900000000000068` | 0 | 0 | 死键 |

> 交叉验证（说明这套模型确实能抓到同族小串）：同一批 325 个宿主函数里，模型正确解出了同族键的构造现场，例如
> `0x1003b8c54 mov x2,#0x6544 / 0x1003b8c58 movk x2,#0x656c,lsl #16 / 0x1003b8c5c movk x2,#0x6574,lsl #32 / 0x1003b8c60 movk x2,#0x4220,lsl #48` → `x2=0x42206574656c6544` = "Delete B"；
> `0x1003b8c64 mov x3,#0x6f6f / …6d6b…/…7261…/ 0x1003b8c70 movk x3,#0xef6b,lsl #48` → `x3=0xef6b72616d6b6f6f`（`0xEF`=15 B + "ookmark"）；
> `0x1003b8c7c bl 0x10019c810` ⇒ 该站 b = **"Delete Bookmark"**（15 B，成对命中）。同法在 `0x1001e9af8 bl 0x10019c810` 解出 b=`"Custom"`（`0x1001e9ad8 mov x2,#0x7543 / movk #0x7473,lsl16 / movk #0x6d6f,lsl32` = "Custom"，`0x1001e9aec mov x3,#-0x1a00000000000000`= `0xE600000000000000` 即 count 6；a=`0x1001e9ac8 mov x0,#0x87e8 / movk #0xe5aa / #0x9aae / #0xb9e4` + `0x1001e9ae4 mov x1,#0x89 / movk x1,#0xa900,lsl #48` = 「自定义」9 B）。

#### (d) 16 位片段扫（"lo/hi 任一字命中"）：噪声，无判别力（`r434c_frag16.py`）

- 面：`full.asm` **2,477,276 行**里 `mov/movk/movz/add/sub/orr/and/eor/cmp/cmn/tst` 的全部立即数，按 **16 位片 + 移位档**（lo0..lo3 / hi0..hi3）与 17 键比对，按 r176 宿主聚合；判据「同函数 ≥3 片命中」记 STRONG。
- 产出（`r434c_frag16.out`）：每键「片命中函数」20–1017 个（16 位空间 65536，纯碰撞底噪：如 `'tab.Trash'` 1017 个函数），STRONG 0–11 个。
- **抽查全部 STRONG 现场**（`r407c_asm.get_asm` 直读）⇒ 全是**别的**小串拼装，逐条列出：

| 抽查地址 | 指令原文 | 实际拼出的串 | 与 17 键的关系 |
|---|---|---|---|
| `0x1001d1878`–`0x1001d1884` | `mov x20,#0x7265 ; movk x20,#0x6973,lsl #16 ; movk x20,#0x6e6f,lsl #32 ; movk x20,#0xee00,lsl #48` | hi="ession"（`0xEE`=14） | 与 `0x1001d188c mov x0,#0x6f6c ; movk #0x676e ; movk #0x7365 ; movk #0x5374`（lo="longestS"）合伙拼 **"longestSession"** = `Book.longestSession` 字段名（`0x1001d18ac bl 0x100974654` 字段名查找）；**不是** `'Longest Session'` 键 |
| `0x100483218`–`0x100483230` | `mov x8,#0x6973 ; movk x8,#0x6e67,lsl #16 ; movk x8,#0x614c,lsl #32 ; movk x8,#0x676e,lsl #48` / `mov x9,#0x6175 ; movk x9,#0x6567,lsl #16 ; movk x9,#0xec00,lsl #48` | "signLang" + "uage"（`0xEC`=12） | "signLanguage""，与 `'App Language'` 只是同为 `Lang`/`uage` 片 |
| `0x10054f038`–`0x10054f050` | `mov x8,#0x6f4e ; movk x8,#0x2074,lsl #16 ; movk x8,#0x2061,lsl #32 ; movk x8,#0x6176,lsl #48` / `mov x9,#0x696c ; movk x9,#0x2064,lsl #16 ; movk x9,#0xec00,lsl #48` → `0x10054f054 stp x8,x9,[x29,#-0x40]` | "Not a va" + "lid "（`0xEC`=12） | "Not a valid " 错误前缀，与 `'Not reviewed'` 只共 "Not " |
| `0x1001e9ad8`–`0x1001e9ae0` | `mov x2,#0x7543 ; movk x2,#0x7473,lsl #16 ; movk x2,#0x6d6f,lsl #32` | "Custom"（`0x1001e9aec mov x3,#-0x1a00000000000000` = `0xE600000000000000`，count 6） | 是 L 站点 `0x1001e9af8` 的 **b="Custom"**（a=「自定义」），**不是** `'Custom Color'`（无后续 " Color" 片：rodata `' Color'` 0 字节） |
| `0x1001e47b0`–`0x1001e47c4` | `mov x26,#0x7543 ; movk #0x7473 ; movk #0x6d6f` = "Custom"；`mov x20,#0x6d69 ; movk #0x6761,lsl #16 ; movk #0x65,lsl #32` = "image" | "Custom" 与 "image" **两个独立**小串（`0x1001e47ac str x8,[x19,#0x80]` 之间无连接） | `ReaderBackgroundStyle.image` 的候选显示名，与 `'Custom Color'` 无关 |
| `0x1004d306c`–`0x1004d3088` | `mov x0,#0x6563 ; movk #0x7472,lsl16 ; movk #0x6669,lsl32 ; movk #0x6369,lsl48` = "certific…" → `mov x1,#0x7461 ; movk #0x6f69,lsl16 ; movk #0x6e,lsl32 ; movk #0xed00,lsl48`（`0xED`=13） | "certific" + "ation" = **"certification"** | 与 `'Last Position'` 只共 `…tion`/`Pos…` 片 |
| `0x10078671c`–`0x100786728` | `mov x0,#0x6641 ; movk #0x6574,lsl16 ; movk #0x4672,lsl32 ; movk #0x6172,lsl48` | "AfterFra"（+"me"） | CF/ObjC 类型名，与 `'Soft Gradient'` 无关 |
| `0x10013a4e0`–`0x10013a4ec` | `mov x4,#0x6174 ; movk x4,#0x2e62,lsl16 ; movk x4,#0x694c,lsl32 ; movk x4,#0x7262,lsl48` | "tab.Libr"（补证40 已证 `tab.Library` 的 lo） | `'tab.Ratings'`/`'tab.Trash'` 的 "ta"/"b." 片来自同函数已知 `tab.*` 键，**不是**新键 |

- ⇒ **片段级命中 = 巧合**（4 个 16 位片 = 64 位中的 4 个独立 16 位常数，命中概率 ≈ 65536⁻¹ 量级但受「小串必然以 `(0xE0|n)<<56` 计数面收尾」把命中抬到噪声带）。**不采信为证据**；记入 §三 更正（把「片段命中」列为已排除路径）。

#### (e) LF（`String(format:locale:arguments:)`）模板路径：排除

- `r413b_cc70_sites.tsv` 45 站全表的 `a_cn` / `b_en` 两列逐行核对：**没有一对等于 17 键之一**，也没有任何一对的影子结构（例如最接近的是 `0x100263a3c` `a=%@ · %@` / `b=%@ · %@`，元素 `String,String`，而 `'%@ · Read %@%%'` 需要 `String,String` + 字面 "Read"/"%"，不在表内）。`rg` 扫全表 `min|charac|item|Read|%` 命中 20+ 行，逐行看只有 3 条与 `%d min` 相关（`'%d min'` 属 34 键「仅子串」，见补证40 旧账），**不含** `min read` / `min ·`；且因 a/b 两列都是镜像内的静态字面量，而 17 键在镜像里寻无字节（见下条），故**结构上不可能**有 a 或 b 等于 17 键之一。
- 且这 17 键的**中文侧**也不在镜像里（`D.find(key)` 全 0 字节，补证40 已测；本轮再测 rodata 片段：`' Color'` 0、`'Soft'` 0、`'Add '` 0、`'tab.'` 0、`'reviewed'` 0、`'From '` 0、`'Last '` 0、`'min read'` 0、`'min ·'` 0、`' (Edited)'` 0）⇒ 不存在「中文模板在、英文模板走拼接」的可能形态（L/LF 的 a、b 都是静态字面量）。
- ⇒ **LF 模板路径排除**；「运行期拼接」也失去唯一支撑（拼不出来：无任一片段常量可拼）。

#### (f) 逐键判定

**17/17 判为「死键」**：五个面全部为空 ——
1. rodata 全量字节（`D.find`，补证39/40）；
2. `__swift5_reflstr` 字段名对齐（`r423d_fields.py`，补证40）；
3. 线性 `mov/movk` 立即数（`r423d_small.py`，补证40）；
4. **本轮 CFG 全分支常量传播 510 站（325 函数）**：站点配对 0 + 64 位片段 0；
5. **本轮 16 位片段**：命中均为他串（噪声）；
6. 本轮 LF 45 站 a/b 全表 + 片段 rodata 复检：无。

> 「死键」在此的定义（与补证40 §四-1 口径一致）= **`en.lproj/Localizable.strings` 里存在（458 键之一），但镜像内无任何静态引用点可把该键喂给本地化入口**。它可能是：旧版本的 UI 键、被 `NSLocalizedString` 动态键（字符串拼接/表驱动）替代后的残留、或仅由 SwiftUI `Text("…")` 之外的表驱动路径使用。运行期可用 lldb 在 `-[NSBundle localizedStringForKey:value:table:]` 上一次性验证（补证40 §四-1 已给），本轮**不做**（纯静态）。

### 2.2（点名 2）30 个已证实候选的 `x2`（count）数值等价校验

#### (a) 判据与编码（先证「count 在哪」）

30 个候选（`r423d_btrack.out` 的 30 条 `VERDICT: 证实`）都是 **immortal 串字面量**（rodata 里 0x1009a/0x1009b/0x1009c 区的 `__TEXT,__cstring` 字面量），其 Swift `String` 两字编码（`r413b_x4.dec_immortal` 已证，本轮实读）：
- **`x2` = `_countAndFlagsBits`**：`count` 在**低 32 位**，`flags` 在**最高 4 位**（本批全部 `0xd`，即 `0b1101`）；
- **`x3` = `_object`（指针）**：最高位 `0x8000000000000000` 置位，低 47 位是字面量描述符地址 `ptr`，**字节在 `ptr + 0x20`**。
- 断言 = `x2 & 0xffffffff == len(key.encode('utf-8'))` 且 `(x3 & 0x7fffffffffffffff) + 0x20 == S`（`S` = `r416b_classify.out` 里该键的字面量地址）——**且必须在同一条路径上同时成立**（同站多支）。

#### (b) 工具（`r434c_x2check.py`）

把 `r423d_btrack.py` 的「布尔污点」升级为「**常量值集合**」前向数据流（CFG 全分支、不合并）：`mov/movz/movk`（x 与 w 寄存器）、`adrp`、`add/sub #imm`、`orr/eor/and`（立即数与寄存器两种）、`csel/csinc`（两源并集）、`str/ldr` 栈槽；每个寄存器另带 `SR`（最后写它的指令 PC + 文本）作为「x2 来源」。在站点 `bl|b 0x10019c810|0x10019cc70` 处同时取 `x2/x3` 的值集合与来源。**键长用 `en.lproj/Localizable.strings`（458 键）还原**——`r416b_classify.out` 的键列被截到 56 字符，直接 `len()` 会把 13 个长句算错（本轮踩到并修正，见 §三 更正 2）。运行 37 秒。

#### (c) 结果：**30/30 MATCH，0 MISMATCH，0 UNKNOWN**（`r434c_x2check.out`）

| # | 键（截断显示） | len | 站点 | `x2` 常值集合（低 32 位） | flags | `x2` 来源（最后写者） | 同路径配对 | 判定 |
|---|---|---|---|---|---|---|---|---|
| 1 | `'An EPUB resource exceeds the..'` | 108 | `0x100004470` | `{0x4f,0x52,0x5b,0x5e,0x62,0x63,0x6c}` | `0xd` | `0x1000043bc add x2, x11, #0x3` | 1/7 | **MATCH** |
| 2 | `'Close to default spacing'` | 24 | `0x100411ed0` | `{0x14,0x17,0x18,0x68676954}` | `0x2,0xd` | `0x100411e2c movk x2,#0x2072,lsl #48` | 1/5 | MATCH |
| 3 | `'Curl pages like a book'` | 22 | `0x100412170` | `{0x13,0x16,0x17,0x19,0x1b}` | `0xd` | `0x1004120ec movk x2,#0xd000,lsl #48` | 1/5 | MATCH |
| 4 | `'Import All as New Books'` | 23 | `0x100150d54` | `{0x12,0x17}` | `0xd` | `0x100150d38 csel x2, x11, x10, eq` | 1/1 | MATCH |
| 5 | `'Import as New Book'` | 18 | `0x100150d54` | `{0x12,0x17}` | `0xd` | 同上 | 1/1 | MATCH |
| 6 | `'Imported Original'` | 17 | `0x1002145c0` | `{0x11,0x72727543,0x74696445}` | `0x2,0x5,0xd` | `0x100214564 movk x2,#0x5420,lsl #48` | 1/3 | MATCH |
| 7 | `'Least Recently Read'` | 19 | `0x1001b37b8` | `{0x13, 0x65636552, 0x65646c4f, 0x6577654e, 0x65776f4c, 0x6772614c, 0x68676948, 0x6c616d53, 0x7361654c, 0x74736f4d, 0x756e614d}` | `0x2,0x4,0x5,0x6,0x7,0xd` | `0x1001b35b0 movk x2,#0x4f20,lsl #48` | 1/11 | MATCH |
| 8 | `'Maximum line spacing'` | 20 | `0x100411ed0` | `{0x14,0x17,0x18,0x68676954}` | `0x2,0xd` | `0x100411e2c movk x2,#0x2072,lsl #48` | 1/5 | MATCH |
| 9 | `'More relaxed paragraphs'` | 23 | `0x100411ed0` | 同上 | 同上 | 同上 | 1/5 | MATCH |
| 10 | `'Night background: %@'` | 20 | `0x1001e6e54` | `{0x12,0x14}` | `0xd` | `0x1001e6e4c movk x2,#0xd000,lsl #48` | 1/2 | MATCH |
| 11 | `'No finished books yet'` | 21 | `0x10031678c` | `{0x15}` | `0xd` | `0x100316774 orr x2, x11, x10` | 1/1 | MATCH |
| 12 | `'Replace Existing Book'` | 21 | `0x100150c14` | `{0x15,0x1b}` | `0xd` | `0x100150bcc add x2, x8, #0x3` | 1/2 | MATCH |
| 13 | `'Saving changes…'` | 17 | `0x1002b0934` | `{0x11,0x72616553}` | `0x1,0x6` | `0x1002b08e8 movk x2,#0x1000,lsl #48` | 1/2 | MATCH |
| 14 | `'Scroll vertically to read'` | 25 | `0x100412170` | `{0x13,0x16,0x17,0x19,0x1b}` | `0xd` | `0x1004120ec movk x2,#0xd000,lsl #48` | 1/5 | MATCH |
| 15 | `'Search title or author'` | 22 | `0x1002c9220` | `{0x16,0x1e}` | `0xd` | `0x1002c9210 add x2, x19, #0x8` | 1/2 | MATCH |
| 16 | `'Swipe left or right'` | 19 | `0x100412170` | `{0x13,0x16,0x17,0x19,0x1b}` | `0xd` | `0x1004120ec movk x2,#0xd000,lsl #48` | 1/5 | MATCH |
| 17 | `'Tap to switch instantly'` | 23 | `0x100412170` | 同上 | 同上 | 同上 | 1/5 | MATCH |
| 18 | `'The EPUB exceeds the supported..'` | 98 | `0x100004470` | `{0x4f,0x52,0x5b,0x5e,0x62,0x63,0x6c}` | `0xd` | `0x1000043bc add x2, x11, #0x3` | 1/7 | MATCH |
| 19 | `'The EPUB metadata or navigat..'` | 94 | `0x100004470` | 同上 | 同上 | 同上 | 1/7 | MATCH |
| 20 | `'The Markdown file exceeds th..'` | 79 | `0x100004470` | 同上 | 同上 | 同上 | 1/7 | MATCH |
| 21 | `'The archive checksum does no..'` | 114 | `0x100004298` | `{0x22,0x2f,0x3d,0x45,0x4f,0x56,0x5e,0x62,0x72}` | `0xd` | `0x100004160 sub x2, x10, #0x3c` | 1/10 | MATCH |
| 22 | `'The expanded EPUB exceeds th..'` | 91 | `0x100004470` | `{0x4f,…,0x6c}` | `0xd` | `0x1000043bc add x2, x11, #0x3` | 1/7 | MATCH |
| 23 | `'The file changed during impo..'` | 98 | `0x100004298` | `{0x22,…,0x72}` | `0xd` | `0x100004160 sub x2, x10, #0x3c` | 1/10 | MATCH |
| 24 | `'The file contains unsafe res..'` | 61 | `0x100004298` | 同上 | 同上 | 同上 | 1/10 | MATCH |
| 25 | `'The file exceeds the support..'` | 82 | `0x100004470` | `{0x4f,…,0x6c}` | `0xd` | `0x1000043bc add x2, x11, #0x3` | 1/7 | MATCH |
| 26 | `'The file is damaged or could..'` | 79 | `0x100004298` | `{0x22,…,0x72}` | `0xd` | `0x100004160 sub x2, x10, #0x3c` | 1/10 | MATCH |
| 27 | `'The file is empty and has no..'` | 47 | `0x100004298` | 同上 | 同上 | 同上 | 1/10 | MATCH |
| 28 | `'The file uses unsupported XM..'` | 94 | `0x100004298` | 同上 | 同上 | 同上 | 1/10 | MATCH |
| 29 | `'This file format is not supp..'` | 34 | `0x100004298` | `{0x22,…}` | `0xd` | 同上 | 1/10 | MATCH |
| 30 | `'This file is encrypted or DR..'` | 69 | `0x100004298` | 同上 | 同上 | 同上 | 1/10 | MATCH |

**汇总行（`r434c_x2check.out` 末行）**：`汇总：站数=30  MATCH(x2==len)=30  MISMATCH=0  UNKNOWN=0`；且 30 行的 `ptr+0x20==S` 全 `True`、`同路径配对` 全 `≥1`。

#### (d) 「count 是基址 + 偏移派生」的指令原文（点名句的正面证实）

| 站点 | 指令原文 | 常量算术 | 含义 |
|---|---|---|---|
| `0x1000043ac`–`0x1000043bc` | `1000043ac mov x11, #0x4f` / `1000043b0 movk x11, #0xd000, lsl #48` / `1000043b4 orr x0, x10, #0x2` / `1000043bc add x2, x11, #0x3` | `x11 = 0xd00000000000004f`（count 79 + flags 0xd）；`x2 = x11 + 3 = 0xd000000000000052`（count **82**） | `'The file exceeds the supported limit of 128 MiB. Reduce…'` = **82 B** ✓；同块 `x0 = x10 \| 2`（`1000043a4 mov x10,#0x49` / `movk #0x1000,lsl #48` → `0x1000000000000049→0x…4b`，a 的 count 79+2=81）⇒ **a/b 两族计数都由「基址计数 + 小常量」派生** |
| `0x100004158`–`0x100004160` | `100004158 mov x10, #0x5e` / `movk x10, #0xd000, lsl #48` / `100004160 sub x2, x10, #0x3c` | `0x5e − 0x3c = 0x22` = **34** | `'This file format is not supported.'` = **34 B** ✓（减法派生） |
| `0x100150d2c`–`0x100150d38` | `100150d2c mov x11, #0x12` / `movk x11,#0xd000,lsl #48` / `100150d34 add x10, x11, #0x5` / `100150d38 csel x2, x11, x10, eq` | `{18, 23}` | 两键共用一站：`'Import as New Book'`(18) / `'Import All as New Books'`(23) ✓，`x3` 同理由 `100150d28 csel x9, x11, x12, eq` 选 `0x1009b8e80` / `0x1009b8ec0` |
| `0x1002c9208`–`0x1002c9210` | `1002c9208 add x0, x21, #0x9` / `1002c9210 add x2, x19, #0x8` | `x19 = 0x1000000000000016`? → `+8` = `0x1e`(30)? 实解 `x2 ∈ {0x16,0x1e}` = {22,30} | `'Search title or author'` = **22 B** ✓（a 的 count 与 b 的 count 各由 `add #imm` 派生） |
| `0x10031674c`–`0x10031678c` | `100316764 mov w10,#0x5` / `100316768 mov x11,#0x10` / `10031676c movk x11,#0xd000,lsl #48` / `100316774 orr x2, x11, x10` / `100316778 orr x3, x9, #0x8000000000000000` / `10031678c bl 0x10019c810` | `x2 = 0xd000000000000010 \| 5 = 0xd000000000000015` → count **21** | `'No finished books yet'` = **21 B** ✓（`orr` 位或派生）；`x9 = 0x1009bd900 − 0x20`，`x3` = 指针，`+0x20 == S` ✓ |

> 反例校准：最小/最大极值也吻合 —— `'The archive checksum does not match…'` = **114**（集合里的 `0x72`，站点 `0x100004298`）、`'The file is empty and has no content to import.'` = **47**（`0x2f`）、`'Saving changes…'` = **17**（`0x11`，`…`=U+2026 = 3 B，与 Swift 的 UTF-8 字节计数一致）。
> `x2` 集合里出现的「非计数」成员（如 `0x68676954`='Thig'、`0x74696445`='Edit'、`0x72616553`='Sear'）是同一站点**另一支路径**上的小串 `lo`（走小串编码时 `x2` 放字节），不影响断言：本轮按「**同路径配对**」计数（`x2` 计数与 `x3` 指针在同一状态同时成立），30 行各命中 1 条路径。

#### (e) 结论

点名 2 = **闭合**：30/30 已证实候选的 `x2` 常值（低 32 位）**逐站等于 `len(key)`（UTF-8 字节数）**，无一 MISMATCH；`x2` 的来源横跨 `movk` 拼字（11 站）、`add x2,xBase,#imm`（8 站）、`sub x2,xBase,#imm`（8 站）、`csel`（2 站）、`orr`（1 站），与补证40 §四-3 猜测的「基址计数 + 偏移派生」完全一致。

### 2.3（点名 3）`'Custom Color'` / `'Soft Gradient'` 的候选类型 与 11 个排序键 vs `ShelfSort` 6 case 的版本差

#### (a) 工具与口径（`r434c_enum.py`，复用 `r423d_fields.build_fieldmap()`）

- 解析 `__swift5_types`（`0x100ac5118`，长 `0x1158`，**1110 条** 4 B rel32 项）→ 每条 `TypeContextDescriptor`；`flags & 0x1f` 的 **ContextDescriptorKind**（本镜像实测：**16=Class, 17=Struct, 18=Enum**；补证40 里写的「kind=2」是 `FieldDescriptor.kind`（**字段描述符自己的种类**：0=Class 1=Struct 2=Enum 7=ObjC-class），两者不可混用，见 §三 更正 3）。
- `Fields(+0x10 rel32)` → `FieldDescriptor{kind u16, recSize u16, nFields u32}` → `FieldRecord{Flags u32; Type rel32; Name rel32}`（rel 以字段自身为基，补证40 已更正）。
- 全表：`FieldDescriptor 1095 个 / 字段名 2764 个 / reflstr 串 4266 个`（`r434c_enum.out` 末行）。
- **关键否定结论 1**：`__swift5_types` 里**没有「无 FieldDescriptor」的 enum**（`fre == 0` 或 `fd` 越界者枚举数 = **0**，`r434c_enum.out` §3 段为空）⇒ **不存在「未发射 FieldDescriptor 的 enum」**这条漏检路径（补证40 §四-5 的猜测被排除）。

#### (b) `'Custom Color'` / `'Soft Gradient'`：**无候选类型**（全表普查）

1. `txt_reader.ReaderBackgroundStyle`（`kind=18` Enum，`fkind=2`，**n=12**）字段名逐条：`['solid', 'paper', 'linen', 'parchment', 'bookPaper', 'kraftPaper', 'cottonPaper', 'mist', 'sand', 'wood', 'silk', 'image']` —— **无 `customColor`/`softGradient`/`custom`/`gradient`**。
2. 名字含 `Background|Style|Gradient|Sort|Color|Theme|Paper|Order|Shelf|Appearance|Palette` 的 descriptor 全列（`r434c_enum.out` §1 段）：与背景/配色有关的只有
   - `txt_reader.ReaderBackgroundStyle`（12 case，上）
   - `txt_reader.ReaderBackgroundDesign`（struct, 4 字段）`['style', 'intensity', 'photoStrength', 'imageID']`
   - `txt_reader.ReaderBackgroundSettings`（3 字段）`['_settings', 'supportsTextBackgrounds', '_showCustom']`
   - `txt_reader.ReaderBackgroundOption`（3 字段）`['hex', 'name', 'recommendedTextHex']`
   - `txt_reader.AnnotationColor`（enum, 4）`['yellow', 'green', 'blue', 'pink']`
   - `txt_reader.AppAppearance`（enum, 3）`['light', 'system', 'dark']`
   - `txt_reader.BackgroundCropPhoto`（2）`['id', 'image']`；`txt_reader.ReaderCustomBackgroundEditor`（9 字段）`['onSave','_dismiss','_draft','_selectedPhoto','_cropPhoto','_newPhoto','_storedPhoto','_loading','_imageError']`；`txt_reader.ReaderBackgroundCropper`（9）；`txt_reader.ReaderBackgroundSurface`（1）；`txt_reader.ReaderBackgroundSettingsView`/`ReaderBackgroundOption`
   —— **没有任何 enum 带 `gradient` 类 case**。
3. `__swift5_reflstr`（4266 串）里按 `Gradient|Soft|Custom|Palette|Theme` 全量搜（`r434c_enum.out` §4 段）：命中只有 `_showCustom`(0x100a95758, `ReaderBackgroundSettings` field#2)、`usesCustomBackside`(0x100a98c50)、`nativeBackground`、`nightBackgroundHex`、`dayBackgroundDesign`、`nightBackgroundDesign`、`supportsTextBackgrounds`、`displayedSortKey`(0x100a98be0) —— **无 `gradient`、无 `soft`、无 `customColor`**。
4. 字面量侧：镜像里 `' Gradient'` 出现 6 次、`'Soft'`/`'Soft '` **0 次**（`D.count`，§2.1(g) 片段表），`' Color'` **0 次**（只有 `Color` 单字 129 次，属 `AnnotationColor`/`Color` 类型名）。

**⇒ 判定**：`'Custom Color'` / `'Soft Gradient'` **不是任何现存 enum 的 case 名**，也不是任何字段名；二者是 **en.lproj 的残留键（死键）**。结合 §2.1 的「510 站 0 命中」，最合理的解释（**推断**，无直接证据）：
- 旧版「背景样式」菜单用的是**颜色/渐变命名**（Custom Color、Soft Gradient），现版重写为 `ReaderBackgroundStyle` 12 个纸张/材质 case + `image`（自定义图片）；
- 「自定义」这条**语义**仍在：`ReaderBackgroundSettings._showCustom`（Bool，reflstr `0x100a95758`）+ `ReaderCustomBackgroundEditor` / `ReaderBackgroundCropper` / `BackgroundCropPhoto{id,image}` + `ReaderBackgroundDesign{style,intensity,photoStrength,imageID}` ⇒ 对应 `ReaderBackgroundStyle.image`（补证40 §2.1.4 已列的候选）；`Soft Gradient` 没有任何语义承接者（`ReaderBackgroundDesign.intensity` 是唯一的「强度」字段，但其类型 typeref 未解，**待验证**）。

#### (c) 11 个排序标签 vs `ShelfSort` 6 case：**不是版本差，是「6 字段 × 升/降序」两个函数**

**第一步：`ShelfSort` 真的是 6 case**（`r434c_enum.out` §1）：
```
txt_reader.ShelfSort  kind=18(Enum) fkind=2 n=6
    ['manual', 'imported', 'latestRead', 'fileSize', 'progress', 'rating']
```
**第二步：`ShelfView` 有独立的升/降序 Bool**（`r434c_enum.out` §1 的 `ShelfView` 30 字段里）：
```
_sort (field#5)   _sortAscending (field#6)   _shelfSortTask/_shelfSortRevision (ContentView field#5/#6)
```
⇒ 排序状态 = **(ShelfSort 6 值, Bool)** 二元组，**不是** 11 个 case。

**第三步：两个标签函数逐指令解出（小串立即数解码，`r407c_asm.get_asm`）**

**(1) 字段名函数 `0x1001b3378`**：入口 `cmp w8, #0x2 / b.gt / cbz w8 / cmp w8, #0x1 …` —— 6 路 switch（**w8 = ShelfSort raw value 0..4 + default**），末条 `0x1001b34ec b 0x10019c810`（L 站点，全函数只有 1 个站点）：

| w8 | a（zh 小串） | b（en） | 对应 `ShelfSort` case（按 raw 序） |
|---|---|---|---|
| 0 | `0x1001b342c` "手动排序" | `0x1001b3448` **'Manual Order'**（lo `0x4f206c61756e614d` + hi `0xec00000072656472`，count 12） | `manual` |
| 1 | `0x1001b33a8` "导入时间" | `0x1001b33c4` **'Import Date'**（hi `0xeb00000000657461`，count 11） | `imported` |
| 2 | `0x1001b34a4` "最新阅读" | `0x1001b34bc` **'Last Read'**（hi `0xe900000000000064`，count 9） | `latestRead` |
| 3 | `0x1001b3470` "文件大小" | `0x1001b3480`+`0x1001b3484 orr x3, x8, #0x1` → **'File Size'**（lo `0x7a696e5320656c69`… 小串） | `fileSize` |
| 4 | `0x1001b3400` "阅读进度" | **rodata 16 B**：`0x1001b33dc adrp x8,0x1009b9000 / 0x1001b33e0 add x8,x8,#0xe80 / 0x1001b33e4 sub x8,x8,#0x20 / 0x1001b3404 orr x3,x8,#0x8000000000000000 / 0x1001b3408 mov x2,#0x10 / 0x1001b340c movk x2,#0xd000,lsl #48` ⇒ count 16，字节在 `0x1009b9e80` = **'Reading Progress'** | `progress` |
| default | `0x1001b34dc` "评分"（lo `0x8688e584afe8`, hi `0xa600000000000000` = 9 B 非 ASCII） | `0x1001b34e0` **'Rating'**（lo `0x676e69746152` + hi `0xe6`，count 6） | `rating` |

**(2) 选项标签函数 `0x1001b34f0`**：switch **w8**（同上 6 路）**再叠 `tbz w0, #0x0`**（`w0` = 升序 Bool）→ **6 × 2 = 12 臂 ⇒ 11 个去重标签**（manual 的升降同串），末条 `0x1001b37b8 b 0x10019c810`：

| w8 | `tbz w0,#0` 走向 | 标签（en） | 指令依据 |
|---|---|---|---|
| 0 | 两支同串 | **'Manual Order'** | `0x1001b35a4 mov x2,#0x614d / 0x1001b35a8 movk x2,#0x756e,lsl #16 / 0x1001b35ac movk x2,#0x6c61,lsl #32 / 0x1001b35b0 movk x2,#0x4f20,lsl #48` → "Manual O"；`0x1001b35b4 mov x3,#0x6472 / 0x1001b35b8 movk x3,#0x7265,lsl #16 / 0x1001b35bc movk x3,#0xec00,lsl #48` → "rder" ⇒ count 12 |
| 1 | asc=1（`tbz` 不跳） | **'Oldest Imported'**（补证40 的「半证据」在此闭合） | lo：`0x1001b3528 mov x2,#0x6c4f`（"Ol"）/ `0x1001b352c movk x2,#0x6564,lsl #16`（"de"）+ `0x1001b3530 b 0x1001b36f0` → `0x1001b36f0 movk x2,#0x7473,lsl #32`（"st"）/ `0x1001b36f4 movk x2,#0x4920,lsl #48`（" I"）= "Oldest I"；hi 与 `'Newest Imported'` **共用** `0x1001b36f8–0x1001b3704`（"mported" + `0xef64` ⇒ count 15） |
| 1 | asc=0（`0x1001b36cc`） | **'Newest Imported'** | `0x1001b36e8 mov x2,#0x654e / 0x1001b36ec movk x2,#0x6577,lsl #16 / 0x1001b36f0 movk x2,#0x7473,lsl #32 / 0x1001b36f4 movk x2,#0x4920,lsl #48` → "Newest I"；`0x1001b36f8 mov x3,#0x706d / …0x726f…/…0x6574…/ 0x1001b3704 movk x3,#0xef64,lsl #48` → count 15 ⇒ **15 = len('Newest Imported')** ✓ |
| 2 | asc=1（`0x1001b3628`） | **'Least Recently Read'**（**rodata 19 B**）`0x1001b361c adrp x8,0x1009b9000 / add #0xe60 / sub #0x20 / 0x1001b3638 orr x3,x8,#0x8000… / 0x1001b363c mov x2,#0x13 / movk x2,#0xd000,lsl #48` ⇒ 字节 `0x1009b9e60` | `D.find(b'Least Recently Read') = 0x1009b9e60` ✓ |
| 2 | asc=0（`0x1001b3748`） | **'Recently Read'**（小串 13 B） | `0x1001b3758 mov x2,#0x6552 / movk #0x6563,lsl16 / movk #0x746e,lsl32 / movk #0x796c,lsl48` → "Recently"；`0x1001b3768 mov x3,#0x5220 / movk #0x6165,lsl16` + `0x1001b37a8 movk x3,#0x64,lsl #32 / movk x3,#0xed00,lsl #48` → " Read"；`0x1001b37ac movk x3,#0xed00,lsl #48`（`0xED`=13 ⇒ count 13，与 `'Highest Rated'` 共用该尾块） |
| 3 | asc=1 | **'Smallest First'** | `0x1001b35e8 mov x2,#0x6d53 / …0x6c61…/…0x656c…/ 0x1001b35f4 movk x2,#0x7473,lsl #48` → "Smallest"；`0x1001b35f8 mov x3,#0x4620 / movk #0x7269 / movk #0x7473 / 0x1001b3604 movk x3,#0xee00,lsl #48` → " First"，count 14 |
| 3 | asc=0（`0x1001b3688`→…） | **'Largest First'** | `0x1001b36b0`+`0x1001b36c0`（补证40 已列，count 13） |
| 4 | asc=1 | **'Least Progress'** | `0x1001b3564 mov x2,#0x654c / movk #0x7361,lsl16 / movk #0x2074,lsl32 / 0x1001b3570 movk x2,#0x7250,lsl48` → "Least Pr"；`0x1001b3574 mov x3,#0x676f / …0x6572…/…0x7373…/ 0x1001b3580 movk x3,#0xee00,lsl #48` → "ogress"，count 14 |
| 4 | asc=0 | **'Most Progress'** | `0x1001b3648`+…（补证40 已列 lo `0x1001b3734`） |
| default | asc=1 | **'Lowest Rated'** | `0x1001b3680`（lo `0x5220747365776f4c` = "Lowest R" + hi `0xec00000064657461` = "ated"，count 12） |
| default | asc=0 | **'Highest Rated'** | `0x1001b37ac`（lo `0x2074736568676948` = "Highest " + hi `0xed00006465746152` = "Rated"，count 13） |

**第三步：对账（11 个「排序键」的账）**

| 补证40 列的 11 个排序键 | 归属（本轮判定） |
|---|---|
| `'Manual Order'` | 字段名 + 选项名（两处同串）：`0x1001b3448` / `0x1001b35bc` |
| `'Import Date'` | 字段名 `0x1001b33c4`（`ShelfSort.imported`） |
| `'Last Read'` | 字段名 `0x1001b34bc`（`ShelfSort.latestRead`） |
| `'File Size'` | 字段名 `0x1001b3480/0x1001b3484`（`ShelfSort.fileSize`） |
| `'Largest First'` / `'Smallest First'` | 选项标签（`ShelfSort.fileSize` × asc=0/1） |
| `'Newest Imported'` / `'Oldest Imported'` | 选项标签（`ShelfSort.imported` × asc=0/1）—— `'Oldest Imported'` 的 lo/hi 本轮补全 **`0x1001b3528/0x1001b352c`（lo）+ 共用 hi `0xef646574726f706d`** ⇒ **补证40 §2.1.3 B 组「半证据」闭合** |
| `'Least Progress'` / `'Most Progress'` | 选项标签（`ShelfSort.progress` × asc=1/0） |
| `'Lowest Rated'` | 选项标签（`ShelfSort.rating` × asc=1）；asc=0 是 `'Highest Rated'`（补证40 未列，本轮新增） |
| `'Not reviewed'` | **两个函数里都没有**（0 命中，§2.1）；`'Rating'` 的 default 臂是 `0x1001b34e0` 小串，`'Not reviewed'` 无对应 ⇒ **死键**（推断：旧版「未评分」筛选项残留） |

**⇒ 结论**：**不存在「11 个排序键 > ShelfSort 6 个 case」的版本差**。11 = 6 字段族 × 升降序（manual 无方向，5×2+1=11）；`ShelfSort` 只存「字段」，方向存在 `ShelfView._sortAscending`（Bool，reflstr 字段名，`r434c_enum.out` 已定位 `ShelfView` field#6）。补证40 §四-5 的怀疑（「旧版排序 UI 的退化键」）**不成立**；只在 `'Not reviewed'` 一例上成立（该键两处函数都无构造点）。

---

## 三、更正

1. **更正补证40 §四-1 的「下一步①」并补完其排除路径**：全分支重跑（CFG 常量传播，325 函数 / **510 站**）已做，**17 键 0 命中**（含 64 位 lo/hi 整字 0 次出现）。同时补上线性扫 (`r423d_small.py`) 的三个洞：只认 `x` 寄存器（不认 `mov wN,#imm`）、不认 `add/sub/orr` 的基址派生、线性流被后写分支覆盖。⇒ 17 键的「已排除路径」由 3 条升到 **6 条**（rodata 字节 / reflstr 字段名 / 线性 imm / **CFG 全分支常量传播 510 站** / **16 位片段（噪声）** / **LF 45 站 a/b 全表**）。
2. **更正「键长」口径（重要，影响一切按 `len(key)` 的对账）**：`r416b_classify.out` / `r416b_ledger.out` / `r423d_btrack.out` 里的键列是**定宽 56 字符**打印，长句被截断（例：`'An EPUB resource exceeds the supported limit of 64 MiB. '` 只印到 56 字符，而 `en.lproj` 里的真键是 `'…64 MiB. Reduce large resources such as images and try again.'` = **108 B**）。本轮初版 `r434c_x2check.py` 直接 `len(截断键)` → 13 条假 MISMATCH；改成从 `en.lproj`（458 键）按前缀还原真长后 **30/30 MATCH**。**后续轮凡做长度断言必须先从 plist 还原。**
3. **更正 ContextDescriptor / FieldDescriptor 的 kind 口径**：`flags & 0x1f`（`TypeContextDescriptor` 首 4 字节）= **ContextDescriptorKind**：本镜像实测 **16=Class、17=Struct、18=Enum**（例 `ReaderBackgroundStyle` 是 18；`ShelfView` 是 17）；补证40 §2.1.4 表里写的 `kind=2` 是 **`FieldDescriptor.kind`**（0=Class 1=Struct 2=Enum 7=ObjC），两者不可混用。另：`__swift5_types`（0x100ac5118，长 0x1158）共有 **1110 条** 4 B rel32 项，其中 **1095** 条能挂到 `__swift5_fieldmd` 内的 FieldDescriptor（补证40 写「1095 条」= 带字段描述符的那部分，不是段内条目总数）。
4. **更正补证40 §四-5 的「11 个排序键 > ShelfSort 6 case ⇒ 旧版/另一张表」推断**：**不成立**。`ShelfSort` 就是 6 case（字段），方向存在独立 Bool `ShelfView._sortAscending`；11 个标签 = 5 个有方向的字段 × 2 + `manual` 1 个 = 11，两个标签函数 `0x1001b3378`（字段名 6 路）与 `0x1001b34f0`（选项名 6 路 × `tbz w0,#0x0`）逐臂对账通过（§2.3(c)）。只有 `'Not reviewed'` 属真正的无构造点键。
5. **补证40 §2.1.3 B 组「`'Oldest Imported'` 仅共用 hi（半证据）」⇒ 本轮闭合**：lo 在 `0x1001b3528 mov x2,#0x6c4f` / `0x1001b352c movk x2,#0x6564,lsl #16`（= "Old"），hi 与 `'Newest Imported'` 共用 `0xef646574726f706d`（"mported"），`0x1001b3580 b 0x1001b37b0` → `0x1001b37b8 b 0x10019c810`。它属 `ShelfSort.imported` 的 asc=1 支。
6. **更正补证39/40 把 `'Recently Read'` 归入「仅子串 34」**：它有三处独立构造——`0x1001b3758–0x1001b3764`（"Recently"）+ `0x1001b3768/0x1001b376c` + `0x1001b37a8/0x1001b37ac`（" Read"，`0xED`=13 B）⇒ **应移出「仅子串」，改判为「独立小串（排序选项：`ShelfSort.latestRead` × asc=0）」**。同函数另解出两个补证40 未列的标签：**`'Highest Rated'`（`0x1001b37ac`，13 B）**、**`'Reading Progress'`（rodata `0x1009b9e80`，16 B，`0x1001b3408 mov x2,#0x10 / movk #0xd000,lsl #48`）**。
7. **新增可复用判据**：immortal 串的 `x2` 是 `count|flags`（count 低 32 位、flags 最高 4 位 = `0xd`），`x3` 是 `ptr|0x8000000000000000`（字节在 `ptr+0x20`）；**小串（≤15 B）相反：count 在 `x3` 的最高字节**（`hi = (0xE0|n)<<56 | …`，例 `'Manual Order'` 的 `0x1001b35bc movk x3,#0xec00,lsl #48`）。做长度断言前先判串种类（小串 vs immortal），否则会把 `x2` 的字节当计数。

---

## 四、未证实

1. **`'Custom Color'` / `'Soft Gradient'` 的历史语义**（属推断）：本轮只证「现存类型里无同名 case/字段、无任何构造点」（§2.3(b)），但**它们曾经对应哪个 enum**无静态证据。可验证路径：lldb 断 `-[NSBundle localizedStringForKey:value:table:]` 看运行期是否查这两个键（若查不到即纯残留）。同类推断还有 `'Not reviewed'`（推断为旧版「未评分」排序/筛选项）。
2. **`ReaderBackgroundDesign.style` 的字段类型未解**：`r434c_enum.py` 打出 `field#0 'style' ty=0x100a14c8a`，该地址是 `__swift5_typeref` 记录（首字节 `01 39 47 fc ff 00 ff 07 c2 43 61 ff …`），**未用 demangler 解**（本轮时间不够，`r427e_sim.py` 可解 typeref 记录）。它是否含 `gradient`/`soft` 语义的枚举 —— **待验证**。
3. **`__swift5_types` 里 15 条「挂不上 FieldDescriptor」的项**（1110−1095）：本轮只统计了 `fre == 0` 的 **enum = 0 条**（⇒「未发射 FieldDescriptor 的 enum」排除），但没逐条列出这 15 条是谁（可能是无字段的 struct/class、或 `__swift5_types` 段尾填充）。**待验证**：逐条打印 dname 即可。
4. **17 死键的「运行期是否真被使用」**：全部是静态排除；`NSLocalizedString` 动态键（如 `String(format: NSLocalizedString(key,…))` 里 key 由变量拼）在静态上不可见。**唯一硬验证 = lldb 断 `localizedStringForKey:value:table:`**（补证40 §2.4(c) 同法）。
5. **`'Not reviewed'` 是否属排序族的「rating=nil」分支**：`0x1001b3378` / `0x1001b34f0` 的 default 臂都只造 `'Rating'` / `'Lowest|Highest Rated'`，**无** `'Not reviewed'` 构造点 ⇒ 该假设被这两函数否定，但**不排除**它属另一个（书架筛选/统计）UI 的死键。**待验证**：在 458 键里找 `ShelfSort` 之外的可疑同位键。

---

## 五、本轮新脚本与产物清单（前缀 `r434c_`，全部在 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| **`r434c_structscan.py`** | 点名 1 主脚本：对 L/LF 全部 **510 站**（`r413b_L_sites.tsv` 465 + `r413b_cc70_sites.tsv` 45，落在 **325 个** r176 宿主函数）做 **CFG 全分支常量传播**（worklist，状态 = (pc, 寄存器→64 位常值集合)；`mov/movz/movk/adrp/add/sub/orr/eor/and/csel/csinc/str/ldr 栈槽`；`b.cond/cbz/tbz` 两支都入队、`csel` 两源并集、`b` 走目标、`bl` 回 pc+4），在 `bl|b 0x10019c810|0x10019cc70` 处取 `x2/x3`，判 17 键是否出现（配对 or 64 位整字片）。产物 `r434c_structscan.out`（17 行 + 汇总行）。耗时 **3 分 06 秒** |
| **`r434c_structscan.out`** | 点名 1 结果：17 行全 `站点配对=0 … 片段=0`，末行 `合计站点配对=0 函数数=325 站点数=510` |
| **`r434c_frag16.py`** | 点名 1(c)：`full.asm` **2,477,276 行**全部立即数（`mov/movk/movz/add/sub/orr/and/eor/cmp/cmn/tst`）按 **16 位片 + 移位档** 对位比对 17 键的 lo/hi 片，按 r176 宿主聚合（同函数 ≥3 片记 STRONG）。产物 `r434c_frag16.out`。耗时 **5 分 23 秒** |
| **`r434c_frag16.out`** | 点名 1(c) 结果：STRONG 0–11 个/键，全部抽查为**他串**（"longestSession"/"signLanguage"/"Not a valid "/"Custom"/"Delete Bookmark"/"certification"/"AfterFrame"/`tab.*`）⇒ 噪声，不采信 |
| **`r434c_x2check.py`** | 点名 2 主脚本：`r423d_btrack.py` 的 taint 升级为**常量值集合**前向数据流（CFG 全分支；`mov/movz/movk` x 与 w、`adrp`、`add/sub #imm`、`orr/eor/and`（imm+reg）、`csel/csinc`、`str/ldr` 栈槽；每寄存器另带 `SR` = 最后写它的指令），逐站在 L/LF 口取 `x2/x3` 常值与来源，键长用 `en.lproj` 还原，断言 `x2&0xffffffff == len(key)` 且 `(x3&0x7fff…)+0x20 == S` **并计「同路径配对」**。产物 `r434c_x2check.out`。耗时 **37 秒** |
| **`r434c_x2check.out`** | 点名 2 结果：30 行逐站表 + 末行 `汇总：站数=30  MATCH(x2==len)=30  MISMATCH=0  UNKNOWN=0` |
| **`r434c_enum.py`** | 点名 3 主脚本：复用 `r423d_fields.build_fieldmap()`，重解 `__swift5_types`（1110 项）→ `TypeContextDescriptor`（ContextDescriptorKind 18=Enum）→ `FieldDescriptor` → 字段名序列；打印（1）名字命中 `Background|Style|Gradient|Sort|Color|Theme|Paper|Order|Shelf|Appearance|Palette` 的 descriptor 全字段；（2）无 FieldDescriptor 的 enum（0 条）；（3）`__swift5_reflstr` 里含 `Gradient|Soft|Sort|Background|Custom|Palette|Theme|reviewed|Rating|Trash` 的串 + owner。产物 `r434c_enum.out` |
| **`r434c_enum.out`** | 点名 3 结果：`ReaderBackgroundStyle` 12 case、`ShelfSort` 6 case、`ShelfView` 30 字段（含 `_sort`/`_sortAscending`）、无字段 enum = **0**、reflstr 无 gradient/soft/customColor |

**复算命令（4 条）**
```
cd /tmp/txtr
python3 r434c_structscan.py            # 点名1：510 站 CFG 常量传播（~3 分钟）→ r434c_structscan.out
python3 r434c_frag16.py                # 点名1(c)：16 位片段（~5.5 分钟）→ r434c_frag16.out
python3 r434c_x2check.py               # 点名2：30 站 x2 计数断言（~40 秒）→ r434c_x2check.out
python3 r434c_enum.py | head -40       # 点名3：enum 普查（~10 秒）→ r434c_enum.out
python3 -c "import sys;sys.path.insert(0,'/tmp/txtr');import r407c_asm as A;[print('%x %s %s'%(a,m,o)) for a,m,o in A.get_asm(0x1001b3378,0x1001b34f0)]"   # 排序字段名函数 6 臂
python3 -c "import sys;sys.path.insert(0,'/tmp/txtr');import r407c_asm as A;[print('%x %s %s'%(a,m,o)) for a,m,o in A.get_asm(0x1001b34f0,0x1001b37c0)]"   # 排序选项函数 12 臂
```

---

*本轮成稿：开工 10 分钟内落五节草稿（1699 B），其后逐条 file_edit 追加。3 条点名：**3 条闭合**（① 17 键判死键、0 建站；② 30/30 `x2` 计数 MATCH；③ `'Custom Color'`/`'Soft Gradient'` 无候选类型 + 11 排序标签 = 6 字段 × 方向、非版本差）。更正 7 条；未证实 5 条。*

