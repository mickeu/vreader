# TOC 目录跳转专项 · 补证22（第 390 轮 A）

> 承接：`TOC目录跳转专项-补证21.md`（第 319 轮）§五 未证实（U-18-G / `EbookBookmark` size-stride / 3 个数组元素类型名 / `Environment<Value>.Content` 尺寸）。
> 本轮点名 4 条，逐条取证。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，反汇编 `/tmp/txtr/full.asm`，函数边界 `/tmp/txtr/r176_fstarts.json`。

## 一、方法与工具

- 布局引擎：`r387c_fov.py desc <hex>`（Metadata.cpp `swift_initStructMetadata` → `performBasicLayout`：`size=roundUp(size,align_i); FOV[i]=size; size+=size_i; alignMask=max(...); stride=roundUp(size,alignMask+1)`）。
- 类型名/字段表：`r385b_ty.py --fields`、`r377_tbl.py`。
- 锚点回验：`r387c_fov.py` 的 108 个 `bl 0x1000a1a40` → `ldrsw xN,[x0,#imm]` 锚点（本轮实测其判别力边界，见 §3.3）。
- 静态 metadata 的 FOV 直读法：`r171_fixups.pkl` 的 rebase 表里反查「rebase 目标 == 描述符」的槽 `s` ⇒ `kind = u32(s-8)`（须 `==0x200`=Struct），`VWT = FIX[s-0x10][1]`（`VWT+0x40`=size、`+0x48`=stride、`+0x50`=flags、`+0x54`=extraInhabitants），**FOV 向量基址 = `s + u32(desc+0x18)*4`**（`desc+0x18` = fieldOffsetVectorOffset，word 单位）。mi=1（completer）类型无静态 FOV，只能走 completer 压栈槽推导。
- stdlib 源码依据：swift-6.2.1-RELEASE `include/swift/Runtime/Exclusivity.h`、`include/swift/ABI/MetadataValues.h`、`stdlib/public/runtime/Exclusivity.cpp`（本轮拉取，清单见 §六）。

## 二、结论汇总

| # | 点名项 | 结论 | 判定 |
| --- | --- | --- | --- |
| 1 | `EbookBookmark` size/stride + 字段 FOV + `EbookLocation` 嵌套偏移 | size=0x70(112) / stride=0x70(112) / align=8；FOV `id@0x0`、`location@0x10`、`label@0x58`、`createdAt@0x68`。`EbookLocation` size=0x41(65) / stride=0x48(72)，FOV `section@0x0 / fraction@0x8 / chapterFraction@0x10 / fragment@0x20 / pdfPoint@0x30`（**静态 metadata 的 FOV 向量直读**，非推导） | **闭合** |
| 2 | 3 个数组元素类型名 | `0x1009d7658 = EbookSection`（2 字段，0x20）、`0x1009d763c = EbookNavigationItem`（4 字段，0x38）、`0x1009d7620 = EPUBPrintSource`（8 字段，0x50）；`EbookPublication.sections: [EbookSection]`、`.navigation: [EbookNavigationItem]?`、`.printSources: [EPUBPrintSource]?` | **闭合**（并更正补证21 的三个猜名） |
| 3 | `Environment<Value>.Content` 精确尺寸 | 仍然**不能从本镜像闭合**；同时**更正**：补证21 把「108/108 锚点命中」当作对 9 B 假设的实证是不成立的——锚点只查「访问宽度 ≤ 字段 size」这一侧，对 ±8 偏移平移不敏感（`env ∈ {8,9,16,17,24}` 七组全 108/108、0 OVER，见 §3.3；残留风险：若 `DismissAction` ≥16 B 则 `#10` 起右移） | **未证实**（并更正判据） |
| 4 | U-18-G `swift_beginAccess` flags 位语义 + `State._modify` 识别 | flags 在 **w2**（`ExclusivityFlags`：`Read=0x0 / Modify=0x1 / ActionMask=0x1 / Tracking=0x20`），源文件 `include/swift/ABI/MetadataValues.h:1521-1533`（swift-6.2.1-RELEASE）+ `include/swift/Runtime/Exclusivity.h:39-41` 签名；`_$s7SwiftUI5StateV` 在 stubmap/GOT 里**无** `vM`（modify 访问器）桩（对照：镜像内确有 3 个 `vM` 桩，见 §三.4） | flags 位语义**闭合**；`State._modify` 协程识别**未证实** |

