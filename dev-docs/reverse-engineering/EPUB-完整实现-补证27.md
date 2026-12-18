# EPUB 完整实现 · 补证 27：`ReaderSettings` byFormat 写入 20/21 字段（`usesTXTSpacing` 丢失）/ 读取侧 21 键 + legacy 回落 / 枚举描述符 28B = ABI 原样

- 轮次：第 283 轮（EPUB 补证 27）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`（30460 条）
- 前序：`EPUB-完整实现-补证26.md`（未证实 1/2/3/5）、`EPUB-完整实现-补证25.md`（未证实 3/4）、`任务书-下一会话续跑.md`（关键 ABI 节）
- 主攻（两条主线，另加一条顺手闭合）：
  1. `ReaderSettings` 持久化：byFormat 字典读写是否覆盖全部 21 字段 + 缺键回落（补证 26 未证实 1）
  2. 枚举描述符 28 字节与 ABI 的「差距」（补证 26 未证实 3）——顺手做掉，因为它是纯字节/头文件对照
  3. `TextAnnotation` 编码器键策略（补证 26 未证实 2）——本轮做到「同构证据级」，见 §3
  4. 「前缀静态现象」+ `initStructMetadata` 版本（补证 25 未证实 3/4）——见 §4

---

## 结论先行

1. **（闭合 补证 26 未证实 1 的一半，且给出反例）`ReaderSettings` 走的是「手写 `[String: Any]` 字典」而不是 `Codable`**：
   - 写端 **`0x1001b46b4`**（`r176_fstarts` 区间 `0x1001b46b4..0x1001b4b5c`，长 `0x4a8`）把 `ReaderSettings` 展开成 **21 个 `(String, Any)` 对**（`swift_allocObject(w1=0x410, w2=7)` + `_ContiguousArrayStorage` 头 `0x20` ⇒ `(0x410−0x20)/0x30 = 21` 条，每条 48 B = `String`(16) + `Any`(32)，与 §1.2 逐条地址吻合）；随即 `0x10019fd44` 把它转成 `Dictionary<String, Any>`（`DictionaryStorage.allocate` + 每条 `lsl #4` 键、`lsl #5` 值，正好 16 B / 32 B）。
   - **21 条里只有 20 条是 `ReaderSettings` 的字段，第 21 条是版本戳 `backgroundAppearanceVersion = 1`（Int）；21 字段中的 `usesTXTSpacing`（偏移 `0x28`，Bool）字段既不在写入集里，也在全二进制内找不到任何以它为键的字典读写**（`r283_smolscan.py` 全量扫 101 MB：`usesTXTSpacing` 命中 **0** 处；同法对 `pageSidePadding` 命中 1 处 = `0x1001cd12c`，证明扫描器灵敏）。⇒ **byFormat 持久化口径下 `usesTXTSpacing` 是「死字段」**（不落盘、不读回，恒取默认值）。
   - 读端 **`0x1001ccd34..0x1001ce790`**（长 `0x1a5c`）读 20 个字段键（含 `pageSidePadding`，说明它是写端漏写、读端照读的不对称），缺键回落策略见 §1.4：数值键走 `0x1001b4598`（**缺键/类型不符/NaN → 默认值；越界 → 夹到 `[lo, hi]`**），布尔键缺键回落 **legacy `reader.xxx` 前缀键（UserDefaults 直读）**，再不行取硬默认（例：`showReadingStatusBar` 默认 **true**，`0x1001cd6e0 mov w8,#0x1`）。
   - **容器级回落**：`0x1001ccd34+0x1fc`（`0x1001ccf30`）：入参字典为空 ⇒ `UserDefaults.dictionaryForKey("reader.settings.v1")`（selector `0x100ab63d8 = dictionaryForKey:`，键 `0x1009b9a90`）当字典用（旧版全局档）。**字段级回落**：7 个字段有 `reader.` 前缀旧键（`reader.showReadingStatusBar` / `reader.showReadingProgress` / `reader.firstLineIndentCharacters` / `reader.lightBackgroundHex` / `reader.nightBackgroundHex` / `reader.dayTextHex` / `reader.nightTextHex`）。
   - **新老版本闸门**：`backgroundAppearanceVersion`（`0x1009b9c40`）在 `0x1001cdca4` 读出 → `integerValue`（selector `0x100ab6e37`）→ `cmp x21,#0x1` / `b.ne 0x1001cdd30`：**`== 1` 才走 `dayBackgroundDesign/nightBackgroundDesign` 复合对象路径，否则退回 `reader.*Hex` 旧键路径**。
2. **（闭合 补证 26 未证实 3）枚举描述符 28 字节不是差距，是上一轮的字段命名写错了**：Swift 6.2 ABI 的 `TargetEnumDescriptor` 在 20 B type 前缀之后**只有 2 个 u32**（`NumPayloadCasesAndPayloadSizeOffset` @`+0x14`、`NumEmptyCases` @`+0x18`，合计 28 B，`r262_Metadata62.h:4957-4962` 原文），**没有 `NumFields`**；`TargetStructDescriptor` 才是 `NumFields` + `FieldOffsetVectorOffset`（同样 28 B）。前一轮的 `+0x18 == FD.NumFields` 是「无载荷枚举下 `NumEmptyCases == NumFields`」的巧合（实测 **220/227** 成立）。
3. **（补证 26 未证实 2 → 闭合到「同构证据级」）`TextAnnotation` 的 encode 侧是编译器合成、无自定义键映射**：`Encodable` 见证 thunk `0x1001b03d0` → `0x1001af900`（长 `0x370`），**11 个 encode 站点**逐个对应 11 个 CodingKeys（顺序 = 字段顺序），唯一的分支是 `try` 错误传播（`cbnz x21, 0x1001afc3c`）；**`note`/`chapterTitle` 两个 `String?` 用 `encodeIfPresent`（nil 时不写键）**，其余 9 个无条件写。⇒ 没有改名、没有选择性省略（除两个 optional）。**残留**：`JSONEncoder.keyEncodingStrategy` 是否被改成 `.convertToSnakeCase` 仍未定（见 §未证实 5）。见 §4。
4. **（补证 25 未证实 4/3）「前缀静态」与 `swift_initStructMetadata` 版本**：本轮**未推进**（时间用在 §1 与 §5）。已顺带记录：`TextAnnotation` 静态 metadata `0x100b735e0` 的 VWT `0x100b73568` 仍是占位 `flags=0x00400000 (Incomplete)`、`size=0 stride=0`、11 个字段偏移全 0（`r255_layout.py 0x1009d8e54` 输出），与补证 25 §1 的「运行期补全」一致；但「前缀静态」的一般规律本轮没有加新样本。

---

## 1. 闭合 补证 26 未证实 1：`ReaderSettings` 的 byFormat 持久化链

### 1.1 调用链（全部由 `bl` 实证）

