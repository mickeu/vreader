# TXT 分页 补证 25：闭包 `0x1002c6574` 实参视图 A 的内层解码 + `0x10019c810` 文案与 `State<String>` 字段号补证

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次**：第 294 轮。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**主攻**：补证 24 未证实 **V1**（闭包 `0x1002c6574` 的实际调用点：解 typeref 内 `<01 0x1009da460>` 找内层视图 A → A 的 body 找读字段 → `blr`）、**V4**（`0x10019c810` 具体文案 + `0x1002afcf0 cbnz x20` 读的 `State<String>` 字段号）。
**次级（有余力）**：V2 / V3 / V5 / V6。

> 本文件为进行中草稿，逐节追加。

---

## 〇、进度看板（进行中）

| 项 | 状态 | 备注 |
|---|---|---|
| V1 | 进行中 | 待解 typeref `0x100987db8` 内 `<01 0x1009da460>` |
| V4 | 进行中 | 待解 `0x10019c810` 的 movk 字面量 + `0x1002af310` 内 `cbnz x20` 前的 `ldrsw` 字段号 |
| V2 | 未动 | — |
| V3 | 未动 | — |
| V5 | 未动 | — |
| V6 | 未动 | — |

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

（后续章节逐节追加）
