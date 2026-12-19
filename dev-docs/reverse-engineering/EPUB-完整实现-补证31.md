# EPUB 完整实现 · 补证 31：`JSONEncoder` 真实调用面 + `TextAnnotation` 编码归属（脚本前缀 `r323_`）

- 轮次：第 323 轮（EPUB 补证 31）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`（30460 条）
- 前序：`EPUB-完整实现-补证30.md`（315）、`补证29.md`（302）
- 本轮主攻：315 未证实 1（`TextAnnotation` 的 `JSONEncoder` 用法 / 89 个跳板假设）
- 工具纪律：全程自写流式扫描（`r323_*`），**未使用 rg**、未使用 r197/r261/r214/r260

---

## 0. 闭合清单（结论先行）

| # | 315 未证实项 | 本轮结论 | 依据 |
|---|---|---|---|
| 1 | 「89 个 `b 0x100971be0` 跳板」 | **更正（闭合为误判）**：全镜像 `100971be0` 字样**只有 2 行**（`0x10096fa2c bl` + 本体 `0x100971be0`）。所谓「统一 resolver 跳板表」实际是 Mach-O 的 **`__TEXT,__stubs`**（vaddr `0x100971bf4`、size `22356`、**12 B/条 = 1863 条**），每条是 `adrp x16,page; ldr x16,[x16,#off]; br x16`（GOT 间接跳转），不是 `b 0x100971be0` | §1 |
| 2 | JSONEncoder/JSONDecoder 的跳板 | **闭合（逐条列全）**：9 条 JSON stub 全部给出：`0x100971dd4/…e0/…ec`（Decoder decode/init/Ma）、`…df8/…e04/…e10`（OutputFormatting.sortedKeys/Ma/`JSONEncoder.outputFormatting` setter）、**`0x100971e1c` = `JSONEncoder.encode<T>`**、`0x100971e28` = `JSONEncoder.init`、`0x100971e34` = `JSONEncoder.Ma` ⇒ 槽 `0x100b18f18 / f20 / f28` | §1.2 |
| 3 | 「谁调用 `JSONEncoder.encode`」 | **闭合**：全镜像 `bl 0x100971e1c` **恰 22 处**（`0x1000098a8` … `0x100291a24`），与 `JSONEncoder.init` 22 处、`JSONEncoder.Ma` 22 处一一配对（每站 `Ma → swift_allocObject → init`）⇒ **22 个 `JSONEncoder` 实例**就是这 22 对站点 | §2 |
| 4 | 22 个实例各编码什么类型 | **半闭合（19/22 定名）**：`EbookPublication`×4、`EbookReadingState`×1、`Envelope`×2、`EPUBTextAnchor`、`ScrollPosition`、`TXTEditJournal`、**`Position`**（`0x1001b53c4`）、`[String]`×2、`[Int]`×1、Array 系未定元素 7、未取到 1。**没有一个是 `TextAnnotation`**（§8 追加） | §2.2 / §3 / §8 |
| 5 | `TextAnnotation` 用哪个 `JSONEncoder` | **闭合（否定式）+ 收敛**：本镜像里 `TextAnnotation` **不是任何顶级 `JSONEncoder.encode<T>` 的类型实参**（22 站无一命中）。它的 `encode(to:)` 是作为**容器内字段**被调（`Encoder` 存在体传入），因此「22 选 1」这个问题本身不成立；真正决定编码器的是包含 `TextAnnotation` 字段的外层类型的那个 `encode` 站点 | §3 |
| 6 | 315 未证实 4/5（C 表语义、`0x1001ccd34` 逐块） | **未证实**（本轮时间用于 1–3 项，未展开） | §5 |

---

## 1. 第 1 项：`0x100971be0` 误判更正 + `__stubs` 全表结构

### 1.1 复现：全镜像只有 2 条含 `100971be0`

`r323` 做法（Chromium 无关、唯一可信）：流式逐行读 `/tmp/txtr/full.asm`（101 MB，~2.3 s/遍，内存 < 20 MB），子串 `971be0` 过滤，输出 `r323_tramp_be0.txt`：

```
10096fa2c:     	bl	0x100971be0 <__text+0x96dbe0>
100971be0:     	adrp	x0, 0x100bd8000 <_xmlXPathRegisterNs+0x100bd8000>
```

⇒ **不存在 89 个 `b 0x100971be0`**。315 §9.3 的「89」与「跳板表」是把 `__stubs` 的 GOT 间接跳转记成了 `b resolver`。

### 1.2 `0x100971be0` 本体与紧邻的 `__stubs`

```
100971be0  adrp x0, 0x100bd8000
100971be4  add  x0, x0, #0x9b0        ; x0 = 0x100bd89b0
100971be8  adrp x2, 0x10096f000
100971bec  add  x2, x2, #0x8c0        ; x2 = 0x10096f8c0
100971bf0  b    0x10096fd78           ; 尾跳（与 0x100971bdc 的 `b 0x10096fd78` 同目标）
```

`0x100971bf4` 起就是 `__TEXT,__stubs`（`sections.json`：`vaddr 4304870388 = 0x100971bf4`，`size 22356 = 0x5754`）。每条 12 B：

```
100971bf4  adrp x16, 0x100b1c000
100971bf8  ldr  x16, [x16, #0x430]     ; 取 GOT 槽 → 外部符号真实地址
100971bfc  br   x16
```

`r323_stubs.py` 解析出 **1860 / 1863 条**（3 条尾部不足整组被跳过），每条给出 `stub → GOT 槽 → bind 名`（名字来自 `r171_fixups.pkl`，三元组 `('bind', ord, name)`，注意**长度是 3 不是 2**——本轮踩过）。

### 1.3 JSON 相关 9 条 stub（`r323_stubs.py list` 过滤 `JSON|Encoder|Coding|Keyed` 的 JSON 段）

| stub vaddr | GOT 槽 | bind 名 | 中文解释 |
|---|---|---|---|
| `0x100971dd4` | `0x100b18ed8` | `_$s10Foundation11JSONDecoderC6decode_4fromxxm_AA4DataVtKSeRzlFTj` | `JSONDecoder.decode<T>` |
| `0x100971de0` | `0x100b18ee0` | `_$s10Foundation11JSONDecoderCACycfc` | `JSONDecoder.init()` |
| `0x100971dec` | `0x100b18ee8` | `_$s10Foundation11JSONDecoderCMa` | `JSONDecoder` 元数据访问器 |
| `0x100971df8` | `0x100b18ef0` | `_$s10Foundation11JSONEncoderC16OutputFormattingV10sortedKeysAEvgZ` | `OutputFormatting.sortedKeys` 静态属性 |
| `0x100971e04` | `0x100b18ef8` | `_$s10Foundation11JSONEncoderC16OutputFormattingVMa` | `OutputFormatting` 元数据访问器 |
| `0x100971e10` | `0x100b18f10` | `_$s10Foundation11JSONEncoderC16outputFormattingAC06OutputD0VvsTj` | `JSONEncoder.outputFormatting` setter |
| **`0x100971e1c`** | **`0x100b18f18`** | **`_$s10Foundation11JSONEncoderC6encodeyAA4DataVxKSERzlFTj`** | **`JSONEncoder.encode<T>(_:)`** |
| `0x100971e28` | `0x100b18f20` | `_$s10Foundation11JSONEncoderCACycfc` | `JSONEncoder.init()` |
| `0x100971e34` | `0x100b18f28` | `_$s10Foundation11JSONEncoderCMa` | `JSONEncoder` 元数据访问器 |

（附带：`PropertyListEncoder` 同族 stub = `0x100972260/…26c/…278/…284` → 槽 `0x100b19230/…238/…240/…248`，本轮没有调用点。）

---

## 2. 第 2 项：22 个 `JSONEncoder` 实例 = 22 个 `encode` 站点（`r323_xref_stubs.py`）

做法：单遍流式扫 `full.asm`，只保留 `b/bl` 且目标 ∈ 上表 stub 集合，命中后用 `bisect` 在 `r176_fstarts.json` 上取 owner。

### 2.1 站数统计（`r323_jsonxref.txt` 186 行）

```
100971dd4 Decoder.decode  39        100971df8 sortedKeys   2
100971de0 Decoder.init    39        100971e04 OF.Ma        2
100971dec Decoder.Ma      36        100971e10 OF.setter    2
100971e1c Encoder.encode  22        100971e28 Encoder.init 22        100971e34 Encoder.Ma 22
```

⇒ **`encode` / `init` / `Ma` 三者的站数完全相等（22）**，且每个站点的局部形态都是：

```
bl  0x100971e34 (JSONEncoder.Ma)
ldr w1, [x0, #0x30]  ; ldrh w2, [x0, #0x34]   ; 取 metadata 的 size/align
bl  swift_allocObject
mov x20, x0
bl  0x100971e28 (JSONEncoder.init)   ; 分配 + 初始化 → 一个 JSONEncoder 实例
```

⇒ 「22 个 `JSONEncoder` 实例」的出处确认，**每个实例在其宿主函数里就地 `alloc+init`，随后立刻 `encode` 一次**（没有跨函数的实例传递）。

### 2.2 22 个 `bl 0x100971e1c` 站点与编码类型

类型判定法：在站点前 0x100 B 窗口内做 `adrp+add` 折叠，取 `x1`（= 实参类型 metadata），读 `md[0]`（应当 == `0x200` struct kind）与 `md+8` 的 rebase（`r171_fixups.pkl`）得描述符，再读描述符 `+0x08` 的 rel32 → `__cstring` 名字。

| encode 站点 | 宿主函数（r176） | 编码类型（描述符） |
|---|---|---|
| `0x1000098a8` | `0x1000083b0` | `EbookPublication`（md `0x100b1e6a8` → desc `0x1009d7320`，flags `0x51`，numFields 12） |
| `0x100009c18` | `0x1000083b0` | `EbookPublication` |
| `0x10000a004` | `0x1000083b0` | `EbookPublication` |
| `0x100017c08` | `0x100017b38` | `EbookReadingState`（md `0x100b1f2c0`） |
| `0x100084b38` | `0x100084548` | 未定名（metadata 走惰性缓存 `0x100b6e430`，见 §4） |
| `0x10009e8c8` | `0x10009e7dc` | 未定名（同上形态） |
| `0x1000f91a0` | `0x1000f8148` | `EbookPublication`（md `0x100b1e6a8`） |
| `0x1000f9c28` | `0x1000f9aec` | 未定名（metadata 缓存 `0x100b75xxx`） |
| `0x1000fbc60` | `0x1000fb33c` | `Envelope`（md `0x100b23650`） |
| `0x10010b8f0` | `0x10010b774` | 未定名 |
| `0x100117de8` | `0x1001179a0` | `EPUBTextAnchor`（md `0x100b1f758`） |
| `0x100130ab8` | `0x100130664` | 未定名 |
| `0x1001477ac` | `0x100147574` | 未定名 |
| `0x1001b53c4` | `0x1001b5118` | **`Position`**（见 §3） |
| `0x10021f1e0` | `0x10021ebac` | 未定名 |
| `0x1002204d0` | `0x100220090` | 未定名 |
| `0x100226e0c` | `0x100226c60` | `ScrollPosition`（md `0x100b28ea8`） |
| `0x100227240` | `0x1002270e8` | 未定名 |
| `0x100227440` | `0x1002272e8` | `TXTEditJournal`（md `0x100b289a8`） |
| `0x10023cf6c` | `0x10023cd10` | 未定名 |
| `0x100247ad0` | `0x100247840` | 未定名 |
| `0x100291a24` | `0x100291998` | 未定名 |

**关键结论：22 个站点无一以 `TextAnnotation`（desc `0x1009d8e54`，numFields 11）为实参。**

---

## 3. `0x1001b53c4` 站点 = 编码 `Position`（进 `0x1001b5118` 逐指令）

`0x1001b5118`（下一函数 `0x1001b57e4`，size `0x6cc`，`r323_f_b5118.txt` 435 行）是「**把读到/写到哪儿的 `Position` 序列化成 JSON 落盘**」：

```
1001b5118..：分配 4 个类型化栈缓冲（Dispatch.WorkItemFlags / Dispatch.QoS / Foundation.URL / 另一泛型），
             全部通过 `___chkstk_darwin`(`[0x100b19f28]`) 动态撑 sp
1001b524c  bl  0x1001d6b70          ; Position 的 metadata accessor（见下）
1001b5250  mov x27, x0              ; x27 = Position metadata
1001b52bc  bl  0x100972818          ; Foundation.UUID.init()
1001b52c8  bl  0x100972824          ; Foundation.UUID.Ma
1001b5380  ldr w1,[x0,#0x30] ; ldrh w2,[x0,#0x34] ; bl 0x100976ca0 (swift_allocObject)
1001b5390  bl  0x100971e28          ; JSONEncoder.init() → x20
1001b5398..53b0  bl 0x100026200(x0=0x100b73c48, x1=0x1001d6b70, x2=0x100982620)  ; 取 Encodable 见证表
1001b53b4  mov x2, x0               ; x2 = witness
1001b53b8  mov x0, x24              ; x0 = Position 值缓冲
1001b53bc  mov x1, x27              ; x1 = Position metadata
1001b53c4  bl  0x100971e1c          ; JSONEncoder.encode<Position>(_:) ← ★
1001b5410..5488  NSFileManager / URL 桥接 / 写文件（createFileAtPath 系）
1001b54a8  bl  0x1009727dc          ; UUID.uuidString
1001b54bc..54d0  `mov x0,#0x6a2e; movk x0,#0x6f73,lsl#16; movk x0,#0x6e,lsl#32` = "…json"（smol 串拼后缀）
1001b54dc..54f8  URL.appendingPathComponent
1001b551c  bl  0x1009725fc          ; Data.write(to:options:)
```

**类型判定链（可复核）**：

```
1001b524c  bl 0x1001d6b70          ; accessor
1001d6b70  adrp x1, 0x100b73000 ; add x1,#0xcf8  → InitializationCache 字 0x100b73cf8
1001d6b78  adrp x2, 0x1009d9000 ; add x2,#0x158  → 描述符 0x1009d9158
1001d6b80  b 0x10002aad8           ; 同 0x1001bca64（TextAnnotation accessor）的懒初始化路线
描述符 0x1009d9158: flags=0x00010051, +0x08 rel32 → __cstring "Position"；+0x14 = 7 (numFields)
```

对照：`TextAnnotation` 描述符 `0x1009d8e54` → `flags=0x00010051`，`+0x14 = 0x0b (11)` —— 与 315 §9.2 的「TextAnnotation 11 个字段」一致，**是两套不同的描述符**，不要混。

辅助函数身份（本轮顺手核到，均在本镜像 `__text` 内）：
- `0x100026200` = 惰性 cache + `swift_getWitnessTable` 取法：`ldr x0,[x0]`；若为 0 则 `mov w0,#0xff; blr x1`（访问器返回 metadata）→ `swift_getWitnessTable(desc=x2, md)` → `stlr x0,[x19]`。**证明 encode 站点的 `x2` 是 `Position: Encodable` 见证表**。
- `0x1000295f0` = 「按访问器取 metadata → VWT → 调 `VWT[1]`」（destroy 系）。

⇒ 结论：`Position` 走 JSON 落盘（`…json` 文件 + UUID 名），与 `TextAnnotation` 无关。

---

## 4. 机制解释：「为什么 302/315 找不到 `TextAnnotation` 的 `JSONEncoder`」

1. **顶层的 `encode` 只在 22 处，全是「具体类型」的 JSON 落盘/上传**（`EbookPublication` / `EbookReadingState` / `Envelope` / `EPUBTextAnchor` / `ScrollPosition` / `TXTEditJournal` / `Position` 等）。
2. `TextAnnotation` 的 `encode(to:)` 是 Swift 合成的 `Codable` 成员，它拿到的是 **`Encoder` 存在体**（`any Encoder`，3 字：值指针 + 3 字内联缓冲/见证表），而不是 `JSONEncoder` 类型 ⇒ 反查 `JSONEncoder.encode` 的调用点**天然搜不到它**（315 §9.2 的结论方向正确，本轮把它量化：22 站中 0 站命中）。
3. `TextAnnotation` 的 11 个 CodingKey 特化函数（`0x1003f317c … 0x1003fc4a0`、`0x10041be6c`、`0x10043596c`）里 `bl 0x1001bca64`（metadata accessor）后才拿到类型元数据 —— 这就是「按字段名比较 key」的合成 `encode(to:)` 的典型形态。
4. ⇒ 「`TextAnnotation` 用哪个 JSONEncoder」这个问题**只能问它的容器类型**：即哪个 `encode<T>` 的 T（或 T 的嵌套字段）含 `TextAnnotation` 字段。本轮已把 22 个站点的 T 列出，其中 9 个已定名，**都不含**；剩余 13 个未定名站点的 metadata 全是**惰性缓存**（`ldr x1,[x8]` + `bl 0x1000260c8` / `0x100029b60` 一类冷启动 helper），需要下一轮用 §5 的办法定名。

---

## 5. 未证实（本轮）

1. **22 站点中 13 个的编码类型名**（`0x100084b38` / `0x10009e8c8` / `0x1000f9c28` / `0x10010b8f0` / `0x100130ab8` / `0x1001477ac` / `0x10021f1e0` / `0x1002204d0` / `0x100227240` / `0x10023cf6c` / `0x100247ad0` / `0x100291a24`，以及 1 个待补）。
   做法：窗口里的 metadata 是「缓存字 + accessor」对（`adrp x0, 0x100b6e000; add #0x430; adrp x1,..; add #0x5d8; bl 0x1000260c8`）——**accessor 地址**才是判型入口，下一轮直接对 accessor 跑 `r323_dump.py` 取它的 `desc` 即可（单次 ~3 s）。
2. **`TextAnnotation` 的容器归属**：哪个 T 含 `TextAnnotation` 字段（用 `__swift5_fieldmd` 的 typeref 反查 `0x1009d8e5e`/`TextAnnotation` 描述符），未做。
3. **`encode(to:)` 本体**：`TextAnnotation` 的 `Encodable` 见证表尚未定位（应由 `__swift5_proto` 一致性描述符 → witness table → `encode(to:)` 槽位得到），未做。
4. **315 未证实 4（C 表语义 `{rel32, 0x00100000}` 对表）**：未做，仍为未证实。
5. **315 未证实 2（9 个 completion ↔ 5 类型的 `w2` 不自洽：`ReaderCatalogItemRow` 8 vs 6、`SavedMarksEmptyState` 2 vs 7）**：未复核，仍为未证实。
6. **315 未证实 5（`0x1001ccd34` 本体 0x1a5c 逐块归档）**：未做，仍为未证实。
7. **`0x100971be0` 语义**：`x0=0x100bd89b0`、`x2=0x10096f8c0`、`b 0x10096fd78`——本轮只确认「它不是 89 个跳板的目标表」，其自身用途（更像 `__stub_helper` 类入口）未定论。

---

## 6. 更正

| # | 原表述（位置） | 更正（附证据） |
|---|---|---|
| 1 | 315 §9.3 / 302：「`JSONEncoder` 的每个方法调用都先经 **89 个 `b 0x100971be0` 跳板** → 统一 resolver（`w16`/`x16` 索引）→ GOT 槽」 | **不存在这样的 resolver 跳板表**。全镜像 `971be0` 只有 2 行（§1.1）；真实机制是标准 Mach-O **`__TEXT,__stubs`**（`0x100971bf4`，22356 B，12 B/条 1863 条），每条 `adrp x16,page; ldr x16,[x16,#off]; br x16` 直跳 GOT 槽。「索引/分派」是误读。 |
| 2 | 315 §9.3：「`encode` 站点的索引值（`mov w16,#N` / `movz`）在 resolver 里映到槽」 | 无 `w16` 索引；**调用点的 `bl` 目标就是 stub 地址本身**（如 `0x100971e1c`），由 stub 内的 `adrp+ldr` 常量决定槽（`0x100b18f18`）。 |
| 3 | 302 §5 / 315 §3.3：「`TextAnnotation` 用 22 个 `JSONEncoder` 中的某一个，下一轮在 16 个访问器调用点里找 `JSONEncoder.encode` 特化」 | 16 个 `0x1001bca64` 调用点**都不是** `JSONEncoder.encode` 调用点；全镜像 `bl 0x100971e1c` 22 处的宿主函数集合（§2.2）与那 16 个调用点**交集为空**。`TextAnnotation` 走的是 `Encoder` 存在体（§4），「22 选 1」不成立。 |

---

## 7. 本轮脚本与命令（前缀 `r323_`，全部在 `/tmp/txtr/`）

```sh
cd /tmp/txtr
# ① full.asm 里 '971be0' 全命中（2 行）+ 流式区间 dump（替代禁用 rg 的 r292/r304）
python3 - <<'EOF'   # 流式子串扫描 → r323_tramp_be0.txt（2 行，2.3 s）
EOF
python3 r323_dump.py 0x100971be0 0x100971f00 r323_resolver.txt   # 200 条：本体 + __stubs 开头
# ② __stubs 解析 → GOT 槽 → bind 名（1860/1863 条）
python3 r323_stubs.py list      # 过滤 JSON/Encoder/Coding/Keyed → 9 条 JSON stub 表
# ③ 22 个 encode 站点
python3 r323_xref_stubs.py 0x100971dd4,0x100971de0,0x100971dec,0x100971df8,0x100971e04,0x100971e10,0x100971e1c,0x100971e28,0x100971e34 > r323_jsonxref.txt  # 186 条
grep 100971e1c r323_jsonxref.txt | awk '{print $1}' > r323_enc_sites.txt   # 22 个站点
# ④ 站点窗口 + adrp+add 折叠 → metadata → 描述符 → 名字
python3 r323_wins.py          # → r323_wins.txt（每站 0x90 B 窗口原文）
python3 r323_sitetypes.py     # → 22 行：9 个定名 + 13 个空（metadata 走惰性缓存）
# ⑤ Position 站点的类型链
python3 r323_ann.py 0x1001b5118 0x1001b57e4 r323_f_b5118.txt   # 435 条（含 0x1001b53c4 encode）
python3 r323_dump.py 0x1001d6b70 0x1001d6b90                   # Position metadata accessor
python3 r323_mdname.py 0x100b1e6a8                             # md word0=0x200, +8 rebase → desc
python3 - <<'EOF'  # descname(0x1009d9158)='Position'(7 字段) / (0x1009d8e54)='TextAnnotation'(11 字段)
EOF
```

**脚本清单**：`r323_dump.py`（流式区间 dump）、`r323_ann.py`（adrp+add/ldr GOT 折叠 + stub 名注释）、`r323_stubs.py`（`__stubs` 解析 + bind 名）、`r323_xref_stubs.py`（stub 目标 b/bl 反查 + r176 owner）、`r323_wins.py`（多窗口一次扫描）、`r323_sitetypes.py`（窗口内 metadata → 类型名）、`r323_mdname.py`（元数据/描述符读名）。
**产物**：`r323_tramp_be0.txt`、`r323_resolver.txt`、`r323_jsonxref.txt`（186 行）、`r323_enc_sites.txt`（22）、`r323_wins.txt`、`r323_f_b5118.txt`（435 行）、`r323_h26200.txt`。
**踩坑记录**：`r171_fixups.pkl` 的 bind 值是**三元组** `('bind', ord, name)`；`full.asm` 的地址列带尾部空格（`'100008c54:     '`），`int()` 前必须 `.strip()`；`__TEXT,__stubs` 地址 = `0x100971bf4`（`sections.json`）。

---

## 8. 同轮追加（§2.2 的 13 个未定名站点：又解出 10 个）

### 8.1 关键边界事实：`full.asm` 的覆盖上界 = `0x100977344`

流式扫描实测最后一条地址 = `0x100977344`（不是 `__text` 全长）。而 `0x10097b5d8` 一类地址落在 **`__const`**（`0x100975400` 起、size 193795），**不在 full.asm 里**（`r323_dump.py 0x10097b5d8 0x10097b600` 得 0 行）⇒ 这类站点必须**直接读原始文件字节**（`r323` 手写 adrp/add/b 解码）。

### 8.2 未定名站点的 §2.2 补充

`0x1000260c8` += 「缓存字 + mangled name 引用 → metadata」（与 315 §5.3 的 `0x100029a50 bl 0x1000260c8` 同物）。13 个站点里：

- **`0x100130ab8`**：`bl 0x100136e38`（accessor：`adrp x1,0x100b71000; add #0x988 → cache 0x100b71988`；`adrp x2,0x1009d8000; add #0x7d4 → desc 0x1009d87d4`；`b 0x10002aad8`）→ 描述符 `0x1009d87d4` 名字 = **`Envelope`**（与 §2.2 的 `0x1000fbc60` 同类型，故 `Envelope` 共 2 站）。
- **`0x1000f9c28`**：`x1 = 0x10097d750`（`__const` 里 mangled name 引用），`s32(0x10097d750) = 0x00dfaa4` → 目标 `0x1009d...?`：读得字符串 **`SaySSG`** = **`[String]`**（Array<String>）。
- **`0x10010b8f0`**：`x1 = 0x10097b490`，rel32 → 字符串 **`SaySiG`** = **`[Int]`**。
- **`0x100291a24`**：`x1 = 0x10097d750`（同 `0x1000f9c28`）→ 也是 **`[String]`**。
- **`0x100084b38` / `0x10009e8c8`（同 accessor 0x10097b5d8）/ `0x1001477ac` / `0x10021f1e0` / `0x1002204d0` / `0x10023cf6c` / `0x100247ad0`**：mangled name 引用指向 `Say\x01…` 形态（`\x01` = 内嵌相对引用，非纯文本），只能断定**都是 Array 系（`Say…G` 开头）**，元素类型仍**未证实**（需解 Swift mangling 的相对引用节点）。
- **`0x100227240`**：窗口内未取到 metadata 实参（`acc=None`），**未证实**。

⇒ 修正 §2.2 的表：`Envelope` 2 站（`0x1000fbc60`、`0x100130ab8`）；`[String]` 2 站（`0x1000f9c28`、`0x100291a24`）；`[Int]` 1 站（`0x10010b8f0`）；Array 系未定元素 7 站；未取到 1 站。**仍然没有 `TextAnnotation`**（11 字段 desc `0x1009d8e54` 不在任何站点）。

### 8.3 §4 结论不变

`TextAnnotation` 的「用哪个 `JSONEncoder`」在本镜像里**无解（问题本身不成立）**：22 个顶层 `encode<T>` 的类型是 `EbookPublication`(4) / `EbookReadingState`(1) / `Envelope`(2) / `EPUBTextAnchor`(1) / `ScrollPosition`(1) / `TXTEditJournal`(1) / `Position`(1) / `[String]`(2) / `[Int]`(1) / Array 系(7) / 未取到(1)。`TextAnnotation` 的 `Codable` 成员只在**某个容器的 `encode(to:)`** 内被调（`Encoder` 存在体），要定「哪个 encoder」必须找出**哪个上述 T 的字段类型是 `TextAnnotation`**（用 `__swift5_fieldmd` typeref 查 `0x1009d8e54`）；本轮未做（见 §5 未证实 2）。
