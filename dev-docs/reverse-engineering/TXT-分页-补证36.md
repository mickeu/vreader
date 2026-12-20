# 静页阅读反汇编取证 · TXT 分页 补证36

（第 398 轮，脚本前缀 `r398b_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证35.md` §四 未证实 1/2/3/5（本轮点名为 4 条）与 §三 更正。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`。全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，含 r308 回补 ret，地址列冒号后带空格）；函数边界只取 `/tmp/txtr/r176_fstarts.json`。已知：`BookSearchDraftField` desc `0x1009da460`（4 字段，第 4 = `onEdit:(String)->Void` ySSc）、`BookTextSearchView` desc `0x1009da400`（25 字段）、`BookSearchDraftField.body` = fn `0x1002ace64`、`BookTextSearchView.body` = fn `0x1002ada84`、`onChange(of:initial:_:)` stub `0x100973f64`。)

## 方法

- `r326_dump.py <lo> <hi>` 取区间反汇编；`r377_tbl.py <desc>` 出字段表 + 包装器归类；`r387c_fov.py <desc>` 取 FOV/字段偏移（本镜像 `BookSearchDraftField` 无元数据访问器，静态 FOV 缺失，需从 body 的 `ldrsw [md,#off]` 读点反推）；`r388c_mn.py <rec>` 解 mangled 类型记录；`r388c_adrp2.py` / `r371_who.py` 找地址物化点；`r369_blprof.py <lo> <hi>` 列 bl 目标语义；`r391b_slot.py <fn> <off…>` 折算 x29 相对访存；`r396b_seq.py <lo> <hi>` 线性 dump + 就地解析 bl 目标符号名。
- 每条结论按「地址 + 指令/字节原文 + 中文解释」给出，闭合 / 强推断 / 未证实分节。
- 本轮新增脚本前缀 `r398b_`（见 §脚本清单）。

## 一、结论汇总

（待填）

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
| `1002ad088..0ac` | `add x0,#0x104`(=0x1002c8104) / `add x2,#0x1c`(=0x1002c811c) / `mov x1,x24` / `mov x4,x19` / `bl 0x100974204` | `Binding.init(get: 0x1002c8104, set: 0x1002c811c)`，get/set 各带一个 120 B context |
| `1002ad0b0..0bc` | `ldp x20,x23,[x29,#-0xe0]` / `ldp x24,x26,[x29,#-0xd0]` / `ldur q0,[x29,#-0x80]` / `stur q0,[x29,#-0xe0]` | 把刚生成的 **32 B `Binding<String>`** 读回 4 个字（并顺手把 title 写进同一缓冲留给 `TextField`） |
| `1002ad0d8..0fc` | `x5 = x7 = 0x100026be8`、`str xzr,[sp]`、`x1..x4 = x20,x23,x24,x26`、`bl 0x1009743cc` | `TextField.init(_:text:onEditingChanged:onCommit:)`：text 实参就是上面 4 个字；两个默认闭包 `{}`（fn 0x100026be8，ctx = 0 / x19） |

- 说明：`x1..x4` 四字 = `title: String`（2 字）+ … 注意 `1002ad0bc` 之后 `-0xe0..-0xd0` 已被 title 覆盖，因此 **`x1=x20, x2=x23` = title 的两字？** —— 不是：`x20,x23` 是**覆盖前**从 `-0xe0/-0xd8` 读回的第一、二字（Binding 的头两字）；`x24,x26` 是 Binding 的第 3、4 字。四字连续（x1..x4）即 32 B `Binding<String>` 的寄存器传递，title（String）走 `-0xe0` 缓冲（`x0 = x29-0xe0` 是 `TextField` 的 sret，title 经 `_printChanges`/`0x1000282d0` 再入栈）。此点仅影响「谁走寄存器」的读法，不影响 onEdit 定位。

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
        let b = Binding<String>(                // 0x1002acf9c..: Binding.init(get:0x1002c8104[→0x1002c7a50], set:0x1002c811c[→0x1002c7a54])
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

## 三、更正

（待填）

## 四、未证实

（待填）

## 五、脚本清单

（待填）
