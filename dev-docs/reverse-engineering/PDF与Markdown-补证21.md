# PDF 与 Markdown 补证 21：类型 X（`0x10018b590`）与 `0x100a5d460` 记录末尾 `Sg` 的归属（第 198 轮）

> 轮次：198。素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 0x100000000，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信）、`/tmp/txtr/r171_fixups.pkl`、`/tmp/txtr/stubmap.json`、`/tmp/txtr/r185_lib.py`。
> 上游：`PDF与Markdown-补证20.md`（§2.2 拷贝/析构取证、§3 第 47 号字段类型更正、§4.1/§4.2 #16/#57/#69、§6 未证实 1/3）、`PDF与Markdown-补证19.md` §7.1–7.2。

## 0. 结论速览

1. **【定案】类型 X = `Foundation.UUID`（16 B）。#16 `_navigationID` / #57 `_continuousWebSession` / #69 `_themeRevision` 的字段类型都是 `SwiftUI.State<Foundation.UUID>`，每字段 24 B（UUID 16 + `_location` 8），不是 80 B。**
   - 断言依据：三字段共用同一条类型记录 `0x100a5d358`（12 B）：`02 0f ed 0b 00 | 79 | 02 d9 c3 0b 00 | 47`。外层 `02` 段的 fixup 是 **bind** 到 `_$s7SwiftUI5StateVMn`（GOT 槽 `0x100b1c068`，fixup 索引 1681）；`79`='y' 开始泛型实参表；内层 `02` 段的 fixup 是 **bind** 到 `_$s10Foundation4UUIDVMn`（GOT 槽 `0x100b19738`，fixup 索引 363）；`47`='G' 结束实参表 ⇒ `SwiftUI.State<Foundation.UUID>`。
   - 两条独立路径落到同一条记录：字段描述符 `0x100aa3018` 第 16/57/69 条 FieldRecord 的 MangledTypeName 指向 `0x100a5d358`；拷贝见证函数里惰性元数据 holder `0x10097ba20`（`rel/len` = →`0x100a5d358`, len 12）也是这条记录。
   - **第三条（代码级）**：字段 69 的写入点 `0x10002e89c bl 0x100972818` = `UUID.init()` + `0x10002e8c8 bl 0x1009740d8` = `State.init(wrappedValue:)`；读取点 `0x100056e3c bl 0x1009727f4` = `UUID.==`（§2.7）。三条独立证据一致。

2. **【更正 · 关键】补证 20 §6 未证实 3 与 §4.1 的两条前提都不成立**：
   - 「#16/#57/#69 字段类型记录首段 fixup 目标 `0x100b18138` rebase → 函数 `0x10018b590`」**不可复算**：`0x100b18138` 在 `__DATA_CONST,__got` 里，内容是 rebase 到 `0x10018b590`，但它被引用的 5 处全部在 `__TEXT,__const`（`0x10097dcdb / 0x10098574b / 0x1009898eb / 0x10098f1d3 / 0x10098fab3`），形态是 **KeyPath 字面量模式**（指向属性的 getter 符号），与字段 #16 的类型无关。全镜像 `__swift5_typeref` 段内扫描结果：rebase 目标命中 3841 次，**全部落在 nominal descriptor 区间 `0x1009d7000..0x1009e9000`，没有一个落在 `__text`**（§2.2 复算脚本）。
   - 「`ldrsw x22,[x21,#0x48]` 是它们的 State `_location` 偏移 → size(X)=0x48」**是把字段槽读成了 `_location` 偏移**：slot 语义是 `metadata+0x10+4*index`，`0x48 = 0x10+4*14` 正是 **第 14 号字段 `_source`** 的槽。`0x1000a54f0` 内 `ldrsw …, [x21,#0x48]` 只有两处（`0x1000a5714` 基址 x23、`0x1000a6250` 基址 x21），两者都紧跟字段 14 的处理（§2.5）。
   - 三字段的真实 `_location` 偏移是**运行时**从 `State<UUID>` 元数据读的：`ldrsw x8,[x0,#0x1c]`（`0x1000a6408`）/`ldrsw x8,[x23,#0x1c]`（`0x1000a73a0`、`0x1000a78e0`）——即 `State<Value>` 字段偏移向量的第 2 项（成员 1 = `_location`）。
   - 补证 20 §4.1 称「#69 块里对 X 本体的内联拷贝显示字节刻到 `+0x40`（`ldrb w8,[x22,#0x40]`）且 `+0x28` 是 Dictionary」——**张冠李戴**：`ldrb w8,[x26,#0x40]` 属 **#46 号字段**块的尾部（`0x1000a70c0`，在下一条 `ldrsw x8,[x21,#0xcc]`=`0x1000a70e4` 之前），对应的是 `EbookLocation` 的 `pdfPoint: CGPoint?` 的 tag 字节（`+0x40`）与 `fragment: String?` 的对象字（`+0x28`），不是三字段的类型 X。
   - 连带后果：#16/#57/#69 各按 24 B 计（补证 20 按 80 B 计），补证 20 §4.2 偏移表**自 #16 起全部偏移作废**，需按新尺寸重算（§4）。