```
0x1001a5990  (def: defaults, dict: [BookFormat : ReaderSettings])   ← 写入口，长 0x3bc
  ├─ 0x1001a59c0 → 0x1001a3c28(dict)        : [BookFormat:ReaderSettings] → [(String, [String:Any])]
  │      ├─ 0x1001a3dcc..0x1001a3e84        : BookFormat(1 B) → 格式名字（smol）switch
  │      ├─ 0x1001a3ec8 → 0x10009a5cc       : 值类型拷贝（VWT witness#2 initializeWithCopy）
  │      ├─ 0x1001a3ed0 → 0x1001b46b4       : ReaderSettings → 21 条 (String, Any) 数组
  │      │      └─ 0x1001b4af4 → 0x10019fd44: [(String,Any)] → Dictionary<String,Any>
  │      └─ 0x1001a3f08..0x1001a3f1c        : append (String key, 值) 到 24 B 步长的数组
  ├─ 0x1001a5a14 → 0x1001c4908              : Dictionary(uniqueKeysWithValues:)  → [String: [String:Any]]
  ├─ 0x1001a5a54 → _bridgeToObjectiveC      : NSDictionary
  ├─ 0x1001a5a68..0x1001a5a78               : 键 0x1009b9ab0 "reader.settings.byFormat.v1"（len 0x1b=27）
  ├─ 0x1001a5a98 → objc_msgSend(sel 0x100ab8c97 = setObject:forKey:)
  ├─ 0x1001a5aac → NSUserDefaults.standardUserDefaults（sel 0x100ab90e6）
  ├─ 0x1001a5acc : cmp x20, x22 / b.ne 0x1001a5d08  → 只有 defaults === .standard 才做后面的旧档镜像
  └─ 0x1001a5ad4..0x1001a5d04 : 取字典第一个 ReaderSettings → 0x10009a5cc 拷贝 → 3 组 (word,word) 收集
        → 0x100096a58（[String:String] 构造，见 §1.6）→ 0x1001f27c8
```

`0x1001c4908`（`Dictionary(uniqueKeysWithValues:)` 特化，长 `0x38c`）在 `0x1001a5a18` 有 `cbnz x21, 0x1001a5d2c`（失败路径 → `swift_unexpectedError`，`0x1001a5d2c` 处 `swift_unexpectedError(x0=x21, x1=0x1009aa270, w2=0x25, w3=1, w4=0x202e)`）⇒ 说明这一步带 `try`/不可失败假设。

### 1.2 写端 `0x1001b46b4`：21 条 `(String, Any)` 逐条地址（**唯一证据表**）

分配：`0x1001b46d8..0x1001b46f4`
```
0x1001b46e8 bl 0x1000260c8      ; 取 _ContiguousArrayStorage 的泛型 metadata（x0=0x100b6e2c0, x1=0x10097b440）
0x1001b46ec mov w1,#0x410       ; 字节数 0x410
0x1001b46f0 mov w2,#0x7         ; 对齐掩码 7（2^3=8）
0x1001b46f4 bl swift_allocObject
0x1001b4700 ldr q0,[x8,#0x7c0]  ; 0x1009807c0 常量（count/capacity）
0x1001b471c str q0,[x0,#0x10]   ; _countAndCapacity
```
⇒ `(0x410 − 0x20) / 0x30 = 0x3f0/0x30 = 21` 条，元素基址 `storage+0x20 + i*0x30`。元素内布局（由写法反推）：`+0x00` 键 `String`(16 B)、`+0x10` 值内联区 (≤16 B)、`+0x28` `Any` 的类型 metadata 指针（8 B）——即 `MemoryLayout<(String, Any)>.size` 的 16+32=48 布局。

| # | 元素基址 | 键构造指令（地址） | **键名** | 值来源（指令 @ 地址） | 值类型 metadata |
|---|---|---|---|---|---|
| 0 | `0x20` | smol `0x1001b4704..0x1001b4718` + tag `0x1001b4720` | **`fontSize`** | `ldr d0,[x20]` @`0x1001b4728` → `str d0,[x0,#0x30]` | `_$sSdN` @`0x1001b4730` (Double) |
| 1 | `0x50` | smol `0x1001b4738..0x1001b4758` | **`fontFamily`** | `ldur q0,[x20,#0x8]` @`0x1001b475c` → `str q0,[x0,#0x60]` | `_$sSSN` @`0x1001b4768` (String) |
| 2 | `0x80` | smol `0x1001b4770..0x1001b4790` (tag `0xEB`=11) | **`lineSpacing`** | `ldp d0,d1,[x20,#0x18]` → `str d0,[x0,#0x90]` | `_$sSdN` |
| 3 | `0xb0` | cstr `0x1009b9ad0` + count `0xd000..0010` @`0x1001b47ac/0x1001b47b4` | **`paragraphSpacing`** (16) | `d1` → `str d1,[x0,#0xc0]` | `_$sSdN` |
| 4 | `0xe0` | cstr `0x1009b9af0` @`0x1001b47bc..0x1001b47d4` | **`characterSpacing`** (16) | `ldp d0,d1,[x20,#0x30]` d0 → `str d0,[x0,#0xf0]` | `_$sSdN` |
| 5 | `0x110` | cstr `0x1009b9b40` + count `0xd0..19`(=25) @`0x1001b47f0` | **`firstLineIndentCharacters`** (25) | `d1` → `str d1,[x0,#0x120]` | `_$sSdN`（注意：字段类型是 **Double**，见 `r255_layout.py`） |
| 6 | `0x140` | smol `0x1001b4804..0x1001b4828` (tag `0xEF`=15) | **`pageSidePadding`** | `ldr d0,[x20,#0x40]` → `str d0,[x0,#0x150]` | `_$sSdN` |
| 7 | `0x170` | smol `0x1001b4834..0x1001b4854` (tag `0xEC`=12) | **`keepScreenOn`** | `ldrb w10,[x20,#0x48]` → `strb w10,[x0,#0x180]` | `_$sSbN` @`0x1001b4860` (Bool) |
| 8 | `0x1a0` | cstr `0x1009b9b60` + count `0xd0..14`(=20) @`0x1001b4878` | **`showReadingStatusBar`** (20) | `ldrb [x20,#0x49]` → `strb [x0,#0x1b0]` | `_$sSbN` |
| 9 | `0x1d0` | cstr `0x1009b9ba0` + count `0xd0..13`(=19) | **`showReadingProgress`** (19) | `ldrb [x20,#0x4a]` → `strb [x0,#0x1e0]` | `_$sSbN` |
| 10 | `0x200` | smol `0x1001b48b0..0x1001b48cc` (tag `0xE9`=9) | **`nightMode`** | `ldrb [x20,#0x4b]` → `strb [x0,#0x210]` | `_$sSbN` @`0x1001b48d4` |
| 11 | `0x230` | smol `0x1001b48dc..0x1001b48f0` (tag `0xE8`=8) | **`pageMode`** | `ldr q0,[x20,#0x50]` → `str q0,[x0,#0x240]` | `_$sSSN` @`0x1001b48fc` |
| 12 | `0x260` | smol `0x1001b4908..0x1001b492c` (tag `0xED`=13) | **`backgroundHex`** | `ldp w8,w9,[x20,#0x60]` w8 → `str w8,[x0,#0x270]` | `_$ss6UInt32VN` @`0x1001b4934` |
| 13 | `0x290` | cstr `0x1009b9c00` + count `0xd0..12`(=18) | **`nightBackgroundHex`** (18) | `w9` → `str w9,[x0,#0x2a0]` | `_$ss6UInt32VN` @`0x1001b4950` |
| 14 | `0x2c0` | cstr `0x1009b9c60` + count `0xd0..13`(=19) | **`dayBackgroundDesign`** (19) | `ldur q0,[x20,#0x68]`/`ldur q1,[x20,#0x78]`/`ldr x8,[x20,#0x88]`（40 B 结构体）→ `0x1001de8a0` 装箱 → `str x20,[x19,#0x2d0]` | 装箱类 metadata（`0x1000260c8` 返回，`str x0,[x19,#0x2e8]`） |
| 15 | `0x2f0` | cstr `0x1009b9c80` + count `0xd0..15`(=21) | **`nightBackgroundDesign`** (21) | `ldp q0,q1,[x21,#0x90]` + `ldr x8,[x21,#0xb0]` → `0x1001de8a0` | 同上 |
| 16 | `0x320` | smol `0x1001b4a18..0x1001b4a2c` (tag `0xEA`=10) | **`dayTextHex`** | `ldp w8,w9,[x20,#0xb8]` w8 → `str w8,[x0,#0x330]` | `_$ss6UInt32VN` @`0x1001b4a30` |
| 17 | `0x350` | smol `0x1001b4a3c..0x1001b4a5c` (tag `0xEC`=12) | **`nightTextHex`** | `w9` → `str w9,[x0,#0x360]` | `_$ss6UInt32VN` @`0x1001b4a60` |
| 18 | `0x380` | cstr `0x1009b9c40` + count `0xd0..1b`(=27) @`0x1001b4a78` | **`backgroundAppearanceVersion`** (27) | **常量** `mov w8,#0x1` @`0x1001b4a94` → `str x8,[x19,#0x390]` | `_$sSiN` @`0x1001b4a8c` (Int) |
| 19 | `0x3b0` | cstr `0x1009b9ce0` + count `0xd0..18`(=24) @`0x1001b4aac` | **`dayTextMatchesBackground`** (24) | `ldrb w8,[x21,#0xc0]` → `strb w8,[x19,#0x3c0]` | `_$sSbN` @`0x1001b4abc` |
| 20 | `0x3e0` | cstr `0x1009b9d00` + count `0xd0..1a`(=26) @`0x1001b4ad4` | **`nightTextMatchesBackground`** (26) | `ldrb w8,[x21,#0xc1]` → `strb w8,[x19,#0x3f0]` | `_$sSbN` @`0x1001b4ae8` |

