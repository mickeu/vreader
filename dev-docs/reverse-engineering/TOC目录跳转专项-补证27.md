# TOC 目录跳转专项 · 补证27（第 416 轮 c 支）

> 承接 `TOC目录跳转专项-补证26.md` §四 未证实：**U-26-A / U-26-C / U-26-D / U-24-B**（四条点名，只做这四条）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`；函数边界只用 `/tmp/txtr/r176_fstarts.json`；符号 `r368_stubmap.json` / `r358_binds.json` / `r171_fixups.pkl` / `r313_mdacc.json`。
> 源码副本：`/tmp/rt_dl`（Swift runtime：`Records_ok.h` = `swift/ABI/Reflection/Records.h`、`Enum.cpp`）、`/tmp/irgen_dl`（`GenReflection.cpp`、`GenEnum.cpp`）。
> 纪律：共享目录只用 `file_write` / `file_edit`；扫描全程 `rg`；禁用工具（r261_dump / r197_dump2 / r214_fast / r251_typeref / r238_fields）未用；未联网。

## 一、本轮点名条目结论

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-26-A** `FieldRecord.flags` 位域语义 | **闭合**。Swift 反射头 `/tmp/rt_dl/Records_ok.h`（`swift/ABI/Reflection/Records.h`）L32-L76 的 `class FieldRecordFlags` 定义：**bit0 `IsIndirectCase = 0x1`（间接枚举 case）、bit1 `IsVar = 0x2`（可变 `var` 存储属性）、bit2 `IsArtificial = 0x4`（人造字段）**；IRGen 侧 `/tmp/irgen_dl/GenReflection.cpp` L935-989 是唯一置位处（`addField(Field)`：`flags.setIsVar(!isLet)`；`Field::DefaultActorStorage` / `NonDefaultDistributedActorStorage` -> `setIsArtificial()`；`addField(EnumDecl*,EnumElementDecl*,...)`：只 `setIsIndirectCase()`）。=> **补证26 实测的 `0x2` = `IsVar`（可变 `var`）**，`0x0` = 未置位（`let` 存储属性）。**EbookCatalogEntry：`id`/`title`/`section` = 0x0（`let`）；`depth`/`fragment`/`pdfPoint` = 0x2（`var`）**；`EbookLocation` 5 字段、`EbookBookmark` 4 字段全 0x2（全 `var`）。全镜像交叉（1202 个 FieldDescriptor / 4562 条 FieldRecord）：`0x0` x2667、`0x2` x1860、`0x1` x12（只在 kind=3 MultiPayloadEnum）、`0x6` x23 = `IsVar|IsArtificial`（只在 kind=1 Class 的 rec[0]，字段名 `$defaultActor` = 分布式 actor 存储）；kind=2 Enum 全部 0x0（与 L983-989 一致） | **闭合** |
| 2 | **U-26-D** `BookFormat` raw->case 静态核对 | **MATCH（7/7）**。desc `0x1009d9118`（flags 0x52，kind=18 Enum，name `BookFormat`，NumFields(desc)=0，FOVOff 7），FD `0x100aa5410` **Kind=2(Enum)** RecSize=12 NumFields=7，7 条 case 按声明序：`0 txt / 1 pdf / 2 epub / 3 markdown / 4 mobi / 5 azw / 6 azw3`（全部 `MangledTypeName rel=0` = 无载荷 => `NoPayloadEnumImplStrategy`）。md `0x100b26e08`（word0=0x201，md+8 rebase -> desc），其 VWT（槽 0x100b26e00 fixup -> `0x100b26d88`）：**size@+0x40 = 1、stride@+0x48 = 1、extraInhabitantCount@+0x54 = 0xf9 = 249 = 256-7**（1 字节判别器 + 恰好 7 个合法状态）。判别器序 = 声明序（`GenEnum.cpp` L1208-1211：`// The elements are assigned discriminators in declaration order.` -> `getTagIndex(elt)`）。代码侧 `0x1000539b0` 的 switch（`ldrb w8,[x28,x8]` 取 `book.format.rawValue`）立即数逐条对上：`0 -> "TXT"`、`1 -> PDF 短路`、`2 -> "EPUB"`、`3 -> "MD"`、`4 -> "MOBI"`、`5 -> "AZW"`、`>5 -> "AZW3"` | **闭合（MATCH）** |
| 3 | **U-24-B** `epub.bookmark.open.`（0x1009b2e70）/ `.delete.`（0x1009b2e90）的消费方 | **闭合：两条串是 UI 无障碍标识符（`accessibilityIdentifier`），不是埋点。** (1) 生成点 `0x10008e658`：`StringGuts.grow(0x15)` + `String.append(UUID.description)` 得 `"epub.bookmark.open.<UUID>"`，`grow(0x17)` 得 `"epub.bookmark.delete.<UUID>"`；(2) 落点 = **`SavedTextRow`（desc `0x1009da85c`，11 字段，md `0x100b79cb0`，Ma `0x1002f33b4`）的字段 #9 `openIdentifier: String`（FOV 槽 0x34）与字段 #10 `deleteIdentifier: String`（FOV 槽 0x38）**（`0x10008ed50 ldrsw x8,[x20,#0x34]; 0x10008ed58 stp x27,x28,[x8]` / `0x10008ed5c ldrsw x8,[x20,#0x38]; 0x10008ed64 stp x21,x24,[x8]`），**不是塞进闭包盒**（补证24 该处更正，见 §三）；(3) **消费方 = `SavedTextRow` 行体构造器所在的函数 `0x1002dffbc`**：`0x1002e0390 ldrsw x8,[x28,#0x34]`（读 `openIdentifier`）-> `0x1002e0398 ldp x20,x27,[x8]` -> `0x1002e03e0 bl 0x100973dc0` = `SwiftUI.View.accessibilityIdentifier(_:)`（套在 action = 字段 #7 `onOpen`（FOV 0x2c）的 `Button` 上，`0x1002e02e4 bl Button(action:label:)`）；`0x1002e05b0 ldrsw x8,[x8,#0x38]`（读 `deleteIdentifier`）-> `0x1002e05bc ldp x0,x1,[x8]` -> `0x1002e05d8 bl 0x1009731fc` = `ModifiedContent<...>.accessibilityIdentifier(SS)`（套在「删除」`Button`（`0x1002e0468`）上，同行 `0x1002e0588 bl 0x100973d00 accessibilityLabel`）。=> 「埋点 / telemetry / track」假设**否定** | **闭合** |
| 4 | **U-26-C** `0x1000542e4` 死写的来源级解释 | **部分闭合（原假设被源码否定；来源级「为何生成」仍不能定论）**。① 源码布局公式：`SinglePayloadEnumImplStrategy::completeFixedLayout`（`GenEnum.cpp` L7041-7120）：**`sizeWithTag = payloadTI.getFixedSize().getValue() + extraTagByteCount`**（L7083-7085），`setTaggedEnumBody(IGM, enumTy, payloadSizeInBits, ExtraTagBitCount)`（L1472-1503）把枚举体建成 **`isPacked=true`** 的 `{[payloadBytes x i8], [tagBytes x i8]}` => **单载荷枚举的 tag 紧跟 payload 的 size 之后，不是 stride**；运行时 `swift_initEnumMetadataSinglePayload`（`Enum.cpp` L126 起）同样 `size = payloadSize + getEnumTagCounts(...).numTagBytes`、`stride = alignTo(size, align)`（stride 只是对外步长）。② 对 `EbookLocation`（size 0x41 / stride 0x48）：若它是某单载荷枚举（如 `Optional<EbookLocation>`）的 payload，tag 应在 **0x41**，不在 **0x48** => 「loc+0x48 = 外层单载荷枚举 tag」这一解释**被源码否定**。③ 镜像同形检查：全镜像 `sturb w?, [x29, #-0x38]` 共 7 处（`0x100038dcc / 0x1000542e4 / 0x10009320c / 0x10011327c / 0x100157a2c / 0x100525418 / 0x10059d558`），与 `EbookLocation` 构造同块的只有 `0x1000542e4`（goto）与 `0x100038dcc` 两处；后者前一条 `0x100038dc4 mov w9,#0x1`、`0x100038dc8 strb w9,[sp]`、`0x100038dcc sturb w9,[x29,#-0x38]`，随后在 `sp+0x60` 用同一常量构造 `EbookLocation`（`chapterFraction` tag=1 @sp+0x78、`pdfPoint` payload=0 @sp+0x90、`pdfPoint` tag=1 @sp+0xa0）并 `0x100038df4 bl 0x100035ed4` => **「同一 tag 值写两处、其中一处在 stride 偏移」是这两处的共同形状**，但两处都在 EbookLocation 构造上下文里，没有第二个独立类型的旁证 | **已排除原假设；定论未获** |

