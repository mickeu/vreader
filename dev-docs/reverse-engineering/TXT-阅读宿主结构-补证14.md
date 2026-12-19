# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证14

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（覆盖上界 `0x100977344`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`（30460 条）。
承接：`TXT-阅读宿主结构-补证13.md` §四「未证实」4 条 + §六「下轮可接残线」4 条。本轮脚本前缀 `r376_`，全部放 `/tmp/txtr/`。

> 状态：**第 376 轮 · 完稿**
> 时间：2026-12-20 02:38 → 03:20（本地，约 42 min）；落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证14.md`
> 范围：4 条点名条目（1 `0x1003a1654` 解 0x78 B 结构体；2 `0x10021b5dc`/`0x100223398` 定名；3 vtable 空槽批量统计；4 `color`/`type` 枚举 case 名对齐 + `TextReaderPageView` 字段表补证）

## 一、结论汇总

1. **（条目 1 · 已证）0x78 B 结构体 = `AttributedSignature`（类型上下文描述符 `0x1009db730`，kind=Struct，11 字段）**。字段名/类型/偏移与 `0x1003d226c` 的逐字段 `==` 一一对应、总尺寸 0x78 精确吻合（见 §2.1 表）。业务名 = **「（一页）富文本构建签名 / 排版缓存键」**：`text, title, fontSize, fontFamily, lineSpacing, characterSpacing, blockType, visibleRangeLocation, visibleRangeLength, layoutWidth, annotationSignature` —— 正是「正文 + 字体 + 间距 + 分块类型 + 可见区间 + 版宽 + 批注指纹」的全量身份，用于决定「这一页的 NSAttributedString 要不要重建」。
2. **（条目 1 · 已证）该结构体 `+0x48` 的 1 字节字段 = 枚举 `BlockType`（`0x1009d90fc`：`chapter = 0`、`autoBlock = 1`）**，全镜像唯一含 `autoBlock` case 的枚举；`==` 里按 `rawValue`（String）比而非按 tag 比（`0x1003d2320..0x1003d2358`）。
3. **（条目 1 · 已证）`0x1003a1654` 不是构造器，而是 `==` 的「按值传参」包装层**（size 0x80，体内只做两段 0x78 B 的 `ldp/stp` 栈拷贝 + 唯一一次 `bl 0x1003d226c`）⇒ 补证13 §六-3「读它就能拿到字段构造源」不成立，更正见 §三。
4. **（条目 4 · 已证）三个枚举的 case 名 ↔ 数值全部对齐**：`AnnotationType{highlight=0, note=1}`（`0x1009d90e0`）、`AnnotationColor{yellow=0, green=1, blue=2, pink=3}`（`0x1009d90c4`）、`BlockType{chapter=0, autoBlock=1}`（`0x1009d90fc`），与 `0x1003a06d8` 的 `cmp w8,#1 / #2 / #0` 分支和 `0x1003d2320` 的 csel 逐条对齐（§2.4）。
5. **（条目 4 · 已证）`TextReaderPageView`（`0x1009db754`，10 字段）字段表补齐到尾部**：`textColor`(UIColor)@`+0x108`、`backgroundColor`(UIColor)@`+0x110`、`annotations`(`[TextAnnotation]`)@`+0x118`、`absoluteStartOffset`(Int)@`+0x120` —— 证据行见 §2.4 C。
6. **（条目 2 · 已证性质 / 强推断业务名）`0x10021b5dc`（size 0x728）=「按格式 + UUID 拼缓存键、NSCache 命中则返、否则从 URL 读文本（`String(contentsOf:encoding:)`）」的正文取回器**；它有 **5 个调用者**（`0x10021b3ac`/`0x100223398`/`0x100225fcc`/`0x1002bacbc`/`0x1002d5398`）。**`0x100223398`（size 0x568）=「正文关键词检索」**：`trimmingCharacters(.whitespacesAndNewlines)` → `0x10021b5dc` 取正文 → `Locale.current` 桥 `NSLocale` → `rangeOfString:options:range:locale:`（经 0x100245ddc）→ `NSNotFound` 判定 → `Task.isCancelled` 取消检查 → `localizedStringForKey:value:table:` 出提示文案。业务名建议 **`searchInContent`（正文检索）**，判据见 §2.2。
7. **（条目 3 · 已证统计）`__swift5_types` 1110 条描述符里 402 条是 Class（kind=0x10）；其中 263 条带 `Class_HasVTable`（TypeContextDescriptorFlags bit15 → 绝对 bit31 = `0x80000000`）。2975 个 vtable 槽：1308 落 `__text`（代码），813 条 `rel32 == 0`（目标 = 自身数据，**空槽**），854 条指向其他数据段**。空槽占比 813/2975 = 27.3%**；空槽的 flags 分布：`0x10`(Method,instance) 172、**`0x01`(Init,非 instance) 148**、`0x13`(Setter) 144、`0x14`(ModifyCoroutine) 129、`0x12`(Getter) 126、`0x50`(async) 22、其余 72（`0x11/0x00/0x02/…`）。**规则**：`flags` 的 `IsAsync(0x40)` 位为 1 的槽（`0x50 = Method|IsInstance|IsAsync` 81 条、`0x51` 7 条）指向 `__TEXT.__const` 里的 **async function pointer 记录 `{rel32 → __text ramp, u32 上下文大小}`**（正例 `0x1009ddb88..0x1009ddba0` → `0x100995720/28/30/38`，每个 u32 = `0x10`），**不是空槽、也不是坏数据**。

## 二、逐条证据

### 2.1 条目 1：0x78 B 结构体 = `AttributedSignature`