3. **【定案】`0x100a5d460` 记录末尾的 `Sg` 属于该记录本身、且 `Sg` = `Optional`（可选后缀）⇒ 第 47 号字段 `_searchReturnWindow` 的类型是 `SwiftUI.State<ReaderSearchReturnWindow?>`（含 `?`）。补证 20 §3 的「更正」应撤回，补证 19 §7.1 的结论正确。**
   - 记录 `0x100a5d460`（12 B）：`02 07 ec 0b 00 | 79 | 02 11 af 0b 00 | 53 67 | 47` = `State`（bind `_$s7SwiftUI5StateVMn`） + `y`（实参表开始） + 符号引用（GOT 槽 `0x100b18378` rebase → 描述符 `0x1009d908c` = `ReaderSearchReturnWindow`，3 字段） + `Sg`（`Optional`） + `G`（实参表结束）。**不存在「记录粘连 / 记录被共享」**：`Sg` 就在这条记录的第 10~11 字节，记录长度 12，holder `0x10097bf18` 给的长度 14 = 12 + 2 B 零填充。
   - `Sg = Optional` 的同镜像自校准（同文件内 A/B 对照）：#3 `onOpened`=`yyc`（`() -> ()`）vs #6 `onUnfinish`=`yycSg`（`(() -> ())?`）；#13 `ySiSgG` = `State<Int?>`；#18 `ySSSgG` = `State<String?>`；#24 `ySo11PDFDocumentCSgG` = `State<PDFDocument?>`；#7 `Sg` 直接贴在 `EbookSearchTarget` 描述符引用之后 = `EbookSearchTarget?`。
   - 「48 B newValue 就是 `R` 而不是 `R?`」的旧论证**不成立**：`Optional<T>` 在本镜像**不放大**载荷尺寸（`T` 有富余位时）。同函数 `0x100043bfc` 里就并列着实测反例：第 46 号 `State<EbookLocation?>` 的 newValue 是 **72 B = size(EbookLocation)**、State 自拷贝 80 B（`0x100043c2c..c58` 搬 `0x50` 字节）⇒ `size(EbookLocation?) = 72`（`EbookLocation` = `{Int, Double, Double?, String?, CGPoint?}`）。`R` 同理可为 48 B，故 `State<R?>` 与本轮实测的 56 B 字段宽度、`_location`@`+0x30` 完全自洽（§3.4）。

4. **【未证实】「setter 内部对 `+0x30` 是否 retain」在本镜像内不可验证**：`0x1009740f0` 是 `__stubs` 桩（`adrp x16,0x100b1c000; ldr x16,[x16,#0x50]; br x16`），`__got` 槽 `0x100b1c050` 的 fixup 是 bind `_$s7SwiftUI5StateV12wrappedValuexvs`（SwiftUI 动态库外部符号），函数体不在本二进制里。镜像内能看到的 retain/release 都在 EbookReaderView 自己的拷贝/析构见证函数里（§3.5）。

## 1. 方法（可复算）

- 函数边界：`r176_fstarts.json`（`bisect` 取 `fstart/fend`）。本轮用到的边界：`0x10018b590..0x10018b618`（0x88 B）、`0x100043bfc..0x100043d44`（0x148 B）。
- 字段描述符解析（本轮逐字节复核，**ABI 顺序与记录起点均以前轮记法为准做修正**）：
  - FieldDescriptor 头 = `mangledTypeName(rel32) superclass(rel32) kind(u16) fieldRecordSize(u16) numFields(u32)`（16 B）；FieldRecord = **`flags(u32) mangledTypeName(rel32) fieldName(rel32)`**（12 B）。相对指针语义：`type@ = (rec+4) + type_rel`、`name@ = (rec+8) + name_rel`。
  - EbookReaderView FieldDescriptor = **`0x100aa3018`**（`0x100aa3020: 00 00 0c 00` ⇒ kind=0=struct、recSize=12；`0x100aa3024: 46 00 00 00` ⇒ numFields=70），**记录数组起点 `0x100aa3028`**。
  - 校验：`rec_47 = 0x100aa3028+12*47 = 0x100aa3260`：`flags=2`、`type_rel = 0xfffba200 (-286208)` → `0x100aa3264-286208 = 0x100a5d460` ✓；`name_rel = 0xffff02fc (-64772)` → `0x100aa3268-64772 = 0x100a93560` = `_searchReturnWindow` ✓。
  - 注：前轮记法（记录首址差 4 字节、把 flags 记在尾部）会得到同样的**目标地址**（`rec+rel` 与 `(rec+4)+rel` 因起点差 4 而抵消），所以前轮所有 `type@/name@` 地址仍然有效，只是记录起点与字段次序需按上面修正。
- 惰性元数据 holder：8 B = `rel32 + len(u32)`，`name@ = holder + rel32`，内容是该类型的 typeref 记录（`len` 为字节数，可能含 2 B 零填充）。
- typeref 记录：`02 <rel32> [suffix]` = **符号引用**，`target = rel32字段地址 + rel32`（已用 3 个样本验证「相对 rel32 字段自身」而非记录首地址：`0x100a5d359+0xbed0f=0x100b1c068`、`0x100a5d35f+0xbc3d9=0x100b19738`、`0x100a5d467+0xbaf11=0x100b18378`）。GOT 槽若是 rebase→descriptor 则指向类型描述符；若是 bind→`…Mn` 则指向外部模块的 nominal type metadata 符号（名字在 fixup 里，直接可读）。
- 后缀记法：`y` 起泛型实参表，`G` 结束；`Sg` = `Optional`（后缀式，贴在类型之后）；`Si`=Int、`SS`=String、`Sb`=Bool、`Sd`=Double、`SD`=Dictionary、`Si`…（本例用到 5 个）。
- ARC 符号：`swift_retain=0x100977048`、`swift_release=0x100977030`、`swift_bridgeObjectRetain=0x100976d18`、`swift_bridgeObjectRelease=0x100976d00`、`swift_getKeyPath=0x100976e98`、`ObservationRegistrar.access=0x100972b48`、`State.wrappedValue.setter=0x1009740f0`（外部桩）。

## 2. 主攻一：类型 X

### 2.1 `0x10018b590` 的真实形态（不是元数据访问器，也不是它被字段类型引用）

