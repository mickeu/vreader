# 静页阅读反汇编取证 · TOC 目录跳转专项 补证 19（第 381 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证18.md`（第 361 轮）§四 未证实 U-18-A / E / F / G / H。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（含全量 ret，地址列冒号后带空格，上界 `0x100977344`）。
> 本轮范围：只做点名的 4 条（U-18-A、U-18-E、U-18-H、U-18-F+U-18-G 合并）。**只读**；未改 `进度.md`，未碰 `/tmp/vr-tools`。
> 新脚本前缀 `r381b_`，全部在 `/tmp/txtr/`（见 §六）。

## 一、结论汇总

| # | 项 | 结论 | 级别 |
|---|---|---|---|
| **U-18-A** | 闭包对 `(GeometryProxy)->CGSize` + `(CGSize)->Void` 的最终去向 | **没有任何 `onGeometryChange` 调用**：全二进制原始字节搜 `onGeometryChange` **0 命中**，也无 `GeometryReader.init(content:)` 导入；唯一调用者 `0x100038e10`（47 条 `bl/b` 全列）里也没有几何类消费者。闭包对在本函数内**只被写入一个 32 B 结构字段**（`0x100039b50..b70`），不传给任何 SwiftUI API 参数 ⇒ 它们是某个「值类型」的两个存储属性（thick closure `(fn,ctx)`×2），由读出该字段的人调用。本轮新证据：本二进制**导入了 `SwiftUI._GeometryActionModifier` 的 nominal 描述符（GOT `0x100b1b5d8`, bind 1343）与其 conformance（GOT `0x100b1b5e0`, bind 1344）**，且本函数自己的 typeref 里出现 7 次 `_GeometryActionModifier<…>`（其中 4 次显式 `<CoreGraphics.CGFloat>`）、另有 `GeometryReader<…>` 出现在 body 类型中。`_GeometryActionModifier<T>` 正是 `View.onGeometryChange(for:of:action:)` 落地的那个 `ViewModifier`（两个属性恰为 `(GeometryProxy)->T` + `(T)->Void`），API 本体因 `@inlinable` 被**内联进客户端**（故无 stub、无 bind）。⇒ 闭包对最终去向 = `_GeometryActionModifier<CGSize>` 的 `value`/`action` 字段（onGeometryChange 语义），由 SwiftUI 在布局阶段回调。**残留**：本函数 typeref 里出现的是 `<CGFloat>` / `<未知 rebase 0x100b1e410>`，**没有 CGSize**，故「这对闭包 = `_GeometryActionModifier<CGSize>`」不能按类型名钉死 | 闭合：无 API 直调、消费者不在 0x100038e10、去向=结构字段；强推断：字段类型 = `_GeometryActionModifier<CGSize>` |
| **U-18-E** | `0x1000a1a40`（`EbookReaderView` 元数据访问器）对应描述的字段名 + 3 个槽位归属 | 描述符 = `0x1009d7d74`（kind=17 Struct，name `EbookReaderView`，**70 字段**），`AccessFn=0x1000a1a40`。`0x100049a6c` 内 6 处 `ldrsw` = 6 个字段偏移读取，按「字段偏移向量基址 = metadata+0x10」换算并用语义互证：`#0x58`→**`_errorMessage`**(#18)、`#0x4c`→**`_state`**(#15)、`#0x48`→**`_source`**(#14)、`#0x3c`→`_publication`(#11)、`#0x18`→`onProgressChange`(#2)、`#0x9c`→`_markedFinished`(#35) | 字段表闭合；槽位归属强推断（附另一种基址读法的对照表） |
| **U-18-H** | `0x100049ccc` 三个 String 对的 count 口径 | **口径 = UTF-8 码元（字节）数**。中文串实际是「**阅读位置保存失败，请检查设备存储空间。**」= **19 字 / 57 字节**（不是 48 B/16 字），count `0x39`=57 完全吻合；英文串 64 字节 = `0x40` ✓；`readonly-reading-state.json` 27 字节 = `0x1b` ✓。补证18 的「不吻合」来自**转写错误**（把串抄成了「您的位置保存失败…」并误计 48 B） | **闭合** |
| **U-18-F** | U-17-F onMove 的 switch 归属 | **未证实**（本轮未下钻到跳表）。新锚点已取：`ContinuousEPUBView` 描述符 `0x1009d7c58`（18 字段，AccessFn `0x100077fd0`），`onMove` = **字段 12**，其类型记录 `0x1009eada0` 首字节 `y` + `02 <SR2>` ⇒ `(EbookLocation) -> Void` 形态；`onNavigate`=#13、`onChapterAnchor`=#7（`ySi_SStc`=`(Int,String)->Void`） | 未证实 |
| **U-18-G** | U-17-G `w1` bit0 的 stdlib 语义 | **未证实**。本地 `/tmp/rt_dl`（Swift runtime：`Metadata.cpp`/`MetadataLookup.cpp`/`ABIMetadata.h`/`Enum.cpp`…）与 `/tmp/irgen_dl`（IRGen：`GenArchetype.cpp`/`ClassLayout.cpp`…）都不含 SwiftUI `State`/`_searchReturnWindow` 协程 ABI，grep `State` 命中的全是 `TypeState`/IRGen 状态机 | 未证实 |

## 二、方法与口径

- 地址→文件偏移：`fileoff = vaddr - 0x100000000`（Python 64 位整数）。反汇编切片：`full.asm` 正则 `^\s*([0-9a-f]+):\s+(\S+)\s*(.*)$`；需要原字节时直接 `open(bin,'rb')`。
- **本轮新增关键口径（重要）**：`0x1000260c8` 这个「惰性元数据缓存桩」的第 2 参 `x1` **不是 mangled 名字符串**，而是一个 **8 字节记录 `{int32 rel, uint32 len}`**：名/类型字节流地址 = `记录自身地址 + rel`，长度 = `len`。流内 `0x01 <rel32>` / `0x02 <rel32>` 是 Swift symbolic reference（`SR1`=直接指向描述符、`SR2`=指向 GOT 槽，rel 基准 = rel32 字段自身地址），其余字节是 mangling ASCII 片段。⇒ 补证18 记录 x1 为「mangled name ptr」的写法需按此理解（见 §四 C1）。
- 名字解析：`r361_name.py`（`stubmap.json` stub VA→mangled）；GOT → 导入名用 `r358_binds.json`；fixup 类型用 `r171_fixups.pkl['fix']`。
- 字段表：`r377_fields.py <描述符>`；typeref 流解码：本轮新写 `r381b_ty.py`。

## 三、逐条证据

### U-18-A　闭包对 `(GeometryProxy)->CGSize` + `(CGSize)->Void` 的最终去向

#### 1) 唯一调用者 `0x100038e10` 里没有几何消费者（闭合）

`r361_fncalls.py 0x100038e10 0x100039344`（上界 = 下一 fstart `0x100039344`，见 `r176_fstarts.json`）输出 47 行，全部如下（`r381b_a1.txt`）：

| 地址 | 指令 | 目标 / 名字 |
|---|---|---|
| `100038e48` | `bl 0x1000a1a40` | `EbookReaderView` 元数据访问器（U-18-E） |
| `100038e80` `100038eac` `100039090` `100039188` | `bl 0x100974360` | `$s7SwiftUI9AlignmentV6centerACvgZ`（×4） |
| `100038e98` `100038ec8` `100038ef0` … | `bl 0x1000260c8` | 惰性元数据缓存桩（×9） |
| `100038ea8` | `bl 0x100039344` | **本项唯一被调查的 body（6.8 KB）** |
| `100038f00` `100039264` | `bl 0x100974354` | `$s7SwiftUI9AlignmentV6bottomACvgZ`（×2） |
| `100038f78` | `bl 0x1009739a0` | `$s7SwiftUI4EdgeO3SetV10horizontalAEvgZ` |
| `100038f88` | `bl 0x100972db8` | `$s7SwiftUI10EdgeInsetsV4_allAC12CoreGraphics7CGFloatV_tcfC` |
| `100038f60` `1000390e4` | `bl 0x100976ca0` | `swift_allocObject`（×2） |
| `100039134` | `bl 0x100974324` | `$s7SwiftUI9AlignmentV11topTrailingACvgZ` |
| `1000391cc` | `bl 0x1009740e4` | `$s7SwiftUI5StateV12wrappedValuexvg`（State getter） |
| `1000391e8` | `bl 0x100974438` | `$s7SwiftUI9UnitPointV6centerACvgZ` |
| `100039204` `10003920c` `100039218` | `bl 0x10097301c/3028/3034` | `AnyTransition.scale(_:anchor:)` / `.opacity` / `.combined(with:)` |
| `100039224` `10003922c` | `bl 0x100977030` | `swift_release`（×2） |
| 其余 | `bl 0x10004264c` `0x100042c00`(×2) `0x10002f860`(×2) `0x100029670`(×2) `0x10002962c`(×2) `0x100029c5c`(×2) `0x100029a38`(×2) `0x100043168` `0x10004387c` | 全是本地 builder/helper（`txt-reader` 内函数，无导入名） |

⇒ **该函数里没有任何 `onGeometryChange` / `GeometryReader` / 几何回调类导入**。补证18 §四 U-18-A 列的「下一个待查点」在此**闭合**：消费者不在调用者层。

#### 2) 全二进制没有 `onGeometryChange`（闭合）

```
python3 -c 原始字节搜 : onGeometryChange -> 0 hits
```
- `onGeometryChange`（37 B ASCII）在整份 binary **0 命中** ⇒ 既无 stub 也无 bind。
- `GeometryReader` 仅 4 处 ASCII：`0x100bbe93e` / `0x100bbe95d`（互相重叠，实为同一处）与 `0x100c5b45b` / `0x100c5b47a`，内容都是 bind 名字串 `_$s7SwiftUI14GeometryReaderVMn` 与 `_$s7SwiftUI14GeometryReaderVyxGAA4ViewAAMc`（**只有类型描述符 + `GeometryReader: View` conformance，没有 `init(content:)`**）。
- `GeometryProxy` 12 处：`safeAreaInsets` / `size` / `frame(in:)` / `bounds(of:)` / `Ma` / `Mn` 六个成员（bind 0x100b1ac88..0x100b1acb0，stub 0x100973088..0x1009730b8）。

#### 3) 【本轮新证据】二进制导入了 `SwiftUI._GeometryActionModifier`

| 项 | 值 |
|---|---|
| GOT `0x100b1b5d8` | `('bind', 1343, '_$s7SwiftUI23_GeometryActionModifierVMn')` = `_GeometryActionModifier` 的 **nominal 类型描述符** |
| GOT `0x100b1b5e0` | `('bind', 1344, '_$s7SwiftUI23_GeometryActionModifierVyxGAA04ViewE0AAMc')` = 该泛型 struct 的 **协议 conformance 描述符** |
| typeref 里被引用次数 | 扫全 binary 的 `02 <rel32>` 模式，命中 `0x100b1b5d8` 的 **84 处**（对照：`GeometryReaderVMn` 0x100b1ad68 命中 **348 处**） |

（`r171_fixups.pkl` 交叉核对：`4306613720 -> ('bind',1343,'_$s7SwiftUI23_GeometryActionModifierVMn')`、`4306613728 -> ('bind',1344,'...Mc')`，与 `r358_binds.json` 一致。）

⇒ SwiftUI 的 `_GeometryActionModifier<Value>` 是「`View.onGeometryChange(for:of:action:)` 的落地类型」，其两个存储属性恰为 `value: (GeometryProxy) -> Value` 与 `action: (Value) -> Void`（= 32 B 两个 thick closure）。本二进制**大量**在类型签名里用到它（84 个 typeref 流），却没有导入 `onGeometryChange` 符号 ⇒ 该 API 是 `@inlinable`，编译器把它的实现内联进客户端，客户端直接**手搓 modifier 结构体字段**。

#### 4) 本函数 typeref 里确实出现 `_GeometryActionModifier<…>` 与 `GeometryReader<…>`（新写 `r381b_ty.py` 解码）

`r381b_ty.py --fn 0x100039344 0x10003ade8`（输出 `r381b_a3.txt`，37 条记录）摘录：

| bl 站点 | 记录 | 流地址 / 长度 | 解出的类型骨架（`<SR2 GOT 名>`） |
|---|---|---|---|
| `100039380` | `0x10097c070` | `0x1009fea38` / 1066 | body 全类型（VStack/TupleView/ModifiedContent×5/HStack/Button/Image/_EnvironmentKeyWritingModifier<Font>/…），其中含 `<SR2 0x100b1b5d8 _$s7SwiftUI23_GeometryActionModifierVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` ⇒ **`_GeometryActionModifier<CoreGraphics.CGFloat>`** |
| `1000393c0` | `0x10097c078` | `0x1009fee64` / 1081 | 同上（再加一层 ModifiedContent），同样含 `_GeometryActionModifier<CGFloat>` |
| `100039428` | `0x10097c080` | `0x1009ff29e` / 1083 | 同上 |
| `100039620` | `0x10097c0b0` | `0x1009ff7a2` / 51 | `ModifiedContent< ModifiedContent< GeometryReader<ModifiedContent<ModifiedContent<Image,_FrameLayout>,_PositionLayout>>, _AllowsHitTestingModifier>, AccessibilityAttachmentModifier>` |
| `100039664` | `0x10097c0b8` | `0x1009ff7d6` / 53 | 同上 `+ Sg`（Optional 一层） |
| `1000396c8` | `0x10097c0c0` | `0x1009ff80c` / 85 | 又一处 `_GeometryActionModifier<CGFloat>` |
| `100039938` `100039978` `1000399b8` | `0x10097c0f8` `0x10097c100` `0x10097c108` | `0x1009ffb36` / 433、`0x1009ffce8` / 474、`0x1009ffec4` / 520 | 含 `<SR2 0x100b1b5d8 _GeometryActionModifierVMn>y<SR2 0x100b1e410 ?(rebase)>…A64_SQ12CoreGraphicsyHCg_ GG` |

- `0x100b1e410` 在 fixup 表里是 **rebase**（非 bind）：`('rebase', 4305286040)`，即指向本二进制内部的一个类型描述符（未解析成名字）。
- `A64_ SQ12CoreGraphicsyHCg_`：`A64_` = 替换表索引 64（前文已出现的某个类型）+ 一段 CoreGraphics 数值类型的 mangling 糖衣；**具体未定**（缺 demangler），只可确认属 CoreGraphics 数值类型族。
- 关键点：**这 37 条 typeref 里没有任何 `CGSize`**（`rg -c 'CGSize' r381b_a3.txt` = 0 命中）⇒ `_GeometryActionModifier<CGSize>` 这一层类型名在本函数没有出现。

#### 5) 两个闭包体的 ABI 形态（16 B 的 `Value`、经指针间接传参/返回）

`0x10003ade8`（get 半，`r326_dump.py 0x10003ade8 0x10003ae80`）：

```
10003ade8  stp x20,x19,[sp,#-0x20]!
10003adec  stp x29,x30,[sp,#0x10]
10003adf0  add x29,sp,#0x10
10003adf4  mov x19,x8            ; x8 = 间接结果缓冲（closure 返回值走内存）
10003adf8  mov x20,x0            ; x0 = 形参（GeometryProxy，swiftself）
10003adfc  bl  0x100973094       ; GeometryProxy.size  ($s7SwiftUI13GeometryProxyV4sizeSo6CGSizeVvg)
10003ae00  stp d0,d1,[x19]       ; 把 16 B（两个 Double）写回结果缓冲
10003ae04..ae08  恢复现场（尾两条是 0x10003ae08 的 ldp 与下一函数交界）
```

⇒ 签名 = **`(GeometryProxy) -> 16 字节值`**；结果经 `x8` 内存回传 —— 这不是「具体类型 CGSize」的普通返回（CGSize 是 2×Double 的 HFA，正常走 `d0/d1`），而是**泛型上下文里 `Value` 走间接返回**的形态（`_GeometryActionModifier<Value>` 的 `value` 闭包在泛型 `ViewModifier` 体内被调用/内联时的典型码）。

`0x10003ae10`（set 半，头 6 条）：

```
10003ae30  mov x19,x1            ; x1 = self（由 partial apply forwarder 0x1000af19c 补齐）
10003ae34  ldp d8,d9,[x0]        ; 新值经 x0 指针间接传入，取 16 B
10003ae38  mov x0,#0x0
10003ae3c  bl  0x1000a1a40       ; EbookReaderView 元数据
10003ae44  ldrsw x8,[x0,#0xb0]   ; 取某字段偏移
10003ae48  add x8,x19,x8
10003ae4c  ldr d10,[x8]          ; 读 State<Double> #1
10003ae50  ldr x23,[x8,#0x8]
```

⇒ 签名 = **`(16 字节值经 x0 指针) -> Void`**，且闭包捕获 `self`（EbookReaderView）并与两个 `State<Double>` 比较后才写（补证17 §闭-3 同口径）。
两个半边的 ABI 都指向「泛型 `Value` 被间接传递」，且 `Value` 宽度 = 16 B = `CGSize` 宽度。

#### 6) 落地：它们只被写入一个结构字段，不作为实参传给任何 API

```
100039b50  ldr  x8,[x19,#0xb8]     ; x8 = 一枚元数据/描述符指针（溢出槽 #0xb8）
100039b54  ldrsw x8,[x8,#0x24]     ; 取 int32 字段偏移
100039b58  add  x8,x26,x8          ; x8 = 正在构造的值的基址(x26) + 偏移
100039b5c  adrp x9,0x10003a000
100039b60  add  x9,x9,#0xde8       ; x9 = 0x10003ade8  ← get 半
100039b64  stp  x9,xzr,[x8]        ; 字段 [+0x00] = (fn=0x10003ade8, ctx=NULL)
100039b68  adrp x9,0x1000af000
100039b6c  add  x9,x9,#0x19c       ; x9 = 0x1000af19c  ← set 半的 partial apply forwarder
100039b70  stp  x9,x21,[x8,#0x10]  ; 字段 [+0x10] = (fn=0x1000af19c, ctx=x21)
```

- 32 B 连续写入 = **两个 thick closure（fn+ctx）**，落在「被构造值 x26」的某个字段上（偏移来自描述符 `+0x24`）。
- 之后**没有任何 `bl` 把这对闭包当参数传出去**（`r361_fncalls.py` 的 47 条已逐条核过）；它们只能被「读该字段的代码」调用 ⇒ 它们是**某个值类型的存储属性**（不是 API 实参）。
- 这正与 `_GeometryActionModifier<Value>` 的 `{value: (GeometryProxy)->Value, action: (Value)->Void}` 布局一致：两个字段 = 32 B，`value` 先、`action` 后。

#### 7) 结论

```swift
// 逻辑等价（0x100039344 的 body 内，被内联的 View.onGeometryChange）
content
  .modifier(_GeometryActionModifier<Value>(          // 0x100039b50..b70 手写 32 B
      value:  { proxy in proxy.size },              // 0x10003ade8  → GeometryProxy.size
      action: { newSize in                          // 0x10003ae10
                  let (w, h) = newSize              // (self._readerWidth, self._readerHeight) 两个 State<Double>
                  if self._readerWidth != w || self._readerHeight != h { … }
                }))
```

- **闭合**：① 不是 `onGeometryChange` 的 `bl`（全 binary 0 命中）；② 消费者不在 `0x100038e10`（47 条全列）；③ 闭包对不传给任何 API 实参，只写进一个 32 B 结构字段。
- **强推断**：该字段 == `SwiftUI._GeometryActionModifier<Value>` 的 `value`/`action`（依据：`_GeometryActionModifier` Mn + conformance 均被导入；本函数 typeref 里 7 次出现 `_GeometryActionModifier<…>` 与 `GeometryReader<…>`；两闭包 ABI 呈现泛型 `Value` 间接传递；32 B = 两 thick closure）。语义等价于 `View.onGeometryChange(for:of:action:)`（`@inlinable`，内联后无符号）。
- **未证实（残留）**：本函数 typeref 出现的 `Value` 是 `CoreGraphics.CGFloat` 或未解析 rebase，**没有 `CGSize`** ⇒ 「这对闭包归属 `_GeometryActionModifier<CGSize>`」缺一条类型名直接证据；列 U-19-A。

---

### U-18-E　capture block `0x1000a1a40` 对应记录的字段表 + 3 个槽位归属

#### 1) `0x1000a1a40` 是元数据访问器 → 描述符 `0x1009d7d74`

```
1000a1a40  adrp x1,0x100b6e000
1000a1a44  add  x1,x1,#0x7b8      ; x1 = 0x100b6e7b8（元数据缓存槽）
1000a1a48  adrp x2,0x1009d7000
1000a1a4c  add  x2,x2,#0xd74      ; x2 = 0x1009d7d74  ← 类型描述符
1000a1a50  b    0x10002aad8       ; 尾跳 = 通用「取/建类型元数据」模板
```

`r377_fields.py 0x1009d7d74`：

```
desc 0x1009d7d74  Flags=0x00010051 kind=17(Struct) generic=0 unique=1 invProto=0 kindSpec=0x1
  Parent=0x1009d7264 -> txt_reader
  Name  @0x10097ba50 = "EbookReaderView"
  AccessFn @0x1000a1a40
  Fields=0x100aa3018  NumFields(desc+0x14)=70  FieldOffsetVectorOffset=2
```

⇒ 该记录就是 **`txt_reader.EbookReaderView`（struct，70 个字段）**。`0x100049a6c`（`saveReadingPosition`，补证17/18 主线）里 `bl 0x1000a1a40` 拿到的正是它的元数据；补证18 §四 U-18-E 说的「`ldrsw x8,[x25,#0x58]` 等 3 处」= 从**该元数据的字段偏移向量**里读「第 N 个字段的字节偏移」，再 `add x8,x24,x8`（`x24` = self 内联值基址）取字段地址。

#### 2) 字段名表（`r377_fields.py 0x1009d7d74` 全 70 项，`#` = 字段索引）

| # | 字段名 | # | 字段名 | # | 字段名 | # | 字段名 |
|---|---|---|---|---|---|---|---|
| 0 | `book` | 18 | `_errorMessage` | 35 | `_markedFinished` | 52 | `_displayedNightMode` |
| 1 | `_settings` | 19 | `_showMarks` | 36 | `_finishAnimationVisible` | 53 | `_epubCanvas` |
| 2 | `onProgressChange` | 20 | `_marksTab` | 37 | `_finishAnimationTask` | 54 | `_epubSnapshot` |
| 3 | `onOpened` | 21 | `_showBookmarks` | 38 | `_settingsPanelHeight` | 55 | `_foregroundCanvas` |
| 4 | `onReadingSessionEnd` | 22 | `_showContents` | 39 | `_readerHeight` | 56 | `_foregroundPaintTask` |
| 5 | `onFinish` | 23 | `_pageCount` | 40 | `_readerWidth` | 57 | `_continuousWebSession` |
| 6 | `onUnfinish` | 24 | `_pdfDocument` | 41 | `_showSearch` | 58 | `_searchCanvasSnapshot` |
| 7 | `initialSearchTarget` | 25 | `_readerReady` | 42 | `_selectionSearchQuery` | 59 | `_searchRevealTask` |
| 8 | `onRequestClose` | 26 | `_hasRenderedEPUBPage` | 43 | `_pendingEPUBNote` | 60 | `_searchPresentationActiv`(e) |
| 9 | `_dismiss` | 27 | `_saveTask` | 44 | `_searchTarget` | 61 | `_marksPresentationActive` |
| 10 | `_scenePhase` | 28 | `_showSettings` | 45 | `_searchOrigin` | 62 | `_autoInterval` |
| 11 | `_publication` | 29 | `_showDisplay` | 46 | `_searchReturnLocation` | 63 | `_autoScrollSpeed` |
| 12 | `_catalog` | 30 | `_sessionAccumulator` | 47 | `_searchReturnWindow` | 64 | `_autoRunning` |
| 13 | `_selectedCatalogID` | 31 | `_readingActivityClock` | 48 | `_pdfLocationProvider` | 65 | `_autoCanResume` |
| 14 | `_source` | 32 | `_sessionStartProgress` | 49 | `_bottomControlsHeight` | 66 | `_autoTask` |
| 15 | `_state` | 33 | `_previousIdleTimer` | 50 | `_controlsVisible` | 67 | `_themeRevealTask` |
| 16 | `_navigationID` | 34 | `_isVisible` | 51 | `_openingPageHasChanged` | 68 | `_previousThemeSettings` |
| 17 | `_pageTurnRequest` | | | | | 69 | `_themeRevision` |

（带 `_` 前缀 = 被 `@State`/`@StateObject` 等属性包装器投影后剩下的原始存储名；类型列见 `r377_fields.py` 原文，`0x1009ebxxx` 为 typeref 记录地址。）

#### 3) `0x100049a6c` 里 6 处 `ldrsw` → 字段归属（`r361_a.txt` 行号：43/72/114/154/182/185）

字段偏移向量基址取 **metadata + 0x10** 时（索引 = `(word_off - 0x10)/4`）得到语义自洽的一组：

| 站点 | 指令原文 | 字偏移 | 索引 | 字段名 | 语义互证（依据） |
|---|---|---|---|---|---|
| `100049b14` | `ldrsw x20, [x0, #0x48]` | `0x48` | 14 | **`_source`** | 紧接 `100049ad0 bl 0x1009724e8`=`$s10Foundation3URLVMa`（alloca 一个 `Foundation.URL`），随后 `100049b2c add x20,x24,x20` + `bl 0x1009740e4`(State getter) ⇒ 该字段是「书源 URL」；`0x100017b38` 里把它 `deletingLastPathComponent()` 后写 `readonly-reading-state.json`（补证18 U-17-A）。**State getter 读 URL 型 State 的属性名无法从类型确认，但「是 URL」与 `_source`（字段类型 typeref `0x1009eb1a8`）相符** |
| `100049b88` | `ldrsw x8, [x25, #0x3c]` | `0x3c` | 11 | **`_publication`** | 用于构造待编码结构中的书目元信息 |
| `100049c30` | `ldrsw x8, [x25, #0x4c]` | `0x4c` | 15 | **`_state`** | 紧接着 `ldp q0,q1,[x8,#0x40]; ldr x9,[x8,#0x60]; ldp q0,q1,[x8]; ldp q1,q0,[x8,#0x20]` = 整块拷 **0x68 = 104 B** 到 `x19+0x20..x19+0x88`；随后 `100049c6c sub x8,x29,#0xb0`（间接结果缓冲）+ `100049c70 add x20,x19,#0x20`（**swiftself = 刚拷的 104 B**）+ `100049c74 bl 0x1009740e4`（`State.wrappedValue.getter`）⇒ 读的是「某 State 的 wrappedValue，宽度 ≈ 104 B」，再 `100049c78 x20=x29-0xb0` 把该值交给 `100049c84 bl 0x100017b38`（`JSONEncoder.encode` + `Data.write`）。⇒ **`readonly-reading-state.json` 的顶层载荷 = `_state.wrappedValue`**（`State<T>` 的存储内联 T，故 `State` 本身也 ~104 B） |
| `100049cd0` | `ldrsw x8, [x25, #0x58]` | `0x58` | 18 | **`_errorMessage`** | catch 分支专用：`0x100049ccc bl 0x10019c810` 取本地化文案（`String` 在 x0/x1）→ `stp x0,x1,[x19,#0x8]` → `100049d1c bl 0x1009740f0`（`State.wrappedValue.setter`）。**「保存失败 → 写错误文案 State」= `_errorMessage`** |
| `100049d40` | `ldrsw x8, [x25, #0x18]` | `0x18` | 2 | **`onProgressChange`** | `ldp x27,x21,[x8]` = 取 **16 B thick closure `(fn, ctx)`**；成功分支尾 `blr x27`（`x0=0, w1=1, x20=x21`）。字段类型 typeref 为 `ySd_…`=`(Double) -> Void` ⇒ 只有 `onProgressChange` 符合 |
| `100049d4c` | `ldrsw x8, [x25, #0x9c]` | `0x9c` | 35 | **`_markedFinished`** | `ldrb w9,[x8]; ldr x8,[x8,#0x8]` 读 1 字节 + 指针（Bool State 的读取形态）；随后 `100049d94 bl 0x100030164`（`d0=1.0`，动画/进度）⇒ 「若尚未标记读完 → 动画把进度推到 1.0」完全自洽 |

**对照（另一种基址读法）**：若按描述符自报的 `FieldOffsetVectorOffset=2`（即基址 metadata+0x8，索引 = `(off-8)/4`），六处会落到 `_navigationID`(16) / `_pageTurnRequest`(17) / `_marksTab`(20) / `onReadingSessionEnd`(4) / `_finishAnimationTask`(37) / `_catalog`(12)。该组与代码形态**逐条矛盾**：catch 分支写的是字符串却落到 `_marksTab`（Bool State）、`ldp x27,x21` 取到的 16 B thick closure 落到 `_finishAnimationTask`（Task 引用）、`ldrsw` 读 URL 却落到 `_navigationID`（String）。⇒ **以 metadata+0x10 为基址（索引 = (off-0x10)/4）为准**，`FieldOffsetVectorOffset` 的「+2 字」与实际存在 8 B 偏差（记为 U-19-B：需用第二例（如 `ContinuousEPUBView` 的 `onMove`）复算确认基址常量）。

#### 4) 与本轮主线（TOC 目录跳转）的接口

- `0x100049a6c` 的 catch 分支写 **`_errorMessage`**（#18）、成功分支读 **`_markedFinished`**（#35）并调 **`onProgressChange`**（#2）、写入载荷的是 **`_state`**（#15，104 B 整块）⇒ 「立即保存」的读写字段集合首次钉死到名字级。
- 与 TOC 直接相邻的两个字段：**`_catalog`**(#12) / **`_selectedCatalogID`**(#13) / **`_showContents`**(#22) / **`_navigationID`**(#16) / **`_searchReturnLocation`**(#46) / **`_searchReturnWindow`**(#47)。

---

### U-18-H　`0x100049ccc` 三个「String 对」的 count 口径 —— **闭合：UTF-8 字节数**

#### 1) 现场指令原文（`r326_dump.py 0x100049ca0 0x100049d40`）

```
100049ca0  adrp x9, 0x1009b2000
100049ca4  add  x9, x9, #0xa10          ; x9 = 0x1009b2a10（英文串字符起点）
100049ca8  sub  x9, x9, #0x20           ; x9 = 0x1009b29f0（= 起点 - 0x20）
100049cac  orr  x1, x8, #0x8000000000000000   ; 中文串的 object word
100049cb0  orr  x3, x9, #0x8000000000000000   ; 英文串的 object word
100049cb4  mov  x0, #0x39               ; =57   ← 中文串 count
100049cb8  movk x0, #0x1000, lsl #48    ; 标志位 0x1000
100049cbc  mov  x2, #0x40               ; =64   ← 英文串 count
100049cc0  movk x2, #0xd000, lsl #48    ; 标志位 0xd000
100049cc4  mov  x4, #0x0
100049cc8  mov  x5, #0x0
100049ccc  bl   0x10019c810
```

⇒ 实参确形 = 3 个 Swift `String`（各 16 B：`_countAndFlagsBits` + `object`），第 1 个 `(0x1000000000000039, x8|bit63)`、第 2 个 `(0xd000000000000040, 0x800000001009b29f0)`、第 3 个 `(0, 0)` = 空串。

#### 2) 三个字面量的真实字节（直接读 binary）

| 字面量 | 字符起点 | 实测字节数 | 字符数 | 代码里的 count | 判定 |
|---|---|---|---|---|---|
| `阅读位置保存失败，请检查设备存储空间。` | `0x1009b29d0` | **57** | 19 | `0x39` = 57 | **吻合** |
| `Unable to save reading position. Check available device storage.` | `0x1009b2a10` | **64** | 64 | `0x40` = 64 | 吻合 |
| `readonly-reading-state.json`（`0x100017c30` 处 `0x1b`） | `0x1009aa590` | **27** | 27 | `0x1b` = 27 | 吻合 |

原始字节（`0x1009b29d0`，57 B）：
```
e9 98 85 e8 af bb e4 bd 8d e7 bd ae e4 bf 9d e5 ad 98 e5 a4 b1 e8 b4 a5
ef bc 8c e8 af b7 e6 a3 80 e6 9f a5 e8 ae be e5 a4 87 e5 ad 98 e5 82 a8
e7 a9 ba e9 97 b4 e3 80 82 00
```
（`e9 98 85` = 阅、`e8 af bb` = 读、`e4 bd 8d` = 位、`e7 bd ae` = 置 …；末 `e3 80 82` = `。`）

#### 3) 结论

- **count 口径 = UTF-8 码元（字节）数**，不是 UTF-16 code units、也不是「含 padding」。3 例全部对上（57 / 64 / 27）。
- 补证18 §四 U-18-H 的「中文串 `0x39`=57 对 48 字节/16 字不吻合」**根因是转写错误**：真实文案是「**阅读**位置保存失败…」（不是「您的位置…」），19 字 × 3 B = **57 B**，与 57 完全相等。见 §四 C2。
- 附带观察（记为 U-19-C，不影响上面结论）：三个字面量的 `object` word 都是 `字符起点 − 0x20` 再 `orr #0x8000000000000000`（`0x100049ca8 sub x9,x9,#0x20` 是编译期显式减法）。但这 0x20 B 前缀**并不是**含 count/flags 的记录头（`0x1009b29b0` 处是上一串 ASCII `reader.epub.autoScrollSpeed`、`0x1009b29f0` 处是中文串尾部字节）⇒ 该 −0x20 只是一条**固定偏移约定**，count 实际来自 `_countAndFlagsBits` 低 48 位。−0x20 的 stdlib 侧理由留给后续（需 libswiftCore 反汇编）。

---

### U-18-F + U-18-G（合并）　**均未证实**，仅补锚点

#### U-18-F（U-17-F onMove 的 switch 归属）

本轮只取到字段表锚点，未下钻跳表：

| 项 | 值（`r377_fields.py 0x1009d7c58`） |
|---|---|
| 描述符 | `0x1009d7c58`，kind=17 Struct，name `ContinuousEPUBView`，`AccessFn 0x100077fd0`，**18 字段**，`Fields=0x100aa2db4` |
| 字段 7 | `onChapterAnchor`，类型记录 `0x1009ead96`，mangle 片段 `ySi_SStc` ⇒ `(Int, String) -> Void` |
| 字段 12 | **`onMove`**，类型记录 `0x1009eada0`，片段 `y \x02 …` ⇒ `(EbookLocation) -> Void`（与补证17 §闭-2 一致） |
| 字段 13 | `onNavigate`，类型记录 `0x1009ead58` |
| 字段 14 | `onError`，`ySSc` = `(String) -> Void` |
| 字段 15 | `canvasReference`（flag 0x2，无修饰器） |

下一步做法（不变）：对 `0x1009eada0` 的类型流解出 `EbookLocation` 的 SR2 目标 → 找到对应闭包体函数 → 在该函数内找 `adrp+add` 到 `__TEXT,__const` 跳表 + `ldrsw` + `add` + `br` 模式 → 用 `r381b_ty.py`/`r361_name.py` 把每格目标定名。**注意**：`r381b_ty.py` 第 2 种用法（`<record_addr>`）假定输入是 `{rel32,len}` **8 字节记录**；`__swift5_fieldmd` 的字段记录是 12 B（`{name_rel, type_rel, …}`），字段**类型**应直接把 `typeRecAddr` 当「mangled 类型流起点」来读，不能当记录头。本轮试跑 `r381b_ty.py 0x1009eada0` 因此解出垃圾长度（`len=6488082`）——已定位为口径问题，不是数据损坏。

#### U-18-G（U-17-G `w1` bit0 的 stdlib 语义）

- 本地源码副本盘点：`/tmp/rt_dl` = Swift **runtime** 源码（`Metadata.cpp` `MetadataLookup.cpp` `ABIMetadata.h` `Enum.cpp` `HeapObject.cpp` `KnownMetadata.cpp` `Records*.h`）；`/tmp/irgen_dl` = **IRGen** 源码（`GenArchetype.cpp` `ClassLayout.cpp` `CallEmission.h` `APIGen.*` …）。**两者都不含 SwiftUI 的 `State` / `_searchReturnWindow` 协程（`_modify`）ABI**；`rg -il 'State'` 命中的是 `TypeState`/IRGen 状态机等无关内容。
- ⇒ 结论维持补证17/18：二进制侧「`w1` 恒 0、`tbz` 分支静态不执行」不变；**stdlib 侧原因仍未证实**（需 libswiftCore 的 `SwiftUI.State._modify` 生成器代码或设备 `dyld_shared_cache` 反汇编）。

---

## 四、更正前轮

| # | 原结论（位置） | 新证据 | 改判 |
|---|---|---|---|
| **C1** | 补证18 §三 C3 / §二 U-17-A：「`0x1000260c8` 的第 2 参是 mangled 名指针（`x1=0x10097c070` 之类）」 | 该地址处是 8 B 记录 `{int32 rel, uint32 len}`：`0x10097c070` → `rel=0x829c8,len=0x42a` ⇒ 流地址 `0x1009fea38`（1066 B），内容为 typeref 流（`02 <rel32>` = SR2） | 该桩的第 2 参应记为「**typeref 记录指针**」，不是字符串指针；解读方式见 §二 |
| **C2** | 补证18 §四 U-18-H：「中文串 … `0x39`=57 对 **48 字节 / 16 字** 不吻合」；§三 C3 把文案写作「**您的位置保存失败，请检查设备存储空间。**」 | 实际字节 `0x1009b29d0` 起 57 B =「**阅读**位置保存失败，请检查设备存储空间。」（19 字 × 3 B = 57 B） | 文案与长度均更正；count 口径 = **UTF-8 字节数**，三例全对，U-18-H **闭合** |
| **C3** | 补证18 §一 U-17-H / §四 U-18-A：把 `0x100039344` 的闭包对去向留作「待查 `0x100038e10`」 | `0x100038e10` 47 条 `bl/b` 全列 → 无几何消费者；全 binary `onGeometryChange` 0 命中；新发现 `_GeometryActionModifier` 的 Mn/conformance 均被导入，本函数 typeref 中 `_GeometryActionModifier<…>` 7 次 | 该项从「未证实」升级为「闭合（无直调/去向=结构字段）+ 强推断（`_GeometryActionModifier`）」 |
| **C4** | 补证18 §四 U-18-E：「`0x1000a1a40` 对应的 record 待跑字段名」 | 描述符 = `0x1009d7d74`（`EbookReaderView`，70 字段），字段表已出（§三 U-18-E 2） | `#0x58`=`_errorMessage`、`#0x4c`=`_state`、`#0x48`=`_source`（另有 `#0x3c`/`#0x18`/`#0x9c`），补证18 的三个「未知槽」全部给出名字 |
| **C5** | 补证18 §二 U-17-A / §四 U-18-E：「捕获块 **96 B**」 | `0x100049c30..c54` 的整块拷贝 = `ldp q0,q1,[x8,#0x40]`(32) + `ldr x9,[x8,#0x60]`(8) + `ldp q0,q1,[x8]`(32) + `ldp q1,q0,[x8,#0x20]`(32) = **0x68 = 104 B**，源 = `self._state`（#15）；再经 `bl 0x1009740e4`(State getter，swiftself = 该 104 B 副本、x8 = `x29-0xb0`) → `bl 0x100017b38` 编码落盘 | 「96 B」更正为「**104 B**，字段 = `_state`（`State<T>.wrappedValue`）」 |

---

## 五、未证实（本轮产出）

| # | 项 | 现状 | 判据 / 下一步 |
|---|---|---|---|
| **U-19-A** | 闭包对归属 `_GeometryActionModifier<CGSize>` 的类型名直接证据 | 形状/ABI/导入三面吻合，但 `0x100039344` 的 37 条 typeref 里只有 `<CGFloat>` 与 `<未解析 rebase 0x100b1e410>`，无 `CGSize` | 解 `0x100b1e410` 的 rebase 目标描述符（`('rebase',4305286040)`）；或找另一个「用 `(GeometryProxy)->CGSize`」的 body 的 typeref |
| **U-19-B** | `EbookReaderView` 字段偏移向量基址常量（实测 metadata+0x10 vs 描述符报 `FieldOffsetVectorOffset=2` ⇒ +0x8） | 已用「catch 写 String / 16 B thick closure / Bool State / URL」四条语义反证 +0x8 读法 | 用第二例复算：`ContinuousEPUBView`（`FieldOffsetVectorOffset=2`）的 `onMove`(#12) 在某个 `body` 里的 `ldrsw` 站点，看偏移字是否落在 `0x10+4*12 = 0x40` |
| **U-19-C** | 字符串字面量 `object` word = `字符起点 − 0x20` 的 stdlib 理由（那 0x20 B 不是头部记录） | 3 例一致，且 `sub x9,x9,#0x20` 是显式编译期减法 | 需 libswiftCore / dyld_shared_cache |
| **U-19-D** | `SQ12CoreGraphicsyHCg_` / `A64_` 的完整 demangle（CoreGraphics 数值类型糖衣） | 反向搜得 ASCII 出现 76 次，属 mangling 固定片段 | 需 `swift-demangle` |
| **U-18-F** | onMove 的 switch 归属 | 见 §三 | 见 §三 |
| **U-18-G** | `w1` bit0 的 stdlib 语义 | 见 §三 | 见 §三 |

---

## 六、本轮新脚本清单（全部在 `/tmp/txtr/`，前缀 `r381b_`）

| 文件 | 作用 |
|---|---|
| `r381b_mnames.py` | `<lo> <hi>` 区间内所有 `bl 0x1000260c8` 站点 + 其 `x1` 实参（**第一版**：把 x1 当字符串读，输出为乱码 —— 已由 `r381b_names2.py` 取代，保留以示口径演进的对照） |
| `r381b_names2.py` | 同上，但把 `x1` 当 `{int32 rel, uint32 len}` 记录解引用（仍按字符串打印，用于快速确认「不是字符串」） |
| **`r381b_ty.py`** | ① `r381b_ty.py --fn <lo> <hi>`：区间内所有 `bl 0x1000260c8` 的 typeref 记录 → 解码成 `<SR2 GOT 名>`+ASCII 的可读类型骨架；② `r381b_ty.py <record_addr>`：单条 8 B 记录解码。**注意**：只适用于 `{rel32,len}` 8 B 记录（`__swift5_typeref`），不能喂 `__swift5_fieldmd` 的 12 B 字段记录（U-18-F 已踩） |
| `r381b_a1.txt` | `r361_fncalls.py 0x100038e10 0x100039344` 输出（47 行，U-18-A 闭合证据） |
| `r381b_a2.txt` | `r381b_names2.py 0x100039344 0x10003ade8` 输出（37 行，证明 x1 不是字符串） |
| `r381b_a3.txt` | `r381b_ty.py --fn 0x100039344 0x10003ade8` 输出（78 行，U-18-A 的 typeref 解码，含 7 处 `_GeometryActionModifier`） |

```bash
# U-18-A
python3 /tmp/txtr/r361_fncalls.py 0x100038e10 0x100039344 > /tmp/txtr/r381b_a1.txt
python3 /tmp/txtr/r381b_ty.py --fn 0x100039344 0x10003ade8 > /tmp/txtr/r381b_a3.txt
python3 - <<'EOF'   # 全 binary 搜 onGeometryChange / GeometryReader + SR2 命中数
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()
print(B.count(b'onGeometryChange'), B.count(b'GeometryReader'))
for tgt in (0x100b1b5d8,0x100b1ad68):
    n=0
    for i in range(len(B)-6):
        if B[i]==2 and (0x100000000+i+1)+struct.unpack_from('<i',B,i+1)[0]==tgt: n+=1
    print(hex(tgt),n)
EOF
python3 /tmp/txtr/r326_dump.py 0x10003ade8 0x10003ae80     # 两个闭包体
python3 /tmp/txtr/r326_dump.py 0x100039b20 0x100039bf0     # 闭包对落户点

# U-18-E
python3 /tmp/txtr/r326_dump.py 0x1000a1a40 0x1000a1a54     # 访问器 -> 描述符 0x1009d7d74
python3 /tmp/txtr/r377_fields.py 0x1009d7d74               # 70 字段名表
rg -n 'ldrsw' /tmp/txtr/r361_a.txt                         # 6 处字段偏移读取

# U-18-H
python3 -c "
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()
for va in (0x1009b29d0,0x1009b2a10,0x1009aa590):
    o=va-0x100000000; s=B[o:o+90].split(b'\x00')[0]
    print(hex(va), len(s), s.decode('utf-8'))"

# U-18-F
python3 /tmp/txtr/r377_fields.py 0x1009d7c58               # ContinuousEPUBView 18 字段，onMove = #12
```

---

## 七、下轮可接残线

1. **U-19-B**（最省力、收益直接）：用 `ContinuousEPUBView.onMove`(#12) 复算字段偏移向量基址 → 若确认为 `metadata+0x10`，则 `EbookReaderView` 的 70 个字段偏移可**一次性全表算出**，后续任何 `ldrsw [x25,#xx]` 都能 1 秒定名，主线（TOC/阅读位置）受益最大。
2. **U-19-A**：解 `0x100b1e410` 的 rebase 目标（`4305286040`）→ 定 `_GeometryActionModifier<?>` 的 `Value`；若它是 `CGSize`，U-18-A 即可从「强推断」升级为闭合。
3. **U-18-F**：按 §三 的做法（把 `typeRecAddr` 当 mangled 流起点）解 `0x1009eada0` → `EbookLocation` 跳表。
4. **`_state`（104 B）的 JSON 顶层结构**：本轮已把 104 B 载荷源头钉到 `EbookReaderView._state`（#15）；下一步对该字段的 typeref 记录 `0x1009eb232` 解出 struct 名与字段表，即可枚举 `readonly-reading-state.json` 的 key。