## 二、逐条证据

### 2.1 U-26-A：`FieldRecordFlags` 位域（源码 + 镜像交叉，脚本 `r416c_a_flags.py`）

**(a) 头文件定义（`/tmp/rt_dl/Records_ok.h`，逐行）**

```
L32  class FieldRecordFlags {
L33    using int_type = uint32_t;
L34    enum : int_type {
L36      IsIndirectCase = 0x1,      // Is this an indirect enum case?
L39      IsVar = 0x2,               // Is this a mutable `var` property?
L42      IsArtificial = 0x4,        // Is this an artificial field?
       };
L45    int_type Data = 0;
L47    bool isIndirectCase() const { return (Data & IsIndirectCase) == IsIndirectCase; }
L51    bool isVar()          const { return (Data & IsVar) == IsVar; }
L55    bool isArtificial()   const { return (Data & IsArtificial) == IsArtificial; }

L83  template <typename Runtime> class TargetFieldRecord {
L84    const FieldRecordFlags Flags;                    // 记录首 4 B
L86    const TargetRelativeDirectPointer<Runtime, const char> MangledTypeName;  // +0x04 rel32
L87    const TargetRelativeDirectPointer<Runtime, const char> FieldName;        // +0x08 rel32
```
记录 = `Flags@+0` + `MangledTypeName@+4` + `FieldName@+8` = **12 B**，与镜像 FD 的 `FieldRecordSize=12`、`GenReflection.cpp` L902 `B.addInt32(flags.getRawValue())` / L915 `static const uint32_t FieldRecordSize = 12;` 一致。

**(b) 置位唯一来源（`/tmp/irgen_dl/GenReflection.cpp`）**

```
L902   B.addInt32(flags.getRawValue());          // FieldRecord 首 4 B = flags
L935   void addField(Field field) {
L937     reflection::FieldRecordFlags flags;     // 默认 0
L938     bool isLet = false;
L940     switch (field.getKind()) {
L941     case Field::Var: { auto var = field.getVarDecl(); isLet = var->isLet(); break; }
L946     case Field::DefaultActorStorage:                 flags.setIsArtificial(); break;
L951     case Field::NonDefaultDistributedActorStorage:   flags.setIsArtificial(); break;
L955     flags.setIsVar(!isLet);
L957     addField(flags, field.getInterfaceType(IGM), field.getName());
L983   void addField(const EnumDecl *enumDecl, const EnumElementDecl *decl, bool hasPayload) {
L985     reflection::FieldRecordFlags flags;     // 默认 0，只可能置 0x1
L987     if (hasPayload && (decl->isIndirect() || enumDecl->isIndirect()))
L988       flags.setIsIndirectCase();
```
=> 结构体/类字段：`let` -> 0x0，`var` -> 0x2；人造存储（`$defaultActor`）-> 0x2|0x4 = 0x6；枚举 case：只可能 0x0 或 0x1。

**(c) 三个 Ebook 类型实测（`r416c_a_flags.out`）**

