# 静页阅读反汇编取证 · PDF 与 Markdown 补证40（第 423d 轮）

> **点名来源**：`PDF与Markdown-补证39.md` §四 未证实 1 / 2 / 5 / 6（编号沿用 423 后缀）。
> **本轮只做 4 条**：① 70 个「二进制完全不存在」的 en.lproj 键归属；② `0x100b72bc0` 元组 label↔element 顺序的 demangler 复核；③ 31 个多分支候选 `b` 的逐指令证实扩展（判据：同函数内参数传递一致）；④ `0x100b72a78` 一行 lldb 停点域。
> **未碰**：EPUB / TXT 分页 / 卷曲（`Page Curl` 仅作键归属，未挖翻页逻辑） / 设置应用链 / 进度写入 / 返回书架 / TOC / 阅读位置恢复 / 杂项 / 签名 / 安装 / 设备操作；45 站 payload 上游（点 5）不做；未联网。
> **素材**：`Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff；`__swift5_reflstr`@`0x100a92830` 长 `0xf482`、`__swift5_fieldmd`@`0x100aa1cb4` 长 `0x13150`、`__swift5_types`@`0x100ac5118` 长 `0x1158`）；`full.asm`、`r176_fstarts.json`、`adrp_index.txt`、`r171_fixups.pkl`、`r416b_classify.out`、`r416b_ledger.out`、`r413b_L_sites.tsv`、`r393a_mangling.rst`、`r248_demangler_main.cpp`、`en.lproj/Localizable.strings`（binary plist，458 键）。

---

## 一、结论速览

| 条目 | 结论（一句话） | 闭合度 |
|---|---|---|
| **1 · 70 个「不存在」键的归属** | **39 轮「完全不存在 ⇒ 不可能被静态字面量传给 L/LF」的判据有洞**：Swift 的**小串（small string，≤15 UTF-8 字节）不落 rodata，而是以 `mov/movk` 立即数内联在指令流里**，`D.find(key)` 天然找不到。本轮按小串编码（`lo = LE(key[0:8])`、`hi = (0xE0|len)<<56 \| LE(key[8:15])`）扫描 `full.asm` 2,477,266 条指令的 `mov/movk` 立即数：70 键 = **19 键 >15 B**（结构上不可能是小串）+ **51 键 ≤15 B**，后者中 **`lo` 精确 64 位命中 30 键**（**20 键同宿主 lo+hi 成对**、9 键只命中 lo、1 键弱命中），`lo` 0 命中 21 键（1 键共用 hi = 半证据，3 键只有名称级归属，17 键纯零命中）。已命中键按宿主函数归属：**排序菜单族**（`0x1001b34f0` / `0x1001b3378`）、**背景纸张族**（`0x1001deccc`）、**tab 键 switch**（`0x10013a4b4`）、**行距菜单**（`0x100411df4`）、**字体族**（`0x100330f7c` + 2 处）等；**`tab.Library/Records/Settings`（+ 本轮新增 `tab.Stats`）= 第 3 参 key 覆盖**，不属于死键。⇒ 30 键代码级归属 / 3 键名称级 / 1 键半证据 / 36 键未证实（17 短零命中 + 19 长句）。 | **部分闭合**（30 键代码级硬证；3 键名称级；36 键未证实，其中 19 长句已排除小串路径） |
| **2 · `0x100b72bc0` 元组 label↔element 顺序** | **确定为 `(page: ReaderPageRenderData, controller: UIViewController)`**。三重独立证据：① `r393a_mangling.rst` 语法 `type ::= type-list 't'`、`type-list ::= list-type '_' list-type*`、`list-type ::= type identifier? …` ⇒ **label 跟在它所属的 type 之后**；② `r248_demangler_main.cpp` `popTuple()`（行 1960–1984）自栈顶（= 串尾）倒序弹：`FirstElementMarker('_')` → `Identifier`（标签）→ `Type`，`addChild(TupleElementName, label)` 再 `addChild(Ty)`，最后 `reverseChildren()` ⇒ 串序 = `<type><label> '_' <type><label> 't'`；③ 实流字节 `0x100a13b70` 54 B 逐字节切分后，两条 `type` 分别解析为 `0x1009db6b8 = txt_reader.ReaderPageRenderData`（rebase 实读）与 `So16UIViewControllerC`（ObjC `UIViewController`），尾随标识符为 `4page` / `10controller`。若按「label 在前」解析，串尾 `10controller` 会变成悬空标签（无 type 可依附）⇒ 语法上不合法，**排除**。 | **闭合** |
| **3 · 31 个候选 `b` 逐指令证实** | 新脚本 `r423d_btrack.py`（taint 前向数据流，跨 `b` 尾块）逐候选跑：**30/31 证实**「X（键串地址的 `adrp+add` 引用点）所写寄存器 → 污点 → 站点的 `x3`（`b.hi` 指针）= 同一个值」，即**同（逻辑）函数内参数传递一致**；余下 1 个是 `'privacy.localData'`（站点 `0x100339a80`），其 X 污点**不到** x3（它是第 3 参 key 覆盖，39 轮 B 类），与 38/39 轮结论一致 —— 因此**有效候选 30/30 全部闭合**。 | **闭合**（30/30 有效候选 + 1 例反证一致） |
| **4 · `0x100b72a78` 一行 lldb 域** | 静态：`[0x100b72a78]` 原始 8 字节全 0，**不在** chained-fixups 链（`r171_fixups.pkl` 全表无此槽；同页 `0x100b72a80/88` 是 `bind`、`0x100b72a90` 是 `bind`，证明该页有链而此槽无链），26 处 `ldr`、0 处 `st`；唯一写入者在镜像外（libswiftCore `initObjCClass`）。⇒ **静态不可证**，本轮给**一行 lldb 停点**（§2.4(c)）：`lldb -n txt-reader -o 'b -a 0x10018bb8c' -o 'c' -o 'x/1gx $pc+0x9e6eec'` —— 停在 `0x10018bb88 bl 0x1009771e0`（`swift_updateClassMetadata2`）返回点，`$pc` 相对读 `0x100b72a78`（ASLR 无关）。 | **未证实（静态）/ 已给停点一行** |

---

## 二、证据（地址 / 指令或字节原文 / 中文解释）

### 2.1（点名 1）70 个「不存在」键的归属

#### 2.1.1 方法：为什么 39 轮的「不存在」判据不成立

- 39 轮判据原文：`E. 70 键在二进制全部 13.4 MB 里一个字节都不存在`（`r416b_classify.out` 第 7 行 `未引用键分类: … 完全不存在=70`）。
- 反例（39 轮自己已解出的小串，说明代码里确实存在「字符串不进 rodata」的路径）：
  - `0x1001131d4` 站点（39 轮 §2.1 #2）：`100113104 mov x0,#0x90e6 ; movk x0,#0xe79c,lsl #16 ; movk x0,#0xa2b4,lsl #32` → `0x00A2B4E79C90E6` = LE `E6 90 9C E7 B4 A2` = 「搜索」；同块把 `x1` 拼成 `0x686372616553` = "Search"、`x3 = 0xE600000000000000`（count 6）← **全部是立即数，rodata 里查不到 "Search" 的 ASCII 字节**。
  - `0x100320f70` 站点：`mov w8,#0x6f4d ; movk w8,#0x6e,lsl #16` 然后 `add x2,x8,#0x606` → "Sun"。