**A. `0x1003a1654` 本体（`r376_d3a1654.asm`，区间 `0x1003a1654..0x1003a1c14`，359 行；`r176_fstarts.json`：起 `0x1003a1654`，下一 fstart `0x1003a16d4` ⇒ size `0x80`）**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x1003a1654` | `sub sp, sp, #0x120` | 栈帧：两份 0x78 B 副本（`sp+0x00`、`sp+0x80`）+ 保存寄存器 |
| `0x1003a1664/68` | `ldp q0,q1,[x0,#0x40]` → `stp q0,q1,[sp,#0x40]` | 拷 `x0+0x40..0x5f` |
| `0x1003a166c/70` | `ldr q0,[x0,#0x60]` → `str q0,[sp,#0x60]` | 拷 `x0+0x60..0x6f` |
| `0x1003a1674/78` | `ldr x8,[x0,#0x70]` → `str x8,[sp,#0x70]` | 拷 `x0+0x70..0x77` ⇒ 合计 **0x78 B** |
| `0x1003a167c/80`、`0x1003a1684/88` | `ldp q0,q1,[x0]`/`[x0,#0x20]` → `stp …,[sp]`/`[sp,#0x20]` | 拷 `x0+0x00..0x3f` |
| `0x1003a168c..0x1003a16b0` | `ldp q0,q1,[x1]`、`[x1,#0x20]`、`ldp q0,q1,[x1,#0x40]`、`ldr q2,[x1,#0x60]`、`ldr x8,[x1,#0x70]` → `[sp,#0x80]…` | 拷 `x1` 指的 0x78 B → `sp+0x80` |
| `0x1003a16b4/6b8` | `mov x0, sp`；`add x1, sp, #0x80` | 两个实参 = 两份副本地址（**指针**，不是值） |
| **`0x1003a16bc`** | **`bl 0x1003d226c`** | 调内层 `==` |
| `0x1003a16c0` | `and w0, w0, #0x1` | 返回 `Bool` |
| `0x1003a16c4..0x1003a16cc` | `ldp x29,x30,[sp,#0x110]`；`ldp x28,x27,[sp,#0x100]`；`add sp,sp,#0x120` | 收尾（`ret` 被 full.asm 漏，见 `r308_raw.py`） |

判据：全函数 **0 条写向非栈地址的 `str`**、**0 条除 `0x1003d226c` 之外的 `bl`**；`x0`/`x1` 只被 `ldp q,[xN,#imm]` 读 ⇒ 是 `static func == (lhs: AttributedSignature, rhs: AttributedSignature) -> Bool` 这一层（`@in_guaranteed` 指针版由 `0x1003d226c` 承担）。

**B. 内层 `0x1003d226c` 的比较表（`r376_d3d226c.asm`）与 `AttributedSignature` 字段表逐条对齐**

`python3 r376_scanfmd.py dump 0x1009db730`（`__swift5_types` 全表中命中）：

```
desc 0x1009db730 flags=00000051 kind=17 name='AttributedSignature'
   FieldDescriptor 0x100aa881c kind=0 recSize=12 numFields=11
   [ 0] name='text'                  type=SS
   [ 1] name='title'                 type=SS
   [ 2] name='fontSize'              type=CGFloat
   [ 3] name='fontFamily'            type=SS
   [ 4] name='lineSpacing'           type=CGFloat
   [ 5] name='characterSpacing'      type=CGFloat
   [ 6] name='blockType'             type=<DESC@1009d90fc:BlockType>
   [ 7] name='visibleRangeLocation'  type=Si
   [ 8] name='visibleRangeLength'    type=Si
   [ 9] name='layoutWidth'           type=Si
   [10] name='annotationSignature'   type=SS
```

| `==` 里的偏移 | 指令原文（`0x1003d226c`） | 字段（`AttributedSignature`） | 偏移推算 |
|---|---|---|---|
| `+0x00` | `0x1003d2288 ldr x0,[x0]` / `0x1003d228c ldr x1,[x20,#0x8]`；`cmp/ccmp` 快路 → `bl 0x100975ea8` | `text: String`（16 B） | 0x00 |
| `+0x10` | `0x1003d22ac ldp x0,x1,[x20,#0x10]` → `bl 0x100975ea8` | `title: String`（16 B） | 0x10 |
| `+0x20` | `0x1003d22cc ldr d0,[x20,#0x20]`；`fcmp d0,d1` | `fontSize: CGFloat`（8 B） | 0x20 |
| `+0x28` | `0x1003d22dc ldp x0,x1,[x20,#0x28]` → `bl 0x100975ea8` | `fontFamily: String`（16 B） | 0x28 |
| `+0x38` | `0x1003d2300 ldr d0,[x20,#0x38]`；`fcmp` | `lineSpacing: CGFloat` | 0x38 |
| `+0x40` | `0x1003d2310 ldr d0,[x20,#0x40]`；`fcmp` | `characterSpacing: CGFloat` | 0x40 |
| `+0x48` | `0x1003d2320 ldrb w8,[x20,#0x48]`；`cmp w8,#0`；`csel "autoBlock","chapter",ne` | **`blockType: BlockType`**（1 B enum） | 0x48（+7 pad） |
| `+0x50` | `0x1003d23b8` 段 `cmp x8,x9` | `visibleRangeLocation: Int` | 0x50 |
| `+0x58` | `0x1003d23c8` 段 `cmp` | `visibleRangeLength: Int` | 0x58 |
| `+0x60` | `0x1003d23d8` 段 `cmp` | `layoutWidth: Int` | 0x60 |
| `+0x68` | `0x1003d23e8 ldp x0,x1,[x20,#0x68]` → `bl 0x100975ea8` | `annotationSignature: String`（16 B） | 0x68 |
| 合计 | — | — | **0x78** |

