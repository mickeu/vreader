# TXT 分页 补证 26：294 遗留 U-294-1..6 逐条攻坚（键路径解码器 / State 访问器寄存器约定 / UUID 字段类型）+ V3 实参表收尾

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次**：第 303 轮。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`。
**脚本前缀**：`r303_`，全部在 `/tmp/txtr/`。

> 本轮已完成（第 303 轮，收尾版）。

## 〇、进度看板

| 项 | 状态 | 备注 |
|---|---|---|
| U-294-1（V5 源码名 / `swift_getKeyPath(0x100987bf8)`） | **闭合** | pattern 解出 = `\BookSearchInputDraft._query`（偏移 0x10，String）⇒ `0x10029ee74` = `BookSearchInputDraft.query` 的 setter。§一 |
| U-294-2（`0x1009eaae4` initialQueryID 类型串 / V6-U5） | **闭合** | `02 rel→0x100b19738` = `_$s10Foundation4UUIDVMn` ⇒ `initialQueryID: Foundation.UUID`。§二 |
| U-294-3（State getter 寄存器约定异常） | **闭合（call-site 级）** | 约定 = `x20 = &self`、`x0 = 元数据`、`x8 = 结果缓冲`；1632+395+57 个调用点一致。§三 |
| U-294-4（`0x10019c810` key/value 次序） | **闭合** | `forKey: = override ?? 英文`、`value: = 英文`、`table: = "Localizable"`；`ja.lproj` 表里 `"No matching content found"` 命中。§四 |
| U-294-5（V2 / V6） | **半闭合** | V2 负结果（无符号载体）；V6-U5 已闭合；alignUp 字节级实证补齐；V6 其余/U9 未动。§五 |
| U-294-6（`0x1002ad9f8` x1/x2 用途） | **闭合** | x1/x2 入参从未被读（x2 出现 0 次）⇒ 转接层空槽。§六 |
| V3 实参表遗留 | **闭合** | x2 = `&TaskPriority?`、x3 = async 函数指针、销毁路径更正。§七 |

**闭合 4 条 + call-site 级 1 条 + 半闭合 1 条 + V3 收尾**；**更正 8 条**（§八）；**未证实 7 条**（§九）。

---

## 一、U-294-1 闭合：`swift_getKeyPath(0x100987bf8)` = `\BookSearchInputDraft._query`

### 1-1 结论

`0x10029ee74` 里那一句 `swift_getKeyPath(0x100987bf8)` 的 pattern 记录，本轮被完整解码：

```text
pattern 0x100987bf8  words: 00234f18 00000000 000a1c43 000629db 00000000 80000010 ...
  +0x00 -> 0x100bbcb10  (__DATA 里的符号串区，见 §1-4)
  +0x08 -> 0x100a29842  root 类型 typeref = {BookSearchInputDraft @ desc 0x1009da33c}   (bit0=1)
  +0x0c -> 0x1009ea5de  leaf 类型 typeref = "SS" = Swift.String                        (bit0=1)
  +0x14 u32 = 0x80000010  → 组件头：属性偏移 = 0x10
```

`BookSearchInputDraft` 的字段表（描述符 `0x1009da33c`，FieldDescriptor `0x100aa7124`，3 字段）：

```text
[0] flags=0x2  name=_query                 type=SS             (= Swift.String)
[1] flags=0x2  name=_replacement           type=SS
[2] flags=0x0  name=_$observationRegistrar type=<Observation.ObservationRegistrar>
```

`@Observable` 类的实例布局 = isa@0x00、refcounts@0x08、首个存储属性@0x10 ⇒ 偏移 `0x10` 就是 **`_query`**。

⇒ **`0x10029ee74` = `BookSearchInputDraft.query`（String）的 setter 闭包**（`@Observable` 宏展开后的 `set` 分支），其宿主类型名/属性名至此定名。补证 25 §3-1 的「源码名不可得」**更正**为可得（见 §八 更正 1）。

### 1-2 解码方法（本轮新工具 `r303_kpdec.py` + `r303_tr.py`，可复算）

**step 1：`swift_getKeyPath` 调用点枚举**（`r303_kp.py`，扫全 `full.asm`）：全镜像 **868** 处 `bl 0x100976e98`，每处回溯 12 条指令做常量传播，x0 全部落在 `__TEXT,__const` 的 pattern 记录上。

**step 2：pattern 记录布局（本轮实证，4 条样本互证）**

```text
+0x00 u32  rel32 → __DATA 区的一段符号串（与原类型/属性无关的旁路数据）
+0x04 u32  0
+0x08 u32  (rel32 | 1) → root 类型 typeref；rel 基址 = 该字段自身地址（与 typeref 内 rel 同规则）
+0x0c u32  (rel32 | 1) → leaf 类型 typeref
+0x10 u32  0
+0x14 u32  组件头 = 0x80000000 | 属性字节偏移
```

校验样本（同一套解码器，全部自洽）：

| pattern | +0x08 root | +0x0c leaf | 组件头 | 读法 |
|---|---|---|---|---|
| `0x100987bf8` | `{BookSearchInputDraft @0x1009da33c}` | `SS` | `0x80000010` | `\BookSearchInputDraft._query` @0x10 |
| `0x10097b918` | `<_$s7SwiftUI17EnvironmentValuesVMn>` | `<_$s7SwiftUI13DismissActionVMn>` | `0x80000014` | `\EnvironmentValues.dismiss` @0x14 |
| `0x10097c7a0` | `EnvironmentValues` | `<LayoutDirectionOMn>` | `0x80000018` | `\EnvironmentValues.layoutDirection` @0x18 |
| `0x10097c5d8` | `EnvironmentValues` | `SiSg`（`Int?`） | `0x80000018` | `\EnvironmentValues.<Int?> 属性` @0x18 |

后三条是 SwiftUI `EnvironmentValues` 的标准 key path（`dismiss` / `layoutDirection` / 一个 `Int?` 属性），偏移 0x14 / 0x18 / 0x18 与已知的 `EnvironmentValues` 布局吻合 ⇒ 解码器可信。

**step 3：bit0 是标志位**（不是偏移量的一部分）

```text
+0x08 字段地址 0x100987c00，值 0x000a1c43：
  (0xa1c43 & ~1) + 0x100987c00 = 0x100a29842   ← typeref 记录起点（字节 02 在 0x100a29842）
  直接 0x100987c00 + 0xa1c43 = 0x100a29843     ← 会落到 rel 字段中间（错 1 字节）
