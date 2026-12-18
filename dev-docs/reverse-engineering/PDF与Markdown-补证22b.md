# PDF 与 Markdown 补证 22b：`0x10018b590` 归属定名 与 `#48 _pdfLocationProvider` 类型解码（第 213 轮）

> 轮次：213（任务书里的「补证 22b」，与 `PDF与Markdown-补证22.md`（70 字段偏移重算）并行，互不覆盖）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 `0x100000000`，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信，30460 条）、`/tmp/txtr/r171_fixups.pkl` / `r172_symref.py`（GOT chained-fixup 槽解码）、`r172_demangler.cpp`（Swift 官方 demangler 源码，只用它的语法规则）、`r197_lib.py` / `r197_dump2.py`。
> 本轮新脚本：`/tmp/txtr/r213_idx.py`（full.asm 单趟 adrp+add 折叠索引 → `/tmp/txtr/r213_idx.pkl`，全量扫描 6 分 12 秒）。
> 上游：`PDF与Markdown-补证21.md`（§5 未证实 1 / 6、§2.6、§4.1）、`PDF与Markdown-补证22.md`（#48 行：偏移 0x718、宽 24）、`任务书-下一会话续跑.md`「关键 ABI / 解码规则」。

## 0. 结论速览

1. **【定案 · 关闭 补证21 §5 未证实 1】`0x10018b590` = `txt_reader.AppLanguageStore` 的属性 `preferredLanguages`（存储属性 `_preferredLanguages: [String]`，字段偏移 `self+0x18`）的 getter（`@Observable` 宏生成的观察访问器）。**
   - 类型身份：类描述符 `0x1009d8bd4`（flags `0x80010050`，kind 低 5 位 = `0x10` = **Class**），name rel → `0x10097fc30` = `"AppLanguageStore"`，parent → `0x1009d7264` = 模块 `"txt_reader"`（kind 0）；accessFunction rel → **`0x10018baf4`**（该类的元数据访问器，§2.2）。⇒ mangled 类名 `_$s10txt_reader16AppLanguageStoreC`。
   - 它调 `0x100026200(cache=0x100b7f1a0, MA=0x10018baf4, conformance=0x10097fd88)`：`0x10097fd88` 是**协议一致性描述符**，Protocol → GOT 槽 `0x100b25c78` = bind `_$s11Observation10ObservableMp`（Observation.Observable），Type → `0x1009d8bd4`（AppLanguageStore）。⇒ `AppLanguageStore : Observation.Observable`。
   - 同类 3 个字段（FieldDescriptor `0x100aa4a84`，numFields=3）：`_selection: AppLanguage`@`+0x10`（1 B）、**`_preferredLanguages: [String]`@`+0x18`**（8 B）、`_$observationRegistrar: ObservationRegistrar`@`+0x20`。
   - getter 本体 `0x10018b590`: `ldr x0,[x19,#0x18]` + `bl 0x100976d18`（bridgeObjectRetain）；同字段 setter `0x10018b6d0`: `ldr x21,[x20,#0x18]` → `bl 0x10018a044`（**数组相等**，`ldr x19,[x0,#0x10]` 取 count、步长 `0x10` = String 元素）→ `str x19,[x20,#0x18]` → `b 0x100976d00`（bridgeObjectRelease）。⇒ 类型 `[String]` 与 8 B 宽自洽。
   - Swift 级还原：`@Observable final class AppLanguageStore { var selection: AppLanguage; var preferredLanguages: [String]; let _$observationRegistrar: ObservationRegistrar }`；`0x10018b590` 即 `preferredLanguages` 的 `get`。