## 三、逐条证据

### 3.1 `EbookBookmark` size/stride/字段 FOV + `EbookLocation` 嵌套偏移（闭合）

**(a) 描述符头（`desc=0x1009d7830`，raw 28B）**

```
1009d7830: 51 00 01 00 | 30 fa ff ff | 10 32 fa ff | 88 32 65 ff | 80 ad 0c 00 | 04 00 00 00 | 02 00 00 00
           flags=0x10051 parent=-1488 name_rel=-380400 access=-10145144 fd_rel=830848 nf=4 fov_rel=2
```
- `flags=0x10051`：`flags & 0x1F = 0x11 = 17 = Struct`；`(flags >> 16) & 3 = 1` ⇒ **mi=1（有独立 completer）**。
- 名字串 `desc+8+name_rel = 0x1009d7838 - 380400 = 0x10097aa68` → `"EbookBookmark"`（`r387c_fov.py desc` 实测打出）。
- FieldDescriptor = `desc + 0x10 + fd_rel = 0x1009d7840 + 830848 = 0x100aa25c0`（与 `r377_tbl.py 1009d7830` 的 `FD@0x100aa25c0` 一致）。
- `desc + 0x18 = 2` = fieldOffsetVectorOffset（word 单位），但本类型为 mi=1 ⇒ 镜像内**没有**静态 FOV 向量（元数据运行期由 completer 生成）。

**(b) completer：`r387c_fov.completer_of` 公式 `desc + 0x24 + s32(desc+0x24)`**

```
desc+0x24 = 0x1009d7854, s32 = -0x9ac45c  ⇒  completer = 0x1009d7854 - 0x9ac45c = 0x10002b3f8
```
`r387c_fov.emulate(0x10002b3f8)` 压栈槽（4 个，顺序 = 字段声明顺序）：

| 槽 | 原值 | 解析 | (size, align) | 说明 |
| --- | --- | --- | --- | --- |
| 0 | `vwt40(md=extMa _$s10Foundation4UUIDVMa)` | 外部 metadata 的 VWT+0x40 | (16, 8) | `Foundation.UUID` = uuid_t(16×UInt8) |
| 1 | `0x10097aa58` → TypeLayout24 | raw `41 00..00 | 48 00..00 | 07000302 | feffff7f` | (65, 8) | size=0x41=65, stride=0x48=72, flags=0x02030007(align=8), xi=0x7ffffffe |
| 2 | `0x10097aa70` → TypeLayout24 | raw `10 00..00 | 10 00..00 | 07000100 | ffffff7f` | (16, 8) | size=stride=16 = `String` |
| 3 | `vwt40(md=extMa _$s10Foundation4DateVMa)` | 外部 metadata 的 VWT+0x40 | (8, 8) | `Foundation.Date` = 单 Double |

⇒ 4 个槽 = `{UUID(16,8), EbookLocation(65,8), String(16,8), Date(8,8)}`，与 4 个字段类型流一一对应（`r377_tbl.py 1009d7830`：`id → <SR2 _$s10Foundation4UUIDVMn>`、`location → <SR1 0x1009d737c EbookLocation(struct)>`、`label → SS`、`createdAt → <SR2 _$s10Foundation4DateVMn>`）。

**(c) 用 `performBasicLayout`（=Metadata.cpp `swift_initStructMetadata`）算 FOV/size/stride**

```
idx0 id       : roundUp(0,8)=0     size 16 → 16
idx1 location : roundUp(16,8)=0x10 size 65 → 0x51
idx2 label    : roundUp(0x51,8)=0x58 size 16 → 0x68
idx3 createdAt: roundUp(0x68,8)=0x68 size 8  → 0x70
TOTAL size=0x70(112)  stride=roundUp(0x70,8)=0x70(112)  align=8
```
（`r387c_fov.py desc 0x1009d7830` 独立给出同值：`EbookBookmark 0x1009d7830 (112, 112, 8, 'completer 0x10002b3f8')`；`r390a_layout.py 0x1009d7830` 逐字段表同值。）

