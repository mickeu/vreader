# TXT 分页 补证 25：闭包 `0x1002c6574` 实参视图 A 的内层解码 + `0x10019c810` 文案与 `State<String>` 字段号补证

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次**：第 294 轮。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**主攻**：补证 24 未证实 **V1**（闭包 `0x1002c6574` 的实际调用点：解 typeref 内 `<01 0x1009da460>` 找内层视图 A → A 的 body 找读字段 → `blr`）、**V4**（`0x10019c810` 具体文案 + `0x1002afcf0 cbnz x20` 读的 `State<String>` 字段号）。
**次级（有余力）**：V2 / V3 / V5 / V6。

> 本文件为进行中草稿，逐节追加。

---

## 〇、进度看板（已收尾）

| 项 | 状态 | 备注 |
|---|---|---|
| **V1** | **闭合** | 闭包 `0x1002c6574` = `BookSearchDraftField.onEdit`；唯一调用点 **`0x1002ace44 blr x8`**（fn `0x1002acd18` = `Binding.set` 闭包体）。§一 |
| **V4** | **闭合** | 文案 = 「没有找到相关内容」/ "No matching content found"（`0x1009b87c0` / `0x1009b87e0`，+0x20 规则）；`0x1002afcf0` 读的是**字段 #12 `_results: State<[BookTextSearchResult]>`** 的数组 count。§二 |
| V2 | 待动 | 0x1002b5c40 源码方法名 |
| V3 | 待动 | 0x1000c8334 实参表 |
| V5 | 待动 | 0x10029ee74 名 |
| V6 | 待动 | U5/U6/U9 |

**闭合计数**：V1、V4 两条主线闭合（+ 4 条方法论/更正副产品：immortal 串 +0x20 规则、`0x10019c810` 身份钉死、`_results` 类型更正、"State<String>" 更正）。

---

## 一、V1 闭合：闭包 `0x1002c6574` 的实际调用点 = `0x1002ace44 blr x8`（fn `0x1002acd18`）

### 1-1 一句话结论

typeref `0x100987db8` 里的内层视图 **A = `BookSearchDraftField`**（结构体描述符 `0x1009da460`，4 字段：`title: String` / `_value: Binding<String>` / `focus: FocusState<Bool>.Binding` / `onEdit: (String) -> Void`）。闭包 `0x1002c6574` 就是这个 A 的 **`onEdit` 字段（偏移 `0x48`）**；它的唯一调用点是 A 的 `body` 里那个 `Binding(get:set:)` 的 **set 闭包体 `0x1002acd18`**：

```text
1002ace38 ldp  x8, x20, [x19, #0x48]   ; x8 = onEdit.fn, x20 = onEdit.ctx（thick closure 16B @A+0x48）
1002ace3c mov  x0, x21                 ; 新值低字
1002ace40 mov  x1, x22                 ; 新值高字
1002ace44 blr  x8                      ; ★ 唯一调用点：onEdit(newValue, ctx)
```

### 1-2 证据链（六步，全部可复算）

**步 1：解 typeref 里的 `<01 0x1009da460>` → `BookSearchDraftField`**

```text
$ python3 r273_relref.py 1009da460
0x1009da460 : 11 relref(s)     ← 其中 0x100987f9c 在 __TEXT,__const，其余 9 条在 __swift5_typeref、1 条在 __swift5_types
$ python3 r264_fields.py 1009da460
desc 0x1009da460  Fields=0x100aa74d8  NumFields=4  FieldOffsetVectorOffset=2
  [ 0] flags=0x0  name=title    typeptr=0x1009ea5de raw=53 53 00 00 …            → "SS" = Swift.String
  [ 1] flags=0x2  name=_value   typeptr=0x100a78acc raw=02 03 37 0a 00 79 53 53 47 00
  [ 2] flags=0x2  name=focus    typeptr=0x100a3d030 raw=02 1f d9 0d 00 79 53 62 5f 47 53 67 00
  [ 3] flags=0x2  name=onEdit   typeptr=0x1009ead2c raw=79 53 53 63 00 00
描述符名（desc+8+rel）：0x100987f30 → 'BookSearchDraftField'
元数据访问器（desc+0xc+rel）：0x1002c7890（size 0x10 的 localfn：`mov w0,#0; b …`）
```

字段类型的符号解析（`r172_symref.slot_decode`）：

| 字段 | typeref 里的 GOT 槽 | 绑定符号 | 判定 |
|---|---|---|---|
| `_value` | `0x100b1c1d0` | `_$s7SwiftUI7BindingVMn` | `Binding<String>`（`y SS G` = 泛型实参 String） |
| `focus` | `0x100b1a950` | `_$s7SwiftUI10FocusStateV7BindingVMn` | `FocusState<Bool>.Binding`（`y Sb _ G`） |
| `onEdit` | 无 GOT（纯 mangled 尾 `ySSc`） | — | `(String) -> Void`（**推断**：`c` = 函数类型收尾符、非 C 约定；与 §1-6 的两寄存器传参一致） |

**步 2：静态元数据 → 字段偏移向量（证明 `onEdit` 在 `0x48`）**

```text
__DATA_CONST,__const 扫描（u32(va)==0x200 且 desc==0x1009da460）：
  metadata @ 0x100b2b760     md[-8]VWT @ 0x100b2b6f8
  FieldOffsetVectorOffset=2 → 偏移向量起于 md + 2*8 = md+0x10：
     md+0x10 = 0x00 (title)   md+0x14 = 0x10 (_value)   md+0x18 = 0x30 (focus)   md+0x1c = 0x48 (onEdit)
VWT 0x100b2b6f8: size = 0x58 (88)  stride = 0x58  flags = 0x02030007
  自洽：title 16 B @0x00 ｜ Binding<String> 0x20 B @0x10（=0x10+sizeof(String)）｜
        FocusState<Bool>.Binding 0x18 B @0x30 ｜ (String)->Void 0x10 B @0x48 → 共 0x58 ✓
```

**步 3：A 的 `View` 一致性 → `body` 见证 = `0x1002ad40c`**

`r253_conf` 所描述的 `TargetProtocolConformanceDescriptor` 就在 `0x100987f98`（12 B 命中 `0x100987f9c` 的前 4 字节）：

```text
conf desc @0x100987f98
  Protocol        = 0x001a38c1（奇数 → 间接）→ GOT 槽 0x100b1e460+…解码 = bind _$s7SwiftUI4ViewMp  ⇒ SwiftUI.View
  TypeRef         = +0x524c4 → 0x100987f9c + 0x524c4 = 0x1009da460  ⇒ BookSearchDraftField
  WitnessTablePattern = 0
  Flags           = 0x00030000  ⇒ HasResilientWitnesses | HasGenericWitnessTable（resilient 路线）
  ResilientWitnessesHeader @0x100987fa8 = 6  → 6 条 8 B 记录