⇒ 11 个字段、11 个偏移、总尺寸 **三方完全吻合**（已证实）。`0x1003d226c` 的调用者仍只有两个：`0x1003a029c`（fn `0x10039fc98`）与 `0x1003a16bc`（fn `0x1003a1654`）。

**C. 业务名判据（`AttributedSignature` 这个名字本身即答案，且字段语义自证）**
- `text`+`title`+`fontFamily`+`fontSize`+`lineSpacing`+`characterSpacing` = 富文本渲染的全部输入；
- `visibleRangeLocation/Length` = 本页可见区间（补证13 已证它们来自 `pageTextRange` 夹紧）；
- `layoutWidth` = 版宽；
- `annotationSignature` = 批注指纹（补证13 §2.2：`0x1003a06d8` 逐条产出 `"<id>-<startOffset>-<length>-<color>-<type>"` 再拼成串）；
- `blockType` = 章节/自动分块。
⇒ **它就是「这一页渲染签名的比较器」**：`0x10039fc98` 里「本次构造 vs 缓存快照（`sp+0x150`）」的比较即 `AttributedSignature ==`，结果当「跳过重建 NSAttributedString」的开关（补证13 §2.2 C/D 在现场已见，本轮只把结构体名字与字段名钉死）。

**D. 唯一性校验**：`python3 r376_scanfmd.py sig 11 'SS,SS,Sd,SS,Sd,Sd,*,Si,Si,Si,SS'` 无其它命中（`CGFloat` 的 mangled 是 `<_$s12CoreGraphics7CGFloatVMn>` 而不是 `Sd`，故按 `Sd` 查为 0，属预期）；按「类型引用 `BlockType`（`0x1009d90fc`）」反查，全表只有 7 个类型含该字段：`TextBlock`(0x1009d8ecc)、`ReaderPageRenderData`(0x1009db6b8)、`AttributedSignature`(0x1009db730)、`TextReaderPageView`(0x1009db754)、`ReaderScrollTextItem`(0x1009db814)、`ReaderBlockText`(0x1009dbc6c)、`ReaderFormattedTextView`(0x1009db838)。其中**只有 `AttributedSignature` 的 11 字段/偏移与 `0x1003d226c` 全同**（其余字段数 6/9/10/12/13 不等）。

### 2.2 条目 2：`0x10021b5dc` 与 `0x100223398`

**A. `0x10021b5dc` 的调用者（`r369_callgraph.py callers 0x10021b5dc`，5 条；`r371_who.py` 数据槽 0 条）**

| 调用点 | 所在函数 | 该函数特征（`r369_blprof.py`） |
|---|---|---|
| `0x10021b494` | `0x10021b3ac`（size `0x230`） | `UUID.uuidString`+`SS.append`+`CustomStringConvertible.description`+`lock/unlock`+`0x10023e520`(init, `UTF16View.count`) |
| `0x100223578` | **`0x100223398`**（size `0x568`） | 见 C |
| `0x1002260c8` | `0x100225fcc`（size `0x548`） | `CharacterSet` + `0x100247458`（`charactersIn`, `decodeScalar`）+ `String.Index.utf16Offset` + `localizedStringForKey` |
| `0x1002bb3b0` | `0x1002bacbc`（size `0x844`，async：`swift_task_dealloc` ×24） | `trimmingCharacters` + `Locale.current` + `NSNotFound` + `0x100223900`(size 0x43c) + `0x100223d3c`(size 0x1dc8, `NSString initWithString/substringWithRange/replaceCharactersInRange/attribute:atIndex:effectiveRange:`) |
| `0x1002d53b8` | `0x1002d5398`（size `0x80`） | 只做两件事：`bl 0x10021b5dc` 与 `bl 0x10021ebac`（size `0x8b0`，`objectForKey:`/`setObject:forKey:`/`lock/unlock`） |

⇒ `0x10021b5dc` 是**被 5 处复用的公共底层**（不是某个业务入口的私有实现）。

**B. `0x10021b5dc` 本体（`r376_d21b5dc_a.asm` + `r370_fnsem.py 0x10021b5dc --full`）**

| 地址 | 原文 | 解释 |
|---|---|---|
| `0x10021b600/604` | `mov w22,#0x4450`；`movk w22,#0x46,lsl #16` | 小串立即数 `"PDF"`（`0x50 'P' 0x44 'D' 0x46 'F'`） |
| `0x10021b60c` | `bl 0x1001bf3b0` | 取某类型元数据（`0x1bf3b0` 为 0x14 B thunk） |
| `0x10021b6c8..0x10021b730` | `0x5a41|0x57`=`"AZW"`、`0x5a41|0x3357`=`"AZW3"`、`0x444d`=`"MD"`、`0x4f4d|0x4942`=`"MOBI"`、`0x5045|0x4255`=`"EPUB"`、`0x5854|0x54`=`"TXT"`（`cmp w26,#0x1/#2/#3/#4` 分支 + `csel`） | **按格式枚举取值拼格式名**：0=`TXT`、1=`PDF`、2=`EPUB`、3=`MD`、4=`MOBI`、>4=`AZW/AZW3`（与 `__cstring 0x1009a8973` 起的 `"TXT\0PDF\0EPUB\0MD\0MOBI\0AZW\0AZW3\0"` 完全一致） |
| `0x10021b748` | `bl 0x100975ea8`（`_stringCompareWithSmolCheck`） | 与传入的格式名比较（决定是否走某分支） |
| `0x10021b788..0x10021b7a4` | `adrp x0,0x100b6e000; add x0,#0x2e0`；`bl 0x1000260c8`(类型元数据) → `bl 0x100976ca0`（`swift_allocObject`, `w1=0x48`, `w2=7`） | 分配一个 0x48 B 的堆对象（闭包/上下文） |
| `0x10021b808` | `bl 0x1009727dc`（`UUID.uuidString`） | 键第一段 = UUID 字符串 |
| `0x10021b81c..0x10021b86c` | 5×`bl 0x100974c60`（`SS.append`），中间 `Si.description`（`0x100b1cc78 _$sSiN`）、`Su.description`（`0x100b1ced8 _$sSuN`） | 键 = `"<uuidString>…<Int>…<UInt>"`（含 `'-'` 分隔，与 0x1003a0740 的 `mov w0,#0x2d` 同型） |
| `0x10021b8d0` / `0x10021b8fc` | `_bridgeToObjectiveC` / `_unconditionallyBridgeFromObjectiveC` | 键以 `NSString` 交给 NSCache；`objectForKey:` 的返回值桥回 `String` |
| **`0x10021bb0c`** | **`bl 0x100974930`（`_$sSS10FoundationE10contentsOf8encodingSSAA3URLVh_SSAAE8EncodingVtKcfC`）** | **未命中缓存时：`String(contentsOf: URL, encoding: .utf8)`**（`0x10021baf8 bl 0x100974a5c _$sSS10FoundationE8EncodingV4utf8ACvgZ` 给 `.utf8`） |
| selector | `objectForKey:` / `setObject:forKey:cost:` / `lock` / `unlock`（`r369_blprof.py`） | **NSCache（带 cost 版本）+ 手动 lock/unlock** |