| 类型 | desc | FD | 逐字段 flags |
| --- | --- | --- | --- |
| `EbookCatalogEntry` | `0x1009d7d58`（Kind=0 Struct，RecSize 12，Num 6） | `0x100aa2f74` | `id` 0x0 / `title` 0x0 / `section` 0x0 / `depth` 0x2 / `fragment` 0x2 / `pdfPoint` 0x2 |
| `EbookLocation` | `0x1009d737c`（Struct，Num 5） | `0x100aa1f30` | `section` / `fraction` / `chapterFraction` / `fragment` / `pdfPoint` 全 0x2 |
| `EbookBookmark` | `0x1009d7830`（Struct，Num 4） | `0x100aa25c0` | `id` / `location` / `label` / `createdAt` 全 0x2 |

**(d) 全镜像 `__swift5_fieldmd`（0x100aa1cb4, size 0x13150）扫描：1202 个 FieldDescriptor / 4562 条 FieldRecord**

```
flags=0x0  count=2667  未置位（let）      首次: FD 0x100aa1cb4 kind=1 rec[0] "lock"
flags=0x1  count=12    IsIndirectCase     首次: FD 0x100aaf0c0 kind=3 rec[0] "id"
flags=0x2  count=1860  IsVar              首次: FD 0x100aa1cb4 kind=1 rec[1] "entries"
flags=0x6  count=23    IsVar+IsArtificial 首次: FD 0x100aa3d54 kind=1 rec[0] "$defaultActor"
按 Kind：
  kind=0 (Struct)           : 0x0:1299, 0x2:980
  kind=1 (Class)            : 0x0:478,  0x2:554, 0x6:23   <- 0x6 只在此
  kind=2 (Enum)             : 0x0:777                     <- 无一条 0x2（与 L983-989 一致）
  kind=3 (MultiPayloadEnum) : 0x0:57,   0x1:12            <- 0x1 只在此（间接 case）
  kind=7 (ObjCClassProtocol): 0x0:56,   0x2:326
```
=> 四个取值都各有实物落点；**没有单独 0x4 的记录**（`IsArtificial` 总和 `IsVar` 同现，因 L955 无条件 `setIsVar(!isLet)` 而合成字段不是 `let`）。

### 2.2 U-26-D：`BookFormat`（脚本 `r416c_a_flags.py` + `r416c_d_bookformat.py`，产物 `r416c_d_bookformat.out`）

**(a) 描述符 + case 表**

```
desc 0x1009d9118 raw (0x28 B):
  52 00 00 00 48 e1 ff ff bb 85 fa ff f0 a1 7f ff
  e8 c2 0c 00 00 00 00 00 07 00 00 00 51 00 00 00
  flags=0x00000052 kind=18(Enum)  name=BookFormat  NumFields(desc)=0  FOVOff=0x7
  +0x04 Parent rel32=-7864 -> 0x1009d7264 ; +0x0c AccessFn -> 0x1001d3314
  +0x10 Fields rel32=836328 -> FD 0x100aa5410
FD 0x100aa5410 header: 42 59 f4 ff 00 00 00 00 02 00 0c 00 07 00 00 00
  Kind=2(Enum)  FieldRecordSize=12  NumFields=7
  tag 0 -> rec @0x100aa5420 flags=0x0 type rel=0  name "txt"
  tag 1 -> rec @0x100aa542c flags=0x0 type rel=0  name "pdf"
  tag 2 -> rec @0x100aa5438 flags=0x0 type rel=0  name "epub"
  tag 3 -> rec @0x100aa5444 flags=0x0 type rel=0  name "markdown"
  tag 4 -> rec @0x100aa5450 flags=0x0 type rel=0  name "mobi"
  tag 5 -> rec @0x100aa545c flags=0x0 type rel=0  name "azw"
  tag 6 -> rec @0x100aa5468 flags=0x0 type rel=0  name "azw3"
```
全部 case `MangledTypeName rel = 0`（无载荷）+ `flags = 0x0`（枚举 case 永不置 0x2，见 §2.1(b)）。

**(b) md / VWT（1 字节判别器 / 7 个合法状态）**

```
rebase 到 desc 0x1009d9118 的槽: 0x100b18008（__got 内不可用）, 0x100b26e10
md = 0x100b26e08 : word0 = 0x201 ; md+8 槽 0x100b26e10 fixup -> 0x1009d9118
md-8 槽 0x100b26e00 fixup -> VWT 0x100b26d88
VWT 0x100b26d88:
  +0x00..+0x30 = 7 个 value witness 函数指针
  +0x40 = 1            (size)
  +0x48 = 1            (stride)
  +0x50 = 0x00200000   (flags)
  +0x54 = 0xf9 = 249   (extraInhabitantCount = 256 - 7)
```
`NoPayloadEnumImplStrategyBase::getFixedSize()` = `(getDiscriminatorType()->getBitWidth()+7)/8`（`GenEnum.cpp` L963-965）=> 7 个 case 只需 3 bit -> **1 B**，与 size=1 MATCH；249 = 256-7 反证「恰好 7 个合法状态」。

**(c) 判别器序 = 声明序（源码）**

```
/tmp/irgen_dl/GenEnum.cpp
L1208  int64_t getDiscriminatorIndex(EnumElementDecl *elt) const override {
L1209    // The elements are assigned discriminators in declaration order.
L1210    return getTagIndex(elt);
L1211  }
```
（L1316 的另一份 `getDiscriminatorIndex` 重写只用于 C-compatible 显式 raw value 枚举，BookFormat 的 7 个 case 不带 `= n`，走 L1208。）

**(d) 代码侧 switch（`0x1000539b0`，取自 `r414a_d_539b0_a.txt`）**