**核对**：`ReaderSettings` 21 个字段（`r255_layout.py 0x1009d8e38`）与上表**差集 = {`usesTXTSpacing`}**（偏移 `0x28`，Bool，flags `0x2` `Sb`）。写端读的全部偏移为 `0x00,0x08,0x18,0x20,0x28?,0x30,0x38,0x40,0x48,0x49,0x4a,0x4b,0x50,0x60,0x64,0x68..0x90,0x90..0xb8,0xb8,0xbc,0xc0,0xc1` —— **`0x28` 从未被读**（`0x1001b4728` 起逐条对照上表可复核）。⇒ **写集 20 字段 + 1 版本戳**。

**推断（依据：字段名与 `firstLineIndentCharacters` 同为「显示/排版参数」组、且 `usesTXTSpacing` 在描述符里紧跟 `paragraphSpacing`）**：`usesTXTSpacing` 是旧版 TXT 专属开关，byFormat 化之后被 `firstLineIndentCharacters / paragraphSpacing / characterSpacing` 这几个显式数值替代，故写入端被有意剔除；读端也没有任何兜底读取 ⇒ 运行期恒为结构体默认值（默认值填充在别处构造 ReaderSettings 时决定）。

### 1.3 写端外层：`BookFormat → 格式名字符串`（`0x1001a3c28`）

`0x1001a3c28` 里对字典键（1 字节步长，`0x1001a3d0c ldrb w8,[x8,x26]` ⇒ `BookFormat` 是 1 字节 RawRepresentable）做 switch（`0x1001a3dcc..0x1001a3e84`）：

| `w8` | 指令地址 | 常量构造 | 格式名 | tag（长度） |
|---|---|---|---|---|
| 0 | `0x1001a3e38..0x1001a3e48` | `mov w8,#0x5854` + `movk #0x54,lsl16`，`x8=-0x1d00000000000000`(=0xE3…) | **TXT** | 3 |
| 1 | `0x1001a3e08..0x1001a3e18` | `mov w8,#0x4450` + `movk #0x46,lsl16` | **PDF** | 3 |
| 2 | `0x1001a3e4c..0x1001a3e5c` | `mov w8,#0x5045` + `movk #0x4255,lsl16`，`0xE4…` | **EPUB** | 4 |
| 3 | `0x1001a3dec..0x1001a3df8` | `mov w8,#0x444d`，`0xE2…` | **MD** | 2 |
| 4 | `0x1001a3e60..0x1001a3e70` | `mov w8,#0x4f4d` + `movk #0x4942,lsl16`，`0xE4…` | **MOBI** | 4 |
| 5 | `0x1001a3e24..0x1001a3e34` | `mov w8,#0x5a41` + `movk #0x57,lsl16`，`0xE3…` | **AZW** | 3 |
| ≥6 | `0x1001a3e74..0x1001a3e80` | `mov w8,#0x5a41` + `movk #0x3357,lsl16`，`0xE4…` | **AZW3** | 4 |

（与任务书「外层键 = 格式名小串 TXT/PDF/EPUB/MD/MOBI/AZW/AZW3」**一致**；本轮补上每个 case 的地址与常量。）

### 1.4 读端 `0x1001ccd34`：键清单 + 缺键回落

**函数签名（据寄存器用法重建）**
```
func decodeSettings(format: BookFormat /*x0*/, defaults: NSUserDefaults /*x1→x28*/,
                    dict: [String:Any]? /*x2→x23*/, ... /*x3→x24*/, out: UnsafeMutablePointer<ReaderSettings> /*x8→x19*/)
```
（`0x1001ccd64..0x1001ccd74`：`mov x24,x3 / mov x23,x2 / mov x28,x1 / mov x20,x0 / mov x19,x8`；`0x1001ccd84 bl 0x1001cc9f4` 对 `x3` 求值得到 `0..3` 的枚举原始值（格式），并据此在 `0x1001cce24..0x1001cce50` 用 `fcsel` 选默认值：`d10 ∈ {21.0, 24.0}`、`d9 ∈ {0.0, 2.0}`、`d12 ∈ {1.0…, 30.0}`。）