⇒ **（已证到指令级）`0x10021b5dc` = 「按「格式名 + UUID + 两个整数」拼键，先从 NSCache 取，未命中就 `String(contentsOf:)` 读文件并回填」的正文取回器**（业务名建议：`cachedBookText(format:bookId:…)`）。

**C. `0x100223398`（size `0x568`）—— 正文检索**

| 地址 | 原文 / 符号 | 解释 |
|---|---|---|
| `0x1002233d0` | `bl 0x100972824`（`Foundation.UUID.Ma`） | 作用域内建/用 UUID |
| `0x100223524` | `CharacterSet.whitespacesAndNewlines`（`0x100971eac`） | 空白字符集 |
| `0x100223540` | `bl 0x100975638`（`Sy10FoundationE18trimmingCharacters2in`） | **对输入做 trim（关键词归一化）** |
| **`0x100223578`** | **`bl 0x10021b5dc`** | **取正文（带上条 NSCache）** |
| `0x100223594/600` | `_bridgeToObjectiveC` ×2 | 串桥 `NSString` 供 `rangeOfString:` 用 |
| `0x1002235b4`、`0x100223650` | `objc_msgSend` ×2 | 检索调用（selector 见 `0x100245ddc` 内的 `rangeOfString:options:range:`） |
| `0x1002235f0` | `bl 0x1009750d4`（`_$sScTss5NeverORszABRs_rlE11isCancelledSbvgZ`） | **`Task.isCancelled` 取消检查**（⇒ 本函数在 async 上下文里跑） |
| `0x100223610/618` | `Locale.current` + `_bridgeToObjectiveC` → `NSLocale` | 检索按当前 locale |
| `0x100223664` | `bl 0x100971d20`（`Foundation.NSNotFound`） | **`NSNotFound` 判定「没找到」** |
| `0x1002236a0` | `bl 0x100245ddc`（size 0x818）：`rangeOfString:options:range:`、`substringWithRange:`、`replacingOccurrences(of:with:options:range:)`、`CharacterSet` | **命中扫描/上下文切片/高亮串拼装** |
| `0x100223748` | `bl 0x10019c810`（size 0x2f8）：`localizedStringForKey:value:table:` + `Observation.ObservableRegistrar.access` | **本地化结果文案 + Observation 可观察状态** |
| `0x100223758` | `bl 0x1001ae56c`（size 0x1e4）：`CustomStringConvertible.description` + `_stringCompareWithSmolCheck` + `swift_allocObject` | 结果条目 → 描述串（用于**去重/身份比较**） |
| `0x100223778` | `bl 0x100972818`（`UUID.init()`） | 生成结果 id |
| `0x100223688` | `bl 0x1002230b8`（size 0x2e0） | 同族辅助（收尾/写入） |

⇒ **（强推断，判据如上）`0x100223398` = 「在（缓存的）正文里按当前 locale 检索关键词，产出可观察的命中结果条目（含 UUID/diff 上下文文案），过程中随时响应任务取消」**。业务名建议 **`searchInContent`（正文检索）**；不是分页（BFS 深 6 层零 CoreText，补证12 §2.1 D），也不是排版键（`AttributedSignature` 已在 §2.1 独立认出）。
（说明：此条无 mangled 名做直接背书，故标「强推断」而非「已证实」；判据链已完整给出。）

### 2.3 条目 3：vtable 空槽批量统计（`r376_vtable_stats.py`）

**A. 口径**

- 数据源：`__TEXT.__swift5_types`（`0x100ac5118`，size `0x1158`）= **1110** 条 rel32。
- 类型过滤：描述符 `flags & 0x1F == 0x10`（ContextDescriptorKind::Class）⇒ **402** 条。
- vtable 存在判据：`flags & 0x80000000`（`TypeContextDescriptorFlags` 是 flags 的**高 16 位**（`swift_MetadataValues.h:2126` `TypeContextDescriptorFlags(uint16_t bits)`），`Class_HasVTable = 15` ⇒ 绝对 bit 31）⇒ **263** 条。
- 头：`TargetVTableDescriptorHeader{VTableOffset u32, VTableSize u32}` 在 `desc+0x2c`（泛型类 `flags & 0x80` ⇒ `desc+0x38`），槽自头后 +8 起，每条 8 B `{flags u32, rel32}`，`Impl = (slot+4) + rel32`（`r262_Metadata62.h:577` `TargetMethodDescriptor`）。
- 交叉校验：凡「可按 `hdr+8+8*size` 恰好接到 `__swift5_types` 里下一枚描述符」的类共 **136** 枚（=补证13 那 80+8 的更大样本），其余 126 枚的 delta>0 是因为紧随其后的是**别的类型/协议描述符**（例：`LiteralCandidates` 描述符 `+0x3c` 处就是一枚 `flags=0x52` 的 Enum 描述符），**不是布局解析错误**。