```
100053ab0: mov  x0,#0 ; bl 0x1001bf3b0        ; Book.Ma
100053ab8: ldrsw x8,[x0,#0x5c]                ; Book FOV[19] = Book.format 的偏移槽
100053abc: ldrb  w8,[x28,x8]                  ; self.book.format.rawValue
100053ac0: cmp  w8,#0x2 ; b.le 0x100053ae4
100053ac8: cmp  w8,#0x4 ; b.gt 0x100053afc
100053ad0: cmp  w8,#0x3 ; b.ne 0x100053b34    ; ==3 -> "MD"
100053adc: mov  w0,#0x444d                    ; "MD"
100053ae4: cbz  w8,0x100053b14                ; ==0 -> "TXT"
100053ae8: cmp  w8,#0x1 ; b.ne 0x100053b24    ; ==2 -> "EPUB"
100053af0: (==1) mov x0,#-0x1d00000000000000 ; bl 0x100976d00 bridgeObjectRelease ; b 0x100053b78  ; PDF 短路
100053afc: cmp  w8,#0x5 ; b.ne 0x100053b44    ; >5 -> "AZW3"
100053b04..b0c: mov w0,#0x5a41 ; movk w0,#0x57,lsl#16    ; "AZW"
100053b14..b1c: mov w0,#0x5854 ; movk w0,#0x54,lsl#16    ; "TXT"
100053b24..b2c: mov w0,#0x5045 ; movk w0,#0x4255,lsl#16  ; "EPUB"
100053b34..b3c: mov w0,#0x4f4d ; movk w0,#0x4942,lsl#16  ; "MOBI"
100053b44..b4c: mov w0,#0x5a41 ; movk w0,#0x3357,lsl#16  ; "AZW3"
100053b54..b5c: mov w2,#0x4450 ; movk w2,#0x46,lsl#16    ; 比较串 rhs "PDF"
100053b64: bl 0x100975ea8 (stringCompareWithSmolCheck)   ; tbz w24,#0 -> 0x100053c6c
```

**逐项对照表（MATCH 7/7）**

| raw | case（FD 序） | 代码侧字面量 | 补证26 推断 | 判 |
| --- | --- | --- | --- | --- |
| 0 | `txt` | `0x5854 | 0x54<<16` = "TXT"（@0x100053b14） | TXT | MATCH |
| 1 | `pdf` | 直接跳 `0x100053b78`（PDF 分支，不经比较）| PDF | MATCH |
| 2 | `epub` | `0x5045 | 0x4255<<16` = "EPUB"（@0x100053b24） | EPUB | MATCH |
| 3 | `markdown` | `0x444d` = "MD"（@0x100053adc） | MD | MATCH |
| 4 | `mobi` | `0x4f4d | 0x4942<<16` = "MOBI"（@0x100053b34） | MOBI | MATCH |
| 5 | `azw` | `0x5a41 | 0x57<<16` = "AZW"（@0x100053b04） | AZW | MATCH |
| 6 | `azw3` | `0x5a41 | 0x3357<<16` = "AZW3"（@0x100053b44），即 `>5` 的 default 分支 | AZW3 | MATCH |

注：代码侧是「`>5` 才落 AZW3」，因为编译器知道枚举只有 7 个合法状态（raw 7..255 不可表示），default 等价于 case 6。

### 2.3 U-24-B：两条串的落点与消费方（脚本 `r416c_b_consumer.py`，产物 `r416c_b_consumer.out`）

**(a) 落点类型：`SavedTextRow`（不是 `EPUBMarksLibraryView`）**

```
desc 0x1009da85c  flags=0x00010051（mi=1，resilient） kind=17(Struct)  name=SavedTextRow
                  NumFields=11   FieldOffsetVectorOffset=0x2   AccessFn -> 0x1002f33b4 (SavedTextRow.Ma)
FD  0x100aa7978   Kind=0(Struct)  FieldRecordSize=12  NumFields=11
  #0  title             flags=0x0   'SS'    (String)
  #1  excerpt           flags=0x0   'SS'    (String)
  #2  note              flags=0x0   'SSSg'  (String?)
  #3  createdAt         flags=0x0   <SR2 ...>  (Date)
  #4  primaryColor      flags=0x0   <SR2 ...>  (Color)
  #5  secondaryColor    flags=0x0   <SR2 ...>  (Color)
  #6  dividerColor      flags=0x0   <SR2 ...>  (Color)
  #7  onOpen            flags=0x0   'yyc'   (() -> Void)
  #8  onDelete          flags=0x0   'yycSg' (() -> Void)?
  #9  openIdentifier    flags=0x2   'SS'    (String, var)
  #10 deleteIdentifier  flags=0x2   'SS'    (String, var)
md 0x100b79cb0 (word0=0x200；md+8 槽 0x100b79cb8 fixup -> desc 0x1009da85c)
```
mi=1 ⇒ md+0x10 起的 FOV 由运行期完成函数填写（本轮未追），但 **槽下标 i = md+0x10+4i** 不变：`ldrsw x8,[md,#0x34]` = 字段 #9、`[#0x38]` = 字段 #10。

**(b) 生产者 1 = `0x10008e658..0x10008edf0`（补证24 称的 "闭包构造体"）：它构造的是 `SavedTextRow`**

- sret：`0x10008e68c stur x8,[x9,#-0x100]`（x9 = x29-0xc0 ⇒ 落 `x29-0x1c0`），末尾 `0x10008ec94 ldur x19,[x9,#-0x100]` 取回作目标缓冲。
- `0x10008ecbc bl 0x1002f33b4` ⇒ **x20 = SavedTextRow md**，随后逐字段落盘：

```
10008ecf0  ldrsw x8,[x20,#0x20] ; 10008ecfc str  x9,[x19,x8]     ; 字段 #4 primaryColor
10008ed00  ldrsw x8,[x20,#0x24] ; 10008ed0c str   *                ; 字段 #5 secondaryColor
10008ed10  ldrsw x8,[x20,#0x28] ; 10008ed1c str   *                ; 字段 #6 dividerColor
10008ed20  ldrsw x8,[x20,#0x2c] ; 10008ed38 stp  x10,x9,[x8]      ; 字段 #7 onOpen   = {0x1000c0f60, boxA}
10008ed3c  ldrsw x8,[x20,#0x30] ; 10008ed4c stp  x9,x22,[x8]      ; 字段 #8 onDelete = {0x1000c138c, boxB}
10008ed50  ldrsw x8,[x20,#0x34] ; 10008ed58 stp  x27,x28,[x8]     ; 字段 #9 openIdentifier   ← 串 1
10008ed5c  ldrsw x8,[x20,#0x38] ; 10008ed64 stp  x21,x24,[x8]     ; 字段 #10 deleteIdentifier ← 串 2
```
- 两个闭包盒（`0x10008eab8 bl _swift_allocObject` md **0x100b210d98** → boxA；`0x10008eb30` md **0x100b210dc0** → boxB），捕获经 `0x10002962c`（outlined「`blr x2`（Ma）→ `[md-8]`→VWT+0x20 = initializeWithTake」的三参助手，本体见 `0x10002962c..0x10002966c`）：
  - 首捕获：`0x10008ea34 adrp x20,0x1000ab000 ; 0x10008ea38 add x20,x20,#0x698` = **0x1000ab698 = `EPUBMarksLibraryView.Ma`** ⇒ **EPUBMarksLibraryView 值**；
  - 次捕获：`0x10008eae0 adrp x19,0x10002a000 ; 0x10008eae4 add x19,x19,#0xac4` = **0x10002aac4 = `EbookBookmark.Ma`** ⇒ **EbookBookmark 值**；
  - boxB 同（`0x10008eb40 mov x2,x20` / `0x10008eb54 mov x2,x19`）。
  ⇒ **闭包盒内容 = {EPUBMarksLibraryView, EbookBookmark}，盒里没有字符串。**