**键（按读取顺序，均为 `0x10018c2f4`（`[String:Any].index(forKey:)`）的实参）**

| # | 读点地址 | 键名 | 键形态 | 备注 |
|---|---|---|---|---|
| 1 | `0x1001cce80` | `fontSize` | smol(8) | `0x1001cce68..0x1001cce78` 构造；后续 `doubleValue`（sel `0x100ab6477`） |
| 2 | `0x1001ccfe4` | `lineSpacing` | smol(11, tag `0xEB`) | 下限 2.0 夹取（`0x1001cd074 fmov d0,#2.0`） |
| 3 | `0x1001cd2c0` | `fontFamily` | smol(10) | |
| 4 | `0x1001cd39c` | `pageMode` | smol(8) | |
| 5 | `0x1001cd548` | `keepScreenOn` | smol(12, tag `0xEC`) | 缺省值 `1`（`0x1001cd5a0 mov w8,#1`） |
| 6 | `0x1001cd5d0` | `showReadingStatusBar` | LIT `0x1009b9b60` (count 20) | 缺省 **true** |
| 7 | `0x1001cd714` | `showReadingProgress` | LIT `0x1009b9ba0` (count 19) | 缺省 true |
| 8 | `0x1001cd858` | `nightMode` | smol(9, tag `0xE9`) | |
| 9 | `0x1001cd8f4` | `backgroundHex` | smol(13, tag `0xED`) | |
| 10 | `0x1001cdad0` | `nightBackgroundHex` | LIT `0x1009b9c00` (count 18) | |
| 11 | `0x1001cdca4` | `backgroundAppearanceVersion` | LIT `0x1009b9c40` (count 27) | 闸门，见 §1.5 |
| 12 | `0x1001cdde0` | `dayBackgroundDesign` | LIT `0x1009b9c60` (count 19) | 仅在 `version==1` 分支 |
| 13 | `0x1001cdecc` | `nightBackgroundDesign` | LIT `0x1009b9c80` (count 21) | 同上 |
| 14 | `0x1001cdfb8` | `dayTextHex` | smol(10, tag `0xEA`) | |
| 15 | `0x1001ce194` | `nightTextHex` | smol(12, tag `0xEC`) | |
| 16 | `0x1001ce358` | `dayTextMatchesBackground` | LIT `0x1009b9ce0` (count 24) | |
| 17 | `0x1001ce400` | `nightTextMatchesBackground` | LIT `0x1009b9d00` (count 26) | |
| 18 | `0x1001cd0a4` | `paragraphSpacing` | LIT `0x1009b9ad0` | 走 helper `0x1001b4598` |
| 19 | `0x1001cd0d8` | `characterSpacing` | LIT `0x1009b9af0` | 走 helper `0x1001b4598` |
| 20 | `0x1001cd274` | `firstLineIndentCharacters` | LIT `0x1009b9b40` | 走 helper |
| 21 | `0x1001cd12c` | `pageSidePadding` | smol(15, tag `0xEF`) | 走 helper（`0x1001cd140 bl 0x1001b4598`） |

**未出现**：`usesTXTSpacing`（`r283_smolscan.py` 全量 0 命中）。⇒ 读端 20/21，写端 20/21，**两边都在 `usesTXTSpacing` 上缺失**。

**数值键回落 helper `0x1001b4598`（`0x1001b4598..0x1001b46b4`，长 `0x11c`）——伪代码**
```c
double readDouble(/*x0:x1*/ String key, /*d0*/ double def, /*d1*/ double lo, /*d2*/ double hi,
                  /*x2*/ Dictionary<String,Any> dict) {
  if (dict.count == 0) return def;                    // 0x1001b45b4 ldr x8,[x2,#0x10]; cbz
  (idx, found) = dict.index(forKey: key);             // 0x1001b45e4 bl 0x10018c2f4
  if (!found) return def;                             // 0x1001b45e8 tbz w1 -> 0x1001b468c(释放后) -> 0x1001b4694 fmov d0,d10
  Any v = dict.values[idx];                           // 0x1001b45ec..0x1001b45f8 (stride 0x20 = 32 B/Any)
  if (!(v is NSNumber)) return def;                   // 0x1001b4638 swift_dynamicCast → tbz -> 0x1001b4694
  double d = ((NSNumber)v).doubleValue;               // 0x1001b4650 objc_msgSend(sel 0x100ab6477)
  if (fabs_bits(d) > 0x7fefffffffffffff) return def;  // 0x1001b4660..0x1001b4670 (NaN/Inf 退默认)
  if (d < lo) d = lo;                                 // 0x1001b4674 fcmp d9,d11; fcsel d0,d11,d9,ls
  if (d > hi) d = hi;                                 // 0x1001b467c fcmp d0,d8; b.le 返回; 否则 d0=d8
  return d;
}
```
> 该 helper 的**参数序**由 `0x1001cd140` 调用点直接读出：`x0/x1 = key`（smol 对）、`d0 = 默认`、`d1/d2 = 下/上界`（来自 `0x1001ccb88`，见 §1.4.1）、`x2 = dict`。

#### 1.4.1 `0x1001ccb88`（长 `0x1ac`）返回两个界
`0x1001cd100: mov x0,x24; bl 0x1001ccb88; fmov d2,d0; fmov d3,d1` → 再作为 `d1/d2` 传给 `0x1001b4598`（上界/下界）。**推断**：按屏宽/字号算 `pageSidePadding` 的合法区间（同函数在 `0x1001cd100` 之前对 `pageSidePadding` 的默认值 `d10` 也来自它）。**未证实**其内部公式。

### 1.5 版本闸门 `backgroundAppearanceVersion`

```
0x1001cdc84..0x1001cdca4 : dict["backgroundAppearanceVersion"]（键 0x1009b9c40，count 27）
0x1001cdcf8 bl swift_dynamicCast → NSNumber
0x1001cdd0c bl objc_msgSend(sel 0x100ab6e37 = "integerValue")   ; 0x1001cdd08 ldr x1,[0x100b64d70] → 0x100ab6e37
0x1001cdd1c cmp x21, #0x1
0x1001cdd20 b.ne 0x1001cdd30        ; ≠1 → 旧路径（reader.*Hex）
0x1001cdd24 b    0x1001cddb0        ; ==1 → 新路径（dayBackgroundDesign/nightBackgroundDesign）
```
写端写入的常量正是 `1`（§1.2 第 19 条：`mov w8,#0x1`）⇒ **「当前代」结构设计数据（40 B 的 `ReaderBackgroundDesign`）只在 `version == 1` 时被读；老数据只有 hex 时走 `reader.lightBackgroundHex` 等旧键。**（旧键 `reader.lightBackgroundHex` 的读点见 `0x1001cd930`，`adrp_index.txt` 第 29814 行同一区段。）