2. **【定案 · 关闭 补证21 §5 未证实 6】#48 `_pdfLocationProvider` 的类型 = `SwiftUI.State<Optional<() -> EbookLocation?>>`**（Swift 级写法 `@State var pdfLocationProvider: (() -> EbookLocation?)?`），字段宽 **24 B**，与 补证22 #48 行（偏移 0x718、宽 24、`0x1000acec0` niche 守卫 + release@+8/@+0x10）完全自洽。
   - 记录 `0x1009eb2b0`（18 B）：`02 b7 0d 13 00 | 79 | 02 e1 cd 12 00 | 53 67 | 79 | 63 | 53 67 | 47`
     = `02 <SwiftUI.State.Mn>` `y` `02 <EbookLocation 描述符>` `Sg` `y` `c` `Sg` `G`。
   - 句法（Swift 官方 demangler 源码 `r172_demangler.cpp`）：`y`=EmptyList（`()` 空元组，行 1205）、`Sg`=Optional（行 1317–1325，弹栈顶类型包成 `Optional<T>`）、`c`=FunctionType（行 1174 / `popFunctionType` 行 1775：**先弹 ArgumentTuple 再弹 ReturnType**，即「先写返回值、后写参数」的 mangled 顺序）。
   - 与 补证21 已知实例交叉校验（PagedEPUBView 描述符 `0x1009d8290` 的字段类型记录 0x100aa3c54 起）：`onNavigate`=`y <URL> c`=`(URL)->()`；`onError`=`y SS c`=`(String)->()`；`onLoading`=`yycSg`=`(() -> ())?`；`onSearchReturnPage`=`y <Position> c Sg`=`((Position)->())?`。⇒ 规律成立。
   - 尺寸自洽：`() -> EbookLocation?` 闭包 = 16 B（fn 指针 + 上下文）；`Optional<闭包>` 用富余位（niche）**不放大** ⇒ size(T)=16；`State<T> = alignUp(16,8)+8 = 24` ✓（补证22 #48 实测 24 B / 跨度 0x18）。

## 1. 方法（可复算）

1. `r213_idx.py` 单趟扫 `full.asm`：维护 `adrp` 页基址寄存器表，`add xM,xN,#imm` 折叠为真地址；`ldr xM,[xN,#off]` 只收 `0x100b00000..0x100c00000`（数据段）的折叠。输出 `{target: [指令地址…]}`，供本节所有「谁引用 X」查询用（单次 6 分钟，之后查表 0.1 秒）。
2. GOT/符号引用解码：`r172_symref.slot_decode(槽地址)`（chained fixup：高位置 1 → bind 到 imports 表名；否则 rebase）。typeref 符号引用的相对偏移基准 = **该 rel32 字段自身地址**（`target = 字段地址 + rel32`），本轮两例复核一致。
3. 描述符/字段描述符按任务书「关键 ABI」：`flags(u32) / parent rel / name rel / accessFunction rel / fields rel / …`；FieldDescriptor 头 `mangled rel / super rel / kind u16 / recSize u16 / numFields u32`，记录自 `fd+0x10` 起每条 12 B = `flags(u32) type rel(4) name rel(4)`，`type@=(rec+4)+rel`、`name@=(rec+8)+rel`。
4. 类型记录句法对照 `r172_demangler.cpp`（Swift 官方 demangler）逐字符核对，不自造规则。

## 2. 主攻一：`0x10018b590` 属哪个类 / 哪个属性

### 2.1 `0x100026200` 的真实身份（更正 补证21 的口述）

```
100026200  stp  x20,x19,[sp,#-0x20]!
100026204  stp  x29,x30,[sp,#0x10]
100026208  add  x29,sp,#0x10
10002620c  mov  x19,x0              ; x0 = 缓存槽地址（调用方给 0x100b7f1a0）
100026210  ldr  x0,[x0]             ; 槽里已有值？
100026214  cbnz x0,0x100026234      ; 命中即返回
100026218  mov  x20,x2              ; x2 = 协议一致性描述符（调用方给 0x10097fd88）
10002621c  mov  w0,#0xff            ; MetadataRequest 完成标志
100026220  blr  x1                  ; x1 = 元数据访问器（调用方给 0x10018baf4）
100026224  mov  x1,x0               ; x1 = type metadata
100026228  mov  x0,x20              ; x0 = conformance descriptor
10002622c  bl   0x100976f64         ; import swift_getWitnessTable
100026230  stlr x0,[x19]            ; 写回缓存槽
100026234  ldp  x29,x30,[sp,#0x10]
100026238  ldp  x20,x19,[sp],#0x20
```