```

6 条 witness（`Requirement` 是「bit0=1 的间接相对指针」，逐条落到 `__DATA_CONST` 槽里的协议需求名）：

| # | 需求（GOT 槽符号） | Impl |
|---|---|---|
| w0 | `_$s7SwiftUI4ViewP4BodyAC_AaBTn`（关联类型 Body） | 关联类型记录（非函数） |
| w1 | `_$s4Body7SwiftUI4ViewPTl`（Body 一致性） | 关联一致性记录 |
| w2 | `_$s7SwiftUI4ViewP05_makeC04view6inputsAA01_C7OutputsV…Tq`（`_makeView(view:inputs:)`） | `0x1000c6720` |
| w3 | `…05_makeC4List4view6inputs…Tq`（`_makeViewList(view:inputs:)`） | `0x1000c6724` |
| w4 | `…14_viewListCount6inputsSiSg…Tq` | `0x1000c63b0` |
| **w5** | **`_$s7SwiftUI4ViewP4body4BodyQzvgTq`（`body` getter 需求）** | **`0x1002ad40c`** |

（对照校验：同一套解析器对 `0x10098c2b8` = `TextReaderPageView.View` 给出 w4=`0x1000c63b0`、w5=`0x1003a191c`，与补证 21 记录一致 ⇒ 解析正确。）

**步 4：body 见证 thunk `0x1002ad40c` → 真 body `0x1002ace64`**

```text
1002ad40c sub sp, sp, #0x80 / stp x20,x19,[sp,#0x60] …
1002ad41c ldp q0,q1,[x20,#0x20] / 1002ad420 stp q0,q1,[sp,#0x20]   ; 拷 A 值（0x58 B）
1002ad424 ldr q0,[x20,#0x40]  / 1002ad428 str q0,[sp,#0x40]
1002ad42c ldr x9,[x20,#0x50]  / 1002ad430 str x9,[sp,#0x50]
1002ad434 ldp q0,q1,[x20]     / 1002ad438 stp q0,q1,[sp]
1002ad43c mov x20, sp
1002ad440 bl  0x1002ace64                                   ; ★ 真 body（size 0x5a8）
```

**步 5：body `0x1002ace64` 造 `Binding(get:set:)`，两个闭包都捕获 self 副本**

```text
1002acefc/… 三处 chkstk_darwin：为 3 个临时值开栈（CGFloat/Optional 之类）
1002acf58 ldr q0,[x20,#0x30]   ; self.focus（24 B）→ 存 [-0x70]
1002acf60 ldrb w8,[x20,#0x40]  ; focus 的 1 B 标签 → [-0x60]
1002acf68 ldur x28,[x29,#-0x68]
1002acf6c cbz x28,0x1002ad1f0  ; focus binding 为空则走另一分支（长度 0x1002ad1f0 段）
1002acf7c ldr q0,[x26]         ; self.title（16 B）→ [-0x80]
…
1002ad00c bl 0x100976ca0        ; swift_allocObject(size 0x78, align 7) → 闭包上下文箱
1002ad014 stp x19,x23,[x0,#0x10]  ; 箱+0x10 = (MainActor.shared, ScM 见证) —— 隔离捕获（16 B）
1002ad018 ldp q0,q1,[x26,#0x20] / stp q0,q1,[x0,#0x40]
1002ad020 ldr q0,[x26,#0x40]    / str q0,[x0,#0x60]
1002ad028 ldr x8,[x26,#0x50]    / str x8,[x0,#0x70]
1002ad030 ldp q0,q1,[x26]       / stp q0,q1,[x0,#0x20]   ; 箱+0x20..0x78 = self 全值 0x58 B 的副本
1002ad05c bl 0x100976ca0        ; 第二个同形箱（size 0x78）→ x3
1002ad088 adrp x0,0x1002c8000 / add x0,x0,#0x104   ; x0 = 0x1002c8104 = get 闭包
1002ad090 adrp x2,0x1002c8000 / add x2,x2,#0x1c    ; x2 = 0x1002c801c = set 闭包
1002ad09c ldr x19,[0x100b1c938] ; _$sSSN（String 的 metadata）
1002ad0ac bl  0x100974204       ; Binding.init(get:set:)  $s7SwiftUI7BindingV3get3setACyxGxyc_yxctcfC
```

**步 6：set 闭包 → `0x1002acd18` → `blr`**

```text
1002c801c b 0x1002c7a54              ; set 闭包 thunk（4 B）
1002c7a54 ldp x1,x2,[x20,#0x10]      ; 隔离捕获 (MainActor.shared, 见证)
1002c7a58 add x3,x20,#0x20           ; x3 = self 副本
1002c7a5c b   0x1002acd18            ; ★ set 闭包体
1002c8104 b 0x1002c7a50              ; get 闭包 thunk
1002c7a50 b 0x1002c7a60              ; get 闭包体（size 0x54）
1002c7a74 ldp q0,q1,[x20,#0x30]      ; ctx+0x30 = self+0x10 = _value（Binding<String> 32 B）
1002c7a98 bl  0x1009741d4            ; Binding.wrappedValue.getter
```

`0x1002acd18`（size 0x14c，set 闭包体）全量语义：

| 地址 | 指令原文 | 语义 |
|---|---|---|
| `1002acd34` | `mov x19, x3` | x19 = &self 副本 |
| `1002acd38` | `ldp x21, x22, [x0]` | x21:x22 = 新值 String（低字/高字） |
| `1002acd3c` | `ldp x26, x23, [x3, #0x10]` | self.`_value` 的 Binding 头两字（location/transaction） |
| `1002acd44` | `ldr q1, [x3, #0x20]` | self.`_value` 的 `Value@+0x10`（当前 String 16 B） |
| `1002acd5c` `1002acd70` | `bl 0x1002c7b18` / `bl 0x10002992c` | Binding<String> 的 initializeWithCopy / 值拷贝 |
| `1002acd94` | `bl 0x1009741d4` | `Binding.wrappedValue.getter`（当前值） |
| `1002acd98` | `ldp x2, x20, [sp]` | x2:x20 = 当前值 |
| `1002acd9c` `1002acda4` | `cmp x21,x2` / `cmp x22,x20` `b.ne` | 位模式不同的短路判断 |
| `1002acdc8` | `bl 0x100975ea8` | `_stringCompareWithSmolCheck`（smol/大串比较） |
| `1002acdd8` | `tbz w25, #0x0, 0x1002acdf8` | **值没变 → 直接 return（不写、不回调）** |
| `1002ace1c` | `bl 0x1009741e0` | `Binding.wrappedValue.setter`（写回 `_value`） |
| `1002ace38` | `ldp x8, x20, [x19, #0x48]` | **读 A.`onEdit`（thick closure：fn@+0x48、ctx@+0x50）** |
| `1002ace3c` `1002ace40` | `mov x0,x21` / `mov x1,x22` | 实参 = 新值 String |
| **`1002ace44`** | **`blr x8`** | **★ 闭包 `0x1002c6574` 的实际调用点** |

⇒ 源码级还原（伪代码，可直接实现）：

```swift
struct BookSearchDraftField: View {
    var title: String                 // +0x00  (16 B)
    var _value: Binding<String>       // +0x10  (32 B)
    var focus: FocusState<Bool>.Binding   // +0x30 (24 B)
    var onEdit: (String) -> Void      // +0x48  (thick closure 16 B)

    var body: some View {
        TextField(title,
                  text: Binding(get: { _value.wrappedValue },        // 0x1002c8104 → 0x1002c7a60
                                set: { new in                        // 0x1002c801c → 0x1002acd18
                                    if new != _value.wrappedValue {   // 1002acdc8 字符串比较
                                        _value.wrappedValue = new     // 1002ace1c
                                        onEdit(new)                   // ★1002ace44 blr x8
                                    }
                                }),
                  onEditingChanged: …, onCommit: …)
            .focused(focus)                                   // 1002ad158 bl View.focused(_:)
    }
}
```

前文（`0x1002acfe0..0x1002ad0ac`）已把 4 个实参摆好：`0x1002ad0b0 ldp x20,x23,[x29,#-0xe0]` 取回 title（String 两字），`0x1002ad0b8 ldur q0,[x29,#-0x80]; 1002ad0bc stur q0,[x29,#-0xe0]` 把 title 放到实参位，`0x1002ad0fc bl 0x1009743cc` = `TextField<Label>(_:text:onEditingChanged:onCommit:)`（`$s7SwiftUI9TextFieldVA2A0C0VRszrlE_4text16onEditingChanged0F6CommitACyAEGqd___AA7BindingVySSGySbcyyctcSyRd__lufC`），`0x1002ad158 bl 0x100973ee0` = `View.focused(_:)`（`$s7SwiftUI4ViewPAAE7focusedyQrAA10FocusStateV7BindingVySb_GF`）。

### 1-3 与补证 24 的连接（同一根链条，把两端接上）

| 补证 24 的观察 | 本轮补充 |
|---|---|
| fn `0x1002b4660` 把闭包 `0x1002c6574` 拼进一个 0x70 B 的 `ModifiedContent<ModifiedContent<A, _EnvironmentKeyWritingModifier<Font?>>, _ForegroundStyleModifier<Color>>` 值 | **A = `BookSearchDraftField`**（§1-2 步 1），值布局 = `[A 0x58][keyPath 8][Font? 8][Color 8]` = 0x70 |
| 48 B 块搬到 `[x29,#-0x90]` 后「区块再无读也无写」 | 该搬运正是**填 A 的后半段**：`[-0x90]`=A+0x40（focus 的 1 B 标签）、`[-0x88]`=A+0x48（**onEdit.fn**）、`[-0x80]`=A+0x50（**onEdit.ctx**）、`[-0x78]`=A+0x58（keyPath）、`[-0x70]`=A+0x60（Font?）、`[-0x68]`=A+0x68（Color）；闭包因此没被丢弃，而是落进了 `onEdit` 字段 |
| 「消费方不在本函数」（负结果） | 正确且必要：消费方在 A 自己的 body 里（`0x1002ace64` → set 闭包 `0x1002acd18` → `1002ace44 blr`） |

**更正补证 24 §3-5 的推断 1**（「该闭包可能是从未被调用过的死值」）：**不成立**。闭包被放进 `BookSearchDraftField.onEdit` 这个会随值一起交给 SwiftUI 的视图字段，body 里 `Binding.set` 闭包在**值变化时**会 `blr` 它（§1-2 步 6）。补证 24 §3-5 推断 2（「消费方 = 表项实现」）也不成立。

### 1-4 由此得到的业务语义（事实 + 一步推断）

- **事实**：`0x1002c6574` = `BookSearchDraftField.onEdit`；它在「`_value`（Binding<String>）被写入且**新值 != 旧值**」时被调用；实参 = 新值。
- **事实**：`0x1002c6574` 体（补证 24 §3-1）先 `0x1002b58bc(newText)`（`trimmingCharacters(in:.whitespacesAndNewlines)` → 去重写 `_queryIsEmpty` → 若 `_isSearching` 则 `Task.cancel()` + `_isSearching=false` → 清 `_editMessage/_results/_searchedQuery/_userSubmittedSearch`），再尾跳 `0x1002c62e4` → `0x1002b6b54` → `0x1002b5c40(query, userSubmitted: true)`。
- **推断（依据上两条）**：`BookSearchDraftField` = 搜索框（TextField）的可复用封装；`onEdit` = 「用户把输入框文本改成非空/改变后」的回调；`0x1002b5c40(_, userSubmitted: true)` 表示 **dry-run 与提交共用同一入口**，`userSubmitted` 只决定 `_userSubmittedSearch` 置位（补证 24 §一节）。
- **待验证（新增 U-V1a）**：`0x1002c62e4` → `0x1002b6b54` 这一跳里 `userSubmitted: true` 是硬编码还是参数传递（补证 24 已记 `0x1002c62e4` 是包装器尾跳；本轮未重读）。

---

## 二、V4 闭合：文案 = 「没有找到相关内容」/ "No matching content found"；那个 State 不是 `State<String>` 而是字段 #12 `_results: State<[BookTextSearchResult]>`

### 2-1 结论速览

| 问题 | 答案（事实） | 依据 |
|---|---|---|
| `0x10019c810` 的实参是什么 | 两个 Swift 字符串字面量：**「没有找到相关内容」**（24 B）与 **"No matching content found"**（25 B），外加两个 0 | `1002afd28..1002afd64` 常量拼装（§2-2） |
| `0x10019c810` 产出什么文案 | **中文「没有找到相关内容」**（App 语言 == zh-Hans 时直接返回）；否则 `Bundle.localizedStringForKey:"No matching content found" value:(同) table:"Localizable"` | §2-3 反汇编 + 选择器 `0x100ab73fd` |
| `0x1002afcf0 cbnz x20` 读的是哪个字段 | **字段 #12 `_results`**（槽 `#0x40` = `0x10 + 4*12`），类型 **`State<[BookTextSearchResult]>`**，`ldr x20,[x0,#0x10]` 取的是 **Array 的 count**（不是 String 长度） | §2-4 |
| `State<String>` 说法 | **不成立** —— 该处不存在 `State<String>`；`_results` 的元数据 typeref 与字段 #12 的 type 记录是**同一条** `0x100a298d0` | §2-4 |

### 2-2 实参拼装（原始指令 + objdump 复核）

```text
1002afd28 adrp x8, 0x1009b8000        ; b0003848
1002afd2c add  x8, x8, #0x7c0         ; 911f0108  → 0x1009b87c0
1002afd30 sub  x8, x8, #0x20          ; d1008108  → 0x1009b87a0
1002afd34 adrp x9, 0x1009b8000
1002afd38 add  x9, x9, #0x7e0         ; 911f8129  → 0x1009b87e0
1002afd3c sub  x9, x9, #0x20          ; d1008129  → 0x1009b87c0
1002afd40 orr  x1, x8, #0x8000000000000000   ; b2410101 → x1 = 0x8000_0000_1009b87a0（immortal 串的字对象字）
1002afd44 mov  x8, #0x13              ; d2800268
1002afd48 movk x8, #0xd000, lsl #48   ; f2fa0008 → x8 = 0xD000_0000_0000_0013
1002afd4c add  x2, x8, #0x6           ; 91001902 → x2 = 0xD000_0000_0000_0019（= 25）
1002afd50 orr  x3, x9, #0x8000000000000000   ; b2410123 → x3 = 0x8000_0000_1009b87c0
1002afd54 mov  x0, #0x18              ; d2800300
1002afd58 movk x0, #0x1000, lsl #48   ; f2e20000 → x0 = 0x1000_0000_0000_0018（= 24）
1002afd5c mov  x4, #0x0
1002afd60 mov  x5, #0x0
1002afd64 bl   0x10019c810
```

⇒ `0x10019c810(zh: "没有找到相关内容", en: "No matching content found", extra: nil, extra2: 0)`。

**关键坑：Swift immortal 字符串字面量的「+0x20」规则**（本轮新证，方法论级）

寄存器里给出的 `_object` 字 = `0x8000_0000_0000_0000 | (字面量首址 − 0x20)`，即**真实字符数据 = 寄存器值 + 0x20**。编译器用 `add #imm` 再 `sub #0x20` 把指针写成 −0x20 的形式，`0x8000000000000000` 是「immortal」标记。核对（同函数 0x1002af6f0 的另一处调用）：

| 寄存器值 | +0x20 后地址 | 落盘文本 | 字节数 | 计数低字节 |
|---|---|---|---|---|
| `0x8000_0000_1009b87a0` | `0x1009b87c0` | 没有找到相关内容 | 24 | `x0` 低字节 0x18 = 24 ✓ |
| `0x8000_0000_1009b87c0` | `0x1009b87e0` | No matching content found | 25 | `x2` 低字节 0x19 = 25 ✓ |
| `0x8000_0000_1009b8740`（0x1002af6f0 处） | `0x1009b8760` | 输入关键词搜索本书内容 | 33 | `x0` 低字节 0x21 = 33 ✓ |
| `0x8000_0000_1009b8770`（同上） | `0x1009b8790` | Enter keywords to search this book | 34 | `x2` 低字节 0x22 = 34 ✓ |

全量统计（脚本 `r294_c810.py`，全镜像 451 个 `bl 0x10019c810` 调用点，逐条解 x0/x1/x2/x3 常量）：**243 条**满足 `len(cstr(ptr+0x20)) == 计数低字节`，11 条不满足（全是 smol 小串或非字面量，见 §2-5）；0 条在「不加 0x20」时成立。

**因此更正补证 24 §1-3 的「两个字符串字面量在 0x1009b7a0 / 0x1009b7c0」**：`0x1009b7a0` / `0x1009b7c0` 是 −0x20 之后的值，读出来的 "o search this book" 只是长字面量的尾巴；真实字面量是 `0x1009b87c0`「没有找到相关内容」与 `0x1009b87e0` "No matching content found"。

同区块的字面量表（`__TEXT,__cstring` 邻域，用于交叉核对）：

```text
0x1009b8720 len=24  点击搜索开始搜索
0x1009b8740 len=19  Tap Search to begin
0x1009b8760 len=33  输入关键词搜索本书内容
0x1009b8790 len=34  Enter keywords to search this book
0x1009b87c0 len=24  没有找到相关内容
0x1009b87e0 len=25  No matching content found
```

### 2-3 `0x10019c810` 的身份：`Bundle.localizedStringForKey:value:table:` 的本地化助手

`0x10019c810`（size 0x2f8）关键段：

```text
10019c830 stp  x4, x5, [sp]            ; x4:x5 = 可选覆盖串（本处为 0）
10019c834 str  x3, [sp, #0x10]         ; x3 = 英文串的对象字
10019c838 mov  x19, x2                 ; x19 = 英文串的计数/标志字
10019c83c mov  x25, x1                 ; x25 = 中文串的对象字
10019c840 mov  x24, x0                 ; x24 = 中文串的计数/标志字（返回值初值）
...
10019c854 mov  x27, #0x687a            ; 7a 68 → "zh"
10019c858 movk x27, #0x482d, lsl #16   ; 2d 48 → "-H"
10019c85c movk x27, #0x6e61, lsl #32   ; 61 6e → "an"
10019c860 movk x27, #0x73, lsl #48     ; 73    → "s"      ⇒ x27 = "zh-Hans"（8 字节里 7 个字符）
10019c908 bl   0x10018aafc             ; (语言串, Bool) -> String  （AppLanguageStore 家族，补证 273）
10019c91c cmp  x20, x27                ; 与 "zh-Hans" 比
10019c920 mov  x8, #-0x1900000000000000 ; = 0xE700_0000_0000_0000 → smol ASCII 判别字（0xE0|7）
10019c924 ccmp x26, x8, #0x0, eq
10019c928 b.eq 0x10019c948             ; 相等 → 直接返回中文串
10019c940 bl   0x100975ea8             ; _stringCompareWithSmolCheck
10019c944 tbz  w0, #0x0, 0x10019c980    ; 不等 → 走 Bundle 查找
10019c958 mov  x0, x24 / mov x1, x25   ; ★ 返回 (x24, x25) = 入参 (x0, x1) = 中文串
...
10019c980..9c8  （swift_once 惰性全局 + 按当前语言取 NSBundle + 0x10018c6c0 查字典）
10019ca38 mov  x0, #0x6f4c / movk #0x6163 lsl16 / movk #0x696c lsl32 / movk #0x617a lsl48
        ⇒ bytes 4c 6f 63 61 6c 69 7a = "Localiz"
10019ca4c mov  x1, #0x6c62 / movk #0x65 lsl16 / movk #0xeb00 lsl48
        ⇒ bytes 62 6c 65 + 0xEB 标记 = smol ASCII "ble"，长度 nibble 0xB = 11
        ⇒ 合计 "Localizable"（11 字符）
10019ca58 bl   0x100974948             ; String._bridgeToObjectiveC()
10019ca60 ldr  x1, [0x100b64ee8]        ; selref → 0x100ab73fd
10019ca78 bl   0x100976964             ; objc_msgSend
```

`0x100ab73fd` 的 selector 文本 = **`localizedStringForKey:value:table:`**；接收者 x20 = 按语言取到的 `Bundle`，x2/x3/x4 = (key, value, table)。所以：

```swift
func L(_ zh: String, _ en: String, _ override: String? = nil, ...) -> String {
    if AppLanguage.current == "zh-Hans" { return zh }          // 10019c91c..c928
    return bundle(forLanguage).localizedString(forKey: override ?? en,
                                               value: override ?? en,
                                               table: "Localizable")   // 10019ca78 objc_msgSend
}
```

- **事实**：zh-Hans 语言时 `0x10019c810` 原样返回 `x0:x1`（中文串），不做任何查找（`10019c958` 返回 (x24,x25) = 入参）。
- **推断（依据 `localizedStringForKey:value:table:` 的语义 + 两条串互换性缺失）**：非 zh-Hans 时 key/value 同为英文串，即以英文原文作为 key 去 `Localizable.strings` 查表，查不到就用同一条英文兜底。
- 与补证 24 §1-3「`0x10019c810` 是本地格式化/文案 helper」一致，且**身份已钉死**：它调的是 `NSBundle.localizedString(forKey:value:table:)`，不是 `String(format:)`（`String.init(format:locale:arguments:)` 出现在 import 表里但在这条路径上未被本函数直接调用，那段 `Locale` 相关代码属于 `0x10018aafc`/`0x10018c6c0` 的调用链）。

### 2-4 那个「`State<String>`」其实是字段 #12 `_results: State<[BookTextSearchResult]>`

**读点原文（fn `0x1002af310`，R1 判断链）**

```text
1002afcb4 ldrsw x8, [x21, #0x40]        ; ★ 字段偏移槽 index 12（0x40 = 0x10 + 4*12）
1002afcb8 add   x8, x22, x8             ; &self->_results
1002afcbc ldp   x23, x26, [x8]          ; 读 16 B（State<Array> = Array 8 B + location 8 B）
1002afcc0 stp   x23, x26, [x29, #-0x100]
1002afcc4..1002afcd4 bl 0x1000260c8     ; (cache 0x100b7807d0, typeref 0x100987c38) → x27 = 元数据
1002afcdc add   x8, x19, #0x1d8         ; x8 = 结果槽
1002afce0 bl    0x1009740e4             ; State.wrappedValue.getter
1002afce4 ldr   x0, [x19, #0x1d8]       ; x0 = Array 的 buffer 指针
1002afce8 ldr   x20, [x0, #0x10]        ; ★ x20 = Array 的 count（buffer+0x10）
1002afcec bl    0x100976d00             ; swift_bridgeObjectRelease
1002afcf0 cbnz  x20, 0x1002aff34        ; ★ !_results.isEmpty → 走 else 支
```

**类型证据（三条独立）**

1. 字段表 `BookTextSearchView` 描述符 `0x1009da400`（25 字段；metadata 访问器 `0x1002acb1c` → `x2 = 0x1009da400`）：

```text
[12] flags=0x2  name=_results  typeptr=0x100a298d0 raw=02 97 27 0f 00 79 53 61 79 02 36 e9 0e 00 47 47 00
```

2. `r251_typeref.py 100987c38`（R1 现场用的同一 typeref）：

```text
0x100987c38 -> 0x100a298d0 len=16  <02 0x100b1c068 _$s7SwiftUI5StateVMn> y Sa y <02 …> G G
⇒ State<Array<…>>
```

3. Array 元素：`0x100b18210` 处 rebase → `0x1009d9214`（类型描述符）→ 名字串 `0x100982790` = **`BookTextSearchResult`**（8 字段：`id / bookId / matchOffset / matchLength / chapterTitle / snippet / highlightLocation / highlightLength`，`r264_fields.py 1009d9214`）。

⇒ **`_results: State<[BookTextSearchResult]>`**；`cbnz x20` 判的是 `_results.isEmpty`（数组计数），不是字符串长度。补证 24 §1-3 把它写成「某个 `State<String>`」——**更正**（见 §四）。

**顺带更正计数语义**：`[x0,#0x10]` 在 Swift 里既是「大字符串的字符数」也是「Array buffer 的元素数」的共同形状，二者指令级不可区分；本轮靠字段类型（typeref）定案为 Array。

### 2-5 附：451 个调用点的形参画像（供后续轮次复用）

`r294_c810.py` 单趟扫 `full.asm`，对每个 `bl 0x10019c810` 回溯 16 条指令做常量传播（adrp/add/sub/mov/movk/orr），输出 x0..x5。统计：

- 451/451 都是 `(String zh, String en, 0, 0)` 形状（x4=x5=0；未见 x4/x5 非零的站点）。
- x0/x2 的**计数/标志字**两种形态：`0x1000_0000_0000_00LL`（UTF-8 非 ASCII，如 CJK）与 `0xD000_0000_0000_00LL`（ASCII 大串），`LL` = 字节长度。
- smol 短串（≤15 B）时 x0 直接是数据字（如站点 `0x100052cec x2=0x53`、`0x10030b748 x0=0x12`），此时计数低字节无意义 —— 11 条不匹配全部属于这一类。
- 该助手是全 App 统一的「中文直出 + 英文走 Localizable 表」本地化入口（`0x10019c810` 也是补证 273 记录的 451 处引用）。

---

## 三、次级项（V2 / V3 / V5 / V6）

### 3-1 V5：`0x10029ee74`（size 0x124）= `@Observable` 类的 String 属性 setter 闭包（语义闭合，源码名仍不可得）

**调用关系（本轮新证）**

```text
address         fn 边界                    物化点（adrp_index.txt）
0x1002c6514     fn 0x1002c6514 (size 0xc)  adrp x1,0x10029e000 / add x1,x1,#0xe74 → x1 = 0x10029ee74
                                           b 0x1002c6520
0x1002c6520     fn 0x1002c6520 (size 0x54)  mov x19, x1             ; x19 = 0x10029ee74
                                           bl  0x1002acb1c         ; BookTextSearchView 元数据
                                           ldur x8,[x0,#-0x8] / ldrb w8,[x8,#0x50]   ; VWT flags → align
                                           add x9,x8,#0x20 / bic x8,x9,x8            ; alignUp(0x20, align)
                                           ldp x1,x2,[x20,#0x10] / add x3,x20,x8     ; 闭包上下文实体
                                           mov x0,x21 / mov x4,x19
                                           bl  0x1002ad9f8          ; ★ 把 0x10029ee74 当闭包传进去
0x1002ad9f8     fn 0x1002ad9f8 (size 0x8c) ldp x21,x22,[x0]        ; 入参 String
                                           bl  0x1002acb1c / ldrsw x8,[x0,#0x38]     ; ★ 字段 #10 = _inputDraft
                                           bl  0x1009740e4                             ; State.wrappedValue.getter
                                           mov x0,x21 / mov x1,x22 / blr x19          ; ★ 调 x4 闭包（String 实参）
```

⇒ `0x1002ad9f8(x0=&String, x1, x2, x3=self, x4=closure)` 的语义是「读 `_inputDraft` 的 State 当前值并回调 `closure(String)`」。

**`0x10029ee74` 本体（前 24 条 + Observation 段）**

```text
10029ee94 ldp  x0, x22, [x20, #0x10]     ; 捕获槽里的旧 String
10029ee98 cmp  x0, x21 / 10029ee9c ccmp x22, x1, #0x0, eq
10029eea0 b.eq 0x10029eebc                ; 位模式相同 → 直接走存储
10029eeb4 bl   0x100975ea8               ; _stringCompareWithSmolCheck(旧, 新)
10029eeb8 tbz  w0, #0x0, 0x10029eedc      ; 不同 →
10029eebc stp  x21, x19, [x20, #0x10]     ; store 新值
10029eec4..10029eed8 b swift_bridgeObjectRelease（放旧值）
10029eedc adrp x0,0x100987000 / add #0xbf8 / bl 0x100976e98   ; swift_getKeyPath(0x100987bf8)
10029eef0 mov  w9, #0x28 / …___chkstk_darwin                  ; 0x28 字节上下文
10029ef0c stp  x20, x21, [x8, #-0x20] / 10029ef10 stur x19,[x8,#-0x10]
10029ef38 bl   0x100026200                ; lazyWitnessTable(0x100b787c8, 0x10029f244, 0x100986ed0)
10029ef44 ldr  x8,[0x100b1d958]           ; _$sytN（Void 元数据）
10029ef68 bl   0x100972b3c                ; ★ Observation.Registrar.withMutation(of:keyPath:_:)
10029ef6c/ef74: swift_release / swift_bridgeObjectRelease
```

⇒ **事实**：`0x10029ee74` 是「String 存储槽 + 去重（相等则短路）+ `Observation.Registrar.withMutation(of:keyPath:_:)` 通知」的可调用值（thick closure 的 fn 半边）。
⇒ **推断（依据：观察注册/通知模式 + 0x28 B 上下文 + 合成 KeyPath）**：这是某个 `@Observable` 类（或 `@Observable` 宏展开）的 **String 属性 setter**，源码名不可从二进制恢复（无 mangled 符号，见 §3-3）。
⇒ **未证实**：该属性的宿主类型名与属性名（`swift_getKeyPath(0x100987bf8)` 的 KeyPath 记录里应有 `\Type.property` 的 mangled 名，本轮未解）。

### 3-2 V3：`0x1000c8334`（size 0x29c，内联 `Task` 创建）= 实参表已读出（部分闭合）

```text
1000c8354 mov x19, x4      ; x4 = 闭包上下文（+0x10 存 (any Actor)? 隔离：actor + 见证）
1000c8358 mov x23, x3      ; x3 = 另一份上下文（存进新对象 [x0+0x10]）
1000c835c mov x22, x2      ; x2 = 任务闭包的上下文副本（空隔离路径要 0x100029a38 destroy）
1000c8360 mov x21, x1      ; \
1000c8364 mov x25, x0      ; / x0:x1 = String（任务名）
...
1000c8380 bl 0x1000260c8   ; (0x100b6e2f0, 0x10097b470) → 上下文类型的元数据
1000c83bc bl 0x100029c5c   ; initializeWithCopy(ctx ← 捕获值)
1000c83c4 bl 0x10097508c   ; Optional<any Actor> 元数据（x0 = 0）
1000c83d0 ldr x8,[x27,#0x30] / 1000c83e0 blr x8   ; getEnumTagSinglePayload(ctx, 1, md)
1000c83f0 cmp w26, #0x1    ; 隔离非空？
1000c8410 mov w24, #0x1c00 ; task flags
1000c8418 bl 0x100975080   ; $sScP8rawValues5UInt8Vvg（TaskPriority.rawValue）
1000c8434 bfxil x24, x26, #0, #8        ; flags 低 8 位 ← 优先级
1000c8438 ldp x27, x26, [x19, #0x10]    ; 取隔离 (actor, 见证)
1000c8454 swift_getObjectType / 1000c8460 bl $sScA15unownedExecutorScevgTj   ; Actor.unownedExecutor
1000c8480 bl 0x100974b34   ; String.utf8CString（把任务名转 C 串）
1000c849c bl 0x100976ca0   ; swift_allocObject(0x20, align 7)
```

| 寄存器 | 含义（事实/推断） |
|---|---|
| `x0:x1` | String = **任务名**（`1000c8480 $sSS11utf8CStrings…` 证实是 String；**推断**：Swift 6 `Task(name:priority:operation:)` 的 name） |
| `x2` | 任务闭包的上下文副本（空隔离路径在 `1000c84e4` 调 `0x100029a38` 销毁） |
| `x3` | 与 `x4` 一起被存进 0x20 B 新对象（`1000c84a4 stp x23,x19,[x0,#0x10]`） |
| `x4` | 闭包上下文，`+0x10` = `(any Actor)?` 隔离（`1000c8438 ldp x27,x26,[x19,#0x10]` → `Actor.unownedExecutor`） |
| `w24` | task flags = `0x1c00 \| TaskPriority.rawValue & 0xff`（`1000c8434 bfxil`） |

⇒ 补证 23 U3 的「isolation 结论仅推断」升级为**指令级事实**：隔离确实是 `(any Actor)?` 可选（`getEnumTagSinglePayload` 判空，`cmp w26,#1`），非空时走 `Actor.unownedExecutor` 取名，`task flags` 高位置 `0x1c00`。

### 3-3 V2：`0x1002b5c40` 的源码方法名 —— **不可恢复（结论：负结果）**

```text
$ llvm-nm Payload/txt-reader.app/txt-reader | wc -l        → 3262
$ llvm-nm -n … | grep -i 'BookTextSearchView\|b5c40'       → 0 条
```

符号表里既没有 `BookTextSearchView` 家族的 mangled 名，也没有 `0x1002b5c40` 的地址符号；`__swift5_typeref`/`__swift5_fieldmd` 里只记录**类型**与**字段**名，不记录方法名。⇒ 源码方法名在二进制中**不存在**（不是「未找到」，是「无载体」）。可给出的只有语义名（补证 24 §4-3：发起搜索的统一入口）。

### 3-4 V6：补证 23 的 U5/U6/U9 —— 本轮未动

- U5 `initialQueryID` 类型串：字段 #5 的 typeptr = `0x1009eaae4`。**⚠️ 这正是任务书禁用清单里「`r271_typeref.py` 对 `0x1009eaae4` 会卡死」的地址**，本轮按纪律未触碰（另见 §五 U-294-2 的替代方案）。
- U6 `0x1002b1cd4` / `0x1002b1bb0` 源码名、`alignUp(0x20)` 字节级实证、`0x10020dd28` 名、`TextBlock` #3/#4 名：未动。
- U9：未动。

---

## 四、更正（本轮 5 条）

### 更正 1（补证 24 §1-3）：`0x10019c810` 的两个字面量地址错了 0x4000

- 补证 24 写：「两个字符串字面量在 `0x1009b7a0` / `0x1009b7c0`」，并据此打印出 `"o search this book"`。
- 本轮（objdump 复核 + 逐字节字面量表）：**真实字面量是 `0x1009b87c0`「没有找到相关内容」（24 B）与 `0x1009b87e0` "No matching content found"（25 B）**；补证 24 记的地址比真值小 `0x4000`。
- 原因拆解：寄存器里的 immortal 串字 = `0x8000_0000_0000_0000 | (字面量首址 − 0x20)`，所以 `+0x20` 才是字符数据起点：`0x1009b87a0 + 0x20 = 0x1009b87c0` ✓、`0x1009b87c0 + 0x20 = 0x1009b87e0` ✓。而 `0x1009b87a0` 本身是前一长字面量 "Enter keywords to search this book"（首址 `0x1009b8790`）的第 0x10 字节起 ⇒ 读出来正是那句尾巴 `"o search this book"`（补证 24 就是这样误取的）。
- 后续纪律：**凡 immortal 字面量，读到 `0x8000…` 标记字后必须 +0x20 再取文本**（本轮用 451 个调用点中 243 条做了长度吻合校验，见 §2-2）。

### 更正 2（补证 24 §1-3）：`0x1002afce0` 读的不是 `State<String>`

- 补证 24 写：「某个 `State<String>`」「`ldr x20,[x0,#0x10]` = 堆对象 +0x10 = 字符数（count）」。
- 本轮：**`_results: State<[BookTextSearchResult]>`**（字段 #12，槽 `#0x40`），`[x0,#0x10]` 是 **Array buffer 的元素数**；`cbnz x20, 0x1002aff34` = `!_results.isEmpty`。类型证据三条（字段表 / typeref `0x100a298d0` / 元素类型 `BookTextSearchResult`）。

### 更正 3（补证 24 §1-3 的「分量」）：R1 分支的语义修正

- 补证 24 的表述是「输入框为空 + 已提交过搜索 ⇒ 提示 Text，否则 ScrollView 结果列表」。
- 本轮据字段类型更正为：**`_results.isEmpty`（无结果）+ `_userSubmittedSearch == true` ⇒ 显示「没有找到相关内容」**；`_results` 非空（或未提交过搜索）⇒ 走 `0x1002aff34` 的结果列表分支。这与文案字面量（"没有找到相关内容" / "No matching content found"）完全自洽。

### 更正 4（补证 24 §3-5 推断 1）：「闭包可能是从未被调用过的死值」不成立

- 闭包 `0x1002c6574` 落进 `BookSearchDraftField.onEdit`（A+0x48，thick closure 16 B），A 的 `body` 里 `Binding.set` 闭包在值变化时 `1002ace44 blr x8` 调用它。见 §一。

### 更正 5（任务书「关键 ABI」里 smol 串的半字节方向）

- 任务书写：「判别半字节 0xE=ASCII、0xA=非 ASCII；**最高字节高半字节=长度**」。
- 本轮实证（3 个样本，位模式直读）：**最高字节 = 0xE0 | 长度（ASCII）** —— 高半字节是判别子 0xE，**低半字节才是长度**：

```text
0xE700000000000000  低半字节 7  → "zh-Hans"（7 字符）        [10019c860 拼出]
0xEB00000000000000  低半字节 11 → "Localizable"（11 字符）    [10019ca4c 拼出]
0xEC00000000000000  低半字节 12 → "Next Chapter"（12 字符，0x100040754 处）
```

（这与 Swift stdlib `_StringObject` 的小串编码一致：`(count << 4) | 0xE` 是「判别子在低半字节」的写法，但寄存器里是 **小端**，最高字节落在最右边 ⇒ 读到的高半字节是判别子。任务书的描述等价于「最高字节的低半字节 = 长度」。）

---

## 五、未证实 / 待验证（本轮遗留）

- **U-294-1（V5 源码名）**：`0x10029ee74` 的宿主类型/属性名未定。本轮已试：`r251_typeref.py 100987bf8` → `target 0x100bbcb10 len=0`（该处是 SwiftData schema 的字符串区，不是可解记录）；`0x100987bf8` 原始 8 字节 = `18 4f 23 00 00 00 00 00`（lo32 = 0x234f18 → `0x100987bfc + 0x234f18 = 0x100bbcb14`，落在 `__DATA,__bss` 段，静态镜像里是零），说明 `swift_getKeyPath` 的实参不是「offset32+len32」的 typeref 记录，而是 keypath pattern。下一步需要专用解码器（读 `__swift5_reflstr` 侧的 component 串）。
- **U-294-2（U5 类型串）**：`0x1009eaae4`（`initialQueryID` 的类型指针）。禁用 `r271_typeref.py`；替代方案：只读该地址前 8 字节取 `(offset32, len32)`，再**手工**走前 16 字节（避开触发卡死的递归路径）——本轮未做。
- **U-294-3（State getter 的寄存器约定异常）**：`0x1002afce0` / `0x1002aff44` 两处 `bl 0x1009740e4`（`$s7SwiftUI5StateV12wrappedValuexvg` 的 lazy stub）现场寄存器是 `x0 = 元数据`、`x8 = 结果槽`、`x20 = &State 副本`；而同一函数的 **setter**（`0x1002b5e68`）是标准的 `x0 = &值`、`x1 = 元数据`。getter 侧的 self 到底走哪个寄存器**未定**（本轮三处调用点全都是同一形态）。它不影响本轮结论（字段号来自 `ldrsw` 槽、值来自结果槽）。**待验证**。
- **U-294-4（0x10019c810 的 key/value 次序）**：由 `10019c9fc..10019ca1c` 与 `10019ca2c..10019ca34` 看，`forKey:` 与 `value:` 都取英文串（x2/x3）；但这两段的寄存器流向有一处（`x25` 在 `10019c99c` 被改写成 `x3`）容易读错，**标注为推断**。若要坐实，可查 `Localizable.strings` 是否以英文原文为 key。
- **U-294-5（V2 / V6）**：V2 已判负结果（符号表无载体）；V6 的 U5/U6/U9 未动。
- **U-294-6（`0x1002ad9f8` 的 x1/x2 用途）**：该函数收 (x0=&String, x1, x2, x3, x4)；x1/x2 在函数体里未直接用到（本轮 dump 内），疑似是「类型元数据/见证」占位参数，**待验证**。

---

## 六、脚本清单与关键命令

| 脚本 / 文件 | 作用 |
|---|---|
| `/tmp/txtr/r294_c810.py` | 单趟扫 `full.asm`（按 `addr:\tmnemonic\toperands` 三段解析），对每个 `bl 0x10019c810` 回溯 16 条指令做常量传播（adrp/add/sub/mov/movk/orr），输出 x0..x5 的常量与 immortal 串预览；输出落 `/tmp/txtr/r294_c810_out.txt`（451 行） |
| `/tmp/txtr/r294_body.txt` / `r294_body1.txt` / `r294_body2.txt` | `0x1002ace64`（BookSearchDraftField.body）分段 dump（0x5a8 B） |
| `/tmp/txtr/r294_bind.txt` | `0x1002c7ff0..0x1002c8200`（get/set 闭包 thunk 表 + 闭包体入口） |
| `/tmp/txtr/r294_acd18.txt` | `0x1002acd18`（`Binding.set` 闭包体，含 `1002ace44 blr x8`） |
| `/tmp/txtr/r294_get.txt` | `0x1002c7a60`（`Binding.get` 闭包体） |
| `/tmp/txtr/r294_r1a.txt` | `0x1002afc60..0x1002afd70`（R1 判断链 + true 分支实参拼装） |
| `/tmp/txtr/r294_c7a.txt` | `0x1002c7a00..0x1002c7a90`（thunk 与 `0x1002c7a18` 值搬运） |
| `/tmp/txtr/r294_v4a.bin` | `0x1002afd28` 起 0x40 B 原文（objdump 复核立即数用） |
| `/tmp/txtr/r294_bl_c810.txt` | `bl 0x10019c810` 地址清单（451 条） |

关键命令（可直接复跑）：

```bash
# 1) 字段表（V1 的 A / V4 的字段名）
python3 /tmp/txtr/r264_fields.py 1009da460          # BookSearchDraftField 4 字段
python3 /tmp/txtr/r264_fields.py 1009da400          # BookTextSearchView 25 字段（#12=_results, #20=_userSubmittedSearch）
python3 /tmp/txtr/r264_fields.py 1009d9214          # BookTextSearchResult 8 字段

# 2) typeref / 符号
python3 /tmp/txtr/r251_typeref.py 100987c38         # State<[BookTextSearchResult]>
python3 -c "import sys;sys.path.insert(0,'/tmp/txtr');import r172_symref as S;print(S.slot_decode(0x100b1c1d0))"

# 3) 反查引用
python3 /tmp/txtr/r273_relref.py 1009da460          # A 描述符的 11 处 4 字节相对引用
python3 /tmp/txtr/r276_fn.py 1002ace44 1002afcb4 10029ee74   # 函数边界

# 4) 代码 dump（首选 r260_dump.py，区间 <0x1000）
python3 /tmp/txtr/r260_dump.py 1002acd18 1002ace64
python3 /tmp/txtr/r260_dump.py 1002afc60 1002afd70
python3 /tmp/txtr/r260_dump.py 10019c810 10019ca80

# 5) 常量立即数复核（防 r260_dump 注记误读）
python3 - <<'EOF'
D=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read();va=0x1002afd28
open('/tmp/txtr/r294_v4a.bin','wb').write(D[va-0x100000000:va-0x100000000+0x40])
EOF
objdump -D -b binary -m aarch64 --adjust-vma=0x1002afd28 /tmp/txtr/r294_v4a.bin

# 6) 一致性判定（一致性描述符 + resilient witness）
#    见本轮内联脚本：读 0x100987f98 (prot/type/wtp/flags) + header@+0x10 + 6×8B witness
grep -n "100987f98" /tmp/txtr/r284_objc.py 2>/dev/null | head -1   # 参考实现
```

---

## 七、统计

- **闭合 2 条主线**：V1（闭包 `0x1002c6574` 的唯一调用点 = `0x1002ace44 blr x8`，宿主视图 A = `BookSearchDraftField`）、V4（文案 = 「没有找到相关内容」/ "No matching content found"；字段 = #12 `_results: State<[BookTextSearchResult]>`）。
- **部分闭合 2 条**：V5（`0x10029ee74` = `@Observable` String setter 闭包，语义与调用链钉死，源码名不可得）、V3（`0x1000c8334` 实参表 + task flags `0x1c00|priority` + isolation `(any Actor)?` 指令级坐实）。
- **负结果 1 条**：V2（符号表无 `BookTextSearchView` / `0x1002b5c40` 载体，源码名不可恢复）。
- **未证实 6 条**：U-294-1 … U-294-6（§五）。
- **更正 5 条**（§四），其中 3 条直接修正补证 24，2 条为方法论级（immortal 串 +0x20 规则、smol 串长度半字节）。
- **新闭的 ABI 事实 3 条**：`BookSearchDraftField` 布局（size 0x58，`title@0` / `_value@0x10` / `focus@0x30` / `onEdit@0x48`）、`BookSearchDraftField: View` 一致性描述符 `0x100987f98`（resilient witness 6 条，`body` impl = `0x1002ad40c` → `0x1002ace64`）、`BookTextSearchResult` 8 字段。