### 1.6 legacy 字段级回落（布尔键实例：`showReadingStatusBar`）

```
0x1001cd5b0..0x1001cd5d0 : 先 dict["showReadingStatusBar"]（LIT 0x1009b9b60）
0x1001cd5d4 tbz w1, 0x1001cd620   ; 键缺失 -> 释放字典 -> 0x1001cd628
0x1001cd610 bl swift_dynamicCast(→Bool) ; 0x1001cd614 tbz w0 -> 0x1001cd628
0x1001cd618 ldrb w8,[sp,#0x140] ; 命中 → w8 = 值 → b 0x1001cd6e4（写回 out）
0x1001cd628..0x1001cd63c : 旧键 LIT 0x1009b9b80 = "reader.showReadingStatusBar"（count 0x13=19）
0x1001cd650 bl objc_msgSend(defaults, dictionaryForKey:? /*sel [x25,#0xf98]*/)
0x1001cd670 bl _bridgeAnyObjectToAny(0x100975758)
0x1001cd690 ldr x8,[sp,#0x228]; cbz x8 → 0x1001cd6c8（空 Any 路径）
0x1001cd6b8 bl swift_dynamicCast(→Bool) ; 0x1001cd6bc tbz w0 → 0x1001cd6e0 mov w8,#1  ; **默认 true**
0x1001cd6c4 b 0x1001cd6e4
```
（`0x1001cd6c8` 处的 `0x100029a38` 调用是一个 `assert/trap` 型 thunk——传入 `x1=0x100b6d590`、`x2=0x10097e690`；它之后仍落到 `mov w8,#1`，即「空 Any 也取 true」。**未证实**该 thunk 是否 trap。）

**Legacy 键全集（读端 `reader.` 前缀，来自 `adrp_index.txt`）**

| 地址 | 键 | 对应新键 |
|---|---|---|
| `0x1009b9b80` | `reader.showReadingStatusBar` | `showReadingStatusBar` |
| `0x1009b9bc0` | `reader.showReadingProgress` | `showReadingProgress` |
| `0x1009b9b10` | `reader.firstLineIndentCharacters` | `firstLineIndentCharacters` |
| `0x1009b9be0` | `reader.lightBackgroundHex` | `backgroundHex` |
| `0x1009b9c20` | `reader.nightBackgroundHex` | `nightBackgroundHex` |
| `0x1009b9ca0` | `reader.dayTextHex` | `dayTextHex` |
| `0x1009b9cc0` | `reader.nightTextHex` | `nightTextHex` |

（`0x1009b9a90` = `reader.settings.v1`：**容器级**回落，`0x1001ccf30` 处 `UserDefaults.dictionaryForKey`；`0x1009b9ab0` = `reader.settings.byFormat.v1`：写点 `0x1001a5a68`，读点 `0x1001ceab0`/`0x1001ceb5c`（`0x1001ce9bc` 函数内）。）

### 1.7 写端尾部（`0x1001a5ad4..0x1001a5d04`）：「标准 defaults 才写旧档镜像」

- `0x1001a5aac`: `NSUserDefaults.standardUserDefaults`（sel `0x100ab90e6`）→ `0x1001a5acc cmp x20,x22` / `b.ne 0x1001a5d08` ⇒ **只有传进来的 defaults 就是 `.standard` 时才做**。
- `0x1001a5ae4..0x1001a5b94`: 遍历字典 bitset 取第一个非空槽（`ldr x8,[x28,#0x40]!` + `rbit/clz`），`ldr x9,[x25,#0x38]` + `mov w10,#0xc8` + `madd` → **值步长 0xc8 = 200 = `ReaderSettings` stride**（与 `r255_layout.py` 的 `size=194 stride=200` 完全一致）⇒ 取的是 `ReaderSettings` 值。
- `0x1001a5bb8..0x1001a5c14`: 把该 `ReaderSettings`（0xc2 B）整体复制到 `sp+0x150`，再 `0x10009a5cc` 拷一份到 `sp+0x48`；其中 `settings[0x80..0x90)` 与 `settings[0xa8..0xb8)` 两块 16 B 被放到 `sp+0x130/sp+0x140` 区（`0x1001a5c08 stp q0,q1,[x10,#0x20]`）。
- `0x1001a5c3c..0x1001a5cd4`: 循环 **3 次**（`cmp x27,#0x3`）把 `(word, word)` 对中「第一字非 0」的收集进数组；`0x1001a5b30` 分支做清理后 `0x100416a78(x24)`。
- `0x1001a5cd8`: `0x100096a58(array)` → `0x100096a58` 内部 `Dictionary(minimumCapacity:)` + `_$sSSN` / `_$sSSSHsWP` ⇒ **构造 `[String: String]`**；随后 `0x1001a5cf8 bl 0x1001f27c8`（长 `0x778`）消费它。
- **结论（已证）**：尾段确实在「`defaults === .standard`」时把**首个格式的 `ReaderSettings`** 再派生成一个 `[String: String]` 交给 `0x1001f27c8`；**未证实**：`0x1001f27c8` 具体写到哪个键（其函数体内不出现 `reader.settings.v1` 字串——`adrp_index.txt` 里该串只有 `0x1001ccf34`/`0x1001cea20` 两个读点），故**不能**说「写 v1」。列入 §未证实 1。

---

## 2. 读端入口 `0x1001ce9bc`（byFormat 字典的取用处）

`0x1001ce9bc..0x1001cf79c`（长 `0xde0`）是 byFormat/v1 两个键的**唯一**同时引用者：
- `0x1001cea20` → `LIT 0x1009b9a90 + ?`：`reader.settings.v1`
- `0x1001ceb5c` → `LIT 0x1009b9ab0`：`reader.settings.byFormat.v1`

**（本轮未逐指令展开**，只确认它同时是这两个键的读点；`0x1001ccd34` 的 `dict` 入参应当由它切出来，见 §未证实 2。）

---

## 3. 闭合 补证 26 未证实 3：枚举描述符 28 字节 = Swift 6.2 ABI 原样

### 3.1 ABI 原文（`/tmp/txtr/r262_Metadata62.h`）

| 类 | 行号 | 字段 |
|---|---|---|
| `TargetStructDescriptor` | `4713`（类定义）| `4796: uint32_t NumFields;` / `4800: uint32_t FieldOffsetVectorOffset;` ⇒ **20 + 8 = 28 B** |
| `TargetEnumDescriptor` | `4875`（类定义）| `4958: uint32_t NumPayloadCasesAndPayloadSizeOffset;` / `4962: uint32_t NumEmptyCases;` ⇒ **20 + 8 = 28 B**（**没有 NumFields**） |
| 取值器 | `4965 / 4968 / 4972 / 4975` | `getNumPayloadCases() = & 0x00FFFFFF`、`getNumEmptyCases() = NumEmptyCases`、`getNumCases() = 两者和`、`getPayloadSizeOffset() = >> 24` |