⇒ `0x100026200` = **惰性见证表取用器** `(cacheSlot, metadataAccessor, conformanceDescriptor) -> WitnessTable`。
**更正 补证21 §0 第 3 条**「`0x100026200` = 泛型/bind 元数据（三实参：缓存槽/访问器/上下文描述符）」：三实参应为「缓存槽 / 元数据访问器 / **协议一致性描述符**」，返回的是**见证表**而非元数据。
**更正 补证21 §5.4**：`0x100026200` 符号角色已定（见上），`0x100976f64` 是 import `swift_getWitnessTable`。

### 2.2 `0x10018baf4`（x1） = `AppLanguageStore` 的元数据访问器

```
10018baf4  mov  x8,x0
10018baf8  adrp x9,0x100b72000
10018bafc  ldr  x0,[x9,#0xaa8]      ; 0x100b72aa8 = 缓存/就绪判断
10018bb00  cbz  x0,0x10018bb0c
10018bb04  mov  x1,#0x0
10018bb0c  stp  x29,x30,[sp,#-0x10]!
10018bb10  mov  x29,sp
10018bb14  adrp x1,0x1009d8000
10018bb18  add  x1,x1,#0xbd4        ; x1 = 0x1009d8bd4 ← 类型描述符
10018bb1c  mov  x0,x8               ; x0 = 传入的 MetadataRequest
10018bb20  bl   0x100976eec         ; import swift_getSingletonMetadata(request, descriptor)
10018bb24  ldp  x29,x30,[sp],#0x10
```
（函数体 0x38 B，`r176` 边界 0x10018baf4..0x10018bb2c）
`swift_getSingletonMetadata` 是**非泛型类型**元数据访问器的标准形态 ⇒ `AppLanguageStore` 非泛型。`0x1009d8bd4` 即其类描述符。`r213_idx` 查询：`0x1009d8bd4` 全镜像只有 **1** 个 adrp+add 引用，就是 `0x10018bb18`（即这条 MA 本身）。

### 2.3 类描述符 `0x1009d8bd4` 逐字

```
1009d8bd4: 50 00 01 80 8c e6 ff ff 54 70 fa ff 14 2f 7b ff
           ↑flags      ↑parent rel  ↑name rel   ↑accessFn rel
1009d8be4: a0 be 0c 00            ; +0x10 fields rel = 0xcbea0
```
| 字段 | 值 | 解 |
|---|---|---|
| `+0x00` flags | `0x80010050` | 低 5 位 `0x10 = 16` ⇒ **Class**（补证书：16=Class / 17=Struct / 18=Enum） |
| `+0x04` parent rel | `0xffffe68c` | `0x1009d8bd8 - 0x1974 = 0x1009d7264` ⇒ 模块描述符，flags `0`（kind 0=Module），name rel → `0x1009792d2` = `"txt_reader"` |
| `+0x08` name rel | `0xfffa7054` | `0x1009d8bdc - 0x58fac = 0x10097fc30` = `"AppLanguageStore"`（16 字符） |
| `+0x0c` accessFunction rel | `0xff7b2f14` | `0x1009d8be0 - 0x84d0ec = 0x10018baf4`（§2.2 的 MA，闭环 ✓） |
| `+0x10` fields rel | `0x000cbea0` | `0x1009d8be4 + 0xcbea0 = 0x100aa4a84` = FieldDescriptor |

⇒ mangled 类名（按 Swift 5 mangling 规则拼）：**`_$s10txt_reader16AppLanguageStoreC`**。

### 2.4 FieldDescriptor `0x100aa4a84`：3 个字段，类型全解

