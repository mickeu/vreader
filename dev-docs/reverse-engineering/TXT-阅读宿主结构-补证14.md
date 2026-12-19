# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证14

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（覆盖上界 `0x100977344`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`（30460 条）。
承接：`TXT-阅读宿主结构-补证13.md` §四「未证实」4 条 + §六「下轮可接残线」。本轮脚本前缀 `r376_`，全部放 `/tmp/txtr/`。

> 状态：**第 376 轮 · 进行中（边挖边落盘）**
> 时间：2026-12-20 02:38 → 进行中；落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证14.md`
> 范围：4 条点名条目（1 `0x1003a1654` 解 0x78 B 结构体；2 `0x10021b5dc`/`0x100223398` 定名；3 vtable 空槽批量统计；4 color/type 枚举 case 名对齐 + TextReaderPageView 字段表补证）

## 一、结论汇总（滚动更新）

1. **（条目 1，已证实一半）`0x1003a1654` 不是一个「构造器」，而是 0x78 B 结构体 `==` 的二次包装（`@in_guaranteed` 取指针版）**：函数体只做「把 `x0` 指的 0x78 B 拷到 `[sp]`、把 `x1` 指的 0x78 B 拷到 `[sp,#0x80]`，再 `bl 0x1003d226c`」——`0x1003a1654` 的 size 只有 `0x7c`（下一 fstart `0x1003a16d4`），bl 清单里的 9 个目标里唯一的逻辑调用就是 `0x1003d226c`。**⇒ 它是 `static func == (lhs: Self, rhs: Self) -> Bool`（按值传参）这一层，`0x1003d226c` 是接受「两个指针」的内层。** 所以补证13 §四-3 期待的「构造现场」不在这里。
2. **（条目 1，已证实）0x78 B 结构体里 `+0x48` 那个 1 字节字段 = 枚举 `BlockType`（`{chapter = 0, autoBlock = 1}`）**：`__swift5_types` 全域扫描（1110 条）里 case 名含 `autoBlock` 的枚举**只有一枚** —— 类型上下文描述符 **`0x1009d90fc`**（`flags=0x00000052`，`kind=0x12`=Enum，`name="BlockType"`），其 `FieldDescriptor 0x100aa5474`（`kind=2`、`recSize=12`、`numFields=2`）的两条 case 名依次是 **`chapter`(0)、`autoBlock`(1)**，与 `0x1003d2320..0x1003d2358` 的 `ldrb w8,[x20,#0x48]; cmp w8,#0; csel x0,"autoBlock","chapter",ne` 严格对齐。
3. （条目 2/3/4 结果待填）

## 二、逐条证据

### 2.1 条目 1：`0x1003a1654` 现场（`r376_d3a1654.asm`，359 行）

`r176_fstarts.json`：`0x1003a1654` 起，下一 fstart `0x1003a16d4` ⇒ size = `0x80`（含尾 4 B 对齐空洞）。

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x1003a1654` | `sub sp, sp, #0x120` | 栈帧 0x120（两个 0x78 B 副本 + 保存寄存器区） |
| `0x1003a1664/68` | `ldp q0,q1,[x0,#0x40]`；`stp q0,q1,[sp,#0x40]` | 拷 `x0+0x40..0x5f` |
| `0x1003a166c/70` | `ldr q0,[x0,#0x60]`；`str q0,[sp,#0x60]` | 拷 `x0+0x60..0x6f` |
| `0x1003a1674/78` | `ldr x8,[x0,#0x70]`；`str x8,[sp,#0x70]` | 拷 `x0+0x70..0x77` ⇒ 合起来正好 **0x78 B** → `[sp]` |
| `0x1003a167c/80`、`0x1003a1684/88` | `ldp q0,q1,[x0]`；`stp …,[sp]`；`ldp q0,q1,[x0,#0x20]`；`stp …,[sp,#0x20]` | 拷 `x0+0x00..0x3f` |
| `0x1003a168c..0x1003a16b0` | 同型（`[x1]`、`[x1,#0x20]`、`[x1,#0x40]`、`[x1,#0x60]`、`[x1,#0x70]`）→ `[sp,#0x80]` | 拷 `x1` 指的 0x78 B → `[sp,#0x80]` |
| `0x1003a16b4/6b8` | `mov x0, sp`；`add x1, sp, #0x80` | 两个实参 = 两份副本的地址 |
| `0x1003a16bc` | `bl 0x1003d226c` | 调内层 `==`（逐字段比较） |
| `0x1003a16c0` | `and w0, w0, #0x1` | 返回 `Bool` |
| `0x1003a16c4..0x1003a16cc` | `ldp x29,x30,[sp,#0x110]` … `add sp,sp,#0x120` | 收尾（`ret` 被 full.asm 漏掉，见 r308_raw.py） |