头注释原文（`4955-4957`）：「The number of non-empty cases in the enum are in the low 24 bits; the offset of the payload size in the metadata record in words, if any, is stored in the high 8 bits.」

### 3.2 二进制字节对照（`0x1009d93c4` = `ReaderBackgroundStyle`，28 B 后紧接结构体描述符）

```
0x1009d93c4: 52 00 00 00  9c de ff ff  54 9e fa ff  9c a6 81 ff  08 cb 0c 00  00 00 00 00  0c 00 00 00
             flags=0x52     parent        name          access        fields        +0x14=0       +0x18=12
0x1009d93e0: 51 00 00 00  80 de ff ff  78 9f fa ff  08 a7 81 ff  8c cb 0c 00  01 00 00 00  02 00 00 00
             flags=0x51(结构体) ...                                                  +0x14=1(NumFields) +0x18=2(FOVOff)
```
- 枚举：`+0x14 = 0` ⇒ `NumPayloadCases = 0`、`payloadSizeOffset = 0`（无载荷）；`+0x18 = 12` ⇒ `NumEmptyCases = 12`。与 §1.4（12 条 case）、VWT `size=1 / extra=244 ⇒ 256−244=12` 三方自洽。
- 结构体：`+0x14 = 1`（1 个字段）、`+0x18 = 2`（`FieldOffsetVectorOffset = 2` 字 = `metadata+0x10`，正是 ABI 的「2 字头」后第一个字）⇒ **同一套 28 字节模板，字段语义不同**。这段字节同时反证「枚举描述符 = 32 字节」：若按 32 字节读，`0x1009d93e0` 会被迫当成 `NumEmptyCases = 0x51`（81），既与 12 个 case 矛盾，也会让紧随其后的 `0x1009d93e4`（`0xffffde80`）成为非法 flags。

### 3.3 全量校验（`r283_enumabi.py`，扫 `__swift5_types` 全部 227 个 `kind=18` 枚举）

| 判据 | 结果 |
|---|---|
| `NumPayloadCases + NumEmptyCases == FD.NumFields`（且 FD.Kind==2） | **205 / 227** 直接成立；把「FD.Kind 非 2 但数相等」的 14 个（`TimeFragment`/`LocalizedString`/`Asset`/`FileSystemError`/`JSONValue`/`JSONError`/`PendingAttrValue`/`Backing`/`FastQueryPlan`/`PendingTableCharacter`/`XMLError`/`EPUBParserError`/`Node`/`Kind`/`Variant` 等）另计 ⇒ **220 / 227** 数值相等 |
| 数值不等 | **7** 个：`UIUserInterfaceStyle`(0+3/NF=0)、`NavigationDirection`(0+2/NF=0)、`RouteSharingPolicy`(0+4/NF=0)、`NSLinguisticTaggerUnit`(0+4/NF=0)、`NLTokenUnit`(0+4/NF=0)、`InterruptionType`(0+2/NF=0)、`AuthChallengeDisposition`(0+4/NF=0)——**全部是 `FD.NumFields == 0` 且 `FD.RecordSize == 0` 的「无字段记录」枚举**（前 6 个是 ObjC/Clang 导入：`FD.Kind = 3/4`；`NavigationDirection` 是 `FD.Kind=2` 但 `RecordSize=0`、`NumFields=0`）。⇒ **不是 ABI 不符，而是这些枚举本来就没有 FieldRecord**（枚举起自 ObjC 或 SDK 接口，成员表不在本镜像） |
| 有载荷枚举（`NumPayloadCases > 0`）抽样 | `EbookError` payload=1/empty=10/NF=11；`HTTPError` payload=10/empty=2/NF=12；`State` 3+2=5；`Role` 2+2=4；`Variant` 2+5=7；`FastQueryPlan` 12+2=14 —— **全部 `payload+empty == NumFields`** |
| `payloadSizeOffset`（高 8 位）| 出现 `2`（`ContentProtectionOpenError`/`Role`/`SearchError`/`ReadError`…）与 `4`（`Either`），即「payload 大小槽在 metadata 里偏移 2/4 字」 |

### 3.4 更正前一轮的读法

`r271_enum.py` 把 `kind==3` 当枚举（应为 18），并读 `+0x1c/+0x20` 当 `NumPayloadCases/NumEmptyCases`（应为 `+0x14/+0x18`）⇒ 该脚本对枚举**没有打出过正确的 ABI 字段**（报告 26 §1.2 的「列」是手工按 `+0x14/+0x18/+0x18` 读的字节表，结论数值没错，**列名错**）。本轮 `r283_enumabi.py` 按 ABI 重读。

---

## 4. 部分闭合 补证 26 未证实 2：`TextAnnotation` 的 encode 侧（合成、11/11、两个 `encodeIfPresent`）

### 4.1 见证定位（`r283_ta.py`，`__swift5_proto` 全量 1872 条）

`0x1009d8e54`（`TextAnnotation`）的协议一致性 4 条（全部 `ConformanceFlags = 0x30000` = `HasResilientWitnesses | HasGenericWitnessTable`）：

| slot | conf | 协议 | 说明 |
|---|---|---|---|
| `0x100ac373c` | `0x100980f60` | `_$sSQMp` = `Equatable` | witness impl `0x1001b03e4 → b 0x1001c8fbc`（长 `0x218`）= 合成的 `==` |
| `0x100ac3740` | `0x100980f88` | `_$sSEMp` = `Encodable` | 1 条 resilient witness：`req=0x1a669d`(bit0=1 间接) / `impl_rel=-8195024 → 0x1001b03d0` |
| `0x100ac3744` | `0x100980fb0` | `_$sSeMp` = `Decodable` | 1 条：`impl → 0x1001b03bc` |
| `0x100ac3748` | `0x100980fd8` | `_$ss12IdentifiableMp` | 3 条（Identifiable 的 `id` 等） |

`CodingKeys`（`0x1009d8fe4`）的一致性 5 条：`CustomStringConvertible` / `CustomDebugStringConvertible` / `Hashable` / `Equatable` / **`_$ss9CodingKeyMp`（CodingKey）** ⇒ 与「编译器合成 `CodingKeys: String, CodingKey`」完全符合。

### 4.2 两个 thunk（`0x1001b03bc..0x1001b03e4`）

```
0x1001b03bc stp x29,x30,[sp,#-0x10]! ; 0x1001b03c4 bl 0x1001afc70   ; Decodable: init(from:) 长 0x6c4
0x1001b03d0 stp x29,x30,[sp,#-0x10]! ; 0x1001b03d8 bl 0x1001af900   ; Encodable: encode(to:) 长 0x370
0x1001b03e4 b 0x1001c8fbc                                            ; Equatable
```
（`0x1001b03d8 bl 0x1001af900`：见证函数体 = **`0x1001af900..0x1001afc70`**。）

### 4.3 `encode(to:)` 的 11 个 encode 站点（顺序 = 字段顺序 = CodingKeys 顺序）