函数 `0x10018b590 .. 0x10018b618`（0x88 B，`r176` 边界），原文：

```
10018b590  sub  sp,sp,#0x40
10018b594  stp  x22,x21,[sp,#0x10]
10018b598  stp  x20,x19,[sp,#0x20]
10018b59c  stp  x29,x30,[sp,#0x30]
10018b5a0  add  x29,sp,#0x30
10018b5a4  mov  x19,x20                    ; x20 = swiftself ⇒ 保存 self
10018b5a8  adrp x0,0x10097f000 ; add x0,#0xdd0   ; 0x10097fdd0 = KeyPath 模式
10018b5b0  bl   0x100976e98                ; swift_getKeyPath(pattern)
10018b5b4  mov  x21,x0                     ; x21 = keyPath
10018b5b8  adrp x8,0x100b72000 ; ldr x20,[x8,#0xa78]  ; 0x100b7ba78（静态 0，元数据补丁槽）
10018b5c0  str  x19,[sp,#0x8]
10018b5c4  adrp x0,0x100b7f000 ; add x0,#0x1a0   ; 0x100b7f1a0 = 泛型元数据缓存槽
10018b5cc  adrp x1,0x10018b000 ; add x1,#0xaf4   ; 0x10018baf4 = 元数据访问器函数
10018b5d4  adrp x2,0x10097f000 ; add x2,#0xd88   ; 0x10097fd88 = 上下文描述符
10018b5dc  bl   0x100026200                ; swift_getGenericMetadata / 元数据取用
10018b5e0  mov  x2,x0                      ; x2 = 元数据（类型实参）
10018b5e4  add  x0,sp,#0x8                 ; x0 = &self（间接 subject）
10018b5e8  add  x20,x19,x20                ; x20 = self + 静态偏移（= self）
10018b5ec  mov  x1,x21                     ; x1 = keyPath
10018b5f0  bl   0x100972b48                ; Observation.ObservableRegistrar.access(subject,keyPath)
10018b5f4  mov  x0,x21
10018b5f8  bl   0x100977030                ; swift_release(keyPath)
10018b5fc  ldr  x0,[x19,#0x18]             ; ← 读 self+0x18 的属性值
10018b600  bl   0x100976d18                ; swift_bridgeObjectRetain（bridge 对象：String/Array/Dict）
10018b604  ldp/ldp/ldp/add/ret（尾声）
```

判读：**这是一个 `@Observable` 类的属性 getter**（`ObservationRegistrar.access(self, keyPath: \.prop)` + `return self.prop`），`swiftself = x20`，属性值在 `self+0x18`，类型是 bridge 对象（`String` 一类）。它**不是**元数据访问器：元数据访问器签名是 `(MetadataRequest*) -> Metadata`（x0=入参，无 swiftself），且不会调 `ObservationRegistrar.access`。

### 2.2 谁引用 `0x10018b590`：5 条 KeyPath 模式（与字段类型无关）

- GOT 槽 `0x100b18138`（`__DATA_CONST,__got`，`0x100b18000..0x100b1e460`）内容 = `90 b5 18 00 00 00 10 00` = `0x10018b590`；`r171_fixups.pkl` 记为 `('rebase', 4296586640=0x10018b590)`。
- 全镜像扫描「哪条 `02 <rel32>` 的 target == `0x100b18138`」→ **只命中 5 条**，且全部在 `__TEXT,__const`：`0x10097dcdb`、`0x10098574b`、`0x1009898eb`、`0x10098f1d3`、`0x10098fab3`（如 `0x10097dcdb: 02 5c a4 19 00`）。`__TEXT,__const` 里这类带符号引用的结构是 **KeyPath 字面量模式**（`swift_getKeyPath` 的实参），引用的是 getter 符号。
- 反向扫描 `__swift5_typeref`（`0x1009ea3e0..0x100a92830`，逐字节找 `0x02`）的结果：rebase 目标 3841 条，**全部**落在 nominal descriptor 区间 `0x1009d7000..0x1009ea3e0`，**0 条**落在 `__text`（函数）⇒ 「typeref 引用函数符号」这件事在本镜像里对字段类型不成立，`0x10018b590` 与 #16/#57/#69 的类型无关。

### 2.3 #16/#57/#69 的类型记录（三字段共用 `0x100a5d358`）

```
0x100a5d358: 02 0f ed 0b 00 | 79 | 02 d9 c3 0b 00 | 47          (12 B)
             │              │    │                │
             │              │    │                └ 0x47='G' 泛型实参表结束
             │              │    └ 0x02 符号引用：rel32=0xbc3d9，target = 0x100a5d35f+0xbc3d9 = 0x100b19738
             │              └ 0x79='y' 泛型实参表开始
             └ 0x02 符号引用：rel32=0xbed0f，target = 0x100a5d359+0xbed0f = 0x100b1c068
```

| GOT 槽 | fixup | 结论 |
|---|---|---|
| `0x100b1c068` | `('bind', 1681, '_$s7SwiftUI5StateVMn')` | 外层名 = `SwiftUI.State` |
| `0x100b19738` | `('bind', 363, '_$s10Foundation4UUIDVMn')` | 实参 = `Foundation.UUID` |

⇒ 记录 = **`SwiftUI.State<Foundation.UUID>`**。

交叉校验（三条）：
- 字段描述符：`rec_16=0x100aa30e8`、`rec_57=0x100aa32d4`、`rec_69=0x100aa3364`（记录起点 `0x100aa3028`+12i），三者 type_rel 都解到 `0x100a5d358`；字段名分别 `_navigationID`/`_continuousWebSession`/`_themeRevision`。
- 惰性元数据 holder：拷贝见证函数 `0x1000a63f0..0x1000a6400` 的 `adrp x1,0x10097b000 ; add x1,#0xa20` = holder `0x10097ba20`，其 `rel=…, len=12` → `0x100a5d358`（记录长度 12 B 正好是上面 12 字节，字节吻合）。
- 记录长度自洽：`12 = 1+4(外层) +1('y') +1+4(内层) +1('G')` ✓。