```

同理 `+0x0c` 值 `0x000629db` → `&~1` 得 `0x1009ea5de`（`53 53 00` = "SS"）✓。

**step 4：typeref 树解码器（`r303_tr.py`）**，语法（本轮从 `_results` / `_value` / `onEdit` / `BookSearchInputDraft` 四条记录反推并互证）：

```text
0x01 + rel32 → 相对 pointer（落点 = 名义类型描述符），如 0x100a29842: `01 f9 0a fb ff 00`
  → 0x100a29843 + (-0x4F507) = 0x1009da33c = BookSearchInputDraft 描述符 ✓
0x02 + rel32 → GOT 槽（符号绑定），如 0x100a78acc: `02 03 37 0a 00` → 0x100b1c1d0 = _$s7SwiftUI7BindingVMn
0x79 'y'     → 泛型实参表开始（下一层）
0x47 'G'     → 收一层泛型实参表
ASCII        → 内联 mangled 片段（`SS`=String、`Sa`=Array、`Sg`=Optional、`Si`=Int、`c`=函数类型）
0x00         → 记录结束
```

实测输出：

```text
1009eaae4 -> <_$s10Foundation4UUIDVMn>          (6 B)   §二
100a298d0 -> <_$s7SwiftUI5StateVMn><Sa<<rebase->1009d9214>>>   = State<[BookTextSearchResult]>
100a78acc -> <_$s7SwiftUI7BindingVMn><SS>       = Binding<String>
1009ead2c -> <SSc                               = (String) -> Void
```

### 1-3 宿主包的 4 个 `@Observable` 类（顺带产出）

`_$observationRegistrar` 字段名串在 `__swift5_reflstr` 有 4 个（+1 个 ObjC ivar 用串 `0x1009b8cb0`，即补证 297 的 ivar 名），反查 4 个字段记录 → 4 个类描述符（`r303_obs.py`）：

| 类描述符 | 类名 | 字段数 | FieldDescriptor |
|---|---|---|---|
| `0x1009d86b4` | `LibraryTXTSearchSession` | 22 | `0x100aa41a8` |
| `0x1009d8bd4` | `AppLanguageStore` | 3 | `0x100aa4a84` |
| `0x1009d8d1c` | `StoredBookModel` | 28 | `0x100aa4d1c` |
| `0x1009da33c` | **`BookSearchInputDraft`** | 3 | `0x100aa7124` |

**类描述符字段表偏移**（修正用）：`+0x10` = Fields(rel)、`+0x14` = SuperclassType、`+0x18` NegativeSizeInWords、`+0x1c` PositiveSizeInWords、`+0x20` NumImmediateMembers、**`+0x24` NumFields**、`+0x28` FieldOffsetVectorOffset。本轮找 4 个类时先误用 struct 的 `+0x14 NumFields` 得到 0 命中，改 `+0x24` 后 4/4 命中（与补证 297「class 描述符 +0x24 NumFields」一致）。

### 1-4 附：`+0x00` 字段的落点（不是 keypath 目标，是旁路串）

```text
pattern 0x100987bf8 +0x00 = 0x00234f18 → 0x100bbcb10
  bytes @0x100bbcb10 = "tyAAMc\0_$s9SwiftData6SchemaC9Att..."
