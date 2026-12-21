# PDF 与 Markdown 补证41（第 434 轮 C 支 / 434c）

> **点名来源**：`PDF与Markdown-补证40.md` §四 未证实 1 / 3 / 4+5（编号沿用）。
> **本轮只做 3 条**：① 17 个 ≤15 B 但 0 命中的短键用「结构感知小串扫描」（全分支数据流）重扫 465 站；② 30 个已证实候选的 `x2`（count）数值等价校验（`== len(key)`）；③ `'Custom Color'` / `'Soft Gradient'` 候选类型与 11 个排序键 vs `ShelfSort` 6 case 的版本差。
> **未碰**：EPUB / TXT 分页 / 卷曲 / 设置应用链 / 进度写入 / 返回书架 / TOC / 阅读位置恢复 / 签名 / 安装 / 设备操作；未联网；纯静态（不运行程序、不用 lldb）。
> **素材**：`Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）、`full.asm`、`r176_fstarts.json`、`cstring_addr.txt`、`adrp_index.txt`、`r358_binds.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r413b_L_sites.tsv`(465 站)、`r413b_cc70_sites.tsv`(45 站)、`r416b_classify.out`、`r423d_small.*`（上轮脚本）、`r423d_btrack.*`、`r423d_fields.*`。

---

## 一、结论速览

（草稿：开工先落五节骨架，逐条 file_edit 追加。）

| 条目 | 结论（一句话） | 闭合度 |
|---|---|---|
| 1 · 17 短键结构感知重扫 | **全部 17 键在 510 个 L/LF 站点上仍 0 命中**。新脚本 `r434c_structscan.py` 做 **CFG 全分支常量传播**（不合并分支：`b.cond/cbz/tbz` 两支都入队、`csel/csinc` 取两源集合），覆盖 325 个宿主函数 / 510 站：**站点级 (x2,x3) 配对 0；17 键的 64 位 lo/hi 整字在任一可达寄存器状态出现 0 次**。16 位片段扫（`r434c_frag16.py`）命中全是**别的**小串拼装（"longestSession"/"signLanguage"/"Not a valid "/"Custom"/"Delete Bookmark"…）⇒ 噪声无判别力。LF 45 站 (a_cn,b_en) 全表无一对等于这 17 键，且 rodata 连片段都不含（`' Color'`/`'Soft'`/`'Add '`/`'tab.'`/`'reviewed'`/`'min read'` 均 0 字节）⇒ **判定：17 键静态不可达（死键，locale 表残留）；运行期拼接无任何静态支撑**（详见 §2.1） | **闭合（17/17 判为死键；0 建站）** |
| 2 · 30 候选 `x2` 数值等价 | 待填 | 待填 |
| 3 · `'Custom Color'`/`'Soft Gradient'` 与 11 排序键版本差 | 待填 | 待填 |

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

- `r413b_cc70_sites.tsv` 45 站全表的 `a_cn` / `b_en` 两列逐行核对：**没有一对等于 17 键之一**，也没有任何一对的影子结构（例如最接近的是 `0x100263a3c` `a=%@ · %@` / `b=%@ · %@`，元素 `String,String`，而 `'%@ · Read %@%%'` 需要 `String,String` + 字面 "Read"/"%"，不在表内）。`rg` 全表核对 `min|charac|item|Read|%` 的命中只有 `%d min` 相关的 3 条（`'%d min'` 是 34 键「仅子串」里的，见补证40 旧账），**不含** `min read` / `min ·`。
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

---

## 三、更正

（逐条追加）

---

## 四、未证实

（逐条追加）

---

## 五、本轮新脚本与产物清单

（逐条追加）