### 2.4 取证代码原文（`0x1000a54f0` 拷贝见证，三字段各一段，形态完全一致）

字段 16（`0x1000a63d4`）：
```
1000a63d4  ldrsw x8,[x21,#0x50]      ; 字段 16（slot 0x10+4*16）
1000a63d8  add   x22,x19,x8          ; dst
1000a63dc  add   x25,x20,x8          ; src
1000a63e0  mov   x0,x22
1000a63e4  mov   x1,x25
1000a63e8  ldp   x8,x2,[sp,#0x20]    ; 拷贝=self 的 UUID 见证（prologue 0x1000a553c 存 x8/x2）
1000a63ec  blr   x8                  ; 外联：State<UUID> 整块拷贝（dst,src,metadata）
1000a63f0  adrp  x0,0x100b6e000 ; add x0,#0x730   ; 元数据缓存槽 0x100b6e730
1000a63f8  adrp  x1,0x10097b000 ; add x1,#0xa20   ; holder 0x10097ba20 → 0x100a5d358 = State<UUID>
1000a6400  bl    0x1000260c8                      ; x0 = State<UUID> 元数据
1000a6404  mov   x23,x0
1000a6408  ldrsw x8,[x0,#0x1c]       ; ← 字段偏移向量第 2 项：State._location 的偏移（运行时值 = 0x10）
1000a640c  ldr   x26,[x22,x8]        ; dst._location
1000a6410  ldr   x0,[x25,x8]         ; src._location
1000a6414  str   x0,[x22,x8]
1000a6418  bl    0x100977048         ; swift_retain
1000a641c  mov   x0,x26
1000a6420  bl    0x100977030         ; swift_release
```
字段 57（`0x1000a7384`）与字段 69（`0x1000a78c4`）同构，复用同一份元数据（`x23`）：
```
1000a7384  ldrsw x8,[x21,#0xf4]      ; 字段 57
1000a7390..0x1000a739c  同样 blr x8（外联整块拷贝）
1000a73a0  ldrsw x8,[x23,#0x1c]      ; _location 偏移
1000a73a4  ldr x25,[x22,x8] / ldr x0,[x24,x8] / str / bl swift_retain / mov x0,x25 / bl swift_release
                             ⋮
1000a78c4  ldrsw x8,[x21,#0x124]     ; 字段 69（0x10+4*69）
1000a78d8  ldp x8,x2,[sp,#0x20] ; blr x8
1000a78e0  ldrsw x8,[x23,#0x1c]      ; _location 偏移（与 16/57 同一元数据）
1000a78e4  ldr x22,[x21,x8] / ldr x0,[x20,x8] / str / swift_retain / swift_release
```

⇒ 三字段的 ARC 只涉及「值里的非平凡部分（UUID 无引用，整块拷贝）+ 1 枚 `_location`」；`_location` 偏移是从元数据读的动态值。字段宽度按 `State<Value> = alignUp(size(Value),8) + 8` 算：`size(UUID)=16` ⇒ **`State<UUID> = 24 B`**，`_location` 在 `+0x10`（运行时 `[metadata+0x1c]` 的返回值）。

### 2.5 【更正】slot `#0x48` 不是 `_location` 偏移

`0x1000a54f0` 内所有 `ldrsw …, [x21/x23, #0x48]`：

| 地址 | 原文 | 语义 |
|---|---|---|
| `0x1000a5714` | `ldrsw x8,[x23,#0x48]` | 字段 14（`_source`，slot=0x10+4*14=0x48），基址是 Book/base 元数据 x23 |
| `0x1000a6250` | `ldrsw x8,[x21,#0x48]` | 字段 14（`_source`）；随后 `0x1000a6254 add x23,x19,x8` / `0x1000a6258 add x25,x20,x8` / `0x1000a625c bl 0x1009724e8`（Optional 类值搬运） |

⇒ 补证 20 §4.1「`ldrsw x22,[x21,#0x48]` 是它们的 State `_location` 偏移 → size(X)=0x48」作废；其中 x22 也与实际指令（x8）不符。

### 2.6 `0x10018b590` 的 descriptor 请求（若要继续追这个 getter）

- `0x10097fdd0` 是它的 KeyPath 模式（48 B：`e8 4a 23 00 00 00 00 00 15 8f 10 00 19 d4 0d 00 …`），本轮未解到可读的自描述字段（不是 holder 形式，非 `rel32+len`），**待验证**。
- `0x10018baf4`（元数据访问器，`0x100026200` 的 x1）：本轮未展开，**待验证**。
- `0x10097fd88`（上下文描述符）：按 holder 形式解读得到 `len=364104` 的乱码，说明它不是 holder，**待验证**。

### 2.7 代码级二次确认：字段 69 的取值就是 `UUID`（外部符号名直接可读）

同一 holder `0x10097ba20`（→ `0x100a5d358` = 三字段的类型记录）在别处被用来取 `State<UUID>` 元数据，随后紧跟的是 **Foundation.UUID** 的外部符号：