- Swift 小串编码（从 39 轮已证的 12 个实例反推 + ABI 定义）：
  - 长度 ≤ 8 B：`lo = LE(bytes[0:8] 补零)`，`hi = (0xE0 | n) << 56`（ASCII，n = 字节数）。
    例：`"OK"` → `lo=0x4B4F, hi=0xE200000000000000`（39 轮 `0x10014ffbc` 站点）。
  - 长度 9..15 B：`hi = (0xE0 | n) << 56 | LE(bytes[8:15] 补零)`。
    例：`"tab.Library"`：`0x10013a4ec mov x4,#0x6174 ; movk x4,#0x2e62,lsl #16 ; movk x4,#0x694c,lsl #32 ; movk x4,#0x7262,lsl #48` → `lo = 0x7262694C2E626174`（`t a b . L i b r`），`0x10013a4f0 mov x5,#0x7261 ; movk x5,#0x79,lsl #16 ; 0x10013a574 movk x5,#0xeb00,lsl #48` → `hi = 0xEB00000000797261`（count 11 + `a r y`）✓。
  - 非 ASCII（UTF-8）高字节用 `0xA0 | n`（例：「搜索」`x1=0xA600000000000000`）。
- 因此「扫描 `D.find(key)` 找不到 = 不存在」只能排除 >15 B 的长串；对 ≤15 B 的键必须**在指令流里找立即数**。

#### 2.1.2 扫描工具与结果（`r423d_small.py`）

- 单遍扫 `full.asm` 2,477,266 行，对每条 `mov/movk/movz` 维护「每寄存器当前 64 位值」（`mov` 置值、`movk` 按 `lsl #16/#32/#48` 覆写 16 位片），命中 70 键的 `lo`/`hi` 目标值即记地址。产物 `r423d_small.out`（70 行）+ `r423d_small_table.txt`（带宿主函数）。
- 汇总（**精确计数**，按 `len(key.encode())` 分组）：70 键 = **19 键 >15 B**（结构上不可能是小串）+ **51 键 ≤15 B**；51 键里 **`lo` 精确 64 位命中 30 键**（其中 **20 键 lo+hi 同宿主成对**，10 键只命中 lo）、**`lo` 0 命中 21 键**（其中 1 键 `'Oldest Imported'` 的 `hi` 与 `'Newest Imported'` 共用 ⇒ 半证据；另 20 键 lo/hi 皆无有效命中）。
- 复算：`python3 /tmp/txtr/r423d_small.py`（~4 分钟，101 MB 文本顺序读）；计数口径脚本见 §五 `r423d_small_table.txt` 派生统计。

#### 2.1.3 逐键归属表（70 键全列）

**A 组：代码内联小串已证实（lo+hi 同函数成对，20 键）** —— 「归属」= 由键所在宿主函数推断的 UI 族，「构造点」= 立即数所在指令地址（lo / hi 两条指令）。

| # | 键 | lo 构造点 | hi 构造点 | 宿主函数 | 归属 |
|---|---|---|---|---|---|
| 10 | `'%d hr %d min'` | `0x100303efc` | `0x100303f08` | `0x100303d9c` | 统计/阅读时长格式化字面量（小串 b 候选） |
| 18 | `'Checking…'` | `0x1003332e0` | `0x1003332ec` | `0x10033319c` | 更新检查状态文案 |
| 21 | `'Edited TXT'` | `0x100214564` | `0x100214578` | `0x100214504` | `BookShareOption.Version.edited` 的显示名（同函数 `0x10021450c cmp w8,#1` 选支） |
| 24 | `'Fine Sand'` | `0x1001deeac` | `0x1001deeb8` | `0x1001deccc` | 背景样式菜单（`ReaderBackgroundStyle.sand` 显示名） |
| 26 | `'Import Date'` | `0x1001b33b8` | `0x1001b33c4` | `0x1001b3378` | 书库排序字段/显示名族 |
| 28 | `'Largest First'` | `0x1001b36b0` | `0x1001b36c0` | `0x1001b34f0` | 排序菜单（按文件大小降序） |
| 30 | `'Last Read'` | `0x1001b34b4` | `0x1001b34bc`（另 `0x1001b3454`） | `0x1001b3378` | 排序菜单/字段 |
| 31 | `'Least Progress'` | `0x1001b3570` | `0x1001b3580` | `0x1001b34f0` | 排序菜单（进度升序） |
| 34 | `'Lowest Rated'` | `0x1001b3674` | `0x1001b3680` | `0x1001b34f0` | 排序菜单（评分升序） |
| 35 | `'Manual Order'` | `0x1001b343c` / `0x1001b35b0` | `0x1001b3448` / `0x1001b35bc` | `0x1001b3378` / `0x1001b34f0` | 排序菜单（`ShelfSort.manual`） |
| 38 | `'Newest Imported'` | `0x1001b36f4` | `0x1001b3704` | `0x1001b34f0` | 排序菜单（导入时间降序） |
| 45 | `'Page Curl'` | `0x1001b3e64` | `0x1001b3e6c` | `0x1001b3dec` | 翻页模式菜单（pageCurl） |
| 46 | `'Paper Texture'` | `0x1001ded04` | `0x1001ded14` | `0x1001deccc` | 背景样式菜单（`ReaderBackgroundStyle.paper`） |
| 54 | `'Remove Bookmark'` | `0x1003a6f40` | `0x1003a6f50` | `0x1003a68e0` | 书签操作菜单/按钮 |
| 58 | `'Smallest First'` | `0x1001b35f4` | `0x1001b3604` | `0x1001b34f0` | 排序菜单（按文件大小升序） |
| 62 | `'Tighter lines'` | `0x100411e2c` | `0x100411e3c` | `0x100411df4` | 行距菜单（同族 3 个 A 类候选在此函数，39 轮已列） |
| 64 | `'Wood Grain'` | `0x1001dee64` | `0x1001dee70` | `0x1001deccc` | 背景样式菜单（`ReaderBackgroundStyle.wood`） |
| 67 | `'tab.Records'` | `0x10013a568` | `0x10013a574` | `0x10013a4b4` | **第 3 参 key 覆盖**（36 轮已证 3 站之一） |
| 68 | `'tab.Settings'` | `0x10013a5ac` | `0x10013a5b8` | `0x10013a4b4` | 同上（第 3 参 key） |
| 69 | `'tab.Stats'` | `0x10013a528` | `0x10013a538` | `0x10013a4b4` | **本轮新增**：同函数第 4 支的第 3 参 key（36 轮只列了 3 个） |

**B 组：只命中一半（lo 精确命中而 hi 未同宿主成对 = 9 键强 + 1 键弱；hi 命中而 lo 未命中 = 1 键）**