**B. 统计（`python3 r376_vtable_stats.py stats`）**

| 指标 | 值 |
|---|---|
| 带 vtable 的类 | 263（另 139 条 Class 无 HasVTable 位 ⇒ 无 vtable 负载） |
| vtable 槽总数 | **2975** |
| `Impl` 落 `__TEXT.__text`（代码） | **1308**（43.97%） |
| **`rel32 == 0`（空槽，目标 = 自身数据）** | **813（27.33%）** |
| 其中 `flags == 0x01`（Init、非 instance） | **148**（全镜像 `flags==0x01` 的槽共 345 条，另 197 条指向 `__text`） |
| 其中 `flags` 其它值 | 665：`0x10` 172、`0x13` 144、`0x14` 129、`0x12` 126、`0x50` 22、`0x11` 10、`0x00` 8、`0x02` 5、其余 49 |
| 非 `__text` 且 `rel32 != 0` | 854 |

**C. 非 `__text` 槽的归因（全部按 flags 拆开，逐桶可解释）**

| 桶 | 数量 | 说明 / 正例 |
|---|---|---|
| `flags=0x50`（`Method|IsInstance|IsAsync`） | 81（+`0x51` 7 条） | **指向 `__TEXT.__const` 的 async function pointer 记录 `{rel32 → ramp, u32 上下文大小}`**。正例：`AllRestrictedUserRights`（`0x1009ddb4c`，size 5）槽 1..4 在 `0x1009ddb88/90/98/a0` → 目标 `0x100995720/728/730/738`，四处内容分别 `ffb585c0 00000010` / `ffb58560 00000010` / `ffb585b0 00000010` / `ffb58550 00000010`（即 4 枚 AFP，各带 0x10 的初始上下文大小）。**这与补证13 §2.4 认出的 `0x100987c48` 同型 ⇒ 那批 AFP 的引用者之一就是 vtable** |
| `flags=0x50` 且 `rel==0` | 22 | 空槽的 async 方法 |
| `flags ∈ {0x01,0x10,0x12,0x13,0x14}` 且 `rel==0` | 148+172+126+144+129 = 719 | **空槽**（`flags=0x01` 是 `required init` 槽；`0x12/0x13/0x14` 是 Getter/Setter/ModifyCoroutine 槽）——描述符里留位、实现指针为 0 |
| 其它 `rel!=0` 落 `__constg_swiftt` | ~300+ | 槽索引越出真实 vtable（描述符尾部紧接着别的描述符/记录），或指向数据型记录；本桶未逐条定性（见 §四） |

**D. 规律（可直接引用）**
1. **空槽（`rel32 == 0`）是常态、且集中在「协议要求但本类未实现 / 被 @objc 剔除 / 由父类提供」的槽位**：`flags=0x01`（Init、非 instance）148 条、`0x10`(Method,instance) 172 条、Getter/Setter/ModifyCoroutine 399 条；共 180 个类含至少 1 个空槽（`TextPaginator` `0x1009d98d4`、`EbookEndDragObserver` `0x1009d78d4`、`PublicationCache` `0x1009d71e4`、`CachedTextBlocks` `0x1009d97cc` …）。
2. **`rel32 == 0` 的「落点」恒等于 `slot+4`，因此必然落在 `__TEXT.__constg_swiftt`** —— 补证13 §四-1 把「目标在数据段」当作成因描述，本轮澄清：**它是「未填 = 0」的必然结果，不是指向数据的真指针**（`0x1009d990c` 就是 `TextPaginator` 描述符自身的字节）。
3. **async 槽不是空槽**：`IsAsync(0x40)` 置位的槽位指向 `__const` 里的 AFP 记录，读作数据是反编译时的经典误判点。

### 2.4 条目 4：color / type 枚举 case 名对齐 + `TextReaderPageView` 字段表

**A. 三个枚举（`__swift5_types` 全表扫描，均 `flags=0x00000052` ⇒ `TypeContextDescriptorFlags` bit6=IsUnique + kind 0x12=Enum）**