| 地址 | 指令 | 桩符号（`__got` bind 名） | 结论 |
|---|---|---|---|
| `0x10002e894` | `ldrsw x20,[x28,#0x124]`（字段 69 偏移） | — | 目标字段 = `_themeRevision` |
| `0x10002e89c` | `bl 0x100972818` | `('bind',361,'_$s10Foundation4UUIDVACycfC')` = **`UUID.init()`** | 构造一个 `UUID`（16 B，结果写到 `x8`） |
| `0x10002e8bc` | `add x8,x26,x20` + `0x10002e8c8 bl 0x1009740d8` | `('bind',1676,'_$s7SwiftUI5StateV12wrappedValueACyxGx_tcfC')` = **`State.init(wrappedValue:)`** | 把新 `UUID` 包成 `State<UUID>` 写回字段 69 |
| `0x100056e10` | `ldrsw x25,[x8,#0x124]`（字段 69 偏移） | — | 同上 |
| `0x100056e14..0x100056e24` | `adrp x0,0x100b6e730` + `adrp x1,0x10097ba20` / `bl 0x1000260c8` | 元数据取用（缓存槽 `0x100b6e730`，holder `0x10097ba20`） | 元数据 = `State<0x100a5d358 记录>` |
| `0x100056e30` | `bl 0x1009740e4` | `('bind',1677,'_$s7SwiftUI5StateV12wrappedValuexvg')` = **`State.wrappedValue.getter`** | 取出 `UUID` 值 |
| `0x100056e3c` | `bl 0x1009727f4` | `('bind',358,'_$s10Foundation4UUIDV2eeoiySbAC_ACtFZ')` = **`UUID.==`** | 与另一枚 `UUID` 比较（`0x100056e54 tbz w20,#0x0,…` 用比较结果分支） |

⇒ `_themeRevision: State<Foundation.UUID>` **由类型记录 + 元数据 holder + 外部符号（`UUID.init()`/`UUID.==`）三路互证**；#16/#57/#69 共用同一记录 `0x100a5d358`，故三者同为 `State<UUID>`。
附带确认两个桩：`0x1009740d8`=`State.init(wrappedValue:)`、`0x1009740e4`=`State.wrappedValue.getter`、`0x1009740f0`=`State.wrappedValue.setter`。



## 3. 主攻二：`Sg` 归属与 `0x100043bfc` 逐条实参

### 3.1 `Sg` = `Optional`（同镜像 A/B 自校准）

| 字段 | 类型记录 | 后缀原文 | 读法 | 与代码/已知类型是否吻合 |
|---|---|---|---|---|
| #3 `onOpened` | `0x100a5d43c` | `yyc` | `() -> ()` | 闭包 16 B ✓ |
| #6 `onUnfinish` | `0x100a5cd20` | `yycSg` | `(() -> ())?` | 同上 + `?`，**唯一差别就是 `Sg`** |
| #13 `_selectedCatalogID` | `0x100a5d524` | `ySiSgG` | `State<Int?>` | `_location`@+0x10 ✓（补证 20 §2.1） |
| #18 `_errorMessage` | `0x100a5d4ac` | `ySSSgG` | `State<String?>` | 24 B ✓ |
| #24 `_pdfDocument` | `0x1009eb262` | `ySo11PDFDocumentCSgG` | `State<PDFDocument?>` | 16 B ✓ |
| #7 `initialSearchTarget` | `0x1009eabee` | `Sg` | `EbookSearchTarget?` | 72 B，与 `EbookSearchTarget`=0x48 同尺寸 ✓ |

⇒ `Sg` 是后缀式 `Optional` 记号，贴在前一个类型之后。记录 `0x100a5d460` 中 `Sg` 紧跟在「符号引用 `ReaderSearchReturnWindow`」之后 ⇒ 实参 = `ReaderSearchReturnWindow?`。

### 3.2 `0x100a5d460` 记录逐字节

```
0x100a5d460: 02 07 ec 0b 00 | 79 | 02 11 af 0b 00 | 53 67 | 47     (12 B)
             │              │    │                │        └ 'G' 实参表结束
             │              │    │                └ 'Sg' → Optional
             │              │    └ 符号引用 rel32=0xbaf11，target = 0x100a5d467+0xbaf11 = 0x100b18378
             │              │        fixup = ('rebase', 4305293452 = 0x1009d908c)
             │              └ 'y' 实参表开始
             └ 符号引用 rel32=0xbec07，target = 0x100a5d461+0xbec07 = 0x100b1c068 = bind 1681 _$s7SwiftUI5StateVMn
```

`0x1009d908c` = nominal type descriptor（`flags & 0x1f = 17` = struct）：
- name（`+0x08` 相对指针）= `ReaderSearchReturnWindow`
- numFields（`+0x14`）= 3；FieldDescriptor = `0x100aa5538`；`FieldOffsetVectorOffset`（`+0x18`）= 2
- 三个 FieldRecord（`0x100aa5548/5554/5560`）：`distance: Sd`=`Double`（+0x00，8 B）／`lastPosition: 01→0x1009d90a8 + Sg` = `Position?`（+0x08，32 B 槽，tag 字节在 +0x20）／`scrollPositions: SD y SS Sd G` = `Dictionary<String,Double>`（+0x28，8 B）
- `Position`（`0x1009d90a8`，struct，3 字段）= `{section: Int, page: Int, count: Int}`（`Si`×3，24 B，无富余位 ⇒ `Position?` 需 tag 字节，落在 `R+0x20`）

⇒ **`_searchReturnWindow: SwiftUI.State<ReaderSearchReturnWindow?>`**（Value 48 B；State 56 B；`_location`@`+0x30`）。`Sg` 的归属问题**结案**：不是共享记录、不是记录粘连。

### 3.3 `0x100043bfc` 全文（`0x100043bfc..0x100043d44`，0x148 B，`r176` 边界）