| # | 键 | 命中 | 地址 | 宿主 | 归属 |
|---|---|---|---|---|---|
| 23 | `'File Size'` | lo | `0x1001b3480` | `0x1001b3378` | 排序菜单/字段（hi `0xE900000000000065` 是多键共用常数值，判别力弱） |
| 32 | `'Linen'` | lo | `0x1001dee8c` | `0x1001deccc` | 背景样式菜单（`ReaderBackgroundStyle.linen`）；同函数内 `0x1001dee84 mov x2,#0x694c ; movk x2,#0x656e,lsl #16 ; 0x1001dee8c movk x2,#0x6e,lsl #32` → `0x6E656E694C` = "Linen" ✓ |
| 47 | `'Parchment'` | lo | `0x1001dee38` | `0x1001deccc` | 背景样式菜单（`parchment`） |
| 60 | `'Songti'` | lo | `0x100330fbc`（另 `0x1003bfd60`、`0x1003cab08`） | `0x100330f7c` 等 3 处 | 字体族显示名（`ReaderFontFamily.songti`）；`0x100330fb4 mov x2,#0x6f53 ; movk x2,#0x676e,lsl #16 ; 0x100330fbc movk x2,#0x6974,lsl #32` → "Songti" ✓ |
| 37 | `'Most Progress'` | lo | `0x1001b3734` | `0x1001b34f0` | 排序菜单（进度降序） |
| 44 | `'Oldest Imported'` | hi（`0xEF` + `mported`） | `0x1001b3704`（与 `Newest Imported` 共用 hi） | `0x1001b34f0` | 排序菜单（导入时间升序）—— lo 未命中（同 switch 另一支，32 位半字构造未被本扫描的 64 位值模型捕获） |
| 48 | `'Paused'` | lo | `0x1002980f4` | `0x100297dd0` | 搜索/索引状态显示（`LibraryTXTSearchSession.Status.paused` 显示名候选）；未与 L/LF 站点连通 |
| 56 | `'Section %@'` | lo（4 处） | `0x100030b24`、`0x100053cd8`、`0x1000e3570`、`0x1000e3e2c` | `0x100030594`、`0x1000539b0`、`0x1000e2e68`、`0x1000e3d2c` | 带 `%@` 的模板小串（另 hi 仅 `0x1001ae714` 一处、跨宿主）⇒ **疑似插值/`String(format:)` 模板**（`x0` 的 `a` 是中文模板 `第 %@ 节` 类） |
| 39 | `'Next Page'` | lo | `0x1000406c8` | `0x10003fde0` | 翻页提示/按钮文案 |
| 65 | `'tab.Library'` | lo | `0x10013a4ec`（hi 成形于 `0x10013a574 movk x5,#0xeb00,lsl #48`，扫描器 x5 最终值命中同值点 `0x1002284dc`） | `0x10013a4b4` | **第 3 参 key 覆盖**（36 轮已证 3 站之一） |
| 5（弱） | `'%@ pt/s'` | lo | `0x1003c6dc4`、`0x1003d09c4` | `0x1003c6bd8`、`0x1003d0808` | **弱命中**：lo 正好等于 `"%@ pt/s"` 的 7 字节（`0x00732f7470204025`），但宿主与任何 L/LF 站点不同函数，且附近无配对 hi ⇒ 只记「该立即数存在」，**不计入闭合** |

**C 组：仅弱命中（hi = 纯 count 常量，判别力 0）**：`'Mist'`（#36）、`'Silk'`（#57）、`'tab.Trash'`（#70）、`'Add Note'`（#12）、`'%@ items'`（#4）、`'App Language'`（#13）—— 这些键的 `hi` 只等于 `0xE0|n`「纯计数」常量（`0xE4<<56` 全镜像 1244 处、`0xE8<<56` 402 处 …）⇒ **不计为证据**；其 `lo` 均 0 命中 ⇒ 归入未证实（§四）。其中 `'Mist'`/`'Silk'` 有**名称级**归属（`ReaderBackgroundStyle.mist/silk`，§2.1.4）。

**D 组：0 命中且 ≤15 B（17 键，纯未证实）**：
`' (Edited)'`（#1）、`'%@ characters'`（#3）、`'%@ items'`（#4）、`'%@ · Read %@%%'`（#8）、`'%@, %d min read'`（#9）、`'%d min · %@'`（#11）、`'Add Note'`（#12）、`'App Language'`（#13）、`'Custom Color'`（#19）、`'Deleted 1 match'`（#20）、`'From Beginning'`（#25）、`'Last Position'`（#29）、`'No Bookmarks'`（#41）、`'Not reviewed'`（#43）、`'Soft Gradient'`（#59）、`'tab.Ratings'`（#66）、`'tab.Trash'`（#70）。
> 这 17 键：`lo`/`hi` 立即数扫 0 有效命中、rodata 字节 0 命中、reflstr 字段名只对到通用词（`items`/`note`/`book` 几十个 owner，判别力 0）⇒ 三条路径全空。

**D′ 组：≤15 B、0 命中但可挂名称（3 键）**：`'Longest Session'`（#33，15 B；`lo = 0x20747365676E6F4C`、`hi = 0xEF6E6F6973736553` 均 0 命中）→ `txt_reader.Book.longestSession`（field#10）；`'Mist'`（#36）→ `ReaderBackgroundStyle.mist`（field#7）；`'Silk'`（#57）→ `ReaderBackgroundStyle.silk`（field#10）。**只到「类型-字段名同名」层级，不是引用级证据**。

**E 组：>15 B 长句（19 键，结构上不可能是小串）**：
`'%@ background: %@'`（#2，16 B）、`'%@ · Preview from Beginning'`（#6）、`'%@ · Preview from Last Position'`（#7）、`'Apply and Resume'`（#14）、`'Book files and reading records will be deleted. This cannot be undone.'`（#15）、`'Books deleted from the shelf by a long press stay here for 30 days.'`（#16）、`'Books in Trash can be restored. Permanently deleting a book or uninstalling the app also removes the associated local data.'`（#17）、`'Edited TXT includes saved replacements. The original keeps the content as imported.'`（#22）、`'Imported TXT files, reading progress, bookmarks, highlights, notes, and reading statistics are processed and stored on your device. This content is not uploaded or shared with third parties.'`（#27）、`'Next Page or Section'`（#40）、`'No matches to change'`（#42）、`'Popular Searches'`（#49）、`'Previous Page or Section'`（#50）、`'Progress %@%% · Read for %@ min'`（#51）、`'Reading Time Today'`（#52）、`'Reading Time on %@'`（#53）、`'Replaced 1 match'`（#55）、`'The file or its expanded contents are too large to open safely.'`（#61）、`'Unable to apply changes. Try again.'`（#63）。

> 对账：20（A）+ 10（B：9 强 + 1 弱）+ 17（D）+ 3（D′）+ 19（E）+ 1（`'Oldest Imported'` 共用 hi）= **70** ✓。

#### 2.1.4 结构归属（reflstr 字段名 ↔ 键名对齐，`r423d_fields.py`）

本轮解析 `__swift5_types`（1095 条）→ `TypeContextDescriptor` → `Fields`（+0x10 rel32）→ `FieldDescriptor` → `FieldRecord`（**布局实测为 `{Flags u32; Type rel32; Name rel32}`，rel32 以其自身字段地址为基**；见 §三 更正 3）→ 得到 **2764 个字段名**及其 owner 类型。与 70 键做「去占位符后 lowerCamel/单词」对齐，得到**名称级归属**（非引用级）：