**字段 FOV 结论：`id=0x0`（16 B）、`location=0x10`（65 B）、`label=0x58`（16 B）、`createdAt=0x68`（8 B）** ⇒ 注意 `location` 后面有 7 B 填充（0x51→0x58），`id`/`label` 是 16 B 的 Swift String，`createdAt` 是 8 B。

**(d) `EbookLocation` 嵌套偏移（静态 metadata 直读，非推导）**

desc `0x1009d737c`（`flags` kind=17 struct，`fov_rel=2`），rebase 到 desc 的槽 `s = 0x100b1e800`，`metadata kind@(s-8)=0x200=Struct`，VWT（`FIX[s-0x10] = 0x100b1e790`）：

```
VWT+0x40 = 0x41 (65)   VWT+0x48 = 0x48 (72)   VWT+0x50 = 0x02030007 (align 8)   VWT+0x54 = 0x7ffffffe
FOV 向量（基址 = s + fov_rel*4 = 0x100b1e808）: [0x0, 0x8, 0x10, 0x20, 0x30]
```
5 字段（`r377_tbl.py 1009d737c`）：`section:Int @0x0`、`fraction:Double @0x8`、`chapterFraction:Double? @0x10`（9 B → 0x20）、`fragment:String? @0x20`（16 B → 0x30）、`pdfPoint:CGPoint? @0x30`（17 B → 0x41）。

⇒ 三个 Optional 尺寸被这条**静态 FOV + VWT size**联立夹死：`Optional<Double>`=9、`Optional<String>`=16、`Optional<CGPoint>`=17（校验：0x30+17 = 0x41 = VWT size ✓，stride=roundUp(0x41,8)=0x48 ✓）。

### 3.2 三个数组元素类型名（闭合 + 更正）

| desc | 实测名 | kind | 字段表（`r377_tbl.py <desc>`） | 静态 VWT size/stride | 静态 FOV 向量 |
| --- | --- | --- | --- | --- | --- |
| `0x1009d7658` | **EbookSection** | struct | 2 字段：`path:String`、`title:String` | 0x20/0x20 | `0x0, 0x10` |
| `0x1009d763c` | **EbookNavigationItem** | struct | 4 字段：`title:String`、`path:String`、`fragment:String?`、`depth:Int` | 0x38/0x38 | `0x0, 0x10, 0x20, 0x30` |
| `0x1009d7620` | **EPUBPrintSource** | struct | 8 字段：`path:String`、`originalSection:Int`、`section:Int`、`member:Int`、`count:Int`、`readingPath:String`、`start:Double`、`length:Double` | 0x50/0x50 | `0x0, 0x10, 0x18, 0x20, 0x28, 0x30, 0x40, 0x48` |

（FOV 基址：`EbookSection` `0x100b1eef8`；`EbookNavigationItem` `0x100b1ee70`；`EPUBPrintSource` `0x100b1edd8`；三者 VWT 分别 `0x100b1ee80 / 0x100b1edf8 / 0x100b1ed60`，flags 均 `0x02030007`=align 8。）

`EbookPublication`（desc `0x1009d7320`，静态 VWT `0x100b1e640` size=stride=0x90）12 字段 FOV 直读 = `[0x0, 0x10, 0x20, 0x28, 0x29, 0x30, 0x40, 0x50, 0x58, 0x68, 0x78, 0x88]`，与 `r377_tbl.py` 字段名字段类型流（`sections → Say<SR1 0x1009d7658 …>`、`navigation → Say<SR1 0x1009d763c …>GSg`、`printSources → Say<SR1 0x1009d7620 …>GSg`）合并得：

- `sections: [EbookSection]`（FOV 0x20，8 B）
- `navigation: [EbookNavigationItem]?`（FOV 0x50，8 B；数组是类引用 ⇒ Optional 不增尺寸，与 FOV 0x50→0x58 一致）
- `printSources: [EPUBPrintSource]?`（FOV 0x88，8 B → 0x90 = size ✓）

**更正（补证21 §三 U-20-C 表）**：补证21 写的三个猜名 `EbookPublicationSection` / `EbookNavEntry` / `EbookPrintSource` 均为**误猜**，实测名为 `EbookSection` / `EbookNavigationItem` / `EPUBPrintSource`。

### 3.3 `Environment<Value>.Content` 尺寸（仍**未证实**）+ 108 锚点回验的**判据更正**

