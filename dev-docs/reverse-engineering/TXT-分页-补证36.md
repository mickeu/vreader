# 静页阅读反汇编取证 · TXT 分页 补证36

（第 398 轮，脚本前缀 `r398b_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证35.md` §四 未证实 1/2/3/5（本轮点名为 4 条）与 §三 更正。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`。全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，含 r308 回补 ret，地址列冒号后带空格）；函数边界只取 `/tmp/txtr/r176_fstarts.json`。已知：`BookSearchDraftField` desc `0x1009da460`（4 字段，第 4 = `onEdit:(String)->Void` ySSc）、`BookTextSearchView` desc `0x1009da400`（25 字段）、`BookSearchDraftField.body` = fn `0x1002ace64`、`BookTextSearchView.body` = fn `0x1002ada84`、`onChange(of:initial:_:)` stub `0x100973f64`。)

## 方法

- `r326_dump.py <lo> <hi>` 取区间反汇编；`r377_tbl.py <desc>` 出字段表 + 包装器归类；`r387c_fov.py <desc>` 取 FOV/字段偏移（本镜像 `BookSearchDraftField` 无元数据访问器，静态 FOV 缺失，需从 body 的 `ldrsw [md,#off]` 读点反推）；`r388c_mn.py <rec>` 解 mangled 类型记录；`r388c_adrp2.py` / `r371_who.py` 找地址物化点；`r369_blprof.py <lo> <hi>` 列 bl 目标语义；`r391b_slot.py <fn> <off…>` 折算 x29 相对访存；`r396b_seq.py <lo> <hi>` 线性 dump + 就地解析 bl 目标符号名。
- 每条结论按「地址 + 指令/字节原文 + 中文解释」给出，闭合 / 强推断 / 未证实分节。
- 本轮新增脚本前缀 `r398b_`（见 §脚本清单）。

## 一、结论汇总

| 点名项（补证35 §未证实） | 本轮结论 |
|---|---|
| **1** `BookSearchDraftField`（desc `0x1009da460`）4 字段表与内存偏移 | **闭合**。size = stride = **88 (0x58)**、align = **8**（静态 VWT `0x100b2b6f8`：`+0x40`=88、`+0x48`=88、`+0x50`=0x02030007）；**FOV = [0, 16, 48, 72]** 直读自静态 metadata `0x100b2b760` + `0x10`（`r398b_vwt.py 1009da460`）。布局：`title`@0（16 B）、`_value`@16（**32 B**）、`focus`@48（**17 B** = 16 B 载荷 + tag@0x40）、`onEdit`@72（16 B：fn@0x48 / ctx@0x50）。三路互证：FOV 直读 / body 里 `ldr q0,[x20,#0x30]`+`ldrb w8,[x20,#0x40]` / 闭包 setter 里 `ldp x8,x20,[x19,#0x48]`。**「17 B FocusState」假设：17 B 成立，但类型应为 `Optional<FocusState<Bool>.Binding>`（不是 `FocusState<Bool>`**，见 §2-1(e)）。 |
| **2** `onEdit` 在 `BookSearchDraftField.body`（`0x1002ace64`）内的确切 `blr` | **闭合，且推翻候选**。body 内**根本不调 `onEdit`**；两处 `blr`（`0x1002ad170` / `0x1002ad188`）是 VWT 的 `destroy`(VWT+0x08) 与 `initializeWithCopy`(VWT+0x10)。真正的调用点 = **`0x1002ace44 blr x8`**（fn `0x1002acd18`，即 body 自己造的 `Binding(get:set:)` 的 **set 闭包体**），取值链：`0x1002ace38 ldp x8,x20,[x19,#0x48]`（x19 = 捕获的 self 副本、`+0x48` = onEdit）→ `mov x0,x21 / mov x1,x22`（新串）→ `blr x8`。语义 = `if newText != self.value { self.value = newText; self.onEdit(newText) }`。 |
| **3** `onChange` 调用里 self 走 x8 的 ABI | **结构面闭合 / 语义面强推断**。`[x29,#-0xe0]` 全函数**一写一读**（`0x1002adaa8` 写入口 x8 / `0x1002ae840` 读→交给 `0x1002ae860 bl 0x100973f64` 的 x8）；调用点**无栈实参**（最近的 `sub sp,sp,#0x50`+`stp xzr,x25,[sp]` 属上一条 `.alert` 调用，`0x1002ae6ec` 已撤销）。**对照实验**：`onAppear`（stub `0x100973f58`，3 个调用点）的两个站点 `x4..x7` 全空却仍不传 receiver，x8 同样是缓冲指针 ⇒ SwiftUI View 协议扩展方法在本 ABI 下 receiver 就地在 x8 间接结果缓冲（self-returning）。补证35 的强推断 **升级为有对照支撑的结构性结论**。 |
| **4** `<x>Kc` 的 `throws` 语义 | **闭合**。`r321_mangling.rst` **行 810**：`throws ::= 'K'  // 'throws' annotation on function types`；**行 748**：`type ::= function-signature 'c'  // function type (escaping)`；行 795/796-802/886：`function-signature = 结果 + 参数 + …throws?`，空结果/空参数写作 `y`。原始字节：`0x100a298b8` = `79 02 2e e8 0e 00 4b 63` = `y`+sym02(TextEditResult)+**`4b`='K'**+`63`='c' ⇒ `BookTextSearchView` **idx 7 `onEditResult` = `(TextEditResult) throws -> Void`**（有 `K`）；对照 idx 6 `onSelectResult` = `y…63`（无 `K`）= 非 throwing；`BookSearchDraftField` idx 3 `onEdit` = `79 53 53 63` = `ySSc` = `(String) -> Void`（无 `K`）。 |
| 剩余未证实 | 3 条（§四）：SwiftUI 侧 ABI 语义命名无直证、`0x1002c7a18` 辅助函数语义、`BookTextSearchView`（desc `0x1009da400`, flags `0x10051`）FOV 需 completer。 |

## 二、逐条证据

### 2-1 点名项 1：`BookSearchDraftField`（desc `0x1009da460`）字段表 + 偏移（闭合）

**（a）字段表（`r377_tbl.py 1009da460` 原样输出）**

```
# desc 0x1009da460 "BookSearchDraftField" kind=17 NumFields(desc)=4 FOVOff=2 | FD@0x100aa74d8 RecSize=12 NumFields=4
  0 f=0 title                      普通存储/闭包          SS
  1 f=2 _value                     @Binding         <sym02:_$s7SwiftUI7BindingVMn>ySSG
  2 f=2 focus                       普通存储/闭包          <sym02:_$s7SwiftUI10FocusStateV7BindingVMn>ySb_GSg
  3 f=2 onEdit                      普通存储/闭包          ySSc
# TALLY {'普通存储/闭包': 3, '@Binding': 1} total=4
```

**（b）size / stride / align：静态 VWT 直接读出（闭合）**

- 元数据访问器 `desc+0x0c` 的相对指针 → **`0x1002c7890`**：`adrp x0,0x100b2b000` / `add x0,x0,#0x760` / `mov x1,#0` / `b 0x1002be59c`（`r326_dump.py 1002c7890 1002c78e0`）⇒ 该 struct 的**静态 metadata 就在 `0x100b2b760`**（不是惰性 completer）。
- metadata 十字读：`0x100b2b750: 00 00 00 00 00 00 00 00 | f8 b6 b2 00 00 00 20 00` / `0x100b2b760: 00 02 00 00 00 00 00 00 | 60 a4 9d 00 00 00 30 00`。
  - `md+0x00 = 0x00000200` ⇒ **MetadataKind = 0x200 = Struct**（Swift runtime MetadataKind::Struct）。
  - `md+0x08` = chained-fixup 编码 `0x300000009da460` → 目标 `0x1009da460` = 本 desc（`r377_tbl` 读到的名字 `BookSearchDraftField`）。
  - `md-0x08 = 0x100b2b758` 存 rebase → `0x100b2b6f8` = **该类型的静态 VWT**（首字 0x1000000002b868 → `0x10002b868`）。
- VWT 十字读（`q(vwt+0x40)=0x58`、`q(vwt+0x48)=0x58`、`u32(vwt+0x50)=0x02030007`）⇒ **size = 88、stride = 88、align = 8**（且与 `r387c_fov.py desc 0x1009da460` 打印的 `(88, 88, 8, '静态 VWT@0x100b2b758')` 一致）。

**（c）FOV 直读：`[0, 16, 48, 72]`（闭合）**

`FieldOffsetVectorOffset = u32(desc+0x18) = 2`（desc `0x1009da460`：`Flags=0x51`（kind=17 struct）、`NumFields=4`、`Fields` 相对指针 → `0x100aa74d8`）。FOV 落在 `md+0x10 = 0x100b2b770`：

```
0x100b2b770  00 00 00 00 10 00 00 00 30 00 00 00 48 00 00 00
              ^ FOV[0]=0   ^ FOV[1]=16  ^ FOV[2]=48  ^ FOV[3]=72
```

**（d）字段偏移表（最终结论，两路独立互证）**

| idx | 字段 | 类型 | 偏移 | 占位 | 依据（代码侧） |
|---|---|---|---|---|---|
| 0 | `title` | `String` | **0 (0x00)** | 16 B | `1002acf7c ldr q0,[x26]`（x26=self，取 16 B 拷到 `[x29,#-0x80]`）；`1002ad1f0 ldr q0,[x26]` 同 |
| 1 | `_value` | `@Binding Binding<String>` | **16 (0x10)** | **32 B** | ① getter 闭包 `1002c7a74 ldp q0,q1,[x20,#0x30]`（ctx+0x30 = self+0x10，一次搬 32 B 到 `sp+0x10` 再喂 `Binding.wrappedValue.getter`）；② `1002ad0ac bl 0x100974204`（`Binding.init(get:set:)`）返回 32 B 于 `[x29,#-0xe0..-0xc0]`，随后 `1002ad0b0 ldp x20,x23,[x29,#-0xe0]` + `1002ad0b4 ldp x24,x26,[x29,#-0xd0]` **四个字全部读回** |
| 2 | `focus` | `Optional<FocusState<Bool>.Binding>` | **48 (0x30)** | **17 B（16 + 1 tag）** | `1002acf58 ldr q0,[x20,#0x30]`（16 B）+ `1002acf5c stur q0,[x29,#-0x70]`；`1002acf60 ldrb w8,[x20,#0x40]` + `1002acf64 sturb w8,[x29,#-0x60]` ⇒ **tag 字节在 self+0x40 = 48+16** |
| 3 | `onEdit` | `(String) -> Void`（厚闭包） | **72 (0x48)** | 16 B（fn@72 / ctx@80） | `1002ace38 ldp x8,x20,[x19,#0x48]` + `1002ace3c mov x0,x21` + `1002ace40 mov x1,x22` + `1002ace44 blr x8`（见 §2-2） |
| — | **合计** | — | — | **88 / stride 88 / align 8** | FOV[3]=72 + 16 = 88 ✓；闭包 context 捕获段 0x20..0x78 = 88 B（§2-2(a)） |

**（e）「17 B FocusState」假设的核对结果（闭合 + 一处措辞更正）**

- **成立的部分**：`focus` 字段确实占 17 B —— 16 B 载荷 + 1 B tag（tag 在 +0x10）。
- **需要更正的部分**：这 17 B 不是 `FocusState<Bool>`，而是 **`Optional<FocusState<Bool>.Binding>`**。desc 字段 2 的 mangled 类型串是 `<sym02:_$s7SwiftUI10FocusStateV7BindingVMn>ySb_GSg`：`Mn` = `FocusState.Binding` 的 nominal metadata、`ySb_G` = 泛型实参 `Bool`、末尾 `Sg` = `Optional`。也就是说该字段声明类型是 `FocusState<Bool>.Binding?`（`@FocusState var isSearchFocused` 的 projectedValue 类型），不是 `@FocusState` 本体（本体 `FocusState<Value>` 是 `Value? + location`，属另一类型）。
- **`FocusState<Bool>.Binding` 本体 = 16 B**：`1002b4e68 bl 0x100972ddc`（`FocusState.projectedValue`）产出的 Binding 在 `[x29,#-0x140] / [-0x138]`（2 字）+ `[-0x130]`（1 B tag）被取回（补证35 §2-1(c) 已录）；本轮在 body 侧再次看到同一形态（`ldr q0` + `ldrb`），两处同构。

**（f）为什么 `focus` 落在 0x30 而不是「紧跟 `_value`」**：`_value`（32 B，@16）结束于 48，`focus`（align 8）正好 48；`focus` 结束于 65，`onEdit`（align 8）roundUp 到 72，结束 88 = size。整个排布与 `swift_initStructMetadata.performBasicLayout` 逐项吻合，无空洞。

### 2-2 点名项 2：`onEdit` 的确切 `blr`（闭合；并推翻补证35 的候选 `0x1002ad188`）

**结论：`onEdit` 不在 `BookSearchDraftField.body`（`0x1002ace64`）里被调，而在 `BookSearchDraftField` 自己造的那个 `Binding(get:set:)` 的 setter 闭包体里被调 —— `0x1002ace44 blr x8`（fn `0x1002acd18`），读的是 `self+0x48`。补证35 §未证实-2 的两个候选 `0x1002ad170 / 0x1002ad188` 都不是 `onEdit`：它们是 VWT 槽 `destroy`(+0x08) 与 `initializeWithCopy`(+0x10)。**

**（a）body 内两处 `blr` 的真身（`r396b_seq.py 1002ace64 1002ad40c` → `r398b_body_draft.txt`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002acf2c..f30` | `stur x0,[x29,#-0xf8]` / `ldur x22,[x0,#-0x8]` | x0 = `0x1000260c8(0x100b79010, 0x100987ff0)`（元数据查询）→ **x22 = `[x0-8]` = 该类型的 VWT 指针**（不是闭包对象！） |
| `1002acf34` | `ldr x9,[x22,#0x40]` | VWT+0x40 = **size**（Swift VWT 槽位约定，补证35 §方法已立） |
| `1002acef0` | `stur x8,[x9,#-0x100]` | `x9 = x29-8` ⇒ `[x29,#-0x108]` 存 x21 的 VWT（x21 ← `0x1000260c8(0x100b78488, 0x10097dfd0)`） |
| `1002ad15c..164` | `sub x8,x29,#0x8` / `ldur x8,[x8,#-0x100]` / `ldr x8,[x8,#0x8]` | x8 = VWT+0x08 = **destroy** |
| `1002ad168..170` | `mov x0,x25` / `mov x1,x21` / `blr x8` | **destroy(value=x25, md=x21)** —— 2 参，是 VWT 释放，**不是 onEdit** |
| `1002ad174` | `ldr x8,[x22,#0x10]` | x8 = VWT+0x10 = **initializeWithCopy** |
| `1002ad178..188` | `ldp x23,x20,[x29,#-0xf8]` / `mov x0,x20` / `mov x1,x27` / `mov x2,x23` / `blr x8` | **initializeWithCopy(dest=x20, src=x27, md=x23)** —— 3 参，是值拷贝，**不是 onEdit** |
| `1002ad18c..198` | `mov x0,x20` / `ldur x1,[x29,#-0x100]` / `mov w2,#0` / `bl 0x10097709c` | `swift_storeEnumTagMultiPayload` ⇒ 上述两处 blr 归属 `_ConditionalContent(Storage)` 的构造（`1002ad1cc bl 0x100973628`） |
| `1002ad350..36c` | `ldur x22,[x8,#-0x100]` / `ldr x8,[x22,#0x10]` / `mov x0,x20` / `mov x1,x25` / `mov x2,x21` / `blr x8` | 另一条分支的同型 initializeWithCopy（3 参） |
| `1002ad3dc..3e8` | `ldr x8,[x22,#0x8]` / `mov x0,x25` / `mov x1,x21` / `blr x8` | 另一条分支的同型 destroy（2 参） |

⇒ **`BookSearchDraftField.body` 内 `onEdit` 一次都没被读**：全函数对 `self+0x48` 无任何访存（对 dump 的 `grep '#0x48'` 无命中，仅有 `self+0` / `self+0x20..0x58` 的整段拷贝与 `self+0x30/+0x40` 的 focus 读取）。

**（b）body 造的那个 `Binding(get:set:)`：两个闭包都「捕获整个 self」**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002acfdc..ffc` | `bl 0x100975050`（`_$sScM6sharedScMvgZ` = MainActor）、`bl 0x100026200` | 取 MainActor 元数据 + 见证 → 闭包隔离所需 |
| `1002ad00c` | `bl 0x100976ca0` (`swift_allocObject(md=0x100b2b7e0, size=0x78, align=7)`) | 分配**闭包 context，120 B = 16(hdr) + 16(actor 对) + 88(self)** |
| `1002ad014` | `stp x19, x23, [x0, #0x10]` | ctx+0x10 / +0x18 = {MainActor md, 见证} |
| `1002ad030..034` | `ldp q0,q1,[x26]` / `stp q0,q1,[x0,#0x20]` | self+0x00..0x20 → ctx+0x20（title + `_value` 前 16 B） |
| `1002ad018..01c` | `ldp q0,q1,[x26,#0x20]` / `stp q0,q1,[x0,#0x40]` | self+0x20..0x40 → ctx+0x40 |
| `1002ad020..024` | `ldr q0,[x26,#0x40]` / `str q0,[x0,#0x60]` | self+0x40..0x50 → ctx+0x60（含 focus tag 字节） |
| `1002ad028..02c` | `ldr x8,[x26,#0x50]` / `str x8,[x0,#0x70]` | self+0x50..0x58 → ctx+0x70（`onEdit` 的 context 字） |
| `1002ad088..0ac` | `adrp x0,0x1002c8000; add x0,x0,#0x104`(**=0x1002c8104**) / `adrp x2,0x1002c8000; add x2,x2,#0x1c`(**=0x1002c801c**) / `mov x1,x24` / `mov x4,x19` / `bl 0x100974204` | `Binding.init(get: 0x1002c8104, set: 0x1002c801c)`；两枚 fn 都是 4 字节 thunk：`1002c8104 b 0x1002c7a50`（→`b 0x1002c7a60` get 体）、`1002c801c b 0x1002c7a54`（set 体）；get/set 各带一个 120 B context。（另一条分支 `1002ad2d4..2e0` 直接把 get 设为 `0x1002c7a50`、set 设为 `0x1002c7a54`，等价） |
| `1002ad0b0..0bc` | `ldp x20,x23,[x29,#-0xe0]` / `ldp x24,x26,[x29,#-0xd0]` / `ldur q0,[x29,#-0x80]` / `stur q0,[x29,#-0xe0]` | 把刚生成的 **32 B `Binding<String>`** 读回 4 个字（并顺手把 title 写进同一缓冲留给 `TextField`） |
| `1002ad0d8..0fc` | `x5 = x7 = 0x100026be8`、`str xzr,[sp]`、`x1..x4 = x20,x23,x24,x26`、`bl 0x1009743cc` | `TextField.init(_:text:onEditingChanged:onCommit:)`：text 实参就是上面 4 个字；两个默认闭包 `{}`（fn 0x100026be8，ctx = 0 / x19） |

- 说明（`TextField.init` 实参读法，避免歧义）：`1002ad0ac` 的 `Binding.init(get:set:)` 在 `[x29,#-0xe0..-0xc0]` 返回 **32 B** 结果；`1002ad0b0/0b4` 把它的四个字读进 `x20,x23,x24,x26`；紧接着 `1002ad0b8/0bc` 把 title（`[x29,#-0x80]` 的 16 B）写回 `-0xe0`。所以到调用点时：**x1..x4 = 该 32 B `Binding<String>` 的四字**（寄存器传递），**x0 = `x29-0xe0`（放 title 的那个缓冲）**，x5 / x7 = 默认空闭包 fn `0x100026be8`（ctx 走 `[sp]`=0 与 `[sp+8]`=x19），x6=0，x8=`x25`（`TextField` 结果缓冲）。此点只影响「title 与 text 谁走寄存器」的读法，**不影响 `onEdit` 的定位**（onEdit 在 set 闭包里，§2-2(d)）。

**（c）setter 闭包的落地形态（`r396b_seq.py 1002c7a50 1002c7ab4`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| **`1002c7a50`** | `b 0x1002c7a60` | get 闭包 fn（`0x1002c8104` 也是一枚 thunk：`b 0x1002c7a50`，两条分支的 get 等价） |
| `1002c7a74` | `ldp q0,q1,[x20,#0x30]` | **ctx+0x30 = self+0x10 = `_value`（32 B）** |
| `1002c7a8c` | `bl 0x1000260c8(0x100b77260, 0x100987370)` | 取 `Binding<String>` 元数据（`x1=0x100987370`） |
| `1002c7a98` | `bl 0x1009741d4` | `Binding.wrappedValue.getter` → 结果写 `[sp]` |
| `1002c7a9c..aa0` | `ldp x8,x9,[sp]` / `stp x8,x9,[x19]` | 把 16 B `String` 写到 sret（x19 = x8 入口） |
| **`1002c7a54`** | `ldp x1,x2,[x20,#0x10]` / `add x3,x20,#0x20` / `b 0x1002acd18` | **set 闭包入口**：x1/x2 = ctx+0x10（MainActor 对）、**x3 = ctx+0x20 = 捕获的 self 副本**；x0 = 新 String 的间接指针 → 尾调 `0x1002acd18` |

**（d）`0x1002acd18` = 「写入 `_value` 且回调 `onEdit`」的全部逻辑（`r396b_seq.py 1002acd18 1002ace64`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002acd34` | `mov x19, x3` | **x19 = self（捕获副本）** |
| `1002acd38` | `ldp x21, x22, [x0]` | **入参新串两字 → x21/x22**（间接传递：x0 指向 String 载荷） |
| `1002acd3c..d50` | `ldp x26,x23,[x3,#0x10]` / `ldr q1,[x3,#0x20]` / `ldr q0,[x3,#0x20]` … | 从 `self+0x10` 起 32 B（`_value` Binding）铺到 `sp+0x10..0x30`：**取 `self._value` 的投影** |
| `1002acd5c` | `bl 0x1002c7b18` | 取 `@Binding` 内部 `location`/盒引用（`x0=sp+0x48` 结果缓冲） |
| `1002acd94` | `bl 0x1009741d4` | **`Binding.wrappedValue.getter`**（读当前值）→ `ldp x2,x20,[sp]` |
| `1002acd9c..a08` | `cmp x21,x2` / `cmp x22,x20` / `bl 0x100975ea8`（`_stringCompareWithSmolCheck`） | **新串 vs 旧值判等** |
| `1002acdd8` | `tbz w25,#0x0, 0x1002acdf8` | **相等则跳过写入与 onEdit**（走 `1002acddc` 收尾）；不等才走 `0x1002acdf8` |
| `1002acdf8..e1c` | `stp x26,x23,[sp,#0x10]` / `ldur q0,[x19,#0x20]` / `stp x21,x22,[sp]` / `mov x0,x22` / `bl 0x100976d18`（`swift_bridgeObjectRetain`）/ `bl 0x1009741e0` | **`Binding.wrappedValue.setter`（`_$s7SwiftUI7BindingV12wrappedValuexvs`）写回新串**；`[x19,#0x20]` = self+0x10 的 location 字 |
| **`1002ace38`** | **`ldp x8, x20, [x19, #0x48]`** | **从 `self+0x48` 取 `onEdit` 的 {fn, ctx}（fn→x8、ctx→x20）** |
| `1002ace3c..e44` | `mov x0, x21` / `mov x1, x22` / **`blr x8`** | **`onEdit(newText)`：x0/x1 = 新串两字**（`String` 两字寄存器传递），context 走 Swift 闭包约定寄存器 x20 |
| `1002ace48..` | `ldp x29,x30,[sp,#0x90]` … | 返回 |

**（e）闭合结论（可直接实现）**

```swift
struct BookSearchDraftField: View {
    var title: String                       // @0x00, 16 B
    @Binding var value: String              // @0x10, 32 B
    var focus: FocusState<Bool>.Binding?    // @0x30, 17 B (16 + tag@0x40)
    var onEdit: (String) -> Void            // @0x48, 16 B (fn@0x48, ctx@0x50)
    // size = stride = 88, align = 8

    var body: some View {
        let b = Binding<String>(                // 0x1002acf9c..: Binding.init(get:0x1002c8104[thunk→0x1002c7a50], set:0x1002c801c[thunk→0x1002c7a54])
            get: { self.value },                               // 0x1002c7a74 读 self+0x10 → Binding.wrappedValue.getter
            set: { new in                                      // 0x1002acd18
                if new != self.value {                         // 0x1002acd94 getter + 判等
                    self.value = new                           // 0x1002ace1c Binding.wrappedValue.setter
                    self.onEdit(new)                           // 0x1002ace38 / 0x1002ace44 blr x8 ← onEdit
                }
            })
        if focus == nil { TextField(title, text: b) }           // 0x1002ad0fc / 0x1002ad348（两条分支同一 API）
        else { TextField(title, text: b).focused(focus!) }       // 0x1002ad158 .focused + 0x1002ad1cc _ConditionalContent
    }
}
```

⇒ 这也解释了补证35 §2-1(g) 里 `0x1002c6574`（BookTextSearchView 侧传入的 `onEdit`）为何是「`String → resetSearch → 再提交」：**每次文本被用户改写（且与旧值不同）都会立刻驱动一次检索重置 + 重提交**，触发点就是这里的 `0x1002ace44`。

**（f）补证35 「x22 定值点在更早处未追」的答复**：`x22` 在 `1002acf30 ldur x22,[x0,#-0x8]` 由元数据查询结果反取，是 **VWT 指针**（后续 `[x22,#0x40]`=size、`[x22,#0x8]`=destroy、`[x22,#0x10]`=initializeWithCopy 三处槽位语义自证），与闭包无关。

### 2-3 点名项 3：`onChange` 的 `x8` = 「self + 结果」双关缓冲（结构面闭合）

**（a）`[x29,#-0xe0]` 槽位的全部访存：一写一读（闭合）**

```
$ python3 r391b_slot.py 1002ada84 -0xe0
# fn 0x1002ada84..0x1002ae908 ins=929  hits=2
1002adaa8:     	stur	x8, [x29, #-0xe0]  eff=-0xe0 W
1002ae840:     	ldur	x8, [x29, #-0xe0]  eff=-0xe0 R
```

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002adaa0..aa4` | `sub sp, sp, #0x150` / `mov x21, x20` | 分配 0x150 栈帧；**入口 x20 = self（BookTextSearchView 值指针）→ x21**（后续 `1002adf58 ldr q0,[x21,x8]` 以 FOV 偏移读 self 字段自证） |
| **`1002adaa8`** | **`stur x8, [x29, #-0xe0]`** | **槽位唯一写点：入口 x8 原值落栈**（x8 于 8 条指令后被 `1002adac0 ldur x8,[x0,#-0x8]` 覆盖，故此值此后只能来自该槽） |
| `1002adac0..adac` | `ldur x8,[x0,#-0x8]` / `ldr x9,[x8,#0x40]` / `add x8,x9,#0xf` / `and x8,x8,#-0x10` | 之后的 x8 一律是局部临时量（VWT size / 栈分配），与入口值无关 |
| **`1002ae840`** | **`ldur x8, [x29, #-0xe0]`** | **槽位唯一读点**，仅 8 条指令后作 onChange 的第 9 个实参 |
| `1002ae860` | `bl 0x100973f64` | `View.onChange(of:initial:_:)`（`_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF`，见 `r368_stubmap.json`；全镜像 **61 个**调用点，`r398b_onchg.py` 统计） |

⇒ **「x8 的写入」= 函数入口 x8，别无来源；「后续对 x8 的使用」= 只交给 onChange 一个消费者**。

**（b）调用点实参表（x0..x8 全表，与补证35 §2-3(b) 一致，本轮由 3 个外部站点泛化复核）**

| 寄存器 | 实参 | 本轮在目标站点的取法 |
|---|---|---|
| x0 | `&self.initialQueryID`（`of:` 值按地址借出） | `1002ae83c add x0,x23,x28`（x23=self、x28=`ldrsw [md,#0x24]`=FOV idx5） |
| w1 | `initial: Bool = false` | `1002ae844 mov w1,#0x0` |
| x2 / x3 | action 闭包 {fn=`0x1002c26b0`, ctx=x19} | `1002ae834/838 adrp+add #0x6b0` / `1002ae848 mov x3,x19` |
| x4 | 返回类型元数据（记录 `0x100987b98` = `r388c_mn.py` 解出的整条 `ModifiedContent<…alert…>` 巨型链） | `1002ae84c/850` ← `[x29,#-0xf8]`；该槽唯一写点 `1002ade98 stp x8,x0,[x29,#-0x100]`（`1002ade90 bl 0x1000260c8(0x100b78748,0x100987b98)`，x0=metadata、x8=`[x0-8]`=VWT） |
| x5 | `Foundation.UUID` 元数据 | `1002ae7a0 bl 0x100972824`（`_$s10Foundation4UUIDVMa`）→ `x20` → `1002ae854 mov x5,x20` |
| x6 | 不透明返回类型见证（opaque conformance） | `1002ae810 bl 0x100976ed4`（`swift_getOpaqueTypeConformance2`）→ `x22` → `1002ae858` |
| x7 | `UUID : Equatable` 见证表 | `1002ae82c bl 0x100026200(0x100b6e340, UUID md=GOT 0x100b19730, GOT 0x100b19750)` → `1002ae830 mov x7,x0` |
| **x8** | **槽位 `-0xe0` = 入口 x8（本函数无其他用途）** | `1002ae840 ldur x8,[x29,#-0xe0]` |

**（c）不存在栈上实参（闭合）**：该函数内最后一次 `sub sp,sp,#0x50` 是 `1002ae668`，配套的 `stp xzr,x25,[sp]`（`1002ae6ac`）等 5 组 `stp …, [sp, #0x10..0x40]` 全部属于**紧邻的上一次调用 `.alert(…)`**（`1002ae6e8 bl 0x100973e68`），并在 `1002ae6ec add sp, sp, #0x50` 撤销；从 `1002ae6ec` 到 `1002ae860` 之间无 `sub sp`、无 `[sp]` 写。⇒ `onChange` 只收到 **x0..x7 + x8**，没有第 9 个寄存器/栈位留给 receiver。

**（d）决定性旁证：`View.onAppear(perform:)` 的对照实验（本轮新增）**

`r368_stubmap.json` 给出 `0x100973f58` = `_$s7SwiftUI4ViewPAAE8onAppear7performQryycSg_tF`（全镜像 **3 个**调用点：`0x10004aa88` / `0x10035564c` / `0x1003af7f0`）。`onAppear` 的形参只有 1 个可选闭包，**x4..x7 是空的**：

| 站点 | 实参装配（指令原文） | 空着的寄存器 |
|---|---|---|
| `10004aa88` | `10004aa68 mov x3,x0`（`0x1000ab6c4` 返回的见证）/ `10004aa6c..70 x0 = 0x1000ab6b0`（闭包 fn）/ `10004aa7c mov x1,x21`（闭包 ctx）/ `10004aa74 ldr x25,[x19,#0x168]` + `10004aa78 mov x8,x25` | **x4、x5、x6、x7 全空** |
| `10035564c` | `100355628 mov x3,x0`（opaque conformance）/ `10035562c..30 x0 = 0x1003ea254`（闭包 fn）/ `10035563c mov x1,x21`（ctx）/ `100355634 ldr x26,[x19,#0x70]` + `100355638 mov x8,x26` | **x4、x5、x6、x7 全空** |

⇒ 如果 receiver 是「额外一个间接指针实参」，它必然落在下一个空闲寄存器（x4）—— **实际没有**；而两个站点都同样把 x8 设成一个由外层 builder 取出的缓冲指针。**所以 SwiftUI 的 View 协议扩展方法在本 ABI 下不单独传 receiver：receiver 就地躺在 x8 的间接结果缓冲里（self-returning / self-in-place），返回时原地覆写。** 这同时解释了为什么 `BookTextSearchView.body` 自己从不写 [x8] 缓冲（全函数仅 1 读）——返回值由最后一次 onChange 调用写进该缓冲，即本 body 的返回值 = onChange 的输出。

**（e）结论分级**

- **闭合（结构面）**：`-0xe0` 槽一写一读；写 = 入口 x8、读 = onChange 的 x8；onChange 无栈实参；`onChange` 的 61 个站点与 `onAppear` 的 3 个站点实参表同构。
- **强推断（语义面）**：把入口 x8 命名为「body 的间接结果缓冲（sret）」、把 onChange 的 x8 命名为「self 与结果双关缓冲」。依据 = Swift ABI 的 x8 间接结果寄存器约定 + 上表 x0..x7 无空位 + `onAppear` 对照实验；镜像内只有 SwiftUI 的 stub 符号（`0x100973f64` / `0x100973f58` 本体在 SwiftUI.framework），无 `.swiftinterface` 可读，无法给出符号级直证。
- 补证35 §四-3 的措辞「x8 是 sret 缓冲由 self 返回」**方向正确**，本轮把它升级为有对照实验支撑的结构性结论。

### 2-4 点名项 4：`Kc` 的 `throws` 语义（闭合）

**（a）手册原文（`/tmp/txtr/r321_mangling.rst`，本轮直读）**

| 行号 | 原文 | 中文 |
|---|---|---|
| **810** | `throws ::= 'K'                             // 'throws' annotation on function types` | **函数类型上的 `throws` 标记就是 `K`** |
| 795 | `function-signature ::= result-type params-type async? sendable? throws? differentiable? function-isolation? sending-result?` | 函数类型签名 = **结果类型 + 参数类型** + 若干修饰（顺序即 `throws` 在参数之后） |
| **748** | `type ::= function-signature 'c'            // function type (escaping)` | **末尾的 `c` = 「escaping 函数类型」标记**（不是 Void） |
| 886 | `empty-list ::= 'y'` | 空列表编码 `y` |
| 796–802 | `result-type ::= empty-list  // shortcut for ()` / `params-type ::= empty-list  // shortcut for no parameters` | 结果/参数为空时都写作 `y` |
| 812 | `throws ::= type 'YK'                      // 'throws(type)' annotation (SWIFT_RUNTIME_VERSION >= 6.0)` | 带类型 throws（typed throws）才是 `type 'YK'`，本二进制不是这种 |

**（b）`'K'` 在本手册里还有 3 个别的含义（必须按位置消歧）**：行 667 `KNOWN-TYPE-KIND ::= 'K'` = `Swift.BidirectionalCollection`；行 777 `FUNCTION-KIND ::= 'K'` = `@auto_closure`（noescape）；行 933 `FUNC-REPRESENTATION ::= 'K'` = closure。这里 `K` 出现在 **params-type 之后、结尾 `c` 之前**，落在 `function-signature` 的 `throws?` 槽位 ⇒ 唯一解 = **throws**。

**（c）两个字段的原始字节直证（本轮从二进制读出）**

```
0x1009ead2c  (BookSearchDraftField idx 3 onEdit)      79 53 53 63        = 'y' 'S' 'S' 'c'
0x100a298b0  (BookTextSearchView   idx 6 onSelectResult) 79 02 5e e9 0e 00 63      = 'y' <sym02 ref> 'c'
0x100a298b8  (BookTextSearchView   idx 7 onEditResult)   79 02 2e e8 0e 00 4b 63   = 'y' <sym02 ref> 'K' 'c'
```
（`02 …` 是 Swift 5.4+ 的**相对 symbolic reference**，见该手册 `symbolic-reference ::= [\x01-\x17] .{4}`（行 76）；`r377_tbl.py` 把它解成 `<sym02:TextEditResult(struct)>`。）

**（d）解码结论**

| 字段 | 类型串 | 拆解 | 结论 |
|---|---|---|---|
| `BookSearchDraftField` idx 3 `onEdit` | `ySSc` | 结果 `y`=`()` + 参数 `SS`=`String` + `c`（escaping） | **`(String) -> Void`，非 throwing**（无 `K`） |
| `BookTextSearchView` idx 6 `onSelectResult` | `y<TextEditResult>c` | 结果 `()` + 参数 `TextEditResult` + `c` | **`(TextEditResult) -> Void`，非 throwing** |
| **`BookTextSearchView` idx 7 `onEditResult`** | **`y<TextEditResult>Kc`** | 结果 `()` + 参数 `TextEditResult` + **`K`=throws** + `c` | **`(TextEditResult) throws -> Void`** |

⇒ 补证35 §四-5 的「推测」**闭合**：`K` = `throws`（行 810），`c` = escaping function type（行 748）。`onEdit:(String)->Void` 与 `onEditResult:(TextEditResult) throws -> Void` 的差异**就在这个 `K`**。

## 三、更正

1. **【重要】补证35 §未证实-2 / §2-1(h) 的两个 `blr` 候选全部排除**：原文写「`1002ad170 blr x8`（2 参、形似协议见证调用）与 `1002ad188 blr x8`（3 参、从厚闭包对象 x22 的 +0x10 取 fn 槽，形似闭包调用）… `0x1002ad188` 更像 `onEdit(string)`」。**更正**：`x22` 不是闭包对象，是 **VWT 指针**（`1002acf30 ldur x22,[x0,#-0x8]`，其 `+0x40`=size / `+0x8`=destroy / `+0x10`=initializeWithCopy 三槽自证）；`0x1002ad170` = `destroy`（2 参：x0=值、x1=元数据）、`0x1002ad188` = `initializeWithCopy`（3 参：dest/src/md），二者都是 `_ConditionalContent(Storage)`（`0x1002ad1cc bl 0x100973628`）构造期动作。**`onEdit` 的真调用点是 `0x1002ace44 blr x8`**，在 set 闭包体 `0x1002acd18` 里（§2-2）。
2. **【重要】补证35 §2-1(c) 的 `BookSearchDraftField` 栈上偏移读数修正**：原文写「`focus` 字段占 `-0x110..-0x100`（偏移 0..17）」「闭包写在 `-0xf8` = 偏移 0x18 = 24（对齐到 8 后紧跟 17 B 之后）」「布局：17 B Optional 在前、16 B 闭包紧随其后（偏移 24）」。**更正**：该栈帧里结构体基址是 **`[x29,#-0x140]`**（不是 -0x110）。按 FOV 折算：`title`@-0x140、`_value`@-0x130、`focus`@-0x110（tag @-0x100）、**`onEdit`@-0xf8（ctx @-0xf0）**——`1002b5024 stp x8,x20,[x29,#-0xf8]` 正好落在 base+0x48，`1002b5004/500c` 的 -0x110/-0x108 正好是 base+0x30/+0x38，`1002b5020 sturb w9,[x29,#-0x100]` 正好是 base+0x40。也就是说「17 B 后紧跟闭包」是错觉，实际中间有 7 B 对齐填充，且闭包之前还有 48 B 的两个字段。
3. **【重要】补证35 §四-1 的前提不成立**：原文写「镜像里**没有该类型的元数据访问器**（`r388c_adrp2.py 1009da460` = 0 命中）… 类型元数据只经 mangled 记录里的 `<DIRECT 0x1009da460>` 惰性实例化，静态拿不到 FOV」。**更正**：访问器**存在**且可静态找到 —— 它记在 **`desc+0x0c`（AccessFunctionPtr 相对指针）→ `0x1002c7890`**（`adrp x0,0x100b2b000; add x0,x0,#0x760; mov x1,#0; b 0x1002be59c`），因此所有 `adrp` 扫 desc 的脚本（只找代码里对 desc 地址的引用）必然 0 命中；metadata 是**静态发出**的（`0x100b2b760`，`kind=0x200 Struct`，`md+8` = Desc 槽 = `0x1009da460`，`md-8` = rebase → VWT `0x100b2b6f8`），**FOV 可在离线直接读出 = [0, 16, 48, 72]**，不需要 completer 仿真，也不需要运行时。对比：`BookTextSearchView` desc `0x1009da400` 的 flags 是 `0x10051`（bit16 置位）且访问器 `0x1002acb1c` 是 `b 0x10002aad8`（运行期 metadata request）——它才是惰性那一个；`BookSearchDraftField` 是 `0x51`（同 bit 未置位）= 静态。
4. **补证34/35 里「17 B FocusState」的措辞更正**：17 B 是 **`Optional<FocusState<Bool>.Binding>`**（`FocusState<Bool>.Binding` 16 B + 1 B tag），字段 2 的 mangled 类型串 `<sym02:_$s7SwiftUI10FocusStateV7BindingVMn>ySb_GSg` 末尾 `Sg` 即 `Optional`。`@FocusState` 本体（`FocusState<Bool>`）并未出现在本 struct 里。
5. **补证35 §2-1(g) 的「`onEdit` 触发路径」补全**：由 `0x1002c6574`（BookTextSearchView 侧闭包：`resetSearch` + 尾调 `0x1002c62e4` 提交）负责的动作，其**触发点**是 `0x1002ace44`（BookSearchDraftField.body 造的 Binding 的 setter 闭包），且**仅在 `newText != self.value` 时**才触发（`0x1002acd94` 读旧值 + `0x1002acdc8 bl 0x100975ea8` 判等 + `0x1002acdd8 tbz w25,#0x0` 跳过）。补证35 原文只写了「闭包做 resetSearch 再提交」，未指出前置的判等门。
6. **补证35 §四-5「`onEditResult` 的 `throws` 依据仅 mangled token 里的 `K`（未做 token 表核对）」**：本轮已做 token 表核对（§2-4），**闭合**，不再是未证实项。
7. **另附一条本轮发现的规则（供后续轮次复用）**：静态 struct metadata 的 FOV 起点 = **`md + 8 + 4 × FieldOffsetVectorOffset`**。`BookSearchDraftField`：`md=0x100b2b760`、`fovOff=2` → `0x100b2b770`；`BookTextSearchView`（补证35 实测 md+0x10，`fovOff` 同为 2）与之同构 ✔。

## 四、未证实

1. **SwiftUI 的 `onChange`/`onAppear` 官方 ABI 声明不可读（语义面）**。镜像里两枚符号都只是 **stub**（`0x100973f64` / `0x100973f58`，本体在 SwiftUI.framework；`r368_stubmap.json` 只给 mangled 名）。所以「x8 = self 与结果的**双关**缓冲」这条只能由「x0..x7 装不下 receiver + `onAppear` 对照实验（x4..x7 空着仍不传 receiver）」推出（§2-3(d)(e)），**没有符号级直证**。判据：拿到 SwiftUI 的 `.swiftinterface`/SDK 里 `View.onChange(of:initial:_:)` 的 `@inlinable` 实现，或对 `onAppear` 的 3 个站点做动态断点观察 x8 内容。
2. **x4/x5/x6/x7 的语义命名沿用补证35 未重新独立证明**：本轮复核了取值来源（x4 ← `[x29,#-0xf8]` = 记录 `0x100987b98` 的元数据，`r388c_mn.py` 解出整条 `ModifiedContent<…alert…>` 巨型链；x5 ← `0x100972824` `Foundation.UUID.Ma`；x6 ← `0x100976ed4` opaque conformance；x7 ← `0x100026200(0x100b6e340, UUID md, 0x100b19750)`），但「x4 是返回类型元数据 / x7 是 Equatable 见证」这两句仍是**强推断**（无 SwiftUI 形参表可对）。判据同第 1 条。
3. **`0x1002c7a18` → `0x1002c7504` 这两枚辅助函数的语义未定**：`BookSearchDraftField.body` 在 4 处调用（`1002acfd4 / 1002ad040 / 1002ad214 / 1002ad28c`），统一形态 `x0 = self / x1 = &[x29,#-0xe0] / x2 = 0x100b2b760(md)`，疑为 `@Binding` 投影取值或 `struct` 整体复制助手（返回后紧接着 `bl 0x10002992c` / `bl 0x100029998` 做值拷贝）。**待验证**，不影响本轮 4 条结论。
   - 判据：`r396b_seq.py 1002c7504 1002c7a20` 逐指令读，或查 `r369_blprof.py` 该函数的 bl 目标。
4. **`[x29,#-0xe0]` 缓冲在进入本 body 之前是否已被调用方预填**：本 body 全函数从不写该缓冲（仅 1 读），所以静态无法回答「receiver 值是谁放进去的」；按 §2-3(e) 的 ABI 读法，该缓冲即 body 的间接结果缓冲，receiver 由调用方（SwiftUI）在调用前后自己持有。**待验证**（同上，需 SwiftUI 接口）。
5. **`BookTextSearchView`（desc `0x1009da400`）的 FOV 仍只能走 completer/运行期**：本轮 `r398b_vwt.py 1009da400` 有效输出到第 2 行就停（访问器 `0x1002acb1c` 是 `b 0x10002aad8` 的运行期 metadata request，flags `0x10051` 而非 `0x51`）。补证35 已用「`ldrsw [md,#off]` 读点反推 idx」的方式给出 25 字段表，本轮未重复；desc 的 bit16 差异（`0x51` vs `0x10051`）含义未深挖。**待验证**。

## 五、脚本清单（本轮新增，前缀 `r398b_`，均在 `/tmp/txtr/`）

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| **`r398b_vwt.py <desc_hex> [<desc_hex>…]`**（新增） | 对「有静态 metadata 的本地 struct」离线直读：`desc+0x0c` → 元数据访问器 → 其首段 `adrp/add` 常量化 → 静态 metadata 地址 → `md+0==0x200` 判 Struct、`md+8`=Desc 槽、`md-8`=VWT；再读 VWT `+0x40`=size / `+0x48`=stride / `+0x50`=flags(+align)，最后按 `FOV = md + 8 + 4 × FieldOffsetVectorOffset` 打印每个字段名+偏移+类型串原始字节 | `== desc 0x1009da460 "BookSearchDraftField" Flags=0x51 kind=17 NumFields=4 fovOff=2` / `AccessFunctionPtr -> 0x1002c7890` / `静态 metadata @0x100b2b760` / `VWT @0x100b2b6f8` / `size=88 stride=88 align=8` / `FOV @0x100b2b770 = [0, 16, 48, 72]` / `idx3 onEdit off=72 raw='ySSc'` |
| **`r398b_onchg.py [N]`**（新增） | 统计 `full.asm` 里 `bl 0x100973f64`（`View.onChange` stub）的全部调用点（**61 个**），并对前 N 个各打印调用前 18 条指令，用于归纳实参表（x0=&value / w1=0 / x2+x3=闭包对 / x4=元数据 / x5=V.Ma / x6=opaque conformance / x7=Equatable 见证 / x8=缓冲指针，**无栈实参**） | `call sites of 0x100973f64 : 61`；`100046184 sub x0,x29,#0x68` … `100046188 ldur x8,[x29,#-0xb0]` … `1000461a4 bl 0x100973f64` |
| `r398b_body_draft.txt`（产物） | `BookSearchDraftField.body`（fn `0x1002ace64..0x1002ad40c`）全量 362 行带 stub 符号名 dump | §2-1(d)/§2-2(a)(b) |
| `r398b_body_btsearch.txt`（产物） | `BookTextSearchView.body`（fn `0x1002ada84..0x1002ae908`）全量 929 行 dump | §2-3(a)(c) |

**复用（本轮用到）**：`r326_dump.py`（区间反汇编）、`r377_tbl.py`（字段表/包装器归类）、`r387c_fov.py desc`（外部类型尺寸表＋静态 VWT 启发式）、`r388c_mn.py`（mangled 记录解码）、`r388c_adrp2.py` / `r371_who.py`（地址物化点；本轮用它们确认「代码里对 desc `0x1009da460` 的引用 = 0，唯一引用是静态 metadata 的 Desc 槽 `0x100b2b768`」，正是 §三-3 更正的证据）、`r391b_slot.py`（x29 槽位读写点，本轮用于 `-0xe0`/`-0xf8`/`-0x100` 三槽）、`r396b_seq.py`（带 stub 名的线性 dump）、`/tmp/txtr/r321_mangling.rst`（手册行号引用）、`r368_stubmap.json`、`r176_fstarts.json`、`full.asm`。

**本轮复现命令**：

```sh
cd /tmp/txtr
python3 r398b_vwt.py 1009da460                      # 静态元数据 + VWT + FOV [0,16,48,72]，size 88
python3 r398b_vwt.py 1009da400                      # 对照：BookTextSearchView 走运行期 metadata request
python3 r377_tbl.py 1009da460                       # 4 字段表（title/_value/focus/onEdit）
python3 r326_dump.py 1002c7890 1002c78e0            # AccessFunctionPtr 0x1002c7890 → 静态 metadata 0x100b2b760
python3 r396b_seq.py 1002ace64 1002ad40c > r398b_body_draft.txt
python3 r396b_seq.py 1002c7a50 1002c7ab4            # get 闭包 0x1002c7a50（读 self+0x10 = _value）
python3 r396b_seq.py 1002acd18 1002ace64            # set 闭包体：判等 → wrappedValue.setter → 0x1002ace44 blr x8(onEdit)，0x1002ace38 ldp x8,x20,[x19,#0x48]
python3 r326_dump.py 1002ad150 1002ad1d0            # body 内两处 blr 真身（VWT destroy / initializeWithCopy）
python3 r396b_seq.py 1002ada84 1002ae908 > r398b_body_btsearch.txt
python3 r391b_slot.py 1002ada84 -0xe0 -0xf8 -0x100  # -0xe0 一写一读；-0x100/-0xf8 = VWT/元数据
python3 r398b_onchg.py 3                            # onChange 61 站点 + 前 3 个实参装配
python3 r388c_mn.py 100987b98                       # x4 的元数据记录 = 整条 ModifiedContent 链
python3 r326_dump.py 10004aa38 10004aa98            # onAppear 对照站点 A（x4..x7 空）
python3 r326_dump.py 100355600 100355660            # onAppear 对照站点 B（x4..x7 空）
sed -n 740,830p r321_mangling.rst                   # 'K'=throws(810) / 'c'=escaping function(748) / function-signature(795)
sed -n 880,890p r321_mangling.rst                   # empty-list='y'(886)
```

---

**附：本轮 4 条的闭合状态一览** — 1 闭合；2 闭合（且更正补证35 候选）；3 结构面闭合（语义面强推断）；4 闭合。更正 7 条（§三），剩余未证实 5 条（§四，其中 2 条为跨轮遗留的 SwiftUI 接口不可读类）。