**(c) 两条串的生成（`r416c_b_8e658.txt` 第 326–390 行，`r408a_fn` 注解原文）**

```
10008eb70  mov  w0,#0x15                       ; StringGuts.grow(21)
10008eb74  bl   _$ss11_StringGutsV4growyySiF
10008eb84  adrp x8,0x1009b2000 ; add x8,x8,#0xe70   ;; CSTR 'epub.bookmark.open.'  = 0x1009b2e70 (len 19)
10008eb8c  sub  x8,x8,#0x20 ; 10008eb90 orr x8,x8,#0x8000000000000000   ; Swift 小串编码（字面量-0x20，顶位置 1）
10008eb94  mov  x21,#0x13 ; 10008eb98 movk x21,#0xd000,lsl#48           ; count=19 + 小串 flags
10008ebb0  bl   _$s10Foundation4UUIDVMa ; 10008ebd0 bl 0x100026200 (UUID: CustomStringConvertible 一致性)
10008ebe4  bl   _$ss23CustomStringConvertibleP11descriptionSSvgTj       ; UUID.description
10008ebf0  bl   _$sSS6appendyySSF                                        ; 拼接
10008ec1c  mov  w0,#0x17 ; 10008ec20 bl grow ; 10008ec34 add x8,x8,#0xe90 ;; CSTR 'epub.bookmark.delete.' = 0x1009b2e90 (len 21)
10008ec40  add  x9,x21,#0x2                                              ; count = 19+2 = 21
```

**(d) 消费方 = `0x1002dffbc..0x1002e073c`（SavedTextRow 行体构造器）**

```
1002e0280  bl   0x1002f33b4                     ; SavedTextRow.Ma -> x28 = md (1002e0284 mov x28,x0)
1002e0288  ldrsw x8,[x0,#0x2c]                  ; 字段 #7 onOpen -> Button 的 action
1002e02e4  bl   _$s7SwiftUI6ButtonV...action5label...  ; Button(action:label:)  ← 按钮 1（打开）
1002e0390  ldrsw x8,[x28,#0x34]                 ; 字段 #9 openIdentifier
1002e0398  ldp  x20,x27,[x8]                    ; String 两字
1002e03e0  bl   0x100973dc0                     ; View.accessibilityIdentifier(_:)   ★消费点 1
1002e03fc  ldrsw x8,[x28,#0x30]                 ; 字段 #8 onDelete（Optional 闭包）
1002e0404  ldr  x21,[x8] ; 1002e0408 cbz x21,0x1002e062c   ; onDelete == nil ⇒ 整个删除按钮被跳过
1002e0468  bl   Button(action:label:)            ; ← 按钮 2（删除）
1002e0588  bl   0x100973d00                     ; View.accessibilityLabel(_:)
1002e05b0  ldrsw x8,[x8,#0x38]                  ; 字段 #10 deleteIdentifier
1002e05bc  ldp  x0,x1,[x8]                      ; String 两字
1002e05d8  bl   0x1009731fc                     ; ModifiedContent.accessibilityIdentifier(SS) ★消费点 2
```
stub 符号：`0x100973dc0 = _$s7SwiftUI4ViewPAAE23accessibilityIdentifieryAA15ModifiedContentVyxAA31AccessibilityAttachmentModifierVGSSF`；`0x1009731fc = _$s7SwiftUI15ModifiedContentVA2A31AccessibilityAttachmentModifierVRs_rlE23accessibilityIdentifieryACyxAEGSSF`。

**(e) `SavedTextRow.Ma`（0x1002f33b4）全部 7 个 bl 调用点（`r416c_b_consumer.out` (2) 段）**

| 函数 | Ma@ | StringGuts.grow | accessibility API | 判 |
| --- | --- | --- | --- | --- |
| `0x10008e658` | `0x10008ecbc` | 2 处 | 0 | **生产者 1**（串 1/2 写 #9/#10） |
| `0x10008f1f4` | `0x10008f36c` | 2 处 | 0 | **生产者 2**（同形；`0x10008f818`/`0x10008f824` 把 x22,x23 / x20,x21 写 #9/#10） |
| `0x1002d5418` | `0x1002d5524` | 0 | 0 | 生产者 3：`0x1002d5850 mov x9,#-0x2000000000000000 ; 0x1002d5854 stp xzr,x9,[x8]`（#9）、`0x1002d5860`（#10）⇒ **写空串** |
| `0x1002d618c` | `0x1002d629c` | 0 | 0 | 生产者 4：`0x1002d65f0`/`0x1002d65fc`（#9）、`0x1002d6600`/`0x1002d6608`（#10）同样写空串；另有一处 `0x1002d6314 ldrsw x8,[x25,#0x34]` 的槽读（基址 x25 的 md 归属待核） |
| `0x1002dfdc8` | `0x1002dfe88` | 0 | 0 | 未碰 #9/#10（只 `[x0,#0x2c]/[#0x24]/[#0x28]`） |
| **`0x1002dffbc`** | `0x1002e0280` | 0 | **2 处** | **消费者（accessibilityIdentifier）** |
| `0x1002e09f0` | `0x1002e0b60` | 0 | 0 | 未碰 #9/#10（读 #4/#5，正文文本） |