```

补证 25 §五 U-294-1 记「落在 `__DATA,__bss`，静态镜像里是零」——**该观察不成立**：本轮实测该地址静态镜像里有内容（一串 conformance 符号文本，见 §八 更正 2）。它的语义与 keypath 目标无关（4 条样本里这 4 个地址各不相同且都在同一片符号串区），**本轮不动**（记为 U-303-1）。

### 1-5 连带更正：`_inputDraft` 是 `State<BookSearchInputDraft>`，不是 `State<String>`

既然 keypath 的 root 是 `BookSearchInputDraft`，那 `0x1002ad9f8` 读的 `_inputDraft`（字段 #10）到底是什么类型就必须核对。字段 #10 的 typeptr = `0x100a298c2`，本轮解码：

```text
r303_tr.py 100a298c2 -> <_$s7SwiftUI5StateVMn><{BookSearchInputDraft@1009da33c}>   (13 B)
```

⇒ **`BookTextSearchView._inputDraft: State<BookSearchInputDraft>`**（State 里装的是一个 `@Observable` 类引用）。

旁证（同函数内指令级）：
- `1002ada50 ldr x20, [sp, #0x8]`（getter 结果 = 8 B 对象指针）
- `1002ada68 mov x0, x20 / bl 0x100977030`（**swift_release**，不是 `swift_bridgeObjectRelease`）⇒ 结果必须是**类实例**，不可能是 String。

补证 25 §3-1 把它写成「读 `_inputDraft` 的 State 当前值并回调 `closure(String)`」——**回调实参确实是 String，但 State 装的是对象**（见 §六）。

### 1-6 把整条链接起来（BookTextSearchView 的输入框 Binding）

`0x1002b4dd4..0x1002b4df8`（在 `BookTextSearchView` 家族里）造了一个 `Binding<String>`：

```text
1002b4dd4 adrp x0,0x1002c6000 / add x0,x0,#0x4b8   ; x0 = 0x1002c64b8 = get 闭包 thunk
1002b4ddc adrp x2,0x1002c6000 / add x2,x2,#0x514   ; x2 = 0x1002c6514 = set 闭包 thunk（§1-1 的 x19 来源）
1002b4de8 ldr  x4,[0x100b1c938]                    ; x4 = _$sSSN = Swift.String 元数据
1002b4df8 bl   0x100974204                         ; Binding.init(get:set:)
```

| 半边 | 链 |
|---|---|
| get | `0x1002c64b8` → `0x1002c64c4`（`b` 走过去）；`0x1002c64c4` 是**转接 thunk**：`str x0,[sp,#8]` 暂存入参，算 `x2 = 上下文箱 + alignUp(0x20,对齐)`，`ldp x0,x1,[x20,#0x10]` 取捕获值，最后 `br x3`（x3 = 入参 x0 = 真正的读取函数指针，**由 Binding 的调用方传入**）。故「读到 `_inputDraft.wrappedValue.query`」这件事的落点在别处（记 U-303-6） |
| set | `0x1002c6514` → `0x1002c6520` → `0x1002ad9f8` → `blr 0x10029ee74`（`BookSearchInputDraft.query.set`，x20 = 对象） |

⇒ 源码级：`TextField(text: Binding(get: { _inputDraft.wrappedValue.query }, set: { _inputDraft.wrappedValue.query = $0 })` 这一类绑定。**`BookSearchDraftField.onEdit`（补证 25 §一）与这条链是同一条搜索输入通路的两端。**

---

## 二、U-294-2 闭合：字段 #5 `initialQueryID` 的类型 = `Foundation.UUID`

### 2-1 原始字节与解码

```text
0x1009eaae4: 02 53 ec 12 00 | 00 ff 07 a4 09 64 ff 00 00 ...
             ^^ ^^^^^^^^^^^^ ^^
             |  rel32        └─ 记录结束符 0x00（记录长 6 B）
             └─ kind 0x02 = GOT 符号引用
rel 字段地址 = 0x1009eaae5，值 = 0x0012EC53 → 目标 = 0x1009eaae5 + 0x12ec53 = 0x100b19738
0x100b19738 = ('bind', '_$s10Foundation4UUIDVMn')      ← Foundation.UUID 名义类型描述符符号
```

⇒ **`BookTextSearchView.initialQueryID: Foundation.UUID`**（无泛型实参：记录在 `02 <rel32>` 后直接 `00` 收尾，没有 `0x79 'y'` 泛型实参段）。

### 2-2 旁证（同描述符另一字段用了同一个 GOT 槽）

字段 #18 `_appliedInitialQueryID`（typeptr `0x100a0cc06`）的原始字节：

```text
02 61 f4 10 00 | 79 | 02 2b cb 10 00 | 53 67 | 47 00
  → 0x100a0cc07 + 0x10f461 = 0x100b1c068 (State 槽)
  → 0x100a0cc0d + 0x10cb2b = 0x100b19738 (UUID 槽，与 #5 同一个)   Sg=Optional  G=收层
r303_tr.py 100a0cc06 -> <_$s7SwiftUI5StateVMn><<_$s10Foundation4UUIDVMn>Sg>  (记录长 15 B)
```

解码：`State<UUID?>`。与 `initialQueryID` 是一对：输入 ID + 「已应用的 ID」状态 ⇒ `UUID` 语义自洽。

### 2-3 补证 23 首读的偏差（更正 3）

补证 23 §U5 记「以 `02`(间接上下文) + `ff 07`(关联一致性访问函数) 起头」——**`ff 07` 不属于这条 typeref 记录**。记录在 0x1009eaae9 就以 `0x00` 收尾；紧接的 `ff 07 a4 09 64 ff 00 00` 是**另一类 8 字节记录**（见 §2-4）。

### 2-4 副产品：`ff 07 <rel32> 00 00` 8 字节记录 = 关联一致性访问函数引用

`__swift5_typeref` 里 `00 00 ff 07` 出现 **502** 次。结构：

```text
0x1009eaaea: ff 07 | a4 09 64 ff | 00 00
                     rel32 = 0xFF6409A4 = -0x9BF65C
   rel 字段 0x1009eaaec → 0x1009eaaec - 0x9bf65c = 0x10002b490
0x10002b490: stp x29,x30,[sp,#-0x10]! ...
             10002b498 adrp x0,0x100b6e000 / add x0,x0,#0x470
             10002b4a4 ldr  x1,[x1,#0x730]  ; [0x100b19730] _$s10Foundation4UUIDVMa   ← UUID 元数据访问器
             10002b4ac ldr  x2,[x2,#0x748]  ; [0x100b19748] _$s10Foundation4UUIDVSHAAMc ← UUID:Hashable 一致性描述符
             10002b4b0 bl   0x100026200     ; 惰性见证表槽：内部 = blr 元数据访问器(w0=0xff) + swift_getWitnessTable
```

⇒ 8 字节记录 = `[u16 0x07FF][rel32 → 访问函数][u16 0]`，落点是一个「惰性见证表槽获取」函数：`0x100026200(slot, accessor, conformance)`（`0x10002621c mov w0,#0xff; 0x100026220 blr x1; 0x10002622c bl swift_getWitnessTable; 0x100026230 stlr x0,[x19]`）。`0x10002b4c0` / `0x10002b504` / `0x10002b548` 是同族（各带 `swift_getWitnessTable` + `stlr`）。这与字段 #5 是 `UUID`（要求 `Hashable`）完全对得上。

---

## 三、U-294-3 闭合（call-site 级）：`State`/`Binding` 访问器的寄存器约定 = `x20 = &self`、`x0 = 元数据`、`x8 = 结果缓冲`

### 3-1 结论（三条，全部指令级）

| 访问器 | 调用点约定 | 证据 |
|---|---|---|
| `State.wrappedValue.getter`（stub `0x1009740e4`，`$s7SwiftUI5StateV12wrappedValuexvg`） | `x20 = &self`、`x0 = 元数据`、`x8 = 结果缓冲`；结果从 `[x8]` 读回 | 1632/1632 调用点前 6 条指令内必设 `x8`；代表点见 §3-2 |
| `Binding.wrappedValue.getter`（`0x1009741d4`） | 同上 | 395/395 设 `x8`；`0x1002c7a60` 完整可读（§3-2） |
| `State.wrappedValue.setter`（`0x1009740f0`） | `x20 = &self`、`x0 = &新值`、`x1 = 元数据` | §3-3 |

**核心更正**：补证 25 §五 U-294-3 的「getter 侧 self 走哪个寄存器未定」——现在定死：**self 在 x20**（不是 x0/x8），`x8` 是**间接结果缓冲**（`ldur x20,[x29,#-0xf0]` 就是从 x8 缓冲把结果读回来）。

### 3-2 三条最干净的现场

**(a) `Binding.wrappedValue.getter`（`0x1002c7a60` get 闭包体，全 0x54 B）**

```text
1002c7a70 mov  x19, x8                  ; x19 = 闭包的间接结果指针（Swift 闭包返回约定）
1002c7a74 ldp  q0, q1, [x20, #0x30]     ; ctx+0x30 = 捕获的 Binding<String>（32 B）
1002c7a78 stp  q0, q1, [sp, #0x10]      ; 拷到 sp+0x10 → 造出 self 副本
1002c7a8c bl   0x1000260c8              ; x0 = Binding<String> 元数据
1002c7a90 mov  x8, sp                   ; ★ x8 = 结果缓冲（16 B String 落点）
1002c7a94 add  x20, sp, #0x10           ; ★ x20 = &self
1002c7a98 bl   0x1009741d4              ; Binding.wrappedValue.getter
1002c7a9c ldp  x8, x9, [sp]             ; ★ 从 x8 缓冲读回结果
1002c7aa0 stp  x8, x9, [x19]            ; 写进闭包的间接结果
```

**(b) `State.wrappedValue.getter`（`0x10002f028`）**

```text
10002f024 bl   0x1000260c8              ; x0 = 元数据
10002f028 add  x8, x19, #0x30           ; x8 = 结果缓冲
10002f02c add  x20, x19, #0x80          ; x20 = &self
10002f030 bl   0x1009740e4
10002f034 ldr  x20, [x19, #0x30]        ; 从 x8 缓冲读回
```

**(c) `0x100030eb4`（栈槽版，补证 25 引用的那一类）**

```text
100030eac bl   0x1000260c8              ; x0 = 元数据
100030eb0 sub  x8, x29, #0xf0           ; x8 = 结果缓冲（栈）
100030eb4 bl   0x1009740e4
100030ebc ldur x20, [x29, #-0xf0]       ; 结果从 x8 缓冲读回
```

### 3-3 setter 的 x20 也是 self（修正「x0 = &值、x1 = 元数据」的读法）

`0x10002ee6c..0x10002eeec`（`BookTextSearchView` 之外的 `State<String>` 写回）：

```text
10002ee7c bl   0x100975638              ; String.trimmingCharacters(in:) → (x0,x1) = 新 String
10002eebc str  q0, [x19, #0xd0]         ; 24 B State<String>：16 B 值 @0xd0 + 8 B location @0xe0
10002eec0 str  x8, [x19, #0xe0]
10002eec4 stp  x20, x24, [x19, #0x140]  ; 新值 String（16 B）@0x140
10002eed8 bl   0x1000260c8              ; x0 = State<String> 元数据
10002eedc mov  x1, x0                   ; x1 = 元数据
10002eee0 add  x23, x19, #0x140
10002eee4 add  x0, x19, #0x140          ; x0 = &新值
10002eee8 add  x20, x19, #0xd0          ; ★ x20 = &self（24 B 的 State<String>）
10002eeec bl   0x1009740f0              ; State.wrappedValue.setter
```

⇒ 补证 25 §五 U-294-3 提到「setter 是标准的 `x0 = &值`、`x1 = 元数据`」——`x0/x1` 部分对，但**漏了 `x20 = &self`**（§八 更正 4）。

### 3-4 可证边界（为什么只能到「call-site 级」）

- 三个 stub 的目标都在 **dyld shared cache 的 libswiftSwiftUI** 里（stubmap 只有符号名，镜像里没有函数体）⇒ 被调方**内部**怎么用寄存器不能从本镜像读到。
- 但 **call-site 一致率** 极高（`0x1009740e4` 1632 处全设 x8；`0x1009741d4` 395 处全设 x8；`0x1009740fc` 57 处全设 x8），且与 LLVM Swift calling convention 在 arm64 上的保留寄存器 `x20 = self / x21 = error / x22 = async context` 吻合 ⇒ 判为**事实（call-site 级）**，被调方内部实现标「不可静态证（需 dyld shared cache）」。

---

## 四、U-294-4 闭合：`0x10019c810` 的 `forKey:` = `override ?? 英文`，`value:` = 英文，`table:` = "Localizable"

### 4-1 结论

`localizedStringForKey:value:table:`（selector `0x100ab73fd`）的三个参数按 `objc_msgSend` 标准寄存器约定（x0 = self，x1 = _cmd，x2 = arg1，x3 = arg2，x4 = arg3）：

| 形参 | 寄存器 | 实际值 |
|---|---|---|
| receiver | x0 | 按 App 语言取到的 `Bundle`（`10019c99c..10019c9c8` 之前算好，x20） |
| **forKey:** | x2 | `override ?? 英文串`（可选覆盖串 x4:x5 非空时用覆盖串） |
| **value:** | x3 | **英文串**（恒为 x2:x3 入参那一对） |
| **table:** | x4 | `"Localizable"`（`10019ca3c..10019ca54` 拼出，0xEB 长度半字节 = 11） |

⇒ 非 zh-Hans 时：`bundle.localizedString(forKey: en, value: en, table: "Localizable")`，即**以英文原文为 key**，查不到就用同一条英文兜底；有 override 串时 key 换 override，value 仍是英文。

### 4-2 指令级证据（`10019c9f0..10019ca78`）

```text
10019c99c ldr  x25, [sp, #0x10]        ; ★ 覆盖 x25：x25 从「zh 的对象字(x1)」改为「en 的对象字(x3)」
10019c9f0 ldp  x22, x21, [sp]          ; x22=[sp]=x4, x21=[sp+8]=x5  （可选覆盖串的两个字）
10019c9f4 mov  x24, x21
10019c9f8 cbnz x21, 0x10019ca0c        ; 覆盖串非空 → 跳过下面两条，直接用 (x22,x24)=(x4,x5)
10019c9fc mov  x0, x25                 ; （覆盖串为空）x25 = en 对象字
10019ca00 bl   0x100976d18             ; swift_bridgeObjectRetain
10019ca04 mov  x22, x19                ; x19 = x2 = en 的计数/标志字
10019ca08 mov  x24, x25                ; x24 = en 对象字      ⇒ (x22,x24) = en
10019ca14 mov  x0, x22 / mov x1, x24
10019ca1c bl   0x100974948             ; String._bridgeToObjectiveC → x21 = NSString(forKey:)
10019ca2c mov  x0, x19 / mov x1, x25
10019ca34 bl   0x100974948             ; → x19 = NSString(value:)（永远是 en）
10019ca3c..10019ca54                   ; x0 = "Localizable"（4c 6f 63 61 6c 69 7a | 62 6c 65 + 0xEB）
10019ca58 bl   0x100974948             ; → x22 = NSString("Localizable")
10019ca60 ldr  x1, [0x100b64ee8]       ; selref → 0x100ab73fd (localizedStringForKey:value:table:)
10019ca68 mov  x0, x20                 ; self = Bundle
10019ca6c mov  x2, x21                 ; forKey: = override ?? en
10019ca70 mov  x3, x19                 ; value:  = en
10019ca74 mov  x4, x22                 ; table:  = "Localizable"
10019ca78 bl   0x100976964             ; objc_msgSend
```

### 4-3 与 `Localizable.strings` 的交叉核对（坐实 key = 英文原文）

```text
$ python3 -c "import plistlib; pl=plistlib.load(open('en.lproj/Localizable.strings','rb')); print(len(pl), pl['No matching content found'])"
458  'No matching content found'                     ← key 与 value 都是英文原文
$ python3 -c "import plistlib; pl=plistlib.load(open('ja.lproj/Localizable.strings','rb')); print(pl['No matching content found'])"
該当する内容が見つかりません                        ← ★ 同一个 key「No matching content found」在日文表里命中
```

⇒ **铁证**：`forKey:` 用的就是英文原文（`0x1009b87e0` = "No matching content found"），非 zh-Hans 语言在 `Localizable.strings` 里按英文 key 命中本地化译文。与 §4-1 的寄存器流完全对上。`en.lproj/Localizable.strings` 是 binary plist，458 条；`zh-Hans.lproj` 不存在（zh-Hans 走 §2-3 的硬编码直出分支，不查表）。

---

## 五、U-294-5（V2 / V6）：V2 负结果复述 + V6 的 U5 已闭合、alignUp 字节级实证补上

| 子项 | 本轮结果 |
|---|---|
| **V2**（`0x1002b5c40` 源码方法名） | **负结果（不可恢复）**：`llvm-nm` 3262 条符号里无 `BookTextSearchView`/`0x1002b5c40` 载体；`__swift5_typeref`/`__swift5_fieldmd` 只记类型与字段名。**无载体 ⇒ 不是「未找到」而是「不存在」**。 |
| **V6-U5**（`initialQueryID` 类型串） | **闭合**（= U-294-2，`Foundation.UUID`）。 |
| **V6-U6 的一支：`alignUp(0x20)`** | **字节级实证补齐**（下 §5-1）。 |
| **V6-U6 其余**（`0x1002b1cd4`/`0x1002b1bb0` 源码名、`0x10020dd28` 名、`TextBlock` #3/#4 名） | 未动（仍列 §九 未证实）。 |
| **V6-U9** | 未动。 |

### 5-1 `alignUp(0x20, align)` 的字节级实证

补证 25 §3-1 记的 `alignUp(0x20, align)` 在 0x1002c6520 里，本轮给出完整 4 条指令 + VWT 字段号：

```text
1002c6540 ldur x8, [x0, #-0x8]     ; x0 = 元数据 → md[-8] = VWT 指针
1002c6544 ldrb w8, [x8, #0x50]     ; ★ VWT+0x50 = Flags 的低字节 = 对齐掩码（align-1）
1002c6548 add  x9, x8, #0x20       ; 0x20 + mask
1002c654c bic  x8, x9, x8          ; (0x20 + mask) & ~mask = alignUp(0x20, mask+1)
1002c6554 add  x3, x20, x8         ; 闭包上下文箱的载荷起点 = 箱首 + alignUp(0x20, align)
```

同一序列在 `0x1002c64c4`（get 闭包）里出现同形 4 条（`1002c64e4..1002c64f0` + `1002c64f8 add x2, x20, x8`）⇒ 这是 Swift 闭包上下文箱的**通用头长算法**：`箱头 = alignUp(0x20, 对齐掩码+1)`（0x20 = metadata 8 + refcount 8 + 2 个保留字）。对 `align = 8` 得 0x20，与 §1-6 的 `swift_allocObject(0x100b2b2f8, x25+0x10, 7)` 一致（`x25 = 0x20` 那一路）。

---

## 六、U-294-6 闭合：`0x1002ad9f8` 的 x1/x2 是**死参**（函数体内从不读取），真实形参是 x0/x3/x4 + x20

### 6-1 结论表

`0x1002ad9f8`（fn `0x1002ad9f8..0x1002ada84`，size 0x8c）实参：

| 寄存器 | 语义（本轮实证） | 证据指令 |
|---|---|---|
| x0 | **&新 String**（16 B，读写两字） | `1002ada14 ldp x21, x22, [x0]` |
| x1 | **死参**（全函数无一次读） | 全函数 0x8c 字节只出现在函数体内指令操作数里 0 次（见 §6-3 复算） |
| x2 | **死参**（同上） | 同上 |
| x3 | **外层结构体 self**（`BookTextSearchView` 值指针） | `1002ada24 add x8, x20, x8`（`x20 = x3`）+ `1002ada1c bl 0x1002acb1c`（BookTextSearchView 元数据） |
| x4 | **闭包 fn**（`() -> Void`/setter 半边） | `1002ada0c mov x19, x4` → `1002ada64 blr x19` |
| x20（进入时被覆盖） | 用 State getter 的**结果**构造：`BookSearchInputDraft` 对象 | `1002ada50 ldr x20, [sp, #0x8]` |

### 6-2 全函数逐段语义

```text
1002ada14 ldp  x21, x22, [x0]          ; x21:x22 = 新 String（x0 = &String）
1002ada1c bl   0x1002acb1c             ; BookTextSearchView 元数据
1002ada20 ldrsw x8, [x0, #0x38]        ; ★ 字段偏移槽 index 10（0x38 = 0x10 + 4*10）= _inputDraft
1002ada24 add  x8, x20, x8             ; &self->_inputDraft
1002ada28 ldp  x9, x8, [x8]            ; 读 State<BookSearchInputDraft> 的两字
1002ada2c stp  x9, x8, [sp, #0x10]
1002ada40 bl   0x1000260c8             ; (0x100b787c0, 0x100987bf0) → State<BookSearchInputDraft> 元数据
                                       ;   （0x100987bf0 = (offset32 0x000a1cd2, len 0x0c) → 串 0x100a298c2）
1002ada44 add  x8, sp, #0x8            ; x8 = 结果缓冲
1002ada48 add  x20, sp, #0x10          ; x20 = &self（State 副本）      ← §三 的约定
1002ada4c bl   0x1009740e4             ; State.wrappedValue.getter → 对象指针写到 [sp+8]
1002ada50 ldr  x20, [sp, #0x8]         ; ★ x20 = BookSearchInputDraft 对象（下一跳的 self）
1002ada58 bl   0x100976d18             ; swift_bridgeObjectRetain(新 String)
1002ada5c mov  x0, x21 / mov x1, x22   ; 实参 = 新 String
1002ada64 blr  x19                     ; ★ 调 0x10029ee74(newValue: String, self: x20 = 对象)
1002ada68 mov  x0, x20 / bl 0x100977030 ; swift_release(对象)   ← 结果必是类实例，坐实 State<类>
```

⇒ 语义：**「把 `_inputDraft.wrappedValue.query` 改成新值」**（`0x10029ee74` 就是 `BookSearchInputDraft.query.set`，见 §一）。

### 6-3 x1/x2 的「死」到什么程度（复算）

```bash
$ python3 /tmp/txtr/r303_deadargs.py 1002ad9f8 1002ada84 x1 x2
1002ada38  adrp     x1, 0x100987000       ← x1 在这里被「写」（不是读）
1002ada3c  add      x1, x1, #0xbf0        ← 接着写（x1 = typeref 参数）
1002ada60  mov      x1, x22               ← 又写（新 String 的字）
x1 作为操作数出现 3 次     x2 作为操作数出现 0 次
```

⇒ **入参的 x1 / x2 一次都没被读**：x2 全函数 0 次出现；x1 在第一次出现（`1002ada38`）就是被覆盖成 scratch。二者是闭包转接层（partial_apply/reabstraction 外层）留下的空槽，调用方 `0x1002c6520` 按同形签名填了 `ldp x1, x2, [x20, #0x10]`（外层闭包上下文头两字），被调方根本不看。⇒ 补证 25 §五 U-294-6 的「疑似类型元数据/见证占位参数」**更正**为「入参值从未被读，无类型/见证信息」。

---

## 七、V3 实参表（`0x1000c8334`）收尾：x2 = `TaskPriority?`（不是「闭包上下文副本」），x3 = async 函数指针

### 7-1 完整实参表（本轮定稿）

`0x1000c8334`（fn `0x1000c8334..0x1000c85d0`，size 0x29c）= 内联的 `swift_task_create_common`：

| 寄存器 | 语义 | 证据 |
|---|---|---|
| x0:x1 | **`name: String`**（任务名） | `1000c8474 cbz x21,…` → `1000c8478 mov x0,x25 / mov x1,x21 / bl 0x100974b34`（`String.utf8CString`）→ `1000c8488 add x28, x0, #0x20`（C 串起点）→ `1000c852c stur x28, [x29, #-0x98]`（塞进 task 结构） |
| x2 | **`&TaskPriority?`**（优先级，可为 nil） | 见 §7-2 |
| x3 | **async 函数指针记录**（`__TEXT,__const` 里 2×i32：`rel→函数`、`期望上下文尺寸`） | 调用点 `1002b5f78 adrp x3,0x100987000 / add x3,x3,#0xc30`；记录 `0x100987c30` = `08 b2 93 ff` + `20 00 00 00` → 函数 `0x1002c2e38`（fn size 0xb0，序言 `orr x29,x29,#0x1000000000000000` = async 标记），尺寸 0x20 |
| x4 | **操作闭包上下文对象**（引用计数）；**`ctx+0x10` = `(any Actor)?` 隔离对** | `1000c83e8 bl 0x100977048`（retain x4）；`1000c8438 ldp x27, x26, [x19, #0x10]` + `swift_unknownObjectRetain` → `Actor.unownedExecutor`（`1000c8460`） |
| 返回 x0 | task 句柄（`swift_task_create` 的返回值，`1000c8550`/`1000c85ac`） | `1000c8588 mov x0, x20` → 返回 |

### 7-2 x2 的类型是 `Optional<TaskPriority>`（更正补证 25 §3-2）

```text
1000c8368 adrp x24,0x100b6e000 / add x24,x24,#0x2f0   ; x24 = 0x100b6e2f0
1000c8370 adrp x26,0x10097b000 / add x26,x26,#0x470   ; x26 = 0x10097b470
1000c8380 bl   0x1000260c8                            ; → 元数据
r251_typeref.py 10097b470 → 0x1009eae36 len=5  "ScPSg"  = Optional<TaskPriority>
   （ScP = TaskPriority：nm 里 _$sScP7utilityScPvgZ / _$sScPMa / _$sScP13userInitiatedScPvgZ）
1000c8384 ldur x8,[x0,#-0x8]                          ; VWT
1000c8388 ldr  x9,[x8,#0x40]                          ; VWT+0x40 = Size → 算栈缓冲
1000c83ac mov  x0, x22                                ; ★ x22 = 入参 x2 = 源
1000c83b0 mov  x1, x20                                ; 目的 = 栈缓冲
1000c83bc bl   0x100029c5c                            ; initializeWithCopy(src, dst, cache, accessor)
1000c83d0 ldr  x8, [x27, #0x30]                       ; VWT+0x30 = getEnumTagSinglePayload
1000c83d4 mov  x0, x20 / mov w1, #1 / mov x2, x24     ; 判 Optional 是否 nil（1 = 空）
1000c83e0 blr  x8
1000c83f0 cmp  w26, #1
1000c83f4 b.ne 0x1000c8418
   ├─ tag == 1（nil）: 1000c840c bl 0x100029a38（销毁副本）→ w24 = 0x1c00
   └─ tag != 1（有值）: 1000c8418 bl 0x100975080（TaskPriority.rawValue.getter，self 在 x20）
                       1000c8434 bfxil x24, x26, #0, #8  → flags = 0x1c00 | 优先级
```

- `0x100975080` = `$sScP8rawValues5UInt8Vvg`（分解：`ScP` + `8rawValue` + `s`（Swift 模块）+ `5UInt8V` + `g`）= **`TaskPriority.rawValue.getter`**，它读的是 **x20**（此时 x20 = 栈上副本地址）——又一次印证 §三 的「self 在 x20」。
- `1000c8434 bfxil x24, x26, #0, #8` → task flags = `0x1c00 | priority`。

### 7-3 收尾后与补证 25 §3-2 的差异

| 项 | 补证 25 写法 | 本轮 |
|---|---|---|
| x2 | 「任务闭包的上下文副本」 | **`&TaskPriority?`（优先级）** |
| x3 | 「与 x4 一起被存进 0x20 B 新对象」 | 正确定性 = **async 函数指针记录**（`0x100987c30` → `0x1002c2e38`），被存到新上下文 `+0x10`（`1000c84a4 stp x23, x19, [x0, #0x10]`） |
| x4 | 「闭包上下文，+0x10 = (any Actor)? 隔离」 | 一致（不变） |
| x0:x1 | 「推断：任务名」 | **坐实**（`String.utf8CString` → task 名 C 串 → `1000c852c stur x28,[x29,#-0x98]`） |
| 「空隔离路径 destroy」 | — | 更正为「**priority == nil** 路径 destroy 副本（`1000c840c`）」；隔离为 nil 走 `1000c844c cbz x27 → 1000c84c8`（不销毁） |


---

## 八、更正（本轮 8 条）

### 更正 1（补证 25 §3-1 的「源码名不可得」）
`0x10029ee74` 的宿主类型与属性名**本次已定名**：`BookSearchInputDraft.query`（`@Observable` 类的 String 属性 setter）。mangled 符号确实没有，但 keypath pattern 里有 root 类型 + 偏移（§一）。所以「无 mangled 符号 ⇒ 源码名不可恢复」这条推理**不成立**（keypath pattern 是第三条载体）。

### 更正 2（补证 25 §五 U-294-1 的「落在 __DATA,__bss，静态镜像里是零」）
`pattern +0x00` 的落点（本例 `0x100bbcb10`）**静态有内容**：`"tyAAMc\0_$s9SwiftData6SchemaC9Att…"`，是一片 conformance 符号文本区。已改列 U-303-1（语义无关，不动）。

### 更正 3（补证 23 §U5 的「`02`(间接上下文) + `ff 07`(关联一致性访问函数) 起头」）
`ff 07` **不属于**字段 #5 的 typeref 记录。记录在 `0x1009eaae9` 以 `0x00` 收尾（记录长 6 B：`02 53 ec 12 00 00`）；紧随的 `ff 07 <rel32> 00 00` 是另一类 8 字节记录（关联一致性访问函数引用，全 typeref 段 502 处，§2-4）。

### 更正 4（补证 25 §五 U-294-3 的「getter 侧 self 走哪个寄存器未定 / setter 是标准的 x0=&值、x1=元数据」）
- getter：**self 在 x20**，`x8` 是**间接结果缓冲**（结果从 `[x8]` 读回），`x0` = 元数据。1632（State getter）/395（Binding getter）/57（State.projectedValue）个调用点一致。
- setter：同样 **x20 = &self**，`x0` = &新值、`x1` = 元数据（`10002eeec` 现场）。
- 旁证：`TaskPriority.rawValue.getter`（`0x100975080`）在 `1000c8418` 也是读 x20（§7-2）。

### 更正 5（补证 25 §3-1 的 `_inputDraft` 类型与 `0x1002ad9f8` 语义）
- `BookTextSearchView._inputDraft` = **`State<BookSearchInputDraft>`**（typeref `0x100a298c2`），不是 `State<String>`。
- `0x1002ad9f8` 的回调实参确实是 String（`x0:x1` = 新值），但 State 取出来的是**对象指针**，且被 `swift_release`（`1002ada68`）——不是 `swift_bridgeObjectRelease`。
- 「闭包上下文实体」那句补上字节级依据：`VWT+0x50` 低字节 = 对齐掩码，`(mask + 0x20) & ~mask` = `alignUp(0x20, align)`（§5-1）。

### 更正 6（补证 25 §3-2 / V3 实参表）
- `x2` = **`&TaskPriority?`**（优先级），不是「任务闭包的上下文副本」；
- `x3` = **async 函数指针记录**（`0x100987c30` → fn `0x1002c2e38`，期望上下文尺寸 0x20），不是「另一份上下文」；
- 「空隔离路径 destroy 副本（`0x1000c84e4`）」→ 实际是 **priority == nil 路径**（`1000c840c`）destroy；隔离为 nil 走 `1000c844c cbz x27 → 1000c84c8`（不销毁）；
- `x0:x1` = 任务名由「推断」升为**坐实**（`String.utf8CString` → C 串 → task 结构 `[x29,#-0x98]`）。

### 更正 7（补证 25 §五 U-294-6）
`0x1002ad9f8` 的 `x1/x2` 不是「元数据/见证占位」：**入参值从未被读**（x2 全函数 0 次；x1 一出现就被 `adrp` 覆盖成 scratch）。属转接层空槽。

### 更正 8（补证 25 §五 U-294-4 的「key/value 次序只是推断」）
由寄存器流 + `Localizable.strings` 双语表双向坐实：`forKey:` = `override ?? 英文`、`value:` = 英文、`table:` = "Localizable"（§四）。补证 25 中「若要坐实，可查 Localizable.strings 是否以英文原文为 key」——**已查：是**。

---

## 九、未证实 / 待验证（本轮遗留）

- **U-303-1**：keypath pattern `+0x00` 落点的 `__DATA` 符号串区（样本 `0x100bbcb10` / `0x100bb2470` / `0x100bb28a8` / `0x100bb2898`）语义未定。**不是** keypath 的类型/属性载体（4 条样本 root/leaf 各异而落点也各异，且都在同一片 conformance 符号文本区）。
- **U-303-2**：`State`/`Binding` 访问器**被调方内部**（`libswiftSwiftUI`，在 dyld shared cache 里，本镜像无函数体）的寄存器用法**不可静态证**。本轮只在 **call-site 级**闭合（1632/395/57 站点一致 + VWT/元数据侧旁证）。要再进一步必须读 dyld shared cache。
- **U-303-3**：V6-U6 其余（`0x1002b1cd4`/`0x1002b1bb0` 源码名、`0x10020dd28` 名、`TextBlock` #3/#4 名）本轮未动。
- **U-303-4**：V6-U9 未动。
- **U-303-5**：`0x1002b5c40` 调用点里 `x2 = x23`（`1002b5f88`）的上游来源未逐条回核（只证到 x2 的类型是 `&TaskPriority?`）。
- **U-303-6**：`Binding<String>` 的 **get 半边**：`0x1002c64b8` → `0x1002c64c4` 是转接 thunk，末句 `br x3`（x3 = 入参 x0 = 真读取函数，由调用方传入），本轮未追到「谁把哪个函数塞进 x0」，故「get 半边读的是 `_inputDraft.wrappedValue.query`」仍是**推断**。
- **U-303-7**：`0x10029ef58 add x20, x20, x21`（`x21 = [0x100b77bb0]`，算出 `&self._$observationRegistrar`）之后 x20 在本函数内**再未被读**（死值）——是否由 `withMutation` 的调用约定读走（非标准寄存器）**待验证**。此点不影响 §一 的结论。

---

## 十、脚本清单（前缀 `r303_`，均在 `/tmp/txtr/`）

| 脚本 | 作用 | 关键输出 |
|---|---|---|
| `r303_kp.py <n>` | 扫 `bl 0x100976e98`（swift_getKeyPath）全部 868 处，回溯 12 条做常量传播取 x0，dump pattern 前 24 B | 868 处；pattern 全在 `__TEXT,__const` |
| `r303_kpdec.py <pat>…` | **keypath pattern 解码器**：`+0x08` root typeref、`+0x0c` leaf typeref、`+0x14` 组件头（`0x80000000\|偏移`）；rel 需先 `& ~1` | `100987bf8 → {BookSearchInputDraft} / SS / offset 0x10` |
| `r303_tr.py <rec>…` | **typeref 树解码器**（`01`=描述符 rel、`02`=GOT 符号 rel、`79 'y'` 泛型实参、`47 'G'` 收层、`00` 结束、ASCII 内联） | `1009eaae4 → <_$s10Foundation4UUIDVMn>` |
| `r303_obs.py` | 按 `_$observationRegistrar` 字段名串（4 处）反查 4 个 `@Observable` 类描述符与字段表 | 4 类：LibraryTXTSearchSession / AppLanguageStore / StoredBookModel / **BookSearchInputDraft** |
| `r303_state.py <stub>` | 列某 accessor stub 的前若干调用点（±5 条指令） | 用于 §三 现场 |
| `r303_state2.py <stub>…` | 统计每个调用点前 6 条是否设 `x8`/`x20`/`x0`/是否 `bl 0x1000260c8` | `0x1009740e4` 1632 处 x8=1 100% |
| `r303_state3.py <stub>` | 看调用点之后 1..3 条指令对结果的使用形态 | 结果从 `[x8]` 读回 |
| `r303_deadargs.py <lo> <hi> <reg>…` | 数区间内某寄存器作为操作数出现次数（判死参） | `0x1002ad9f8`: x2 = 0 次；x1 3 次（全是写） |

关键命令（可原样复跑）：

```bash
cd /tmp/txtr
python3 r303_kpdec.py 100987bf8 10097b918 10097c7a0 10097c5d8
python3 r303_tr.py 1009eaae4 100a298d0 100a78acc 1009ead2c 100a298c2 100a0cc06
python3 r303_obs.py
python3 r303_state2.py 0x1009740e4 0x1009740f0 0x1009741d4 0x1009740e4
python3 r303_deadargs.py 1002ad9f8 1002ada84 x1 x2
python3 r292_dump2.py 10019c980 10019ca80      # U-294-4 现场
python3 r292_dump2.py 1002ad9f8 1002ada90      # U-294-6 现场
python3 r292_dump2.py 1000c8334 1000c85d0      # V3 现场
python3 -c "import plistlib;print(plistlib.load(open('Payload/txt-reader.app/ja.lproj/Localizable.strings','rb'))['No matching content found'])"
```

---

## 十一、统计

- **闭合 4 条**：U-294-1（`\BookSearchInputDraft._query`）、U-294-2（`initialQueryID: Foundation.UUID`）、U-294-4（key/value/table 次序 + Localizable 双语表铁证）、U-294-6（x1/x2 死参）。
- **闭合（call-site 级，被调方不可静态证）1 条**：U-294-3（`x20 = self`、`x8 = 结果缓冲`）。
- **半闭合 1 条**：U-294-5（V2 负结果 + V6-U5 闭合 + alignUp 字节级实证；V6 其余/U9 未动）。
- **V3 实参表**：定稿并更正 3 处（x2/x3/销毁路径）。
- **更正 8 条**（§八），其中 7 条直接修 294/23 的结论，1 条（更正 2）修 294 的负结果。
- **新工具 2 个**（keypath pattern 解码器、typeref 树解码器）+ 1 个死参计数器。
- **新 ABI 事实**：SwiftUI/State 访问器 `x20 = self`、`x8 = 间接结果`；闭包上下文箱头 = `alignUp(0x20, align)`，align 掩码在 `VWT+0x50` 低字节；keypath pattern 记录布局（24 B）。
- **未证实 7 条**（§九）。