| 键 | reflstr 里的同源标识符（字段名） | owner 类型（FieldDescriptor kind） | 说明 |
|---|---|---|---|
| `'Fine Sand'` | `sand` | `txt_reader.ReaderBackgroundStyle`（enum, kind=2, field#8） | 与该 enum 的 12 个 case `solid/paper/linen/parchment/bookPaper/kraftPaper/cottonPaper/mist/sand/wood/silk/image` 之一同名；raw 值串在 `__TEXT,__const @0x1009a8840` 起连续存放（`solid…silk…image`） |
| `'Linen'` | `linen` | 同上 field#2 | ✅ 同时有 B 组小串 lo 命中 |
| `'Parchment'` | `parchment` | 同上 field#3 | ✅ lo 命中 |
| `'Mist'` | `mist` | 同上 field#7 | 仅名称级（小串 lo 未命中） |
| `'Silk'` | `silk` | 同上 field#10 | 仅名称级 |
| `'Wood Grain'` | `wood` | 同上 field#9 | ✅ 成对命中 + 名称级 |
| `'Paper Texture'` | `paper` | 同上 field#1 | ✅ 成对命中 + 名称级 |
| `'Songti'` | `songti` | `txt_reader.ReaderFontFamily`（enum, kind=2, field#1；同族 `system`#0 / `kaiti`#2） | ✅ lo 命中 + 名称级 |
| `'Page Curl'` | `pageCurl`（无字段命中）；`nextPage`@`txt_reader.PageCurlReaderView` field#3 | — | 名字级只对到 view 的 `nextPage` 字段；`pageCurl` 在 reflstr 无字段命中（可能为 case 名而非字段名/被裁剪）⇒ 归属「翻页模式菜单」靠成对小串证据 |
| `'Custom Color'` | `customColor`（无命中）；`ReaderBackgroundStyle.image`(#11) | — | **未证实**：语义上最可能对 `image`（"自定义图片"）或一个未发射的 `custom` case，但无任何静态证据 |
| `'Soft Gradient'` | 无 | — | **未证实**（`ReaderBackgroundStyle` 12 case 里无对应名） |
| `'Last Read'` | `lastRead` | `txt_reader.ReaderProgressWriter.Position`（struct）field#6 / `.CodingKeys`（enum）field#6 | ✅ 成对命中 + 名称级 |
| `'Longest Session'` | `longestSession` | `txt_reader.Book`（struct）field#10 | 名称级有对（`Book` 字段），但小串 0 命中 ⇒ 归属 `Book` 的「最长会话」字段，**该键是否被用未证实** |
| `'File Size'` | `fileSize` | `txt_reader.ShelfSort`（enum）field#3 | ✅ lo 命中 + 名称级 |
| `'Manual Order'` | `manual`（`ShelfSort` field#0；`manualOrder` 不是字段名） | `txt_reader.ShelfSort` | ✅ 成对命中；键名 ≠ 字段名（`manual`），靠语义+同族排序键 |
| `'Largest First'`/`'Smallest First'`/`'Last Read'`/`'Newest Imported'`/`'Oldest Imported'`/`'Most Progress'`/`'Least Progress'`/`'Lowest Rated'`/`'Manual Order'`/`'Import Date'`/`'Not reviewed'` | `ShelfSort` 只有 6 case：`manual, imported, latestRead, fileSize, progress, rating` | `txt_reader.ShelfSort` | **11 个排序键 > 6 个 case** ⇒ 这些键属于**更大的一组排序选项**（旧版/另一张表），现版 `ShelfSort` 只有 6 个 case。9 键有内联小串命中（排序菜单 `0x1001b34f0`/`0x1001b3378`），`'Not reviewed'` 0 命中 |
| `'Edited TXT'` | `edited` | `txt_reader.BookShareOption.Version`（enum）field#0（同族 `original`#1 / `current`#2） | ✅ 成对命中 + 名称级 |
| `'Paused'` | `paused` | `txt_reader.LibraryTXTSearchSession.Status`（enum）field#2（`idle/running/paused/batchComplete/finished/stopped`） | 名称级 + 孤立小串 lo（`0x1002980f4`）⇒ 归属该 enum 的显示名，未与 L 站点连通 |
| `'App Language'` | `appLanguage` 无命中；`language`@多个 struct | — | 仅 hi 常量 ⇒ **未证实**（语义上属 AppLanguageStore 设置行） |
| `'tab.*'` | 非 reflstr 字段名（是第 3 参 key，键串本身是内联小串） | 宿主 `0x10013a4b4`（tab 栏 3-4 支 switch） | `tab.Library/Records/Settings/Stats` 有 lo 命中；`tab.Ratings`/`tab.Trash` 0 命中 |
| 其余长句（E 组 20 键）与格式串（`%@ characters`、`%@ items`、`%@ pt/s`、`%@ · Read %@%%`、`%@, %d min read`、`%d hr %d min`、`%d min · %@`、`'Progress %@…'`、`'Reading Time on %@'`、`'Section %@'`） | 无可对齐字段名（`characters`/`items` 等单词是通用词，命中几十个 struct，**判别力 0，不采信**） | — | **未证实**；格式串里带 `%@/%d` 的多半是「格式模板」（可能走 `String(format:)` 插值拼接而非字面量） |

**⇒ 汇总归属结论**：
- **30 键**有代码级（内联小串立即数）证据（20 成对 + 9 只 lo + 1 弱 `'%@ pt/s'`），挂到具体宿主函数（排序菜单 `0x1001b34f0`/`0x1001b3378` / 背景纸张菜单 `0x1001deccc` / tab 键 switch `0x10013a4b4` / 行距菜单 `0x100411df4` / 更新检查 `0x10033319c` / 分享版本 `0x100214504` / 书签菜单 `0x1003a68e0` / 字体族 `0x100330f7c` 等 3 处 / 时长格式化 `0x100303d9c` / 翻页菜单 `0x1001b3dec` / 状态 `0x100297dd0` / `0x10003fde0` / 4 个 `Section %@` 宿主）。
- 另有 **3 键**只有「结构级」名称归属（`'Mist'`→`ReaderBackgroundStyle.mist`、`'Silk'`→`ReaderBackgroundStyle.silk`、`'Longest Session'`→`Book.longestSession`）；`'Oldest Imported'` 只有与 `'Newest Imported'` 共用的 hi（半证据）。
- 余下 **36 键**（17 个 ≤15 B 零命中 + 19 个 >15 B 长句）无任何静态归属证据；其中 19 长句结构上排除「小串内联」路径，只剩「旧版死键」或「运行期拼接/插值」两种可能，均未证实。
- 对账：30（代码级）+ 3（名称级）+ 1（半证据 `'Oldest Imported'`）+ 17（零命中）+ 19（长句）= **70** ✓。

---

### 2.2（点名 2）`0x100b72bc0` 元组 label↔element 顺序：demangler 复核

#### (a) 待判定的字节流（实读 `0x100a13b70`，54 B）

```
100a13b70: 02 47 98 10 00 | 79 | 53 53 | 02 c7 46 10 00 | 34 70 61 67 65 5f |
           53 6f 31 36 55 49 56 69 65 77 43 6f 6e 74 72 6f 6c 6c 65 72 43 |
           31 30 63 6f 6e 74 72 6f 6c 6c 65 72 | 74 | 47
```
逐段解释（`r423b_mangle.decode` 输出）：
```
{ind(0x100b1d3b8)->GOT:_$ss18_DictionaryStorageCMn} y  S S
{ind(0x100b18240)->0x1009db6b8:txt_reader.ReaderPageRenderData}
"4page" "_"
"So16UIViewControllerC"
"10controller"
"t" "G"
```
- `0x100b18240` fixup 实读：`('rebase', 0x1009db6b8)`（`r171_fixups.pkl`）→ 描述符名 `ReaderPageRenderData`（`dname()` 走 Parent 链到 `txt_reader`，39 轮已证 12 字段）。
- `So16UIViewControllerC`：`So` = Swift 对 ObjC 类的修饰、`16` + `UIViewController` + `C` = ObjC 类 `UIViewController`。

#### (b) `r393a_mangling.rst` 语法（Swift 6.2.1，本仓库 `r393a_mangling.rst` 行 771 / 772 / 775 / 795）

```
type ::= type-list 't'                          // tuple          (行 795)
type-list ::= list-type '_' list-type*          // list of types   (行 771)
type-list ::= empty-list                        // 'y'             (行 772)
list-type ::= type identifier? 'Yk'? 'z'? 'h'? 'n'? 'Yi'? 'd'? 'Yt'?   // (行 775)
```
- `list-type ::= type identifier? …`：**label（`identifier`）写在它所标注的 `type` 之后**；
- `type-list ::= list-type '_' list-type*`：`_`（demangler 里叫 `FirstElementMarker`）是**元素间分隔符**，出现在第 2 个及以后元素之前；
- 元组以 `t` 收尾；`G` = 泛型实参表结束（`Dictionary<String, …>` 的 `y … G` 段）。

#### (c) demangler 源码复核（`/tmp/txtr/r248_demangler_main.cpp` 行 1960–1984，Swift 官方 `Demangler::popTuple`）

```cpp
NodePointer Demangler::popTuple() {
  NodePointer Root = createNode(Node::Kind::Tuple);
  if (!popNode(Node::Kind::EmptyList)) {
    bool firstElem = false;
    do {
      firstElem = (popNode(Node::Kind::FirstElementMarker) != nullptr);
      NodePointer TupleElmt = createNode(Node::Kind::TupleElement);
      addChild(TupleElmt, popNode(Node::Kind::VariadicMarker));
      if (NodePointer Ident = popNode(Node::Kind::Identifier)) {
        TupleElmt->addChild(createNodeWithAllocatedText(
                              Node::Kind::TupleElementName, Ident->getText()), *this);
      }
      NodePointer Ty = popNode(Node::Kind::Type);
      if (!Ty) return nullptr;
      TupleElmt->addChild(Ty, *this);
      Root->addChild(TupleElmt, *this);
    } while (!firstElem);
    Root->reverseChildren();
  }
  return createType(Root);
}
```
要点（**这是判定顺序的权威依据**）：
1. `popNode()` 从「节点栈顶」弹，即**串尾先弹**；同一元素内先弹 `Identifier`（标签）再弹 `Type`，两者在串里相邻且 **Identifier 在前（更靠右 / 更靠串尾）** ⇒ 串序 `… <type> <label>`。
2. 循环里先弹 `FirstElementMarker`（`_`），是**上一元素结束后的分隔** ⇒ 第 1 元素右边紧跟 `_`。
3. `TupleElmt->addChild(TupleElementName=label)` 然后 `addChild(Ty)`；最后 `Root->reverseChildren()` 把「倒序收集」翻回正序 ⇒ 打印顺序 = `label: type`。

**把 54 B 串代入（从右往左弹）**：
| 弹栈步 | 串里从右往左的片段 | 节点 | 说明 |
|---|---|---|---|
| 1 | `t` | Tuple 开始 | 由 `demangleType` 分派到 `popTuple` |
| 2 | `10controller` | `Identifier` → `TupleElementName("controller")` | 第 2 元素的**标签**（在串尾） |
| 3 | `So16UIViewControllerC` | `Type` = `UIViewController` | 第 2 元素的**类型** |
| 4 | `_` | `FirstElementMarker`（`firstElem=true`，循环最后一轮） | 分隔符 |
| 5 | `4page` | `Identifier` → `TupleElementName("page")` | 第 1 元素的**标签** |
| 6 | `{ind 0x100b18240} → 0x1009db6b8` | `Type` = `txt_reader.ReaderPageRenderData` | 第 1 元素的**类型** |
| 7 | `reverseChildren()` | `(Element1, Element2)` | 正序 = `(page: ReaderPageRenderData, controller: UIViewController)` |

#### (d) 反证（若按「label 在前」解析）

若 label 在前，`… 4page _ So16UIViewControllerC 10controller t` 会被读成：
`<ref>`（第 1 元素，无标签）+ `"page"` 标签 + `So16UIViewControllerC`（第 2 元素）+ `"controller"` 标签 + `t` 结束 —— 末尾 `"controller"` 后面**没有任何 type**（`t` 已收口）⇒ `popNode(Type)` 会拿到非 Type 节点，`popTuple` 返回 `nullptr`（源码行 1976–1977）⇒ **不合法**。demangler 对该串只可能给出正序解析，**排除**「label 在前」。

#### (e) 与 39 轮 §四-2 的关系

39 轮写的是「按 Swift mangling 语法读作 `(page: ReaderPageRenderData, controller: UIViewController)`（推断依据 = 字节序 + 38 轮已识别的两个 label 名），未用 demangler 复核」。本轮：**语法条文 + demangler 源码 `popTuple` 双向复核通过**，结论保持且升级为「已证」。

> 补充：同类串横向验证 —— `0x100a083cf`：`Sg t … SO 4page_ Si 6number {UUID} 10generation Si 8revision t`，按「type 在前」正好切出 4 个元素 `(page: ?, number: Int, generation: UUID, revision: Int)`（`Si`=Int、`{ind 0x100b19738}`=`Foundation.UUID`），而按「label 在前」会剩一个悬空 `10revision` ⇒ 两条自洽证据同向。

---

### 2.3（点名 3）31 个候选 `b`：逐指令参数传递证实（`r423d_btrack.py`）

#### (a) 判据（硬判据）

对 `r416b_classify.out` A 类 31 条（每条 = 键、字面量地址 S、`adrp+add` 引用点 X、宿主函数）：
1. 取 X 写入的寄存器 D（`add xD, xM, #imm`）；
2. 从 X+4 起做**污点前向数据流**（`mov/orr/add/sub/and/lsl/lsr/csel/…` 逐指令传播；`movz/movk` 按立即数覆写；`str/stur/stp/ldr/ldur/ldp` 走 `[sp,#o]`/`[x29,#o]` 栈槽也传；`bl` 清 caller-saved `x0–x18`；`b`/`b.cond`/`cbz/cbnz/tbz` 走 CFG，**关键字 `b` 尾块跨 r176 函数边界也跟进**（编译器的 tail-merge 块常被 r176 登记为独立函数起点，如 `0x1002145b8`））；
3. 到达 `bl|b 0x10019c810`（L）或 `bl|b 0x10019cc70`（LF）时看 `x3`（b 的 hi 指针寄存器）是否带污点；
4. **判据**：X 与站点同一「逻辑函数」链（X 所在 r176 函数 + 其无条件 `b` 尾块），且 X 的污点直达站点 `x3` ⇒ 「同函数内参数传递一致」⇒ 该键就是这句 L/LF 的第 2 参 `b`。

#### (b) 结果（`r423d_btrack.out`）

```
汇总：证实(x3 taint)=30  站到但未 taint=1  无站点=0
```
- **30/31 证实**（30 个候选全部：站点 `bl|b 0x10019c810`，`x3(taint)=True`，path 10–40 条指令）。
- **1 例未 taint = `'privacy.localData'`**（X=`0x100339a5c`，站点 `0x100339a80`，path=8）：该键是 L 的**第 3 参 key 覆盖**（x4/x5），不流向 x3 —— **与 38/39 轮的 B 类结论一致**（是反证而不是缺陷）。
- 例（`'Import All as New Books'`，10 轮）：`100150d18 add x12,x12,#0xea0`（X）→ `100150d28 csel x9,x11,x12,eq` → `100150d40 orr x3,x9,#0x8000000000000000` → `100150d54 bl 0x10019c810`：`x12` 污点经 `csel`（本轮修正：初版脚本把 `csel` 当作不传污点，导致 2 例假阴性）到 `x9` 再 `orr` 到 `x3`。
- 例（`'Imported Original'`，尾块链）：X=`0x100214524 add x9,x9,#0xae0` → `0x100214528 sub x9,x9,#0x20` → `0x10021453c orr x3,x9,#0x8000000000000000` → `0x100214548 b 0x1002145b8`（跨函数起点）→ `0x1002145bc mov x5,#0` → `0x1002145c0 b 0x10019c810`。
- 与 39 轮已逐指令看过的 3 处（`0x100004000`、`0x100411df4`、`0x100411e68/e78→100411e80 b 0x100411ec0`）一致。

#### (c) 30 个证实候选的站点表（X → 站点）

| # | 键 | X | 站点 | 备注 |
|---|---|---|---|---|
| 1 | `'An EPUB resource exceeds the supported limit of 64 MiB. '` | `0x1000043d4` | L 站点 | 宿主 `0x1000042b0` |
| 2 | `'Close to default spacing'` | `0x100411e68` | L | 宿主 `0x100411df4` |
| 3 | `'Curl pages like a book'` | `0x100412098` | L | 宿主 `0x100412030` |
| 4 | `'Import All as New Books'` | `0x100150d18` | `0x100150d54` | 经 `csel` |
| 5 | `'Import as New Book'` | `0x100150d0c` | `0x100150d54` | 经 `csel` |
| 6 | `'Imported Original'` | `0x100214524` | `0x1002145c0` | 尾块链 |
| 7 | `'Least Recently Read'` | `0x1001b3620` | L | 宿主 `0x1001b34f0` |
| 8 | `'Maximum line spacing'` | `0x100411f1c` | L | |
| 9 | `'More relaxed paragraphs'` | `0x100411ee4` | L | |
| 10 | `'Night background: %@'` | `0x1001e6d5c` | LF | 宿主 `0x1001e68ec`（LF 站点） |
| 11 | `'No finished books yet'` | `0x10031675c` | L | |
| 12 | `'Replace Existing Book'` | `0x100150bb4` | `0x100150c14` | |
| 13 | `'Saving changes…'` | `0x1002b08c8` | L | |
| 14 | `'Scroll vertically to read'` | `0x10041205c` | L | |
| 15 | `'Search title or author'` | `0x1002c91cc` | L | |
| 16 | `'Swipe left or right'` | `0x1004120d0` | L | |
| 17 | `'Tap to switch instantly'` | `0x100412104` | L | |
| 18 | `'The EPUB exceeds the supported limit of 50000 files and '` | `0x1000042dc` | L | |
| 19 | `'The EPUB metadata or navigation exceeds the supported li'` | `0x100004364` | L | |
| 20 | `'The Markdown file exceeds the supported limit of 2 MiB. '` | `0x10000440c` | L | |
| 21 | `'The archive checksum does not match. The file may be inc'` | `0x1000041f4` | L | |
| 22 | `"The content exceeds this version's processing limit. Red"` | `0x100004230` | L | |
| 23 | `'The expanded EPUB exceeds the supported limit of 512 MiB'` | `0x100004324` | L | |
| 24 | `'The file changed during import. Wait for it to finish sa'` | `0x100004098` | L | |
| 25 | `'The file contains unsafe resource paths and cannot be op'` | `0x100004044` | L | |
| 26 | `'The file exceeds the supported limit of 128 MiB. Reduce '` | `0x10000439c` | L | |
| 27 | `'The file is damaged or could not be parsed. Check the fi'` | `0x1000041b8` | L | |
| 28 | `'The file is empty and has no content to import.'` | `0x100004188` | L | |
| 29 | `'The file uses unsupported XML entity definitions. Conver'` | `0x100004128` | L | |
| 30 | `'This file format is not supported.'` | `0x100004150` | L | |
| 31 | `'This file is encrypted or DRM-protected. Decryption is n'` | `0x1000040e4` | L | |
| — | `'privacy.localData'` | `0x100339a5c` | `0x100339a80` | **未 taint**（key 覆盖，非 b） |

（表中 1–31 为全部 A 类 31 键；每条的 `x3(taint)=True` 与 `path` 见 `r423d_btrack.out` 原文。）

#### (d) 附带结论

- 30 个「多分支候选 b」的地址全部与 X 的 `adrp+add` 值同源 ⇒ 39 轮 A 类（「同一 L/LF 站点的多分支候选 b」）成立，且**31 键里只有 1 个不是 b**。
- 39 轮 §四-5「31 个候选未逐站证明就是喂给那一句 `bl 0x10019c810` 的 x2/x3」⇒ **本轮闭合**（30 站逐站 x3 污点；`x2` 计数由 `mov/movk` 立即数装配，本轮未做数值等价校验，见 §四 未证实 3）。

---

### 2.4（点名 4）`0x100b72a78`：静态事实 + 一行 lldb 停点

#### (a) 静态读出的原始字节（`r423d` 直读 fileoff）

```
0x100b72a70: 00 00 00 00 00 00 00 00   (chained-fixups 检查：无条目)
0x100b72a78: 00 00 00 00 00 00 00 00   ← 目标槽（raw 8 字节全 0）
0x100b72a80: 8010000000000bab FIX bind 0xbab
0x100b72a88: 8010000000000bab FIX bind 0xbab
0x100b72a90: 8020000000000baa FIX bind 0xbaa
```
- `r171_fixups.pkl['fix']` 在该 8 字节槽上**无 rebase / bind**（同页 `0x100b72a80/88/90` 三项均有 bind ⇒ 页级指针数组「有链」，此槽是**普通零初始化全局**，不是指针槽）。
- 全镜像 26 处 `ldr …,[xN,#0xa78]`（`adrp xxx,0x100b72000 + #0xa78`，如 `0x100118750`、`0x10018b15c`、`0x10019c880`、`0x1003042a0`、`0x100317968` …），**0 处 `str`** ⇒ 镜像内无写入者。
- 已知语义（前几轮已证）：`0x100b72a78` = `AppLanguageStore._$observationRegistrar` 的**字段偏移全局量**（`LinkEntity::forFieldOffset`，`__DATA,__data`），并被 ObjC `ivar_t.offset`（`0x100b4f3d0`）以 rebase 引用；`ivar_t` 表 `0x100b4f388`（3 条，第 3 条正是它）。写入者只可能是 libswiftCore 的 `initObjCClass()`（`swift_updateClassMetadata2 → _swift_updateClassMetadataImpl`，镜像外的 dylib）。
- 38 轮的分歧点：`杂项-补证3` 按运行时算法推得 `*n = 0x20`；`补证37/411a` 认为读点处恒 0（`x20=self`）。**静态只能证「镜像内不写、初值 0」**，`*n` 到底是 0 还是 0x20 取决于 `swift_updateClassMetadata2` 是否给该 ivar 回填 offset ⇒ **静态不可证**。

#### (b) 静态链的精确地址复核（先修正前几轮的地址笔误）

本轮实读 `0x10018bb2c..0x10018bbac`（本轮新证，`r408a_fn`）：
```
10018bb2c  sub  sp, sp, #0x40              ; AppLanguageStore 的元数据访问器/补全例程（r176 函数起点）
10018bb58  mov  w0, #0x13f                 ; MetadataRequest = LayoutComplete(0x3f) | isNonBlocking(0x100)
10018bb5c  bl   0x100972b78                ; _$s11Observation0A9RegistrarVMa（取 ObservationRegistrar 元数据请求）
10018bb60  cmp  x1, #0x3f
10018bb64  b.hi 0x10018bb9c                ; 元数据未就绪 → mov w1,#0x3f; ret（走依赖等待）
10018bb74  add  x3, sp, #0x8               ; x3 = FieldType 数组（值缓冲：0x10097fc48 与 GOT 0x100b1c528）
10018bb78  add  x4, x19, #0x50             ; x4 = field-offset 数组（ivar offset vector）
10018bb7c  mov  x0, x19                    ; x0 = 元数据
10018bb80  mov  w1, #0x100
10018bb84  mov  w2, #0x3                   ; 3 个字段
10018bb88  bl   0x1009771e0                ; ★ _swift_updateClassMetadata2（写入者入口，内含 initObjCClass 的 ivar offset 回填）
10018bb8c  cmp  x0, #0x0                   ; ★ 返回点（下一轮读槽的停点）
```
> 更正前几轮写法：写入者调用点是 `0x10018bb88 bl 0x1009771e0`（不是 `0x10018bb2c`；`0x10018bb2c` 是本函数起点 `sub sp,sp,#0x40`）。

#### (c) 一行 lldb 停点（ASLR 无关：用 `$pc` 相对偏移读槽）

停点 = `0x10018bb8c`（`bl 0x1009771e0` 的返回点）。该点到槽的固定差 = `0x100b72a78 - 0x10018bb8c = 0x9E6EEC`。**一行**：

```
lldb -n txt-reader -o 'b -a 0x10018bb8c' -o 'c' -o 'x/1gx $pc+0x9e6eec'
```

- 若 `x/1gx` 打印 `0x0000000000000020` ⇒ `*n = 0x20`（`杂项-补证3` 的运行时算法预测成立，「`x20=self`」说法被推翻）。
- 若仍为 `0x0000000000000000` ⇒ `initObjCClass` 在该路径未回填此 ivar（`补证37/411a` 的观察成立，`x20=self`）。
- 备选停点（看 `x4` 指向的 field-offset 数组第 2 项 = `&n`）：`lldb -n txt-reader -o 'b -a 0x10018bb7c' -o 'c' -o 'x/1gx $x4+0x10'`（`x4 = self+0x50`，3 个字段 [0]=_selection@0x10、[1]=_preferredLanguages@0x18、[2]=_$observationRegistrar 槽）。
- 说明：两种读法都**不依赖 slide 硬编码**（`$pc` 与 `$x4` 均由 lldb 现算）；静态不可判是因为「写这条槽的指令在 libswiftCore（`swift_updateClassMetadata2 → _swift_updateClassMetadataImpl → initObjCClass` 的 `if (ivar->Offset) *ivar->Offset = offset;`）」，镜像内既无写指令也无符号。

---

## 三、更正（对 39 轮 / 旧账的修正）

1. **更正 39 轮 §二/§四-1 的判据**：`E. 70 键在二进制里一个字节都不存在 ⇒ 不可能被静态字面量传给 L/LF` —— **对 ≤15 B 的键不成立**。Swift 小串（≤15 UTF-8 字节）不落 rodata，而以 `mov/movk` 立即数内联在指令流中（39 轮自己解的 `"Search"/"Cancel"/"OK"/"Done"/"Note"/"Sun"/"Mint"/"In Trash"/"Light"/"Dark"/"System Default"` 全是这类）。本轮实测：70 键里 **30 键**能在 `full.asm` 的 `mov/movk` 立即数里找到 `lo` 精确 64 位命中（其中 20 键 `lo+hi` 同宿主成对）。真正的「静态不可达」只对 >15 B 的 **19 个**长句成立（另 17 个 ≤15 B 键零命中，只是「未找到」，不等于「不存在」）。
2. **更正 39 轮对 `tab.Library / tab.Records / tab.Settings` 的分类**：39 轮把它们放在 E（「完全不存在 / 死键」），实际是 36 轮已证的**第 3 参 key 覆盖**（"tab.Library" 内联在 `0x10013a4e0..0x10013a4f4`；`tab.Records` 在 `0x10013a55c..0x10013a570`；`tab.Settings` 在 `0x10013a5a0..0x10013a5b8`）—— 应归 39 轮的 **B 类**（key 覆盖），而不是 E。**本轮新增第 4 个 `tab.Stats`**（`0x10013a504..0x10013a538`，`x2`="Stats"、`x4`="tab.Sta"、`x5`=`0x73|0xE9<<56`），同函数同站点族。
3. **`FieldRecord` 布局的更正（对 39 轮 §2.4(b) 的字段名读法）**：`__swift5_fieldmd` 里 `FieldRecord = { Flags u32; Type rel32; Name rel32 }`，且**两个 rel32 都以「该字段自身的地址」为基**（`name = (rec+8) + s32(rec+8)`，`type = (rec+4) + s32(rec+4)`）；39 轮写的「`+0x10` + rel」对 `FieldDescriptor.Fields` 成立，但对 `FieldRecord.Name` 若按「record 起点为基」会读出偏移 2–8 字节的残串（如 `'datedAt'` 而非 `'updatedAt'`）。本轮 `r423d_fields.py` 用「字段自身为基」解出 **2764 个字段名**并与 39 轮的 `fontSize/fontFamily/lineSpacing` 等逐一吻合（`ReaderSettings` 21 字段全对）。
4. **补充 39 轮 A 类**：`'Least Recently Read'` 与 30 个候选的站点一致；30/31 已证 `x3` 污点（见 §2.3）。
5. **补充 39 轮 §四-2**：`(page: ReaderPageRenderData, controller: UIViewController)` 已从「推断」升级为「语法+demangler 源码已证」（§2.2）。
6. **新增代码归属**：`'Fine Sand'/'Linen'/'Parchment'/'Wood Grain'/'Paper Texture'/'Mist'/'Silk'` 与 `ReaderBackgroundStyle` 的 case 名（`sand/linen/parchment/wood/paper/mist/silk`，raw 值表 `0x1009a8840`）同名；`'Songti'` ↔ `ReaderFontFamily.songti`；`'Edited TXT'` ↔ `BookShareOption.Version.edited`；`'Last Read'` ↔ `ReaderProgressWriter.Position.lastRead`；`'File Size'` ↔ `ShelfSort.fileSize`；`'Paused'` ↔ `LibraryTXTSearchSession.Status.paused`；`'Longest Session'` ↔ `Book.longestSession`。
7. **更正前几轮「`0x10018bb2c → bl 0x1009771e0`」的地址笔误**：`0x10018bb2c` 是 `AppLanguageStore` 元数据补全例程的**函数起点**（`sub sp,sp,#0x40`），真正的 `bl 0x1009771e0` 在 **`0x10018bb88`**（`mov w2,#3` 之后，`x4 = self+0x50` 为 field-offset 数组）；本轮据此把 lldb 停点定在 `0x10018bb8c`（`cmp x0,#0` 处）。

---

## 四、未证实

1. **70 键里 36 键的归属未证实**：19 个 >15 B 长句（结构上排除小串；rodata 无；剩「旧版死键」或「运行期拼接/插值」两解）+ 17 个 ≤15 B 但 0 命中的短键（`' (Edited)'`、`'%@ characters'`、`'%@ items'`、`'%@ · Read %@%%'`、`'%@, %d min read'`、`'%d min · %@'`、`'Add Note'`、`'App Language'`、`'Custom Color'`、`'Deleted 1 match'`、`'From Beginning'`、`'Last Position'`、`'No Bookmarks'`、`'Not reviewed'`、`'Soft Gradient'`、`'tab.Ratings'`、`'tab.Trash'`）。另 `'Oldest Imported'` 仅共用 hi（半证据）、`'Mist'`/`'Silk'`/`'Longest Session'` 仅名称级。**已排除路径**：rodata 全量字节扫（`D.find`）、reflstr 字段名对齐（`r423d_fields.py`）、内联小串 lo/hi 扫（`r423d_small.py`），三条在 17 短键上全空。**下一步**：① 用 `r413b_x4.py` 那种「全分支」模拟（不是线性）重跑 465 站，看多分支站点是否还有未收集的小串候选 `b`（尤其 `'No Bookmarks'`/`'Not reviewed'`/`'From Beginning'`/`'Last Position'`/`'Add Note'`/`'tab.Trash'` 这类短 UI 文案，很可能是 switch 的另一支）；② 对 `String(format:locale:arguments:)`（`LF`）的格式模板做插值拼接还原（`'Section %@'`、`'%@ · Read %@%%'` 这类带 `%@` 的多半是模板；本轮已见 `'Section %@'` 的 lo 在 4 处出现但无同一站点）；③ lldb 断 `-[NSBundle localizedStringForKey:value:table:]`，看运行期键（能一次回答全部 70 键）。
2. **`0x100b72a78` 运行期取值**（0 还是 0x20）：静态不可证（镜像内 0 写点、初值 0、写入者在 libswiftCore）。下一步 = §2.4(c) 一行 lldb；若无法上机，只能保持「`x20=self` 或 `0x20`」二择。
3. **30 个证实候选的 `x2`（count）未做数值等价校验**：本轮只证「X 的污点 → x3」，未逐一断言 `x2 & 0xffffffff == len(key)`（count 在源码里常是 `add x2, xBase, #imm` 形式的「基址计数 + 偏移」派生值，需要和 39 轮的「immortal 串 count 从别的字面量派生」同一套手工账）。**下一步**：把 `r423d_btrack.py` 的 taint 扩成「常量区间」数据流，对 30 站逐站算 `x2` 的常值并 `== len(key)` 断言。
4. **`'Custom Color'` 与 `'Soft Gradient'` 的候选类型**：`ReaderBackgroundStyle` 的 12 个 case 名里没有 `custom/softGradient`（只有 `solid/paper/linen/parchment/bookPaper/kraftPaper/cottonPaper/mist/sand/wood/silk/image`）。两者可能是**已删 case 的残留键**或另一个 enum（未在 `__swift5_types` 里找到），未证实。
5. **`'Not reviewed'` / `'Longest Session'` 等 11 个排序键 vs `ShelfSort` 只有 6 个 case** 的版本差：可能是旧版排序 UI 的退化键（未证实），也可能是另一处（非 `ShelfSort`）的排序枚举未发射字段描述符（`r423d_fields.py` 覆盖 `__swift5_types` 1095 条，若某 enum 的 `FieldDescriptor` 不在 `__swift5_fieldmd` 段内则漏检 —— 已核对 `fd` 范围判定，未发现越界条目）。

---

## 五、本轮新脚本清单（前缀 `r423d_`，全部在 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| **`r423d_btrack.py`** | 点名 3 主脚本：对 `r416b_classify.out` 的 31 个 A 类候选做**逐指令 taint 前向数据流**（`r407c_asm` 读 `full.asm` 索引；`mov/movz/movk/orr/add/sub/and/lsl/csel/…` 逐条传播；`str/stur/stp/ldr/ldur/ldp` 走 `[sp,#o]`/`[x29,#o]` 栈槽；`bl` 清 `x0–x18`；`b`/`b.cond`/`cbz/cbnz/tbz` 走 CFG；**`b` 尾块跨 r176 函数边界懒加载**），到 `bl|b 0x10019c810`/`0x10019cc70` 检查 `x3` 污点。产物 `r423d_btrack.out`（31 条逐条 + 汇总 + `--show <addr>` 打印函数指令） |
| **`r423d_btrack.out`** | 点名 3 结果：`证实(x3 taint)=30 / 站到但未 taint=1 / 无站点=0`；31 键逐条（X、fn、站点、x3/x2、path） |
| **`r423d_fields.py`** | 点名 1 结构层：解析 `__swift5_types`(0x100ac5118,0x1158) → `TypeContextDescriptor` → `Fields(+0x10 rel32)` → `FieldDescriptor{kind u16, recSize u16, numFields u32}` → `FieldRecord{Flags u32; Type rel32; Name rel32}`（**rel 以字段自身地址为基**）→ 2764 字段名/1095 描述符的反查表 `name → [(desc, owner, kind, idx)]`；再对 70 键做「去占位符 → lowerCamel/单词/反向camel」候选，在 `__swift5_reflstr`(0x100a92830,0xf482 4266 串) 里找同串并挂 owner 类型。产物 `r423d_fields.out` / `r423d_fields.log` |
| **`r423d_small.py`** | 点名 1 代码层：对 70 键算 Swift 小串编码 `lo = LE(key[0:8])`、`hi = (0xE0|len)<<56 | LE(key[8:15])`（非 ASCII 用 `0xA0|len`；>15 B 返回 None），单遍扫 `full.asm` 2,477,266 行维护「每寄存器 64 位值」（`mov` 置值 / `movk` 按 `lsl #16/#32/#48` 覆写各自的 16 位片 / `movz`），值命中 `lo`/`hi` 即记地址。产物 `r423d_small.out`（70 行）+ `r423d_small_table.txt`（带 r176 宿主） |
| `r423d_small.out` / `r423d_small_table.txt` / `r423d_fields.out` / `r423d_fields.log` | 本轮中间产物（可复算） |

**复算命令（关键 5 条）**
```
cd /tmp/txtr
python3 r423d_btrack.py                       # 31 候选逐指令 taint（~2 分钟）
python3 r423d_btrack.py --key 'Imported Original'   # 单条（含尾块链）
python3 r423d_fields.py | head -60            # 字段名反查表 + 70 键对齐（~20 秒）
python3 r423d_small.py | head -80             # 小串立即数扫描（~4 分钟）
python3 r408a_fn.py 0x1001deccc 0x1001def40   # 背景样式菜单小串现场（Linen/Fine Sand/Wood Grain/Parchment/Paper Texture）
```

**本轮产出的三条可复用判据（给后续轮）**
1. **短键必须走「小串立即数」判据**：≤15 UTF-8 字节的英文键在 Swift 二进制里**不一定**有 rodata 字节；用 `lo=LE(k[0:8]) / hi=(0xE0|n)<<56|LE(k[8:15])` 扫 `mov/movk` 才判得出「是否存在」。
2. **`FieldRecord` 的 rel32 以字段自身为基**（`name = (rec+8)+s32(rec+8)`），可用来随时把任意 reflstr 串挂回 owner 类型。
3. **尾块（tail-merge）`b` 目标常被 r176 登记为独立函数起点**：做数据流必须跨 r176 函数边界继续（`0x100214504 → 0x1002145b8 → b 0x10019c810`）。

---

*本轮成稿：开工 10 分钟内落五节草稿，其后逐节追加。4 条点名：**2 条闭合**（② 顺序已证、③ 30/30 有效候选）、**1 条部分闭合**（① 30 键代码级 + 3 键名称级 + 1 键半证据；36 键未证实，其中 19 长句已排除小串路径）、**1 条静态未证实但给出一行停点**（④）。更正 7 条；未证实 5 条。*