`0x1001af980 bl 0x1001d2c84` = 取 `CodingKeys` 的 metadata（同一个 accessor 在 `0x1001b03a4` 被 `CodingKey.description` 见证复用）→ `0x1001af9a0 bl Encoder.container(keyedBy:)`。

| # | 站点地址 | 调用（符号） | 字段（`r255_layout.py 0x1009d8e54`） | 键 |
|---|---|---|---|---|
| 1 | `0x1001af9f0` | `KeyedEncodingContainer.encode<qd__>(_:forKey:)`，前置 `0x1001af9ac bl 0x100972824 = $s10Foundation4UUIDVMa` | `id`（UUID）@0x00 | `id` |
| 2 | `0x1001afa30` | `encode<qd__>`（前置 `0x1001afa00 bl 0x1001bca64` = **TextAnnotation 的 metadata accessor**，`adrp x1,0x100b735c0 / add x2,0x1009d8e54 / b 0x10002aad8`） | `bookId`（**UUID**，不是 String）@0x10 | `bookId` |
| 3 | `0x1001afa5c` | `encode<Si>(_:forKey:)`（`$ss22KeyedEncodingContainerV6encode_6forKeyySi_xtKF`） | `startOffset`（Int）@0x20 | `startOffset` |
| 4 | `0x1001afa88` | 同上（`Si`） | `length`（Int）@0x28 | `length` |
| 5 | `0x1001afab8` | `encode<SS>(_:forKey:)`（`…encode_6forKeyySS_xtKF`） | `selectedText`（String）@0x30 | `selectedText` |
| 6 | `0x1001afafc` | `encode<qd__>`（前置 `0x1001afad8 bl 0x1001d2d44` = `AnnotationType` 的 metadata accessor） | `type`（enum `AnnotationType`）@0x40 | `type` |
| 7 | `0x1001afb40` | `encode<qd__>`（前置 `0x1001afb1c bl 0x1001d2d84` = `AnnotationColor` 的 accessor） | `color`（enum `AnnotationColor`）@0x41 | `color` |
| 8 | `0x1001afb70` | **`encodeIfPresent<SS?>(_:forKey:)`**（`$ss22KeyedEncodingContainerV15encodeIfPresent_6forKeyySSSg_xtKF`） | `note`（`String?`，flags `SSSg`）@0x48 | `note` |
| 9 | `0x1001afba0` | **`encodeIfPresent<SS?>`** | `chapterTitle`（`String?`）@0x58 | `chapterTitle` |
| 10 | `0x1001afc00` | `encode<qd__>`（前置 `0x1001afbbc bl 0x1009727c4 = $s10Foundation4DateVMa`） | `createdAt`（Date）@0x68 | `createdAt` |
| 11 | `0x1001afc34` | `encode<qd__>`（Date） | `updatedAt`（Date）@0x70 | `updatedAt` |

**分支核查**：全函数只有 10 条条件跳转，全部是 `cbnz x21, 0x1001afc3c`（`0x1001af9f8 / 0x1001afa38 / 0x1001afa64 / 0x1001afa90 / 0x1001afac0 / 0x1001afb04 / 0x1001afb48 / 0x1001afb78 / 0x1001afba8 / 0x1001afc08`），即每次 `try` 之后的错误传播；**没有任何数据相关分支**。⇒

- **11/11 个键都写**（顺序 = `CodingKeys` 声明序 = 结构体字段序），无改名、无 skip、无自定义 `encode(to:)` 逻辑（不是手写）。
- **唯一「可省略」的键是 `note` 和 `chapterTitle`**：`encodeIfPresent` ⇒ 值为 `nil` 时**该键整体不出现**（不是 `null`）。其余 9 个键永远存在（`bookId` 是 UUID 而非 Optional，所以它必写）。
- 键名取值仍为 `CodingKeys.stringValue`（= 属性名，补证 26 §2.2 的 11/11 对照）；**`JSONEncoder.keyEncodingStrategy` 未查**（见 §未证实 5）。

**顺带事实**：`AnnotationType`（accessor `0x1001d2d44`，长 `0x40`）与 `AnnotationColor`（accessor `0x1001d2d84`，长 `0x40`）是两个独立枚举类型，**都在 `TextAnnotation` 之外**（不是嵌套类型），分别是 `type` / `color` 字段的类型。`TextAnnotation` 的静态 metadata `0x100b735e0` 的 VWT `0x100b73568` 仍是占位（`size=0 stride=0 flags=0x00400000(Incomplete) extraInh=0`，`r255_layout.py` 输出）——即运行期才由 `0x1001bca78` 系列初始化（补证 25 §1）。

## 更正

| # | 原表述（位置） | 更正（附证据） |
|---|---|---|
| 1 | 补证 26 §1.2 / §3 更正 3：「枚举描述符 `+0x18` = **= case 数 12**」「这组『枚举 +0x18 == FD.NumFields』在本二进制 227 个枚举中有 167 个成立」 | 字段名错：`+0x18` 是 **`NumEmptyCases`**（不是「case 数」也不是「NumFields」），`+0x14` 是 **`NumPayloadCasesAndPayloadSizeOffset`**（不是「NumFields = 0」）。依据 `r262_Metadata62.h:4958-4975`。数值结论（12、244、size=1）不变。 |
| 2 | 补证 26 未证实 3：「`NumPayloadCasesAndPayloadSizeOffset` / `NumEmptyCases` 在本二进制的枚举描述符里看不到（28 字节即接下一个描述符）」 | **它们就在那里**：28 字节 = 20 + 8 恰好容纳这两个 u32；「看不到」是因为当时预期还要多读一组 `NumFields` 而把 `+0x14` 当成了 `NumFields`。⇒ 无 ABI 差距。 |
| 3 | 任务书「ReaderSettings 持久化：… `reader.settings.v1`（…只读——旧版全局档，**无写点**）」 | 本轮**加强**该结论：全二进制对 `0x1009b9a90` 的引用确实只有 2 个读点（`0x1001ccf34`、`0x1001cea20`）；写端尾部（`0x1001f27c8`）不含该字串。**但**写端尾段的语义仍未定性（§未证实 1），不要把「无写点」当成「无写入行为」。 |
| 4 | 任务书 / 补证 26「byFormat 值类型 = `Dictionary<String, Dictionary<String, Any>>`」 | **坐实**：`0x1001a3ed0 → 0x1001b46b4` 返回 `Dictionary<String, Any>`（21 条 `(String, Any)` 经 `0x10019fd44` 的 `DictionaryStorage.allocate` 转换，键 16 B/值 32 B 步长），外层键为格式名小串（§1.3）⇒ 类型就是 `[String: [String: Any]]`。 |

## 未证实