**事实部分**

- 本镜像对这两个字段只有「外部类型入口」：字段流 #9 `_dismiss` = `<SR2 0x100b1aaa8 _$s7SwiftUI11EnvironmentVMn>y<SR2 0x100b1ac58 _$s7SwiftUI13DismissActionVMn>G`，`r387c_fov.py` 里对此类槽只认 `HELP = {0x1000aab04:'StateTyperef', 0x100077fe4:'MaOver', 0x100b1aa98: _$s7SwiftUI11EnvironmentV7ContentOMa}`，VWT 在 SwiftUI dylib 内 ⇒ **镜像内没有任何可直读的 size/stride**。
- 因而表内 `#9/#10` 只能取参数 `env_dismiss / env_scene`（补证21 取 9，align 8）。本轮**未能**从产物内、也未能从公开 swiftinterface（本机无 Xcode SDK；GitHub 代码搜索未做）取到 `@frozen public enum Content { case key(KeyPath<EnvironmentValues, Value>); case value(Value) }` 的权威定义；外部类型 `DismissAction` 的存储布局同样不在镜像内。

**本轮新增的负面证据（判据修正，重要）**：`r387c_fov.py` 的 108 个锚点**完全不能**分辨 `env` 取值。`r390a_envprobe.py` 逐值重跑（其余参数固定 `url_opt=8, est_extra=1, opt_extra=1`）：

| `(env_dismiss, env_scene)` | 模拟 size | stride | 锚点 OK | OVER | idx9 FOV | idx10 FOV | idx11 FOV | idx69 FOV |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| (8, 8) | 0xAA0 | 0xAA0 | **108** | 0 | 0x310 | 0x318 | 0x320 | 0xA88 |
| (9, 9) | 0xAB0 | 0xAB0 | **108** | 0 | 0x310 | 0x320 | 0x330 | 0xA98 |
| (8, 9) | 0xAA8 | 0xAA8 | **108** | 0 | 0x310 | 0x318 | 0x328 | 0xA90 |
| (9, 8) | 0xAA8 | 0xAA8 | **108** | 0 | 0x310 | 0x320 | 0x328 | 0xA90 |
| (16, 16) | 0xAB0 | 0xAB0 | **108** | 0 | 0x310 | 0x320 | 0x330 | 0xA98 |
| (17, 17) | 0xAC0 | 0xAC0 | **108** | 0 | 0x310 | 0x328 | 0x340 | 0xAA8 |
| (24, 24) | 0xAC0 | 0xAC0 | **108** | 0 | 0x310 | 0x328 | 0x340 | 0xAA8 |

原因（`r387c_fov.py::access_extent` + `main` 的判定式）：锚点 = 紧跟 `bl 0x1000a1a40` 的 `ldrsw xN,[x0,#imm]` 取 **FOV 索引**（`idx=(imm-0x10)/4`），再对 `add xD, xSelf, x8` 之后的访存只比一侧 `访问宽度 ext ≤ 模拟 size_i`。**索引与偏移无关**，±8 的整体平移不改变 `ext`/`size_i` 的任何一对比较 ⇒ 无论 `env` 取 8/9/16/17/24 都是 108/108、0 OVER。

⇒ **更正补证21 的表述**：补证21 §五/§表把「108/108 命中」当作对 9 B 假设的实证不成立；108/108 只证明「每个字段的**尺寸**（size_i）与代码实际访问宽度相容」，对 FOV 的**绝对偏移**无约束力。`Environment<Value>.Content` 9 B 仍是**未验证的参数假设**，且下面这条推断提示它可能偏低：

- **强推断（不是闭合）**：`Content` 是 2 case 的 @frozen enum，载荷 = `max(sizeof(KeyPath<EnvironmentValues,Value>)=8, sizeof(Value))`。`ScenePhase` 是简单枚举（≤8 B）⇒ Content 9（或 8，若靠 KeyPath 指针的 spare bits 压 tag）都合理；但 `DismissAction` 是含闭包/上下文的结构（尺寸 ≥16 的可能性大），若 `sizeof(DismissAction)=16` 则 `Content` = 17 或 24，此时 `#10` 起全部字段 FOV 右移 +8 / +16，`size` 变 0xAB8 / 0xAC0。**待设备侧一颗判据**：把 `EbookReaderView` 的 `_dismiss`/`_scenePhase` 两个参数拆开取真值，或在 Xcode 里 `MemoryLayout<Environment<DismissAction>>.size` / 读 `SwiftUI.swiftinterface` 的 `@frozen enum Content` 与 `@frozen struct DismissAction` 存储属性。