```
100aa4a84: 68 42 fe ff | 00 00 00 00 | 01 00 | 0c 00 | 03 00 00 00
           mangled rel   super rel    kind=1  recSize=12  numFields=3
```
| # | 记录地址 | flags | type 记录地址与字节原文 | 解出的类型 | 字段名（name rel → 串） |
|---|---|---|---|---|---|
| 0 | `0x100aa4a94` | 2 | `0x100a0a48e`: `02 91 db 10 00` → rel32 目标 `0x100a0a48f + 0x10db91 = 0x100b18020`，槽内容 rebase → **`0x1009d8c1c`**（flags `0x52`，kind `0x12`=18 Enum，name → `"AppLanguage"`） | `AppLanguage` | `_selection` |
| 1 | `0x100aa4aa0` | 2 | `0x100a5d1f4`: ASCII **`53 61 79 53 53 47`** = `"SaySSG"`（内联 mangled 名） | **`Array<String>` = `[String]`**（`Sa`=Array，`y…G` 实参表，`SS`=String） | **`_preferredLanguages`** |
| 2 | `0x100aa4aac` | 0 | `0x100a0c976`: `02 69 15 11 00` → `0x100a0c977 + 0x111569 = 0x100b1dee0`，bind `_$s11Observation0A9RegistrarVMn` | `Observation.ObservationRegistrar` | `_$observationRegistrar` |

字段顺序与尺寸排布（类对象头 0x10：metadata 8 + refcount 8）：`_selection` 1 B@`0x10` → `_preferredLanguages` 8 B@**`0x18`** → `_$observationRegistrar` 8 B@`0x20`。⇒ **`self+0x18` 就是 `_preferredLanguages`**。

### 2.5 协议一致性描述符 `0x10097fd88`（= 0x100026200 的 x2）

```
10097fd88: f1 5e 1a 00 | 48 8e 05 00 | 00 00 00 00 | 00 00 02 00
```
| 偏移 | 值 | 解 |
|---|---|---|
| `+0x00` Protocol rel（低位置 1 = 间接） | `0x001a5ef1` | 掩掉低位：`0x10097fd88 + 0x1a5ef0 = 0x100b25c78` = GOT 槽 → **bind `_$s11Observation10ObservableMp`**（协议 `Observation.Observable`） |
| `+0x04` Type rel | `0x00058e48` | `0x10097fd8c + 0x58e48 = 0x1009d8bd4` = **AppLanguageStore** ✓ |

⇒ 这是一条「`AppLanguageStore : Observation.Observable`」的一致性记录；见证表缓存槽 `0x100b7f1a0`（`r213_idx`：全镜像 26 处引用，其中 `0x10018b130..0x10018b8c0` 这 8 个就是 AppLanguageStore 自己的观察访问器）。
**更正 补证21 §2.6 / §5.1**：`0x10097fd88` 不是「rel32+len holder 解出乱码」，而是**协议一致性描述符**；`0x10097fdd0` 也不是无法解读的自描述字段，而是 **KeyPath 模式（`\AppLanguageStore.preferredLanguages`）**，被 `0x10018b5a8` 等 6 处 `adrp+add` 引用（`0x10018b5ac`、`0x10018b638`、`0x10018b724`、`0x10018b944`、`0x10019c8cc`、`0x10019cd7c`）。

### 2.6 AppLanguageStore 的 8 个观察访问器（全部实读，`r176` 边界内）