1. **写端尾段 `0x1001f27c8`（`defaults === .standard` 时的附加动作）语义**：已证它消费一个 `[String: String]`（`0x100096a58` 产物），但函数体内没有 `reader.settings.v1` 字串，**不知道它写哪个键或做什么镜像**。下一步：读 `0x1001f27c8` 的 `bl` 目标与 `objc_msgSend` selector（`0x1001f27c8..0x1001f2f40`，`0x778` B）。
2. **`0x1001ce9bc`（byFormat/v1 双键读取入口）未逐指令展开**：已证它是两个键的唯一同时引用者，未证它如何合并 byFormat 与 v1、以及 `0x1001ccd34` 的 `dict` 是否可能为 `nil`（`0x1001ccd34` 有 `cbz x23, 0x1001ccf30` 分支 ⇒ 允许 nil 并走 v1）。
3. **`0x1001ccb88` 的上下界公式**（`pageSidePadding`/`fontSize` 等夹取区间）未展开。
4. **`0x1001cd6c8` 处 `0x100029a38` 是 assert/trap 还是纯占位**未定（`w1=0x100b6d590` / `w2=0x10097e690` 这一对常量还在其它 4 处出现）。
5. **`usesTXTSpacing` 的运行期默认值**未定（只知道不落盘/不读回；默认值由构造 `ReaderSettings` 的地方决定，本轮未查）。
6. **「前缀静态」/`swift_initStructMetadata` 版本**（补证 25 未证实 3/4）：本轮**未推进**（时间用在了 §1 与 §5）。
7. **`TextAnnotation` 的 `init(from:)`（`0x1001afc70`，长 `0x6c4`）未逐指令展开**：只确认了 `Decodable` 见证链（§4.2）。它是否对缺键回退默认值 / 是否 `decodeIfPresent` 未核（`0x1001afc70` 体量 1732 B，需分段 dump）。
8. **`JSONEncoder` / `JSONDecoder` 实例的 `keyEncodingStrategy`（补证 26 未证实 2 的残留）**：本轮只证「合成的 CodingKeys + 合成 encode(to:) 无改名」，**未查**编解码入口处的 encoder 配置（`.useDefaultKeys` 还是 `.convertToSnakeCase`）。下一步：从 `TextAnnotation` 的 `encode(to:)` 反查调用方（在本文件外搜 `bl 0x1001af900` 只会有 thunk），或搜 `JSONEncoder` 的 `keyEncodingStrategy` setter（`$s10Foundation11JSONEncoderC…`）。
9. **`bookId` 字段类型是 `UUID` 而不是 `String`** —— 这是本轮读 `r255_layout.py 0x1009d8e54` 得到的（`[1] bookId off=0x0 flags=0x0 «_$s10Foundation4UUIDVMn»[bind]`，偏移向量全 0 是 Incomplete 占位，真实偏移取自补证 25 §1 的 `0x10`），与「`bookId` 听起来像字符串」的直觉相反；对 JSON 形态的影响：`bookId` 编码为 UUID 的字符串形式（Foundation 的 UUID Encodable 实现），本报告不对其字符串形态下结论（未证实）。

## 脚本与复核命令

```sh
cd /tmp/txtr
python3 r283_enumabi.py                                   # 227 枚举：+0x14/+0x18 vs FD.NumFields
python3 r276_fn.py 0x1001a5990 0x1001b46b4 0x1001ccd34    # 函数边界
python3 r260_dump.py 0x1001b46b4 0x1001b4b5c /tmp/txtr/r283_w46b4.txt
python3 r260_dump.py 0x1001ccd34 0x1001cd534 /tmp/txtr/r283_rd_1001ccd34.txt   # 读端分段（4 段）
python3 r283_keys2.py r283_rd_1001ccd34.txt r283_rd_1001cd534.txt r283_rd_1001cdd34.txt
python3 r283_keyctx.py r283_rd_1001cd534.txt              # 每个 bl 0x10018c2f4 的前 14 条
python3 r283_smolscan.py usesTXTSpacing pageSidePadding   # 全量 101MB 扫 smol 键（~70s）
rg -N --no-heading -e 'bl\s+0x1001b46b4' -e 'bl\s+0x1001a5990' full.asm   # 调用者（0.3s）
python3 r255_layout.py 0x1009d8e38                        # ReaderSettings 21 字段 + 类型
python3 r283_ta.py                                        # TextAnnotation 的 4 条一致性 + 见证
python3 r260_dump.py 0x1001af900 0x1001afc70 /tmp/txtr/r283_encode.txt    # encode(to:)
rg -n 'bl |cbz|cbnz|tbz|tbnz' /tmp/txtr/r283_encode.txt   # 11 个 encode 站点 + 10 条 try 分支
```

**本轮新脚本（`/tmp/txtr/`）**
- `r283_enumabi.py`：`__swift5_types` 全量枚举/结构体描述符 ABI 字段 vs FD.NumFields 校验（§3.3）。
- `r283_keys2.py`：轻量符号求值，在 `bl 0x10018c2f4`（`[String:Any].index(forKey:)`）处解码 Swift 16 B `String` 常量（smol `0xE/0xA`、LIT 大串 `count|0xD0` + `ptr|0x8000…`）。
- `r283_keyctx.py`：打印每个 `bl <tgt>` 前 14 条指令的上下文。
- `r283_smolscan.py`：单趟扫 101 MB `full.asm`，符号化重建 movz/movk 的 small string，报告命中目标串的站点。
- `r283_ta.py`：在 `__swift5_proto`（`0x100ac33d8 + 0x1d40`，1872 条）里筛出 type == `TextAnnotation` / `CodingKeys` 的一致性记录（依赖 `r243_proto.py` + `r228_typeref.py`）。
- 行内一次性脚本：解析一致性记录尾部的 `NumWitnesses` + ResilientWitness（`+0x10` 起 8 B/条）得到 `0x1001b03bc/0x1001b03d0/0x1001b03e4`（§4.1）。

**本轮 dump 文件（`/tmp/txtr/`）**：`r283_w46b4.txt`（写端 `0x1001b46b4`）、`r283_w5990.txt`（写入口 `0x1001a5990`）、`r283_fa3c28.txt`（格式名 switch）、`r283_f9fd44.txt`（`[(String,Any)]→[String:Any]`）、`r283_f4598.txt`（数值键 helper）、`r283_rd_1001ccd34.txt / r283_rd_1001cd534.txt / r283_rd_1001cdd34.txt / r283_rd_1001ce534.txt`（读端四段）、`r283_f9a5cc.txt`、`r283_f96a58.txt`、`r283_ta.txt`（无输出，见行内版）、`r283_thunk.txt`（Codable 见证 thunk）、`r283_encode.txt`（`encode(to:)`）。

**本轮闭合 / 未证实计数**：闭合 **3** 条（补证 26 未证实 1 —— 到「20/21 字段 + 缺键回落」级；补证 26 未证实 2 —— 到「合成 encode、11/11、两个 encodeIfPresent」级；补证 26 未证实 3 —— 完全闭合），新增/残留未证实 **9** 条（§未证实 1–9）。