### 3.4 U-18-G：`swift_beginAccess` flags（w2）位语义**闭合**；`State._modify` 识别**未证实**

**(a) 声明（ABI 层，flags 位置 = w2）** — swift-6.2.1-RELEASE：

- `include/swift/Runtime/Exclusivity.h:39-41`
  ```
  SWIFT_RUNTIME_EXPORT
  void swift_beginAccess(void *pointer, ValueBuffer *buffer,
                         ExclusivityFlags flags, void *pc);
  ```
  同行 `:46 void swift_endAccess(ValueBuffer *buffer);`；`:26 enum class ExclusivityFlags : uintptr_t;`
- `stdlib/public/runtime/Exclusivity.cpp:254-256`
  ```
  void swift::swift_beginAccess(void *pointer, ValueBuffer *buffer,
                                ExclusivityFlags flags, void *pc) {
  ```
  （实现里用 `flags` 建 `accessSet.insert(access, pc, pointer, flags)`。）

⇒ arm64 调用约定下 **x0=pointer、x1=ValueBuffer*、w2=flags、x3=pc**。这就把「`w1` bit0 = read/modify」的前提彻底否掉（`w1` 是缓冲区指针槽），与补证21 §五 的 7785 站点负证据一致。

**(b) 位定义（`include/swift/ABI/MetadataValues.h:1521-1533`）**

```
/// Flags for exclusivity-checking operations.
enum class ExclusivityFlags : uintptr_t {
  Read             = 0x0,
  Modify           = 0x1,
  ActionMask       = 0x1,
  // The runtime should track this access to check against subsequent accesses.
  Tracking         = 0x20
};
```
（紧邻 `getAccessAction(flags) = flags & ActionMask`、`isTracking(flags) = flags & 0x20`，`MetadataValues.h:1542-1548`。）

**(c) 与本镜像站点对照**（本轮 `rg -B3 'bl\t0x100976cf4' full.asm`，stub `_swift_beginAccess` 由 `r368_stubmap.json` 给在 `0x100976cf4`，GOT 绑名 `_swift_beginAccess` @`0x100b1d9e8`）：

```
100005b88: sub x1, x29, #0xf0
100005b8c: mov w2, #0x20        ; Read|Tracking  （动态独占检查的读）
100005b90: mov x3, #0x0
100005b94: bl  0x100976cf4      ; _swift_beginAccess
--
1000078b8: sub x1, x29, #0x78
1000078bc: mov w2, #0x21        ; Modify|Tracking（动态独占检查的写/modify）
1000078c0: mov x3, #0x0
1000078c4: bl  0x100976cf4
```
本轮 `-B3` 窗口内 w2 桶：`#0x1` 2937、`#0x21` 1375、`#0x20` 94（其余站点 w2 由更远处的 `mov`/参数传入，未计入）；**未见 `#0x5`**（补证21 统计里的唯一 `#0x5` 站点不在 `-B3` 窗口；`MetadataValues.h` 的 enum 里没有 0x4 位，`0x5` 属「Modify + 未定义位」，疑为 `flags` 由运行期变量算出或该点不是 beginAccess 语义的常量入参，**待验证**）。

⇒ 位语义：`w2 & 0x1 = 0 → Read`，`=1 → Modify`；`w2 & 0x20 = Tracking`（动态强制独占性检查）。所以 `0x1`=纯 Modify 不跟踪（静态/未强制），`0x20`=Read+动态，`0x21`=Modify+动态。

**(d) `State._modify` / `wrappedValue.modify` 桩：无（负证据）**

`r358_binds.json`（GOT 绑名，9546 条）与 `r368_stubmap.json`（1863 条）中 `_$s7SwiftUI5StateV*` 全部命中：