⇒ **两条串的语义 = 「书签行的『打开』按钮 / 『删除』按钮的 accessibilityIdentifier」，用于 XCUITest 与辅助功能；全链路无任何 track/埋点调用（两个生产者函数与消费者函数的 bl 清单里都没有 telemetry 符号）。**

### 2.4 U-26-C：`0x1000542e4` 的来源级解释（源码公式 + 镜像同形检查）

**(a) 单载荷枚举的 tag 偏移公式（IRGen 固定布局路径）**

```
/tmp/irgen_dl/GenEnum.cpp  L7041 SinglePayloadEnumImplStrategy::completeFixedLayout(...)
L7077    setTaggedEnumBody(TC.IGM, enumTy,
L7078                     payloadTI.getFixedSize().getValueInBits(),   // payload 位数
L7079                     ExtraTagBitCount);
L7081    // The enum has the alignment of the payload. The size includes the added
L7082    // tag bits.
L7083    auto sizeWithTag = payloadTI.getFixedSize().getValue();
L7084    unsigned extraTagByteCount = (ExtraTagBitCount+7U)/8U;
L7085    sizeWithTag += extraTagByteCount;
...
L7110    getFixedEnumTypeInfo(enumTy, Size(sizeWithTag), spareBits.build(), alignment, ...);

L1472    void setTaggedEnumBody(IRGenModule &IGM, llvm::StructType *bodyStruct,
L1473                           unsigned payloadBits, unsigned extraTagBits) {
L1479      auto payloadArrayTy = llvm::ArrayType::get(IGM.Int8Ty, (payloadBits+7U)/8U);
L1482      SmallVector<llvm::Type*, 2> body;
L1487      if (payloadBits > 0) body.push_back(payloadArrayTy);
L1491      if (extraTagBits > 0) {
L1496        auto extraTagArrayTy = llvm::ArrayType::get(IGM.Int8Ty, extraTagSize.getValue());
L1498        body.push_back(extraTagArrayTy);
           }
L1502      bodyStruct->setBody(body, /*isPacked*/true);      // ← packed：tag 紧贴 payload 的 size
```
⇒ **单载荷枚举（payload 无 spare bits 时）的 tag 偏移 = payload 的 size（enum body 是 packed 的 `[payloadBytes][tagBytes]`），与 stride 无关。**

**(b) 运行时同结论（`swift_initEnumMetadataSinglePayload`）**

```
/tmp/rt_dl/Enum.cpp  L126  swift::swift_initEnumMetadataSinglePayload(self, layoutFlags, payloadLayout, emptyCases)
L131    size_t payloadSize = payloadLayout->size;
L133    unsigned payloadNumExtraInhabitants = payloadLayout->getNumExtraInhabitants();
L139    if (payloadNumExtraInhabitants >= emptyCases) { size = payloadSize; ... }
L142    else { size = payloadSize + getEnumTagCounts(payloadSize,
L143                              emptyCases - payloadNumExtraInhabitants,
L144                              1 /*payload case*/).numTagBytes; }
L155    auto rawStride = llvm::alignTo(size, align);
L156    layout.stride = rawStride == 0 ? 1 : rawStride;
```
⇒ 运行期也是「tag 追加在 payload 的 size 之后」，**stride = alignTo(size, align)** 只是对外步长（`EbookLocation`：size 0x41 ⇒ stride 0x48）。

**(c) 应用到 `0x1000542e4`**

- `EbookLocation`（VWT 0x100b1e790）：size = 0x41，stride = 0x48。若它是某单载荷枚举（如 `Optional<EbookLocation>`）的 payload，则 tag 必在 **0x41**（`loc_base+0x41 = x29-0x3f`），**不会**在 0x48（`x29-0x38`）。
- `0x1000542e4 sturb w9,[x29,#-0x38]` 落点 `= (x29-0x80) + 0x48 = loc + stride`，**与源码公式不符** ⇒ 该解释（外层单载荷枚举 tag）**被否定**。

**(d) 镜像同形检查**

```
$ rg -n 'sturb\s+w[0-9]+,\s*\[x29, #-0x38\]' full.asm      → 7 处
100038dcc  sturb w9,  [x29, #-0x38]
1000542e4  sturb w9,  [x29, #-0x38]     ← 本条目
10009320c  sturb w15, [x29, #-0x38]
10011327c  sturb w8,  [x29, #-0x38]
100157a2c  sturb w4,  [x29, #-0x38]
100525418  sturb w0,  [x29, #-0x38]
10059d558  sturb w19, [x29, #-0x38]
```
与本类 `EbookLocation` 构造同块出现的只有 `0x1000542e4` 与 `0x100038dcc` 两处。后者上下文（`full.asm` L54100-54120）：

```
100038da0..db4  ldp q0,q1,[sp,#0x20] -> stp q0,q1,[x29,#-0x80] ; …[x29,#-0x60] ; …[x29,#-0xa0]
100038db8  sub x0,x29,#0xa0 ; 100038dbc bl 0x10002aa54
100038dc0  ldur x8,[x29,#-0x90]                 ; = 前面 State.wrappedValue.getter（100038d9c bl 0x1009740e4）结果里的 location.section
100038dc4  mov  w9,#0x1
100038dc8  strb w9,[sp]
100038dcc  sturb w9,[x29,#-0x38]                ; 同值第二次写（落点相对基址未逐槽定）
100038dd0  str  x8,[sp,#0x60]                   ; EbookLocation.section
100038dd4  str  d8,[sp,#0x68]                   ; .fraction
100038dd8  str  xzr,[sp,#0x70]                  ; .chapterFraction payload
100038ddc  strb w9,[sp,#0x78]                   ; .chapterFraction tag = 1 (nil)
100038de0  movi.16b v0,#0x0 ; 100038de4 stp q0,q0,[sp,#0x80]   ; .fragment = 0 / .pdfPoint payload = 0
100038de8  strb w9,[sp,#0xa0]                   ; .pdfPoint tag = 1 (nil)
100038dec  add  x0,sp,#0x60 ; 100038df4 bl 0x100035ed4   ; 传 EbookLocation（0x100035ed4 是 0x1000ad2d4 的 4 个调用者之一）
```
⇒ 「同一 tag 常量写两处，其中一处落在 stride 偏移」是这两处共有的形状，**但两处都在 `EbookLocation` 构造/传参上下文**，没有第二种类型做旁证；`0x100038dcc` 的基址（`x29-0x38` 相对栈上哪个对象）本轮未逐槽确认。