| 函数 | 关键指令原文 | 判读 |
|---|---|---|
| `0x10018b130`（0x84 B） | `10018b19c  ldrb w0,[x19,#0x10]`；KeyPath 模式 `0x10097fda8`（`10018b14c add x0,x0,#0xda8`） | `selection` 的 getter（取 `_selection: AppLanguage`，1 B） |
| `0x10018b1b4`（0x8c B） | `10018b1cc  ldr x22,[x0]` / `10018b224 ldrb w8,[x22,#0x10]` / `10018b228 strb w8,[x19]`；同一 KeyPath 0x10097fda8 | `selection` 的 KeyPath 读 thunk（`(UnsafePointer<Self>) -> AppLanguage`） |
| `0x10018b264`（0x21c B） | `10018b284 ldrb w0,[x19,#0x10]` → `bl 0x10018a4b0`（**AppLanguage 的 rawValue：跳表 switch，返回 String**，`10018a4d4 ldrb w11,[x9,x8]` / `br x10`）；`10018b38c strb w20,[x19,#0x10]`；`bl 0x100972b3c`（withMutation，闭包 `0x10019cb94`） | `selection` 的 setter（含旧值 rawValue 相关处理） |
| `0x10018b480`（0x110 B） | `10018b49c strb w1,[x0,#0x10]`；`bl 0x100972b3c`（闭包 `0x10019cb5c`） | `selection` 的 setter 另一条目（直接落字段版） |
| **`0x10018b590`（0x88 B）** | `10018b5fc ldr x0,[x19,#0x18]` / `10018b600 bl 0x100976d18`；KeyPath 模式 `0x10097fdd0`（`10018b5a8 add x0,x0,#0xdd0`） | **`preferredLanguages` 的 getter**（swiftself=x20，返回 `[String]`，做 bridgeObjectRetain） |
| `0x10018b618`（0x90 B） | `10018b630 ldr x22,[x0]` / `10018b688 ldr x0,[x22,#0x18]` / `10018b68c str x0,[x19]` / `10018b690 bl 0x100976d18`；KeyPath 模式 0x10097fdd0 | `preferredLanguages` 的 KeyPath 读 thunk |
| `0x10018b6d0`（0x108 B） | `10018b6ec ldr x21,[x20,#0x18]` → `bl 0x10018a044`（**Array 相等**：`10018a054 ldr x19,[x0,#0x10]`/`cmp x19,x8`，逐元素步长 `0x10`=String）→ `10018b700 str x19,[x20,#0x18]` → `10018b71c b 0x100976d00`（bridgeObjectRelease 旧值） | `preferredLanguages` 的 setter（等值短路 + 写入 + 释放旧值） |
| `0x10018b8c0`（0x1d8 B） | `10018b93c ldrb w22,[x21,#0x10]` 与 `10018b970 ldr x20,[x21,#0x18]` 同时读两个字段；先走 KeyPath 0x10097fda8 再走 0x10097fdd0；`bl 0x10018aafc` / `bl 0x10019b6bc` | 同时观察两个字段的方法（读 `selection` + `preferredLanguages` 后做换算，本轮不展开） |

另有两处引用同一 KeyPath 模式的函数 `0x10019c810`（0x2f8 B，出现 `mov x27,#0x687a; movk #0x482d…`=`"zh-Hans"` 字面量）与 `0x10019cc70`（0x20c B，走 `0x1000260c8` 惰性元数据）——同属 AppLanguageStore 的其它成员，**本轮未展开（未证实）**。

### 2.7 主攻一小结（可直接实现）

- 类：`txt_reader.AppLanguageStore`（Swift class，非泛型，`@Observable` 宏展开，遵守 `Observation.Observable`）。
- 属性：`var preferredLanguages: [String]`（存储 `_preferredLanguages`，偏移 `+0x18`）；兄弟属性 `var selection: AppLanguage`（`+0x10`，1 B，rawValue 为字符串，见 `0x10018a4b0` 的跳表常量：`0x10018a4e0` 分支 `mov x0,#0x687a; movk #0x482d; movk #0x6e61` = `"zh-Hans"`，主体分支 `mov x0,#0x7973; movk #0x7473; movk #0x6d65` = `"system"`）、`let _$observationRegistrar: ObservationRegistrar`（`+0x20`）。
- `0x10018b590` = `preferredLanguages` 的 getter。按 mangling 规则其符号应为 `_$s10txt_reader16AppLanguageStoreC18preferredLanguagesSaySSGvg`（**推断**：镜像内无符号名可读，`LC_SYMTAB` 已被 strip，只有描述符可读；见 §4 未证实 1）。

## 3. 主攻二：#48 `_pdfLocationProvider` 的类型（`0x1009eb2b0` 记录 `Sg y c Sg G`）

### 3.1 字段记录定位（复核 补证21 的 FieldDescriptor 布局）

EbookReaderView FieldDescriptor `0x100aa3018`（头 16 B：`ea 81 f4 ff | 00 00 00 00 | 00 00 | 0c 00 | 46 00 00 00` = kind 0 / recSize 12 / numFields 0x46=70），记录数组自 `0x100aa3028` 起：