```
0x100b1c040 _$s7SwiftUI5StateV12wrappedValueACyxGx_tcfC   (init(wrappedValue:))   stub 0x1009740d8
0x100b1c048 _$s7SwiftUI5StateV12wrappedValuexvg           (getter)                stub 0x1009740e4
0x100b1c050 _$s7SwiftUI5StateV12wrappedValuexvs           (setter)                stub 0x1009740f0
0x100b1c058 _$s7SwiftUI5StateV14projectedValueAA7BindingVyxGvg (projectedValue)   stub 0x1009740fc
0x100b1c060 _$s7SwiftUI5StateVMa                          (metadata accessor)     stub 0x100974108
0x100b1c068 _$s7SwiftUI5StateVMn                          (nominal descriptor)
```
**没有** `_$s7SwiftUI5StateV12wrappedValuexvM`（modify 访问器，coroutine）也没有 `State._modify`。对照：同一套 grep 在镜像里能命中 3 个真 `vM` 桩（`_$s10Foundation13URLComponentsV4pathSSvM` @stub `0x100971ff0`、`_$s10Foundation13__DataStorageC9_capacitySivM` @`0x1009720d4`、`_$s7SwiftUI10Animatable…010animatableE0AEvM` @`0x100972d04`）⇒ 检索口径有效，**该符号确实不存在于导入表**。

结论边界：这只证明「本镜像没有走外部符号的 `State.wrappedValue.modify` 调用」；`State.wrappedValue` 的 `_modify` 访问器若被 `@inlinable` 内联进客户端，不产生桩。⇒ `State._modify` 协程的「识别」**仍未证实**（下一步见 §五）。

## 四、更正（对旧报告的修正）

| # | 旧报告/旧说法 | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| C-1 | 补证21 §三 U-20-C：三数组元素名猜为 `EbookPublicationSection` / `EbookNavEntry` / `EbookPrintSource` | **`EbookSection`(0x1009d7658) / `EbookNavigationItem`(0x1009d763c) / `EPUBPrintSource`(0x1009d7620)** | `r387c_fov.py desc` + `r377_tbl.py` 名字串/字段表（§3.2） |
| C-2 | 补证21 U-20-C（副）：`EbookBookmark` mi=1 completer 未跑 ⇒ size/stride 未知 | **size=0x70(112) / stride=0x70(112) / align=8**，FOV `id@0x0, location@0x10, label@0x58, createdAt@0x68` | completer `0x10002b3f8` 压栈 4 槽 + TypeLayout24 `0x10097aa58/0x10097aa70` raw + `performBasicLayout`（§3.1） |
| C-3 | 补证21：`EbookLocation` 的 5 字段内偏移未给（只给 size 0x41/stride 0x48） | FOV 直读 `[0x0, 0x8, 0x10, 0x20, 0x30]`（并可反解 `Optional<Double>`=9、`Optional<String>`=16、`Optional<CGPoint>`=17） | 静态 metadata `0x100b1e800` 的 FOV 向量 @`0x100b1e808`（§3.1d） |
| C-4 | 补证21：用「108/108 锚点命中」为 9 B 的 `Environment<Value>.Content` 假设背书 | **该判据无效**：锚点按 FOV 索引取值且只做单侧 `ext ≤ size` 比较，对 ±8 偏移平移完全不敏感；`(env1,env2) ∈ {8,9,16,17,24}` 全部 108/108、0 OVER | `r390a_envprobe.py` 七组重跑表（§3.3），引擎 `access_extent()`/`sweep()` 源码 |
| C-5 | 补证21 §五 U-18-G 的提问形式「`w1` bit0 的 stdlib 语义」 | **`w1` = `ValueBuffer*`**；flags 在 **`w2`**，`ExclusivityFlags{Read=0x0, Modify=0x1, ActionMask=0x1, Tracking=0x20}` | `Exclusivity.h:39-41`、`MetadataValues.h:1521-1533`、`Exclusivity.cpp:254`（§3.4） |
| C-6 | 补证21 §五 w2 桶 `#0x1 2544 / #0x21 1379 / #0x20 94 / #0x5 1` | 口径差：本轮 `rg -B3 bl 0x100976cf4` 窗口内得 `0x1=2937 / 0x21=1375 / 0x20=94`，未出现 `0x5`（窗口取法不同，非结论冲突；`0x5` 站点待定位） | 同 §3.4c |

## 五、未证实 / 待验证