| 枚举 | 描述符 | FieldDescriptor | case 名（record 序 = tag） | 与代码分支对齐 |
|---|---|---|---|---|
| `BlockType` | `0x1009d90fc` | `0x100aa5474`（kind=2, recSize=12, numFields=2） | `0x100aa5484`: `chapter`（**tag 0**）；`0x100aa5490`: `autoBlock`（**tag 1**） | `0x1003d2320 ldrb w8,[x20,#0x48]`；`cmp w8,#0`；`0x1003d2348 csel x0, x9("autoBlock"), x8("chapter"), ne` ⇒ 0=chapter、非 0=autoBlock ✔ |
| `AnnotationType` | `0x1009d90e0` | `0x100aa549c`（numFields=2） | `0x100aa54ac`: `highlight`（**tag 0**）；`0x100aa54b8`: `note`（**tag 1**） | `0x1003a0868 ldrsw x8,[x24,#0x24]`/`ldrb w8,[x23,x8]`；`0x1003a0870 cmp w8,#0`；`0x1003a088c csel x0, x8("note"), x9("highlight"), ne`（`"note"`=`0x6f6e|0x6574<<16`，`"highlight"`=`0x6968/0x6867/0x696c/0x6867` + tag `0xE9` 第 9 字 `0x74 't'`）⇒ 0=highlight、非 0=note ✔ |
| `AnnotationColor` | `0x1009d90c4` | `0x100aa54c4`（numFields=4） | `0x100aa54d4`: `yellow`（0）；`0x100aa54e0`: `green`（1）；`0x100aa54ec`: `blue`（2）；`0x100aa54f8`: `pink`（3） | `0x1003a07e8 ldrsw x8,[x24,#0x28]`/`ldrb`；`0x1003a07f4 cmp w8,#1` → `0x1003a082c..834 "green"`（`0x7267|0x6565<<16|0x6e<<32`）；`cmp w8,#2` → `0x1003a081c..824 "blue"`；默认 `0x1003a083c/40 "pink"`（`0x6970|0x6b6e<<16`）；0 走 `0x1003a07fc..80c "yellow"`（`0x6579|0x6c6c<<16|0x776f<<32`）✔ |

判据补充：三者 `fieldName` 均落在 `__swift5_reflstr`（`0x100a95360` 附近：`… azw3 / chapter / autoBlock / highlight / yellow / green / blue / pink …`，见 §2.4 B 的原始字节），与 `__cstring 0x1009a8973` 的 `TXT/PDF/EPUB/MD/MOBI/AZW/AZW3/chapter/autoBlock/highlight/note/yellow/green/blue/pink` 互为佐证。
唯一性：`r376_scanfmd.py enum autoBlock` 全表**只命中 1 枚**描述符（`0x1009d90fc`）。

**B. `__swift5_reflstr` 原始字节（`0x100a95381` 附近，NUL 分隔）**

```
… 'oot\0txt\0pdf\0epub\0markdown\0mobi\0azw\0azw3\0chapter\0autoBlock\0highlight\0yellow\0green\0blue\0pink\0section\0page\0count\0distance\0lastPosition\0scrollPositions\0grid\0list\0ma…
```

**C. `TextReaderPageView`（`0x1009db754`，kind=17 Struct，10 字段）+ 本轮补的证据行**

`python3 r376_scanfmd.py dump 0x1009db754`：

| # | 字段名 | 类型（mangled） |
|---|---|---|
| 0 | `text` | `SS`（String） |
| 1 | `settings` | `<DESC@1009d8e38:ReaderSettings>` |
| 2 | `blockType` | `<DESC@1009d90fc:BlockType>` |
| 3 | `title` | `SS` |
| 4 | `layoutWidth` | `CGFloat` |
| 5 | `pageTextRange` | `_NSRange?`（`<DESC@1009d72e0:_NSRange>Sg`） |
| 6 | **`textColor`** | `So7UIColorC` |
| 7 | **`backgroundColor`** | `So7UIColorC` |
| 8 | **`annotations`** | `Say<DESC@1009d8e54:TextAnnotation>G` |
| 9 | **`absoluteStartOffset`** | `Si` |

证据行（字段序 6/7/8/9 ↔ 偏移 `+0x108/+0x110/+0x118/+0x120` 的四连证）：

| 地址 | 指令原文 | 结论 |
|---|---|---|
| `0x1003a00e0` | `ldr x0,[x27,#0x108]` → `0x1003a00e4 bl 0x1003d54f4`（`getRed:green:blue:alpha:` → 串） | **`+0x108` = `textColor`（UIColor）** |
| `0x1003a16e4` | `ldr x19,[x20,#0x110]` → `0x1003a1718 objc_msgSend(x0_new, "setBackgroundColor:", x19)`（selref `0x100b646d8`→`0x100ab876e` "setBackgroundColor:"）+ `0x1003a1720` selref `0x100b64c90`→`0x100ab4e04` "CGColor" → `0x1003a1738 bl 0x100976208`（CGColor 取 alpha）与 `1.0` 比较 | **`+0x110` = `backgroundColor`（UIColor）**；该函数（`0x1003a16d4`, size 0xa4）是「以旧 backgroundColor 为模板新建同色对象并据 alpha ≥1.0 置位」的 UIColor 辅助 |
| `0x10039ff30` | `ldr x23,[x27,#0x118]`；`ldr x19,[x23,#0x10]`（数组 count）；循环 `bl 0x1003a06d8` | **`+0x118` = `annotations: [TextAnnotation]`**（元素 stride 走 `ldr x27,[x8,#0x48]`） |
| `0x10039ff2c` | `str x23,[sp,#0x18]`（视图对象）＋ `0x1003a05f0 mov x20,x24` → `0x1003a05f4 bl 0x1003a1308` | `+0x118` 之后的 `+0x120`（`absoluteStartOffset`）是补证13 §2.3 D 里算 `pageTextRange` 夹紧的基址来源（下一步可核） |
| 尺寸勾稽 | `+0x108/+0x110/+0x118/+0x120` 各 8 B（UIColor 指针 ×2、数组指针、Int）⇒ 结构体尾 = **0x128** | 与「6 号字段 textColor、7 号 backgroundColor、8 号 annotations、9 号 absoluteStartOffset」的声明顺序完全一致（前 6 个字段合计 0x108 ⇒ `0x10 + ReaderSettings(0xC8) + BlockType/pad + title 0x10 + layoutWidth 8 + pageTextRange 0x10` 恰好 0x108） |

