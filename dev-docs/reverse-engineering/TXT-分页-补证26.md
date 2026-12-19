# TXT 分页 补证 26：294 遗留 U-294-1..6 逐条攻坚（键路径解码器 / State 访问器寄存器约定 / UUID 字段类型）+ V3 实参表收尾

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次**：第 303 轮。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`。
**脚本前缀**：`r303_`，全部在 `/tmp/txtr/`。

> 本文件为进行中草稿，逐节追加。

## 〇、进度看板

| 项 | 状态 | 备注 |
|---|---|---|
| U-294-1（V5 源码名 / `swift_getKeyPath(0x100987bf8)`） | **闭合** | pattern 解出 = `\BookSearchInputDraft._query`（偏移 0x10，String）⇒ `0x10029ee74` = `BookSearchInputDraft.query` 的 setter 闭包。§一 |
| U-294-2（`0x1009eaae4` initialQueryID 类型串 / V6-U5） | **闭合** | `02 rel→0x100b19738` = `_$s10Foundation4UUIDVMn` ⇒ `initialQueryID: Foundation.UUID`。§二 |
| U-294-3（State getter 寄存器约定异常） | **闭合（call-site 级）** | 约定 = `x20 = &self`、`x0 = 元数据`、`x8 = 结果缓冲`；1632+395+57 个调用点一致。§三 |
| U-294-4（`0x10019c810` key/value 次序） | 进行中 | |
| U-294-5（V2 / V6） | 进行中 | V2 已负结果（无符号载体） |
| U-294-6（`0x1002ad9f8` x1/x2 用途） | 进行中 | |
| V3 实参表遗留 | 进行中 | |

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

⇒ **`0x10029ee74` = `BookSearchInputDraft.query`（String）的 setter 闭包**（`@Observable` 宏展开后的 `set` 分支），其宿主类型名/属性名至此定名。补证 25 §3-1 的「源码名不可得」**更正**为可得（见 §七）。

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

补证 25 §五 U-294-1 记「落在 `__DATA,__bss`，静态镜像里是零」——**该观察不成立**：本轮实测该地址静态镜像里有内容（一串 conformance 符号文本，见 §七 更正 2）。它的语义与 keypath 目标无关（4 条样本里这 4 个地址各不相同且都在同一片符号串区），**本轮不动**（记为 U-303-1）。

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
   →0x100b1c068        →0x100b19739?? 实际 = 0x100a0cc0d + 0x10cb2b = 0x100b19738（同一个 UUID 槽）
   = State<...>            = Foundation.UUID 槽            Sg=Optional  G=收层
```

解码：`State<UUID?>`（`r303_tr.py 100a0cc06` → 待并入 §八 脚本清单）。与 `initialQueryID` 是一对：输入 ID + 「已应用的 ID」状态 ⇒ `UUID` 语义自洽。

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
             10002b4b0 bl   0x100026200     ; swift_getAssociatedConformanceWitness 家族
```

⇒ 8 字节记录 = `[u16 0x07FF][rel32 → 访问函数][u16 0]`，落点是一个「惰性取关联见证表 + 存全局槽」的函数（`0x10002b4c0` / `0x10002b504` / `0x10002b548` 是同族，各带 `swift_getWitnessTable` + `stlr`）。这与字段 #5 是 `UUID`（要求 `Hashable`）完全对得上。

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

⇒ 补证 25 §五 U-294-3 提到「setter 是标准的 `x0 = &值`、`x1 = 元数据`」——`x0/x1` 部分对，但**漏了 `x20 = &self`**（§七 更正 4）。

### 3-4 可证边界（为什么只能到「call-site 级」）

- 三个 stub 的目标都在 **dyld shared cache 的 libswiftSwiftUI** 里（stubmap 只有符号名，镜像里没有函数体）⇒ 被调方**内部**怎么用寄存器不能从本镜像读到。
- 但 **call-site 一致率** 极高（`0x1009740e4` 1632 处全设 x8；`0x1009741d4` 395 处全设 x8；`0x1009740fc` 57 处全设 x8），且与 LLVM Swift calling convention 在 arm64 上的保留寄存器 `x20 = self / x21 = error / x22 = async context` 吻合 ⇒ 判为**事实（call-site 级）**，被调方内部实现标「不可静态证（需 dyld shared cache）」。

---

## 四、U-294-4（`0x10019c810` key/value 次序）

进行中。

## 五、U-294-5 / 六、U-294-6 / 七、V3 实参表遗留

进行中。