| 编号 | 项 | 现状 | 下一步（可执行） |
| --- | --- | --- | --- |
| **U-22-A** | `SwiftUI.Environment<DismissAction>.Content` 与 `Environment<ScenePhase>.Content` 的真实 size/align（EbookReaderView #9/#10） | **未证实**；镜像内只有 GOT 槽 `_$s7SwiftUI11EnvironmentV7ContentOMa`，VWT 在 SwiftUI dylib；108 锚点对该值**无分辨力**（已证）。强推断：`DismissAction` 若 ≥16 B，则 `Content` = 17 或 24，#10..#69 全部 FOV 右移 +8 / +16、struct size 0xAB8 / 0xAC0 | ①Xcode：`MemoryLayout<Environment<DismissAction>>.size/.stride` 与 `MemoryLayout<Environment<ScenePhase>>.size`；②读 `SwiftUI.swiftinterface` 的 `@frozen public enum Environment<Value>.Content { case key(KeyPath<EnvironmentValues, Value>); case value(Value) }` 与 `@frozen public struct DismissAction` 存储属性；③设备跑 `MemoryLayout` 小工具；拿到后只需改 `r387c_fov.py` 的 `PARAMS.env_dismiss/env_scene`（或把两条硬编码成独立常量）重跑 `r390a_envprobe.py` 看 size 是否变成 0xAB0 |
| **U-22-B** | `State._modify`（`State.wrappedValue` 的 modify 访问器 / 协程）在本镜像的落点 | **未证实**：GOT/stubmap 均无 `xvM`（对照 3 个真 `vM` 桩），不排除被 `@inlinable` 内联 | 在 `full.asm` 找 `State` 的 metadata accessor 桩（`0x100974108`）调用点 → 看对应结构体字段是否以「读-改-写」三段落（`swift_beginAccess w2=0x21` 夹一段 `swift_endAccess`）出现；或查 `swift_makeUnique`/`swift_beginAccess` 0x21 站点与 `State` 成员访问的交叉 |
| **U-22-C** | w2=`0x5` 的那 1 个 `swift_beginAccess` 站点 | **未证实**：`MetadataValues.h` 的 `ExclusivityFlags` 无 0x4 位，`0x5 = Modify|0x4` 语义不明；本轮 `-B3` 窗口未复现 | 用更宽的窗口（`-B8`）或在 `full.asm` 扫全部 `bl 0x100976cf4` 的 w2 定值，定位到具体函数后读上下文 |
| **U-22-D** | `EbookBookmark` 在业务代码中的实际访问点（如 `location.section/fraction` 读取处） | 待验证（本轮只做布局，不做调用链） | 以 metadata accessor（由 completer `0x10002b3f8` 的交叉引用回溯）为锚，扫 `ldrsw [x0,#0x10+4*i]` 站点 |

## 六、脚本清单

| 脚本 | 作用 | 用法 |
| --- | --- | --- |
| `/tmp/txtr/r390a_layout.py` | 单描述符字段表 + 逐字段 (size, align, 来源) + FOV/size/stride/align（复用 `r387c_fov` 的 `type_of_desc/perform_basic_layout`） | `python3 r390a_layout.py 0x1009d7830` |
| `/tmp/txtr/r390a_envprobe.py` | `env_dismiss/env_scene` 敏感度探测：逐值重算 EbookReaderView 布局并统计 108 锚点 OK/OVER（证明锚点无分辨力） | `python3 r390a_envprobe.py`（约 3~5 min，7 组） |

复用的既有工具：`/tmp/txtr/r387c_fov.py`（`desc <hex>` / 主流程 / `sweep`）、`r385b_ty.py --fields <desc>`、`r377_tbl.py <desc>`、`r368_stubmap.json`、`r358_binds.json`。

本轮拉取的源码副本（`raw.githubusercontent.com/swiftlang/swift/swift-6.2.1-RELEASE/...`，HTTP 200）：`/tmp/swift_src/Exclusivity.h`（`include/swift/Runtime/Exclusivity.h`）、`/tmp/swift_src/HeapObject.h`、`/tmp/swift_src/MetadataValues.h`（`include/swift/ABI/MetadataValues.h`）、`/tmp/swift_src/x_Exclusivity.cpp`（`stdlib/public/runtime/Exclusivity.cpp`）。