```
#48 rec = 0x100aa3268: flags=2 | type rel = 0x0012cda8? → 0x1009eb2b0 | name rel → "_pdfLocationProvider"
```
实测：`rec = 0x100aa3268`，`type@ = (0x100aa3268+4) + s32 = 0x1009eb2b0`，`name@ = 0x100aa3270…` 解出串 `_pdfLocationProvider`（与 补证22 表 #48 行一致）。

### 3.2 记录 `0x1009eb2b0` 逐字节（18 B）

```
1009eb2b0: 02 b7 0d 13 00   ; 符号引用 ①：0x1009eb2b1 + 0x130db7 = 0x100b1c068 → bind _$s7SwiftUI5StateVMn  = SwiftUI.State
1009eb2b5: 79               ; 'y' 泛型实参表开始
1009eb2b6: 02 e1 cd 12 00   ; 符号引用 ②：0x1009eb2b7 + 0x12cde1 = 0x100b18098 → rebase 0x1009d737c = struct EbookLocation
1009eb2bb: 53 67            ; 'S' 'g' = Optional（弹栈顶 EbookLocation → EbookLocation?）
1009eb2bd: 79               ; 'y' = EmptyList（空元组 ()）
1009eb2be: 63               ; 'c' = FunctionType（弹参后弹返回）
1009eb2bf: 53 67            ; 'S' 'g' = Optional（弹栈顶函数类型 → (…)?）
1009eb2c1: 47               ; 'G' 泛型实参表结束
```
（记录尾部 `0x1009eb2c2..c3` 为 2 B 零填充；下一条记录自 `0x1009eb2c4` 起 `02 a3 0d 13 00 79 … 47`，属别的字段。）

符号引用 ② 目标复核：`slot_decode(0x100b18098) = ('rebase', 0x1009d737c)`；描述符 `0x1009d737c`：flags `0x51`（kind `0x11`=17 = **Struct**）、parent → `0x1009d7264`（模块 `txt_reader`）、name rel → `0x100979365` = `"EbookLocation"`、fields rel → `0x1009d738c + 0xcaba4 = 0x100aa1f30`（FieldDescriptor，numFields=5，fieldOffsetVectorOffset=2；与 补证21 §0.3 的 `{Int, Double, Double?, String?, CGPoint?}` 5 字段一致）。`EbookLocation` 的尺寸由 补证21 实测：`size(EbookLocation) = 72`（#46 `State<EbookLocation?>` newValue 72 B = 该尺寸，Optional 不放大）。

### 3.3 句法规则与交叉校验（用 Swift 官方 demangler 源码定序）

`r172_demangler.cpp`（Swift 官方 `Demangler.cpp`）：
- `case 'y': return createNode(Node::Kind::EmptyList);`（行 1205）→ `()`。
- `case 'S': demangleStandardSubstitution()` 的 `case 'g'`（行 1317–1325）：**弹栈顶一个 Type，包成 `BoundGenericEnum(Optional, TypeList{它})`** ⇒ 后缀式 `Sg` = 给「前一个类型」套 `Optional`。
- `case 'c': return popFunctionType(Node::Kind::FunctionType);`（行 1174 / 定义行 1775），内部注释「components need to be popped in the reverse of the order they're mangled」，实际弹栈顺序：**先 `popFunctionParams(ArgumentTuple)`，再 `popFunctionParams(ReturnType)`**（行 1819–1826）⇒ 书写顺序 = **先返回类型、后参数元组**。

半字节扫描（PagedEPUBView 描述符 `0x1009d8290`，fields `0x100aa3c54`，20 字段）交叉验证（字段名来自 192 轮报告）：