```
100043bfc  sub sp,sp,#0x180
100043c00..0x100043c10  保存 x19..x30，x29=sp+0x170
100043c14  mov  x19,x20                 ; swiftself（EbookReaderView 值，间接）
100043c18  mov  x0,#0
100043c1c  bl   0x1000a1a40             ; EbookReaderView 元数据
100043c20  mov  x21,x0
100043c24  ldrsw x8,[x0,#0xc8]          ; 字段 46（_searchReturnLocation，slot 0x10+4*46）
100043c28  add  x8,x20,x8
100043c2c..0x100043c58  把字段 46 的 0x50=80 B 整块搬到 [sp,#0x50..0xa0)（ldp q1,q0 / ldp q3,q2 / … / stp）
100043c5c  movi.16b v0,#0
100043c60  stp  q0,q0,[sp]              ; newValue[0x00..0x20) = 0
100043c64  mov  w8,#0x1
100043c68  stp  xzr,x8,[sp,#0x20]       ; newValue[0x20]=0，newValue[0x28]=1（= fragment: String? 取 nil，见 §3.4）
100043c6c  stp  xzr,xzr,[sp,#0x30]      ; newValue[0x30..0x40)=0
100043c70  strb wzr,[sp,#0x40]          ; newValue[0x40]=0
100043c74  adrp x22,0x100b6e000 ; add x22,#0xcc0   ; 0x100b6ecc0 元数据缓存槽（State<EbookLocation?>）
100043c7c  adrp x23,0x10097b000 ; add x23,#0xf10   ; holder 0x10097bf10 → 0x1009eb2a0
100043c84  add  x0,sp,#0xa0             ; x0 = 字段 46 的 State 值副本
100043c88  sub  x1,x29,#0x80            ; x1 = 目的
100043c8c  mov  x2,x22 ; mov x3,x23
100043c94  bl   0x100029c5c             ; State<EbookLocation?> 的外联拷贝（dst,src,缓存,holder）
100043c98  mov  x0,x22 ; mov x1,x23
100043ca0  bl   0x1000260c8             ; x0 = State<EbookLocation?> 元数据
100043ca4  mov  x1,x0                   ; x1 = 元数据
100043ca8  mov  x0,sp                   ; x0 = newValue 指针（72 B）
100043cac  add  x20,sp,#0x50            ; x20 = self（State 值副本，swiftself）
100043cb0  bl   0x1009740f0             ; State.wrappedValue.setter（newValue, metadata）
100043cb4..0x100043cc8  把 [sp,#0x50..0xa0) 的 State 副本搬回 [x29,#-0x80..-0x30)
100043ccc  sub  x0,x29,#0x80 ; mov x1,x22 ; mov x2,x23
100043cd8  bl   0x100029a38             ; State<EbookLocation?> 外联销毁/释放
100043cdc  ldrsw x8,[x21,#0xcc]         ; 字段 47（_searchReturnWindow，slot 0x10+4*47）
100043ce0  add  x8,x19,x8
100043ce4  ldr  x9,[x8,#0x30]           ; 字段 47 的第 7 字（_location）
100043ce8  ldp  q0,q1,[x8]              ; +0x00..0x1f
100043cec  stp  q0,q1,[sp,#0x50]
100043cf0  ldr  q0,[x8,#0x20]           ; +0x20..0x2f
100043cf4  str  q0,[sp,#0x70]
100043cf8  str  x9,[sp,#0x80]           ; 合计 0x38=56 B 整块 → [sp,#0x50..0x88)
100043cfc  movi.16b v0,#0
100043d00  stp  q0,q0,[sp,#0x10]        ; newValue[0x00..0x20) = 0
100043d04  str  q0,[sp]                 ; newValue[0x00..0x10) 再次清零 ⇒ newValue 有效宽度 0x30 = 48 B
100043d08  adrp x0,0x100b7d000 ; add x0,#0x130    ; 元数据缓存槽 0x100b7d130（State<R?>）
100043d10  adrp x1,0x10097b000 ; add x1,#0xf18    ; holder 0x10097bf18 → 0x100a5d460
100043d18  bl   0x1000260c8             ; x0 = State<ReaderSearchReturnWindow?> 元数据
100043d1c  mov  x1,x0                   ; x1 = 元数据
100043d20  mov  x0,sp                   ; x0 = newValue 指针（48 B）
100043d24  add  x20,sp,#0x50            ; x20 = self（State 值副本）
100043d28  bl   0x1009740f0             ; State.wrappedValue.setter
100043d2c..0x100043d40  恢复寄存器、ret（此后无任何 retain/release）
```

实参逐条：`x0`=newValue 指针（`sp`，间接传值）、`x1`=类型元数据（`0x1000260c8` 从 holder 取）、`x20`=self 指针（`sp+0x50`，即该字段 State 值的 56 B 栈副本）、`x2/x3` 未用（该 setter 只有 1 个泛型实参）。

### 3.4 【结论】`_searchReturnWindow: SwiftUI.State<ReaderSearchReturnWindow?>`，48 B newValue 不构成反证