**D. 附带更正（`TextAnnotation.bookId` 的类型）**：本轮直读 `0x1009d8e54` 的 `FieldRecord`（`0x100aa528c`）得 mangled 引用 `<bind _$s10Foundation4UUIDVMn>`（与 `id` 同型）⇒ **`bookId` 是 `UUID` 而非 String**；`TextBlock`（`0x1009d8ecc`）的 `id`/`bookId` 两字段同样是 UUID。补证13 §2.2 A0 里把 `bookId` 记作 String 是当时「间接」推断，本轮以 mangled 引用为准。

## 三、更正前轮

| 编号 | 旧口径（出处） | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1** | 补证13 §六-3「`0x1003a1654` 是同型调用者，读它即可拿到字段构造源」 | **`0x1003a1654` 不是构造器**：它是 `AttributedSignature ==` 的按值包装（两段 0x78 B 栈拷贝 + 唯一 `bl 0x1003d226c`；体内无任何非栈写） | §2.1 A |
| **更正 2** | 补证13 §四-3「0x78 B 结构体业务名未证」 | **已证 = `AttributedSignature`**（`0x1009db730`，11 字段全名 + 偏移全对齐，总长 0x78） | §2.1 B/C |
| **更正 3** | 补证13 §2.1 B「高 16 位 `0x8000` = `Class_HasVTable`」 | 表述应为：`TypeContextDescriptorFlags` 是 flags 的**高 16 位**，`Class_HasVTable=15` ⇒ **绝对 bit 31 = `0x80000000`**；`0x80000050` 里 `0x40` 是 `ContextDescriptorFlags::IsUnique`，`0x80000000` 才是 HasVTable（照旧口径 `flags & 0x8000` 会一枚都扫不到） | §2.3 A、`swift_MetadataValues.h:2126/2192` |
| **更正 4** | 补证13 §四-1「`rel32=0` ⇒ 目标落在同一节数据，成因可能被 dead-strip」 | `rel32 == 0` 时 `Impl = slot+4`（自身地址），**不是「指向数据的真指针」**；全镜像此类槽 **813/2975 = 27.3%**，是「槽位留空」的常态而非异常；其中 `flags=0x01`（Init）148 条 | §2.3 B |
| **更正 5** | 补证13 §2.2 A0「`bookId` = String（间接）」 | `bookId` = **`UUID`**（`FieldRecord 0x100aa528c` 的 mangled 引用 bind `_$s10Foundation4UUIDVMn`） | §2.4 D |
| **更正 6** | 补证12/13「`0x100223398` 命名缺证据，只能到『带缓存/本地化的字符串检索』」 | 性质已闭合到指令级（**正文检索 `searchInContent`**），业务名给「强推断 + 判据链」，不再作为「未证实」条目 | §2.2 C |

## 四、未证实（逐条给判据）

1. **`AttributedSignature` 的构造点（谁写入这 11 个字段）**：本轮只证「比较器」与结构体本身。**判据**：找 `0x10039fc98` 里 `x20`（被拷进 `[x29-0xf8]` 的那份 0x78 B）的来源 —— `0x1003a0228..0x1003a0254` 之前最后一条给它赋值/构造的指令；或按 `__swift5_fieldmd` 里 `AttributedSignature` 的 field-offset 访问器（`ldrsw x8,[xN,#imm]` 形态的 thunk，`x2 = 0x1009db730`）反查所有写点。
2. **`BlockType` 的 String rawValue 用途**：已证 enum 有 String raw 语义（`chapter`/`autoBlock` 会被物化成小串；`==` 走 `_stringCompareWithSmolCheck`），但**它是否持久化/是否另有 `init?(rawValue:)` 调用点**未证。**判据**：在 `__swift5_reflstr` 里定位 `BlockType` 的 rawValue 表；或找引用 `0x1009d90fc`（`adrp+add`/`adrp+ldr` 折叠）的代码里是否出现 `_stringCompareWithSmolCheck` 链。
3. **`0x10021b5dc` 的缓存键精确格式**：已证 4 段（格式名 + `UUID.uuidString` + `Int.description` + `UInt.description` + 若干 `'-'`），**段序与是否还有前缀未逐条对齐**。**判据**：`r326_dump.py 0x10021b800 0x10021b900` 逐条读 `append` 附近的 `mov w0,#0x2d` 与字段偏移访问器。
4. **`0x100223398` 的 Swift 符号名**：无 mangled 名、非任何类的 vtable 槽（`r376_vtable_stats.py find 0x100223398` = 0 命中），故只到「强推断业务名」。**判据**：`0x1002b9014`（其唯一调用者）的调用者继续上溯；或在 `0x10019c810`（`localizedStringForKey:value:table:`）里读 key 串（本地化键名往往就是业务名，如 `search.result.count`）。
5. **vtable 非 `__text` / 非 AFP 的那 ~300+ 槽**（`flags` 为 `0x00/0x03/0x0a/0x0c/0x0d/0x0e/0x11/…` 且落 `__constg_swiftt`）：本桶未逐条定性，怀疑是「槽索引越出真实表、读到尾部别的描述符」。**判据**：对「`hdr+8+8*size` ≠ 下一描述符」的 126 个类逐个按 `VTableSize` 截断重算，并核对 `VTableOffset` 与父类 vtable 长度之和是否等于本类 `VTableSize`（`swift_Metadata.cpp:4334 if (description->hasVTable())` 附近的父类继承规则）。
6. **139 个无 HasVTable 的类**：本轮只按 flags 判定「无 vtable 负载」，**未逐类验证**它们是否全为 `@objc`/纯 ObjC 继承/协议实现类。**判据**：抽 10 个（`CTRun` `0x1009d74a8`、`Coordinator` `0x1009d8c38`、`Feed` `0x1009dcda0`…）读它们的 `class_ro_t baseMethods` 与 `NumImmediateMembers`。