| 字段 | 记录前缀字节 | 解出 | 报告已知签名 |
|---|---|---|---|
| `onReady`(#8) | `79 79 63` | `yyc` = `() -> ()` | `() -> ()` ✓ |
| `onNavigate`(#12) | `79 02 fe e6 12 00 63` | `y <URL> c` = `(URL) -> ()` | `(URL) -> ()` ✓ |
| `onError`(#13) | `79 53 53 63` | `y SS c` = `(String) -> ()` | `(String) -> ()` ✓ |
| `onMove`(#9) | `79 02 f6 d2 12 00 63` | `y <EbookLocation> c` = `(EbookLocation) -> ()` | `(EbookLocation) -> ()` ✓ |
| `onLoading`(#16) | `79 79 63 53 67` | `yycSg` = `(() -> ())?` | `Optional<() -> ()>` ✓ |
| `onSearchReturnPage`(#19) | `79 02 7c fd 10 00 63 53 67` | `y <Position> c Sg` = `((Position) -> ())?` | `Optional<(Position)->()>` ✓ |

⇒ 「`y <T> c` = `(T) -> ()`；`y c` = `() -> ()`；尾部 `Sg` 套在函数类型上」这套读法经 6 条独立样本验证。

### 3.4 #48 代入

`02 <State> y 02 <EbookLocation> Sg y c Sg G`：
1. ① = `SwiftUI.State`（泛型 nominal）；
2. `y` 开实参表；② = `EbookLocation`；`Sg` → **`EbookLocation?`**（这是**返回类型**，因 demangler 先弹参数后弹返回 ⇒ 书写在前者为返回）；
3. `y` = EmptyList ⇒ 参数元组 = **空 `()`**；
4. `c` → 函数类型 **`() -> EbookLocation?`**；
5. `Sg` → **`Optional<() -> EbookLocation?>`**；
6. `G` 收实参表 ⇒ 整个类型 **`SwiftUI.State<Optional<() -> EbookLocation?>>`**。

Swift 级对应声明：`@State var pdfLocationProvider: (() -> EbookLocation?)?`
（语义：一个「取当前 PDF 阅读位置」的提供者闭包，可为 nil；闭包本身返回 `EbookLocation?`，即「当前拿不到位置」也合法。）

### 3.5 24 B 宽度自洽（与 补证22 #48 行对账）

- 类型宽度：闭包 = 16 B（fn 指针 + 上下文）；`Optional<T>` 在有富余位时不放大（补证21 §0.3 实证规则）⇒ `size(T) = 16`。
- `SwiftUI.State<T>` 公式（195 定案、198 复核）：`alignUp(size(T), 8) + 8 = 16 + 8 = 24 B`，`_location`@`+0x10`。**与 补证22 #48「宽 24、跨度 0x18」一致**。
- 析构见证实测（补证22 引用的 `0x1000acec0`，本轮复核原文）：
```
1000acec0  ldr  x8,[x24]          ; 值第 1 字（闭包 fn 指针）
1000acec4  cbz  x8,0x1000aced0    ; ==0 ⇒ Optional 为 nil（富余位表示），跳过闭包释放
1000acec8  ldr  x0,[x24,#0x8]     ; 闭包上下文
1000acecc  bl   0x100977030       ; swift_release
1000aced0  ldr  x0,[x24,#0x10]    ; State._location（@+0x10）
1000aced4  bl   0x100977030       ; swift_release
```
只有 3 个字（`+0`、`+0x8`、`+0x10`）被处理 ⇒ 字段宽 24 B；`+0x10` 是 `_location`，`+0/+0x8` 是闭包值（16 B）⇒ 与 `State<Optional<closure>>` 完全吻合。
（若类型是 补证21 猜的 `Optional<((...) -> ())?>` 之类的非 16 B 闭包，或 8 B 的 `T`，这里都会出现不同的字数/偏移。）

## 4. 未证实 / 待验证

1. **mangled 符号名**：`LC_SYMTAB` 已 strip，镜像内无函数名可读；`_$s10txt_reader16AppLanguageStoreC` 与本报告写的 getter 符号 `_$s10txt_reader16AppLanguageStoreC18preferredLanguagesSaySSGvg` 是**按 Swift 5 mangling 规则从描述符名 + 字段名 + 类型串推导的推断**（类描述符名、字段名、字段类型串本身是字节实证）。同理 0x10018b590 的「属性名 `preferredLanguages`」是由存储属性 `_preferredLanguages` 去掉下划线推得（Swift `@Observable` 宏惯例），未经符号名二次确认。
2. **`0x10018b241` / `0x10018b264` 那条 setter 里 `bl 0x10018a4b0` 的语义**：形态（`and x8,x8,#0xff` + 跳表 `br x10` + 立即数拼出的 `"zh-Hans"`/`"ystem…"` 短串）高度指向「`AppLanguage.rawValue: String`」，本轮未逐 case 展开 2 个跳表目标。
3. **`0x10019c810` / `0x10019cc70`**：同样引用 `0x10097fdd0`(或 0x10097fda8) 与一致性见证缓存的两个函数（0x2f8 / 0x20c 字节），本轮只看了前 28 条，归属未定（疑为 AppLanguageStore 的扩展成员，如默认值设置 / 归档）。
4. **`AppLanguage` 的 case 数与名字**：本轮只确认它是 enum（描述符 `0x1009d8c1c`，flags `0x52`，字段描述符 5 条以下待核），1 B 宽（`ldrb/strb` 实证）。
5. **`EbookLocation` 精确尺寸**：沿用 补证21 的 72 B 实测；本轮未重算（与本轮 #48 结论无依赖——#48 闭包里 `EbookLocation?` 只是返回类型，不占 Storage 宽度）。
6. **KeyPath 模式 0x10097fdd0 内部字节**（48 B）仍未逐字段解码（只从被 6 处引用 + 同函数里的 `swift_getKeyPath` 位置确认它是 `\AppLanguageStore.preferredLanguages` 的模式）。

## 5. 更正（相对旧报告）

1. **更正 补证21 §0 第 3 条 / §5.4**：`0x100026200` 不是「泛型/bind 元数据」，是**惰性见证表取用器** `(cache, metadataAccessor, conformanceDescriptor) -> WitnessTable`（§2.1 指令原文）；三实参为 `0x100b7f1a0 / 0x10018baf4 / 0x10097fd88`。
2. **更正 补证21 §2.6 / §5.1**：`0x10097fd88` = `AppLanguageStore : Observation.Observable` 的**协议一致性描述符**（Protocol → GOT `0x100b25c78` bind `_$s11Observation10ObservableMp`；Type → `0x1009d8bd4`）；`0x10097fdd0` = KeyPath 模式 `\AppLanguageStore.preferredLanguages`。二者都不是「不可读的乱码」。
3. **补充 补证21 §2.1**：`0x10018b590` 的 `self+0x18` 属性在**类 `AppLanguageStore`**上，类型 `[String]`，属性名 `preferredLanguages`（存储 `_preferredLanguages`）；该类的另外两个字段已在 §2.4 列全。
4. **补充 补证22 §3.3 #48 行**：24 B 已证不变；类型由「未解」变为 **`SwiftUI.State<Optional<() -> EbookLocation?>>`**（§3.4），`_location`@`+0x10`、闭包值 `+0/+0x8`。

## 6. 下一步建议

1. 若要闭合 §4.4/§4.5：解 `AppLanguage` 的 FieldDescriptor（`0x1009d8c1c+0x10`）列 case 名，并量 5 个 case 的 rawValue 常量。
2. 若要闭合 §4.3：用 `r197_dump2.annot` 通读 `0x10019c810` / `0x10019cc70`，确认它们是不是 `AppLanguageStore` 的扩展成员（可顺带定 `AppLanguage` 默认值策略）。
3. 若要验证 §4.1 的 mangled 推断：从 `__TEXT,__swift5_typeref` 里找形如 `AppLanguageStoreC18preferredLanguages` 的内联 mangled 串（keypath 的 getter 引用只给 GOT 槽，但 objective-C 名/反射串可能带）；或从 `0x10018b590` 的 KeyPath 模式 0x10097fdd0 里找 `.prop` 名。
4. 与本轮 #48 类型直接相关、可顺手验的：查 `_pdfLocationProvider` 的**调用点**（读 State wrappedValue getter，`0x1009740e4`），看调用后是否 `cbz` 判 nil 再 `blr` 闭包、并对返回值判 `EbookLocation?` 的 tag —— 若成立即为类型结论的第 4 条独立证据。