- 记录层：`0x100a5d460`（§3.2）= `State<Optional<ReaderSearchReturnWindow>>`；字段描述符（`0x100aa3260`）与惰性元数据 holder（`0x10097bf18`）两条独立路径都指向这条记录。
- 布局层：`size(R?) = 48 = size(R)` ⇒ `State<R?> = 48+8 = 56 B`，`_location`@`+0x30`，与 `0x1000a70e4..0x1000a7134`（拷贝）、`0x1000acea0..0x1000aceb4`（析构）逐条吻合。
- **「Optional 会撑大 Value」被同函数内的反例否证**：第 46 号 `State<EbookLocation?>`（记录 `0x1009eb2a0` = `02 c7 0d 13 00 79 02 f1 cd 12 00 53 67 47`，内层 rebase → `0x1009d737c` = `EbookLocation`，5 字段）
  - newValue 缓冲 = `[sp,#0x00..0x48)` = **72 B**；同次调用的 State 自拷贝 `0x100043c2c..0x100043c58` 为 `0x50`=**80 B** ⇒ `State<EbookLocation?> = 72+8`，与 `State<Value>=alignUp(size(Value),8)+8` 一致 ⇒ **`size(EbookLocation?) = size(EbookLocation) = 72`**（此处即为「Optional 不放大载荷」在本镜像的直接实测）。
  - `EbookLocation` 字段表（`fd=0x100aa1f30`，记录起 `0x100aa1f40`，5 条）：`section: Si`=`Int`(8) ／`fraction: Sd`=`Double`(8) ／`chapterFraction: SdSg`=`Double?`(16，tag 字节 @+0x18) ／`fragment: SSSg`=`String?`(16，对象字 @+0x28) ／`pdfPoint: 02→0x1009d73b8 + Sg`=`CGPoint?`(24，tag 字节 @+0x40) ⇒ 0x41 → 对齐 0x48。
  - 所以 `0x100043c5c..0x100043c70` 那段初始化写的是**一个默认 EbookLocation 而非 `.none`**：`[+0x18]=0`=`chapterFraction: nil`、`[+0x28]=1`=`fragment: nil`（String 的富余位 1 表 nil）、`[+0x40]=0`=`pdfPoint: nil`，其余全零 = `section 0, fraction 0` ⇒ `.some(EbookLocation(section: 0, fraction: 0, chapterFraction: nil, fragment: nil, pdfPoint: nil))`。
  - 析构侧的 `cmp x0,#1`（`0x1000ace88 ldr x0,[x24,#0x28]` / `0x1000ace8c cmp x0,#0x1` / `0x1000ace90 b.eq`）**是 `fragment: String?` 自己的 nil 检查**（String 对象字的富余值 1），不是外层 `Optional<EbookLocation>` 的标签——这一点更正本轮初稿的读法。
  - 本镜像 `Optional<T>` 走「复用 T 的富余位」路线，尺寸不变。`R` 里 `lastPosition: Position?` 的 tag 字节在 `R+0x20`（`Position` = 3×Int 无富余位 ⇒ 需 1 字节 tag），`scrollPositions` 的类引用另有富余位，故 `R?` 可保持 48 B。
- 第 47 号析构无 `cmp` 检查（`0x1000acea8 ldr x0,[x20,#0x28]; bl swift_bridgeObjectRelease`）**不矛盾**：`R?` 的标签不放在 Dictionary 字（+0x28）里，`scrollPositions` 恒为合法类引用 ⇒ 无条件释放成立。旁证：`0x1000a70f8 ldur q0,[x25,#0x8]` + `0x1000a70fc ldur q1,[x25,#0x11]`（拷贝 0x08..0x20，**正好覆盖 `R+0x20` 的 tag 字节**），而 `+0x21..+0x27` 的 7 B 填充不拷贝 ⇒ 标签不在填充里。
- 因此补证 20 §3 的「【更正】`State<ReaderSearchReturnWindow>`（不含 `?`）」**撤销**；`_searchReturnWindow` 为 `State<ReaderSearchReturnWindow?>`（补证 19 §7.1 原判正确）。

### 3.5 「setter 内部对 +0x30 是否 retain」→ 本镜像不可验证（未证实）

```
1009740f0  adrp x16,0x100b1c000 ; ldr x16,[x16,#0x50] ; br x16
```
- `__got` 槽 `0x100b1c050` 的 fixup = `('bind', 1678, '_$s7SwiftUI5StateV12wrappedValuexvs')` ⇒ 桩指向 **SwiftUI 动态库**的实现，函数体不在本二进制。
- 相邻桩 `0x1009740fc` → 槽 `0x100b1c058` → `('bind', 1679, '_$s7SwiftUI5StateV14projectedValueAA7BindingVyxGvg')`（同一 `State` 类型的另一符号，佐证桩区语义）。
- `0x100043bfc` 内 `0x100043d28 bl 0x1009740f0` 之后只有收尾 `ldp/ret`，**无 `swift_retain`**；写入后不 retain 是正常语义（`wrappedValue` setter 负责转移/赋值所有权）。
- 镜像内能看到的 `_location` retain/release 只在 EbookReaderView 自己的见证函数：拷贝侧 `0x1000a7120 ldr x22,[x24,#0x30]` / `0x1000a7124 ldr x0,[x25,#0x30]` / `0x1000a7128 str x0,[x24,#0x30]` / `0x1000a712c bl 0x100977048` / `0x1000a7134 bl 0x100977030`；析构侧 `0x1000aceb0 ldr x0,[x20,#0x30]` / `0x1000aceb4 bl 0x100977030`。
- 元数据读取辅助：`0x1000260c8`（本轮顺带确认）首段 `ldr x0,[x0]` / `cbnz x0,→命中` 是标准「惰性元数据缓存槽 + 访问器」取用；`0x100026200` 同形（带额外入参，供泛型元数据用）。

### 3.6 其余写 `_searchReturnWindow` 的站点（供后续核对 `R?` 的 `.none` 编码）

`State<R?>` 元数据缓存槽 `0x100b7d130`（+ holder `0x10097bf18`）的用户共 7 处：`0x10002d4d0`、`0x100043d08`、`0x100048ed8`、`0x100354618`、`0x1003652ac`、`0x10038bed0`、`0x10038d080`。