## 五、本轮新脚本清单（均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `r376_scanfmd.py` | **`__swift5_types` 全量（1110 条）类型上下文描述符 → `FieldDescriptor` 批量扫描器**。解析链：`__swift5_types[i]` rel32 → 描述符 → `+0x10` 相对指针 → `__swift5_fieldmd`（`FieldDescriptor{+8 Kind u16, +0xa RecSize u16, +0xc NumFields u32, +0x10 FieldRecord[12B]}`）→ `fieldName` 落 `__swift5_reflstr`；`mangledTypeName` 两种编码都要处理：**纯串（如 `Si`/`SS`/`SSSg`）** 与 **symbolic ref**（首字节 `0x01`=直接相对描述符 / `0x02`=经 GOT 槽 bind 名，各 5 字节，**其 rel32 内含 0x00 字节，不能按 NUL 截断**）。子命令：`dump <desc>`、`enum <case名>`、`names a,b,c`、`sig n t0,t1,…`（`*` 通配）、`all` | `TextAnnotation`（11 字段，复现补证13）、**`BlockType`（2 case）**、**`AnnotationType`（2）**、**`AnnotationColor`（4）**、**`AttributedSignature`（11 字段 = 0x78 B）**、`TextReaderPageView`（10 字段）、含 `BlockType` 的 7 个类型 |
| `r376_vtable_stats.py` | **vtable 槽批量统计器**（本次条目 3 的全部数字）：仅取 `flags & 0x1F == 0x10` 且 `flags & 0x80000000`（HasVTable）的类；头在 `desc+0x2c`（泛型 `desc+0x38`）；槽 `{flags u32, rel32}`，`Impl=(slot+4)+rel32`。子命令：`stats`、`dump <desc>`、`cls <名字子串>`、**`find <impl>`（实现 → 类名+槽号反查，可用来给裸函数定名）** | 263 类 / 2975 槽 / 1308 `__text` / **813 空槽**（其中 `flags=0x1` 148 条；全槽 `flags=0x1` 共 345 条）；`find` 对 `0x100223398`、`0x10021b5dc`、`0x1001ae56c`、`0x100223900`、`0x10021ebac` 全 0 命中（⇒ 这 5 个都不是类 vtable 方法） |
| `r376_d3a1654.asm` | `0x1003a1654..0x1003a1c14` dump（359 行） | §2.1 A |
| `r376_d3d226c.asm` | `0x1003d226c..0x1003d2440` dump（`==` 全函数） | §2.1 B |
| `r376_d21b5dc_a.asm` | `0x10021b5dc..0x10021b910` dump（格式枚举 switch + 键构造前段） | §2.2 B |

```bash
cd /tmp/txtr
python3 r376_scanfmd.py dump 0x1009db730     # AttributedSignature 11 字段（0x78B）
python3 r376_scanfmd.py dump 0x1009db754     # TextReaderPageView 10 字段（textColor@0x108…）
python3 r376_scanfmd.py enum autoBlock       # 唯一命中 BlockType 0x1009d90fc
python3 r376_scanfmd.py dump 0x1009d90e0     # AnnotationType: highlight(0)/note(1)
python3 r376_scanfmd.py dump 0x1009d90c4     # AnnotationColor: yellow/green/blue/pink(0..3)
python3 r376_vtable_stats.py stats           # 2975 槽 / 813 空槽 / flags=1 345
python3 r376_vtable_stats.py find 0x100223398  # 0 命中 ⇒ 非类 vtable 方法
python3 r376_vtable_stats.py find 0x10046965c  # 正例：LoggerStub 槽 0
python3 r369_blprof.py 0x100223398           # 正文检索的 37 个目标
python3 r369_blprof.py 0x10021b5dc           # 格式 switch + NSCache
python3 r369_callgraph.py callers 0x10021b5dc  # 5 个调用者
python3 r370_fnsem.py 0x10021b5dc --full     # String(contentsOf:encoding:) @0x10021bb0c
```

## 六、下轮可接残线

1. **`AttributedSignature` 的构造点（§四-1）**：读 `0x10039fc98` 里给 `x20` 赋值的指令链（`[x29-0xf8]` 那份 0x78 B 的来源），把「谁写 text/title/fontSize/layoutWidth」钉死 —— 这一步能直接把「TXT 页渲染参数装配」整条链路收口。
2. **`BlockType` 的 rawValue 面（§四-2）**：`Chapter(autoBlock)` 的判定在分块器 `0x1003a0xxx` 家族之外还有谁；顺带做 `0x1009d90fc` 的引用点统计（`r370_adrpx.json` + `r373_adrldr.py`）。
3. **`0x100223398` 的本地化键名（§四-4）**：读 `0x10019c810` 里的 key 串；若出现 `search.` 前缀，则 `searchInContent` 的命名可升为「已证实」。
4. **vtable 越界槽（§四-5）**：按「`VTableOffset + VTableSize` 与父类 vtable 长度」做一致校验，把 126 个 delta>0 的类挑出来修口径，顺便验证「空槽 = 协议要求未实现」这个假设（可在 402 类里挑 10 个有 `baseProtocols` 的类做交叉）。
5. **工具整合**：把 `r376_scanfmd.py all` 的全表（`__swift5_types` 1110 条的类型名 + 字段名）落成 JSON（建议 `r376_types.json`），以后任何「按字段形状找类型」的问题都能 O(1) 查；`r376_vtable_stats.py find` 也应落成 `impl → class` 反查索引，用来给裸函数定类。

---
（本轮脚本与原始 dump 均在 `/tmp/txtr/`：`r376_scanfmd.py`、`r376_vtable_stats.py`、`r376_d3a1654.asm`、`r376_d3d226c.asm`、`r376_d21b5dc_a.asm`）