**判据（已证实）**：`x0`/`x1` 是**指针**（`ldp q,[x0,#…]`），函数体内**没有任何字段构造/赋值**（0 条 `str …,[xN,#imm]` 写向非栈地址，0 条 `bl` 除 `0x1003d226c`）⇒ 它就是 `Equatable` 的按值重载/thunk 层。**⇒ 结构体的构造现场不在此函数**（补证13 §六-3 的预期需改写，见 §三）。

### 2.2 条目 4：枚举 case 名 ↔ 数值（`BlockType` 已闭合；color/type 待填）

**A. 全域扫描法（新脚本 `r376_scanfmd.py`）**：`__swift5_types`（`0x100ac5118`，size `0x1158`，1110 条 rel32 指针）逐条取上下文描述符 → `+0x10` Fields 相对指针 → `__swift5_fieldmd` 内 `FieldDescriptor{+8 Kind u16, +0x0a RecordSize u16, +0x0c NumFields u32, +0x10 FieldRecord[]}`（每条 12 B：`{flags u32, mangledTypeName rel32, fieldName rel32}`），`fieldName` 直指 `__swift5_reflstr` 的 NUL 串。

| 地址 | 原始字节 / 值 | 中文解释 |
|---|---|---|
| `0x1009d90fc` | `flags = 0x00000052`（低 5 位 `0x12` = **ContextDescriptorKind::Enum**） | `BlockType` 的上下文描述符 |
| `0x1009d90fc+0x08` | rel32 → name 串 `"BlockType"` | 类型名 |
| `0x1009d90fc+0x10` | rel32 → `0x100aa5474`（`__swift5_fieldmd`） | `FieldDescriptor` |
| `0x100aa5474` | `kind=2`、`recSize=12`、**`numFields=2`** | 枚举 case 表 |
| `0x100aa5484`（record 0） | `flags=0`，fieldName → `"chapter"` | **case 0 = `chapter`** |
| `0x100aa5490`（record 1） | `flags=0`，fieldName → `"autoBlock"` | **case 1 = `autoBlock`** |
| 唯一性 | `python3 r376_scanfmd.py enum autoBlock` 只命中这 1 枚描述符 | 全镜像仅此一枚含 `autoBlock` 的枚举 |

**B. 与 `==` 里的物化串对齐（已证实）**：`0x1003d2320 ldrb w8,[x20,#0x48]`；`0x1003d2328..0x1003d2334` 拼 `"chapter"`（`0x6863 'ch'`,`0x7061 'ap'`,`0x6574 'te'`,`0x72 'r'`）；`0x1003d2338..0x1003d2344` 拼 `"autoBlock"`（`0x7561 'au'`,`0x6f74 'to'`,`0x6c42 'Bl'`,`0x636f 'oc'`）+ 尾字 `0x1003d2350/54 mov x11,#0x6b 'k'; movk x11,#0xe900,lsl48`（Swift 小串布局）；`0x1003d2348 csel x0, x9("autoBlock"), x8("chapter"), ne` ⇒ **tag 0 → chapter，tag ≥1 → autoBlock**。两边都再做 `String ==`（`0x1003d236c cmp x0,x2` 快路，不等落 `0x100975ea8 _stringCompareWithSmolCheck`）。
**⇒ 字段 `+0x48` 语义 = `BlockType`，且 `==` 是按 `rawValue`（String）而不是按 tag 比的**（`rawValue` getter 被内联成 switch→csel）。

（color/type 枚举、TextReaderPageView 字段表待填）

## 三、更正前轮

（待填，初拟：补证13 §六-3「读 0x1003a1654 即可拿到字段构造源」→ 该函数是 `==` 的按值包装，无构造）

## 四、未证实

（待填）

## 五、本轮新脚本清单

| 文件 | 说明 |
|---|---|
| `r376_scanfmd.py` | `__swift5_types` 全量（1110 条）类型上下文描述符 → `FieldDescriptor` 批量扫描：`dump <desc>` 单点、`enum <name>` 找含该 case 名的枚举、`names a,b,c` 找字段名集合、`sig n t0,t1,…` 按 mangled 类型签名匹配、`all` 全表。**已产出**：`BlockType`（`0x1009d90fc`，2 case）、`TextAnnotation`（`0x1009d8e54`，11 字段）复现 |
| `r376_d3a1654.asm` | `0x1003a1654..0x1003a1c14` 区间 dump（359 行） |
| `r376_d3d226c.asm` | `0x1003d226c..0x1003d2440` 区间 dump（`==` 全函数） |

## 六、下轮可接残线

（待填）