## 三、更正

| # | 旧说法（来源） | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| C-27-1 | 补证24 §2.2(a) 表：「两次 `swift_allocObject` … 两条串也只是被 `String.append(UUID.description)` 拼好后**塞进闭包上下文盒**」；并把 `0x2c/0x30/0x34/0x38` 这四个 FOV 槽当成 `EPUBMarksLibraryView` 的字段 | **更正**：`0x10008e658` 的 sret 产物是 **`SavedTextRow`**（desc `0x1009da85c`，11 字段），`x20` 在 `0x10008ecbc bl 0x1002f33b4` 之后 = **SavedTextRow md**（此前 x20 = EbookBookmark md，见 `0x10008e698 mov x20,x0`）。两条串写进 **SavedTextRow 字段 #9 `openIdentifier` / #10 `deleteIdentifier`**（`0x10008ed50..0x10008ed64`）；两个闭包盒（md `0x100b210d98` / `0x100b210dc0`）只捕获 **{EPUBMarksLibraryView, EbookBookmark}**，盒内没有字符串。闭包对 `{0x1000c0f60, boxA}` / `{0x1000c138c, boxB}` 分别落到 SavedTextRow 字段 #7 `onOpen` / #8 `onDelete` | §2.3(a)(b)(e) |
| C-27-2 | 补证26 §四 U-26-C 的假设「Swift 对非 resilient 单载荷枚举的 tag 偏移**可能 = stride**」 | **更正（否定）**：源码 `GenEnum.cpp` L7077-7085 + L1472-1503（body 为 `isPacked=true` 的 `[payloadBytes][tagBytes]`）与运行时 `Enum.cpp` L126-156（`size = payloadSize + numTagBytes`，`stride = alignTo(size, align)`）都表明 **tag 紧跟 payload 的 size**；`loc+0x48`（= stride）不可能承载外层单载荷枚举 tag | §2.4(a)(b)(c) |
| C-27-3 | 补证26 §2.1(b) 注：「`flags=0x2`（depth/fragment/pdfPoint）与 `0x0` 的系统语义本轮未单独取证，仅记录差异」 | **已取证**：`0x2 = IsVar`（可变 `var`），`0x0` = 未置位（`let`）；另有 `0x1 = IsIndirectCase`、`0x4 = IsArtificial`（镜像里以 `0x6 = IsVar|IsArtificial` 出现，只在 `$defaultActor` 这类人造存储上）。⇒ `EbookCatalogEntry` 的 `id/title/section = let`，`depth/fragment/pdfPoint = var` | §2.1(a)(b)(c)(d) |
| C-27-4 | 补证24 §2.2(a) 的行文「`0x10008ee54 ldrsw x8,[x0,#0x2c]`（字段 #7 `_dismiss`）」 | **该结论不改**（该处基址 x0 来自 `0x1000ab698` = `EPUBMarksLibraryView.Ma`，字段 #7 = `_dismiss` 成立）；但补一条口径更正：**同一个立即数 `0x2c` 在 `0x10008e658` 里是 `SavedTextRow` 的字段 #7（`onOpen`）**，两函数 md 不同，FOV 槽不可互抄。另外 `EPUBMarksLibraryView` 的 md 在 `0x10008e658` 里只用于两个闭包盒的首捕获（`0x10008ea38` = `0x1000ab698`），不再做 FOV 写 | §2.3(b)(e) |
| C-27-5 | （本轮无工具口径更正） | 本轮未改任何工具；`r408a_fn.py` 的 `adrp+add` 注解仍可靠，本报告两条串的落点即由它的 `;; CSTR '…'` 注解得来 | — |

## 四、未证实

| 编号 | 项 | 现状 | 下一步（可执行） |
| --- | --- | --- | --- |
| U-27-A | `0x1000542e4` 死写的「来源级」定论（为什么编译器会生成它） | **仍未证实**。已排除：外层单载荷枚举的 tag（§2.4 源码否定）。剩余候选（推断，非结论）：(i) 帧槽合并（stack slot coalescing）让某个被 SROA 删剩 1 字节的临时与 `loc` 尾部邻接槽重叠；(ii) 同一 `CGPoint?` tag 值的两次 SSA store 落到两个 alloca，其中一个 alloca 其余写全被删 | ① 造最小 Swift 源（`struct EbookLocation{…; var pdfPoint: CGPoint?}` + `func goto(_ l: EbookLocation)`，实参取自 `EbookCatalogEntry.pdfPoint`）用同版本工具链编译，比对该类 byte-store；② lldb 在 `0x1000542e4` 之后监视 `x29-0x38` 是否被读 |
| U-27-B | `0x100038dcc` 的 `sturb w9,[x29,#-0x38]` 的基址（属栈上哪个对象） | 未逐槽确认（只知与 `0x1000542e4` 同常量同偏移，且同函数在 `sp+0x60` 造 `EbookLocation` 后 `bl 0x100035ed4`） | `r313_slots.py 0x100038c00 0x100038e10` |
| U-27-C | `SavedTextRow` 的静态 md FOV（mi=1；md `0x100b79cb0` 只露出 `0x0, 0x10, 0x20` 三个占位，全部字段偏移在运行期由完成函数填） | 静态不可得（resilient）。本轮靠「槽下标 i = md+0x10+4i」+ 字段名 `openIdentifier`/`deleteIdentifier` 直接命中，结论不依赖运行期值 | lldb 打印 `md 0x100b79cb0` 的 `[md+0x10 .. md+0x3c]` 24 个 u32 |
| U-27-D | `0x1002d618c` 里 `0x1002d6314 ldrsw x8,[x25,#0x34]` 的基址 md 归属（是否 SavedTextRow） | 未核（x25 未追到 Ma 调用；该函数已知还会在 `0x1002d65f0/0x1002d6600` 往 SavedTextRow 的 #9/#10 写空串） | 回看 `0x1002d618c` 前缀（`0x1002d61bc bl 0x1001bca64`）定 x25 的类型 |
| U-27-E | `SavedTextRow` 行由哪个 SwiftUI 容器/ForEach 消费 | 未追（不属本轮点名） | 已定位 7 个 `SavedTextRow.Ma` 调用点（§2.3e），可从 `0x1002dffbc` 的调用者继续 |
| U-27-F | `BookFormat` 是否另有 `RawRepresentable`/`CaseIterable` 一致性（raw 值的第二证据） | 未取（desc 的 conformance 段本轮未读）；但「无载荷枚举 + 1 B 判别器 + xi=249 + 声明序」三者已足 | `r412c_desc.py 0x1009d9118` 的 conformance 列表 |
| U-23-B | 同补证26（`Environment<DismissAction>.Content` / `<ScenePhase>.Content` size/stride） | 未证实（lldb 域），本轮未触碰 | lldb 断 `0x1000aa8c4` / `0x1000aa900` 读 `$x8` |
| ~~U-24-B~~ | 两条串的消费方 | **本轮闭合，转出未证实**（= accessibilityIdentifier，见 §一 #3 / §2.3） | — |