`0x100048ea8`（另一处写入，作对照）：
```
100048ea8  ldrsw x8,[x21,#0xcc]        ; 字段 47
100048eb0  ldr x9,[x8,#0x30] ; ldp q0,q1,[x8] ; … ; str x9,[sp,#0x120]   ; 56 B 自拷贝
100048ec8  movi.16b v0,#0
100048ecc  stp  q0,q0,[sp,#0xa0]        ; newValue[0x00..0x20)=0
100048ed0  mov  w8,#0x1
100048ed4  stp  x8,x0,[sp,#0xc0]        ; newValue[0x20]=1，newValue[0x28]=x0（前一条 bl 0x10019f6a0 的返回值）
100048ee8  bl   0x1000260c8             ; State<R?> 元数据（槽 0x100b7d130 + holder 0x10097bf18）
100048ef8  bl   0x1009740f0             ; setter
```
⇒ 该站点把 `newValue[+0x20]` 写成 **1**、`[+0x28]` 写成上一条 `bl 0x10019f6a0` 的返回值（未做 retain，属所有权转移，故 `x0` 应为 `scrollPositions: Dictionary<String,Double>` 一类的类引用值）；与 `0x100043cfc` 的全零不同。`+0x20` 正是 `lastPosition: Position?` 的 tag 字节，`+0x28` 是 `scrollPositions`。**`Position?` 的 tag 约定（0 = `.none` 还是 1 = `.none`）、以及两处写入值分别表示 `.none` 还是默认值，本轮未定（未证实）**；此项只影响运行时语义（置空还是置默认），不影响类型判定。

## 4. 【更正】尺寸与偏移表的连带修正（需下一轮重算）

- #16 `_navigationID`、#57 `_continuousWebSession`、#69 `_themeRevision` = `State<Foundation.UUID>` = **24 B**（补证 20 §4.2 记 80 B，每处多算 56 B，累计多算 168 B）。
- 补证 20 §4.2 的偏移自 #16 起全部作废（其后每字段偏移都要减去 56/112/168）。本轮**不复原**整表（题目只要求定 X 与 `Sg`），但给出可复算规则：`offset[i+1] = align8(offset[i] + size[i])`，`size[i]` 由 `0x1000a54f0` 每块内联指令的最大 `偏移+宽度` 量出；对「外联 `blr` + 动态偏移」块（#16/#57/#69 等 `State<泛型>`）必须用类型记录算，不能量。
- 一条可用的自检：字段宽度必须等于 `alignUp(size(Value),8)+8`（`State`）——#16/#57/#69 用 `size(UUID)=16` 得 24；#47 用 `size(R?)=48` 得 56；#46 用 `size(EbookLocation?)=72` 得 80（与 `0x100043c2c..c58` 搬 80 B 吻合）。
- 补证 20 §4.1 的两处张冠李戴（`+0x40 ldrb` / `+0x28 Dictionary` 归到 #69）实为 #46 块尾（`0x1000a70c0..0x1000a70e0`），对应 `EbookLocation` 的 `pdfPoint: CGPoint?` tag 字节（`+0x40`）与 `fragment: String?` 对象字（`+0x28`，bridge 释放）。

## 5. 未证实 / 待验证

1. **`0x10018b590` 的身份细节**：形态已定（`@Observable` 属性 getter，`self+0x18` 返回 bridge 对象），但它属哪个类/哪个属性未定；其 KeyPath 模式 `0x10097fdd0`、元数据访问器 `0x10018baf4`、上下文描述符 `0x10097fd88` 尚未解到可读的名字（`0x10097fd88` 不是 `rel32+len` holder 形式）。建议：用 `0x100026200` 的实参约定反推 `0x10018baf4` 的 descriptor。
2. **`State.wrappedValue` setter 内部对 `+0x30` 是否 retain**：函数体在 SwiftUI 动态库，本镜像只有桩（§3.5）。要定案必须拿到 SwiftUI 的 dylib 或从 `@State` 的语义推断。
3. **`Position?` / `R?` 的 `.none` 富余位编码值**：`0x100043cfc`（全零，`R+0x20` tag 字节 = 0）与 `0x100048ed4`（`R+0x20` = 1）两处写法不同，哪一种表示 `.none`、哪一种表示默认值未定；另需确认 `0x10019f6a0` 的返回类型（推断为 `scrollPositions: Dictionary<String,Double>`，依据是值被直接存进 `newValue+0x28` 且无 retain）。
4. **`0x100026200` / `0x100029c5c` / `0x100029a38` 的准确符号名**：本轮只按调用形态定角色（元数据取用 / 外联拷贝 / 外联销毁），未逐个反汇编。
5. **重建后的 70 字段偏移表**：本轮只给规则与三类关键尺寸，未输出新表（下一轮建议直接做）。
6. 附：`#48 _pdfLocationProvider` 的记录 `0x1009eb2b0` 后缀为 `… 53 67 79 63 53 67 47`（`Sg`+`y c`+`Sg`+`G`），本轮未解（可能涉及函数类型/协议），不影响本报告两条结论。

## 6. 下一步建议

1. 按 §4 规则重算 70 字段偏移表，并用「`State` 宽度公式」逐个对撞（`size(Value)` 从类型记录算）；输出 `rev/r198_field_offsets.json`。
2. 用 `0x100026200` 的三个实参（缓存槽 / 访问器 / 上下文描述符）反查 `0x10018baf4` 的 mangled name，把 §5.1 的 getter 归属补上（顺带可确认 `_continuousWebSession` 是否另有一个 `@Observable` 类关联对象）。
3. 若还要定 §5.3：找 `ReaderSearchReturnWindow` 的 `init(distance:lastPosition:scrollPositions:)` 调用点（`Position` 的 24 B 构造 + `Dictionary` 构造），看是否给 `+0x20` 写 1；或找读字段 47 的 `wrappedValue` getter 后对 `+0x20` 的比较指令（`cmp w,#1`）。