## 五、本轮新脚本与产物（前缀 `r416c_`，全部在 `/tmp/txtr/`）

| 文件 | 用途 | 用法 |
| --- | --- | --- |
| `r416c_a_flags.py` | **U-26-A + U-26-D 脚本**：`EbookCatalogEntry`/`EbookLocation`/`EbookBookmark` 逐字段 FieldRecord flags；全镜像 `__swift5_fieldmd`（0x100aa1cb4+0x13150）扫 FieldDescriptor → 统计 flags 取值分布（0x0/0x1/0x2/0x6）与按 Kind 分布；`BookFormat`（desc 0x1009d9118）7 条 case 名序 | `python3 r416c_a_flags.py` |
| `r416c_a_flags.out` | 上述输出（1202 FD / 4562 记录；`0x1` 只在 kind=3、`0x6` 只在 kind=1 rec[0] `$defaultActor`；BookFormat cases txt/pdf/epub/markdown/mobi/azw/azw3） | — |
| `r416c_d_bookformat.py` | **U-26-D 脚本**：desc 0x1009d9118 的 md 候选（`word0=0x201`）→ md-8 槽 fixup → VWT 0x100b26d88 的 size/stride/flags/xi（1/1/0x00200000/0xf9）；7 条 case 记录；代码侧 switch 立即数清单 + 小串字面量解码（`0x5854|0x54<<16='TXT'` 等） | `python3 r416c_d_bookformat.py` |
| `r416c_d_bookformat.out` | 上述输出（含 `字面量解码: 'TXT' 'EPUB' 'MD' 'MOBI' 'AZW' 'AZW3' / rhs 'PDF'`） | — |
| `r416c_b_consumer.py` | **U-24-B 脚本**：读 `SavedTextRow`（desc 0x1009da85c）FD 11 字段；扫 `full.asm` 找 `SavedTextRow.Ma`（0x1002f33b4）全部 `bl` 调用点并归到 `r176_fstarts` 函数，列出各函数内 `accessibilityIdentifier`（`0x100973dc0`/`0x1009731fc`）stub 调用与 `StringGuts.grow` 调用；确认两条 cstring 长度（19/21） | `python3 r416c_b_consumer.py` |
| `r416c_b_consumer.out` | 上述输出（7 个 Ma 调用点；唯一带 accessibility 调用的是 fn `0x1002dffbc`，2 处） | — |
| `r416c_b_8e658.txt` | `r408a_fn.py 0x10008e658 0x10008edf0`：SavedTextRow 构造体全段 486 行（两条串的 `;; CSTR '…'` 注解、两次 `_swift_allocObject`、`0x10008ed50/0x10008ed5c` 的 #9/#10 槽写） | `python3 r408a_fn.py 0x10008e658 0x10008edf0` |
| `r416c_b_f2e0_open.txt` | `r408a_fn.py 0x1002e0360 0x1002e0420`：**消费点 1**（`0x1002e0390 ldrsw [#0x34]` → `0x1002e03e0 bl 0x100973dc0` `View.accessibilityIdentifier`） | 同左 |
| `r416c_b_f2e0_del.txt` | `r408a_fn.py 0x1002e0570 0x1002e05f0`：**消费点 2**（`0x1002e0588 accessibilityLabel` → `0x1002e05b0 ldrsw [#0x38]` → `0x1002e05d8 bl 0x1009731fc` `ModifiedContent.accessibilityIdentifier`） | 同左 |
| `r416c_b_f8f7a0.txt` | `r408a_fn.py 0x10008f7a0 0x10008f978`：生产者 2（fn `0x10008f1f4`）尾部（`0x10008f818`/`0x10008f824` 往 #9/#10 写 → `0x10008f8d8 bl contextMenu`） | 同左 |
| `r416c_b_f2d5840.txt` | `r408a_fn.py 0x1002d5820 0x1002d5934`：生产者 3（fn `0x1002d5418`）往 #9/#10 写空串（`0x1002d5850 mov x9,#-0x2000000000000000 ; 0x1002d5854 stp xzr,x9,[x8]`） | 同左 |
**复用未改动的工具/索引**：`r413c_fmd.py`（desc/FD/FieldRecord 直读）、`r408a_fn.py`（区间注解 + `;; CSTR '…'`）、`r313_slots.py`、`r176_fstarts.json`（唯一边界来源）、`r171_fixups.pkl`、`r313_mdacc.json`（Ma -> 类型名）、`r368_stubmap.json`（stub 符号）——本轮全部只读复用，未改一行。
 （本轮脚本清单结束）
