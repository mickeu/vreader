# 静页阅读反汇编取证 · TOC 目录跳转专项 补证 17（第 352 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证16.md`（第 342 轮）§10「未证实 / 下一步」U-16-A..U-16-H（8 条）。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）。反汇编：`/tmp/txtr/full.asm`。
> 符号表：`stubmap.json`（1860 条）、`r171_fixups.pkl['fix']`（`('bind',ord,名)` / `('rebase',va)`）。
> 本轮脚本前缀 `r352_`，全部在 `/tmp/txtr/`。本轮**只读**，未改动任何既有文件。

## 一、闭合

### 闭-1　U-16-D 闭合：`0x100016a10` = 自造 scheme 串构造函数 `"jingye-source-" + String(describing: Int) [+ "-" + String]`

**函数边界**（`r176_fstarts.json`）：`0x100016a10..0x100016b20`（272 B，独立函数）。

**入参 ABI（事实）**
- `x0,x1` = 一个 **`String?`**（第 2 字为 0 时按 nil 处理，见下）；
- `x20` = 指向一个结构的指针，函数只读它的 **`+0x20`**（8 B，当一个 `Int` 用）；
- 返回 `(x0,x1)` = 新 `String`（16 B，寄存器返回）。

**指令依据（逐条）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `100016a28` | `mov x22, x20` | 保存结构指针 |
| `100016a2c` | `mov x23, x1` | 保存 `String?` 第 2 字 |
| `100016a30` | `mov x21, x0` | 保存 `String?` 第 1 字 |
| `100016a34` | `mov x19, #-0x2000000000000000` | `0xE000000000000000` = 空小串（count=0, 判别位 `0xE0`） |
| `100016a38` | `stp xzr, x19, [sp, #0x10]` | 累加器初值 = 空 `String` |
| `100016a40..a44` | `mov w0,#0x10 ; bl 0x100975908` | `$ss11_StringGutsV4growyySiF` = `_StringGuts.grow(_:)`，容量预分配 16 |
| `100016a50..a70` | `mov x8,#0x696a / movk #0x676e,lsl16 / movk #0x6579,lsl32 / movk #0x732d,lsl48`；`mov x9,#0x756f / movk #0x6372,lsl16 / movk #0x2d65,lsl32 / movk #0xee00,lsl48`；`stp x8,x9,[sp,#0x10]` | 小串常量：`x8=0x732d6579676e696a` → 字节 `6a 69 6e 67 79 65 2d 73` = **`"jingye-s"`**；`x9=0xee002d656372756f` → `6f 75 72 63 65 2d 00 ee` = **`"ource-"`** + 判别字节 `0xEE`（count=14）⇒ **常量 = `"jingye-source-"`（14 字符）**，并直接作为累加器写入 `sp+0x10` |
| `100016a74..a78` | `ldr x8,[x22,#0x20]` / `str x8,[sp,#0x8]` | **读结构 `+0x20`（8 B）到栈** |
| `100016a7c..a90` | `adrp/ldr x0=0x100b1cc78` / `x1=0x100b1ccc8` / `add x20,sp,#0x8` / `bl 0x100975ddc` | `x0 = ('bind',2067,'_$sSiN')`（**Int 元数据**）、`x1 = ('bind',2077,'_$sSis23CustomStringConvertiblesWP')`（Int 的 `CustomStringConvertible` witness 表）；`0x100975ddc = $ss23CustomStringConvertibleP11descriptionSSvgTj`（协议 witness 分派，self 经 x20 间接传入）⇒ **`String(describing: Int)`** |
| `100016a98..a9c` | `add x20,sp,#0x10 ; bl 0x100974c60` | `$sSS6appendyySSF` = `String.append(_:)` 把 description 追加进累加器 |
| `100016aa8..ab0` | `mov x1,x23 ; ldp x23,x22,[sp,#0x10] ; cbz x1,0x100016ad4` | **第 2 字为 0 ⇒ nil 分支**（Swift `String?` 的 spare-bit 编码在本二进制的实测口径 = 第 2 字全 0） |
| `100016ad4` | `mov x21,#0x0` | nil：`x21=0`，`x19` 仍是 `0xE000000000000000` ⇒ 之后追加的是空串（**无后缀**） |
| `100016ab4..ac8` | `mov w8,#0x2d ; mov x9,#-0x1f00000000000000 ; stp x8,x9,[sp,#0x10] ; mov x0,x21 ; bl 0x100974c60` | 非 nil：临时串 `"-"`（`0x2d` + 判别位 `0xE1`，count=1），再把入参 `String`（`x21`=字0，`x1` 仍 = `x23`=字1）`append` 进去 ⇒ `"-" + s` |
| `100016ae4..af0` | `add x20,sp,#0x10 ; mov x0,x21 ; mov x1,x19 ; bl 0x100974c60` | 把 `"-"+s`（或空串）追加进累加器 |
| `100016b04` | `ldp x0, x1, [sp, #0x10]` | 返回累加器 |

**伪代码（可直接实现）**
```swift
// 0x100016a10  (x20 = 结构指针，x0/x1 = String?)
func sourceToken(_ s: String?) -> String {           // 返回 "jingye-source-<n>[-<s>]"
    var out = "jingye-source-"                       // 0x100016a50..a70，14 字符常量
    out += String(describing: UnsafePointer<Int>(bitPattern: ctx)! .pointee_at_0x20)  // Int → description
    if let s { out += "-" + s }                      // nil（第 2 字 == 0）时不追加
    return out
}
```

**7 处调用点**（`python3 /tmp/txtr/r352_bl.py 0x100016a10`，全文件 4B 对齐 `bl` 扫描）

```
0x10001efa4  (in func 0x10001edd8)     0x1000250b0 / 0x1000250f4 (in func 0x100024eb4)
0x100036994  (in func 0x1000365b4)     0x10005eeac (in func 0x10005e840 = onNavigate)
0x100098ef8 / 0x100098f54 (in func 0x10009859c)
```
- 5 处把「结果再喂回第 1 参」形成两段式：`0x1000250f0 mov x1,#0x0` / `0x100098f50 mov x1,#0x0`（**显式传 nil**，即不带后缀的短形式），并在调用后用 `cbnz x20`（第 2 字）判非空；`0x10001ef9c`、`0x10003698c` 取 `[sp/结构]` 的字 0 作第 1 参。
- **onNavigate 现场（0x10005ee9c..0x10005eeb4）**：
```
10005ee9c  ldr  x20,[x19,#0x58]     ; URL
10005eea0  bl   0x1009724dc         ; $s10Foundation3URLV8fragmentSSSgvg → String? （x0,x1）
10005eea4  mov  x23,x1              ; 记下第 2 字（后面 10005eec4 对它 swift_bridgeObjectRelease）
10005eea8  add  x20,x19,#0x1c0      ; ★ x20 = 锚点元素副本（补证16 §1.4 的 0x50 B 元素，循环里 10005eca0..ecb8 拷入）
10005eeac  bl   0x100016a10
10005eeb0  mov  x20,x0 ; 10005eeb4 mov x22,x1   ; → EbookLocation.fragment（10005ef30 stp x20,x22,[x19,#0x88]）
```
⇒ B 路 `fragment = "jingye-source-" + String(elem[+0x20]) + (URL.fragment != nil ? "-" + fragment : "")`。

**连带新事实**：锚点元素（`prepared + 0x88` 表，0x50 B）**`+0x20` = `Int`**（补证16 §1.4 只列了 `+0x00 String / +0x18 Int / +0x30 String / +0x40 Double`）。见 §二 更正 C2。

---

### 闭-2　U-16-C 主项闭合：两个视图的 18 字段属性名全表（`r320_typeref.py`）

`python3 /tmp/txtr/r320_typeref.py 0x1009d7bf0`（**LocalPublicationView**，`fd 0x100aa2c1c`，nf=18，recSize=12）：

```
[ 0] url                  Foundation.URL            [ 9] pageTurnRequest      DIRECT@0x1009d7b88?
[ 1] root                 Foundation.URL            [10] catalogFragments     [String]
[ 2] fraction             Double (Sd)               [11] onChapterAnchor      ySSc        = (String) -> Void
[ 3] fragment             String? (SSSg)            [12] onReady              yyc         = () -> Void
[ 4] fixedLayout          Bool (Sb)                 [13] onToggleControls     yyc
[ 5] settings             ReaderSettings            [14] onEndAttempt         yyc
[ 6] format               BookFormat                [15] onScroll             ySdc        = (Double) -> Void
[ 7] navigationID         Foundation.UUID           [16] onNavigate           y<Foundation.URL>c = (URL) -> Void
[ 8] searchTarget         EbookSearchTarget?        [17] onError              ySSc        = (String) -> Void
```

`python3 /tmp/txtr/r320_typeref.py 0x1009d7c58`（**ContinuousEPUBView**，`fd 0x100aa2db4`，nf=18，recSize=12）：

```
[ 0] publication          DIRECT@0x1009d7320         [ 9] onReady              yyc
[ 1] root                 Foundation.URL            [10] onToggleControls     yyc
[ 2] location             DIRECT@0x1009d737c         [11] onEndAttempt         yyc
[ 3] settings             ReaderSettings            [12] onMove               y<EbookLocation>c = (EbookLocation) -> Void
[ 4] navigationID         Foundation.UUID           [13] onNavigate           y<Foundation.URL>c = (URL) -> Void
[ 5] searchTarget         EbookSearchTarget?        [14] onError              ySSc
[ 6] pageTurnRequest      DIRECT@0x1009d7b88?       [15] canvasReference      EPUBCanvasReference?
[ 7] onChapterAnchor      ySi_SStc   （两参函数类型，见下方注）  [16] selectionContext  DIRECT@0x1009d7bcc?
[ 8] onLoading            yyc                       [17] onSearchReturnScroll ySDySSSdG_SdtcSg（原文，未解）
```

> 注：`r320_typeref.py` 原样输出的 mangling 串：字段 7 `ySi_SStc`（`Si`=Int、`SS`=String、`_` 参数分隔、末 `c` = 返回 Void ⇒ 读作 `(Int, String) -> Void`；尾部 `t` 的确切含义待 demangler 复核，故**不**主张可选性）、字段 17 `ySDySSSdG_SdtcSg`（含 `Dictionary<String, Double>`，未解完）。其余 `yyc`=`() -> Void`、`ySSc`=`(String) -> Void`、`ySdc`=`(Double) -> Void`、`ySi_SStc` 的两参形式与 `ySSc` 同族。

**据此把补证16 §6 的 7 个闭包上下文落到属性名**

| allocObject 元数据 | 落点字段 | **属性名（本轮闭合）** | 闭包函数指针 |
|---|---|---|---|
| `0x100b22180` | `ContinuousEPUBView` 字段 8 | **`onLoading`** | `0x1000c2a8c` |
| `0x100b221a8` | `ContinuousEPUBView` 字段 9 | **`onReady`** | `0x1000c267c` |
| `0x100b221d0` | `ContinuousEPUBView` 字段 13 | **`onNavigate`** | `0x1000c67b0` |
| `0x100b221f8` | `ContinuousEPUBView` 字段 14 | **`onError`** | `0x1000c67dc` |
| `0x100b22108` | `LocalPublicationView` 字段 12 | **`onReady`** | `0x1000c667c` |
| `0x100b22130` | `LocalPublicationView` 字段 16 | **`onNavigate`** | `0x1000c288c` → `0x1000c2a94` → `0x10005e840`（补证16 §1） |
| `0x100b22158` | `LocalPublicationView` 字段 17 | **`onError`** | `0x1000c2890` → `0x1000c2ad4` → `0x10005f0ac`（补证15 §4） |

**TOC 相关的新字段事实（补证16 未列）**
- `ContinuousEPUBView` 字段 7 **`onChapterAnchor`** 类型串 `ySi_SStc`：两参函数类型，读作 **`(Int, String) -> Void`** —— 与目录跳转（章节序号 + 锚点串）签名对应的回调槽（`LocalPublicationView` 侧的同名字段则是单参 `(String) -> Void`）。
- `LocalPublicationView` 字段 11 **`onChapterAnchor`** 类型 `ySSc`：`(String) -> Void`；字段 10 **`catalogFragments: [String]`**。
- `ContinuousEPUBView` 字段 12 **`onMove`** 类型 `y<EbookLocation>c`：`(EbookLocation) -> Void`（补证16 U-16-G 的 onMove 字段名 = 字段 12）。

---

### 闭-3　U-16-H 闭合：`0x10002d510` 只有 5 个调用现场，`w1` bit0 静态恒 0

- `python3 /tmp/txtr/r352_bl.py 0x10002d510` → **hits=0**（全文件 4B 对齐 `bl` 扫描无命中）⇒ `0x10002d510` 只能经 `0x10002d448` 的**返回值**（x0）用 `blr` 到达。
- `python3 /tmp/txtr/r343_scanptr.py 0x10002d510` → **hits=0**（8B 对齐 chained-fixup 指针扫描无命中）⇒ 没有数据段指针引用。
- `python3 /tmp/txtr/r352_bl.py 0x10002d448` → 5 个调用点，逐个核 `w1`：

| # | `bl 0x10002d448` | `blr`（→ `0x10002d510`）| `w1` 现场 |
|---|---|---|---|
| 1 | `0x1000360b0`（func `0x100035ed4`）| `0x1000360e4 blr x28` | `1000360e0 mov w1,#0x0` |
| 2 | `0x10003729c`（func `0x10003726c`）| `0x1000372cc blr x21` / `0x1000372e8 blr x21` | `1000372c8 mov w1,#0x0` / `1000372e4 mov w1,#0x0` |
| 3 | `0x100038c0c`（func `0x100038be0`）| `0x100038c38 blr x21` / `0x100038c54 blr x21` | `100038c34 mov w1,#0x0` / `100038c50 mov w1,#0x0` |
| 4 | `0x10003aec8`（func `0x10003ae10`）| `0x10003af10 blr x20` | `10003af0c mov w1,#0x0` |
| 5 | `0x10004c94c`（func `0x10004c934`）| `0x10004c994 blr x19` | `10004c990 mov w1,#0x0` |

⇒ **`tbz w1,#0` 之外的那条「对 盒[0x98] 多做一次 retain/release」路径（补证16 §2.2 末）在本二进制里静态永不执行**；`0x10002d510` 全程只走 `w1=0` 形态。

**4 个新调用现场的语义（事实，可供 TOC 侧复用）**
- 5 处都是「取当前值 → 若 `[x1,#0x28]`（= `盒+0x98`，值里的引用字）非零则先算新值 → 提交」的模板：`1000372a4 ldr x8,[x1,#0x28] ; cbz x8,0x1000372e0`（3/4/5 号位同形）。
- **4 号位 `0x10003ae10` 与 5 号位 `0x10004c934` 直接把该字段写成 nil**：
```
10003aed8  stp  xzr,xzr,[x1,#0x8]      ; 载荷清零
10003aedc  str  xzr,[x1,#0x18]
10003aee0  mov  w8,#0x1
10003aee4  strb w8,[x1,#0x20]          ; tag = 1 → nil（x1 = 盒+0x70 = 0x10002d448 返回的 yield 缓冲）
10004c95c..968 同一模板
```
- 4 号位前面 `10003ae34..aebc` 是「读 `view` 两个 `State<Double>`（md 槽 `[x22,#0xb0]`、`[x22,#0xac]`）与入参 `d8,d9` 比较，任一不等才写」；5 号位 `10004c96c ldr x0,[x0,#0x970]`（GOT `0x100b1d970`）+ `bl 0x10019f6a0` + 回写 `[x20,#0x28]`。

---

### 闭-4　U-16-A 主项闭合：`_saveTask` 走 0.5 s `sleep` 分支，睡眠后调 **`0x100049a6c`（`EbookReaderView` 方法，swiftself=x20）** 就是业务调用点

**1) 任务入口链路（事实）**

| 链接 | 地址 | 原文 / 依据 |
|---|---|---|
| async 函数指针记录 | `0x10097c810` | `python3 -c` 解 `{int32 rel; uint32 len}`：`rel=-0x8c6024` ⇒ 目标 `0x1000b67ec`（补证16 §4 的 `x3=0x10097c810` 即此记录） |
| 闭包入口 trampoline | `0x1000b67ec` | `mov x19,x0`；`bl 0x1000a1a40`（`EbookReaderView` md 访问器）→ `ldrb w8,[md,#0x50]; add x9,x8,#0x20; bic x24,x9,x8`（内联值偏移）；`ldp x21,x23,[x20,#0x10]`；`ldr w0,[0x10097c80c]` + `bl swift_task_alloc`；`stp x22,(0x1000c63ac),[x0]`；`add x3,x20,x24`；`b 0x10005b664` |
| **任务体首恢复点** | `0x10005b664` | `10005b67c str x3,[x22,#0x10]`（★ `[ctx+0x10]` = &EbookReaderView 内联值）；`bl 0x100975a7c ($ss15ContinuousClockVMa)`；`bl swift_task_alloc`（时钟临时值）；`bl 0x10097505c ($sScMMa)`；`bl 0x100975050 ($sScM6sharedScMvgZ)`；`bl 0x100975008 ($sScA15unownedExecutorScevgTj)`；`10005b704..718 b 0x100977114`（`swift_task_switch(0x10005b71c, …)`）⇒ **切到 MainActor 执行器** |
| 睡眠体 | `0x10005b71c` | `ldr x8,[x22,#0x28]`（时钟缓冲）；`bl 0x100975fa4 ($ss5ClockPss010ContinuousA0VRszrlE10continuousADvgZ)`；`mov x8,#0xd3b20000 / movk #0x5b59,lsl32 / movk #0x6f0,lsl48` ⇒ **`0x06F05B59D3B20000` = 5×10^17 阿秒 = 0.5 s**；`ldp w9,w0,[0x10097d418]`（`rel=-0x8901e4` ⇒ 子异步函数 `0x1000ed234`；`len=128` = 子帧上下文尺寸）+ `bl swift_task_alloc`；`stp x22,(0x10005b7a0),[x0]`；`mov x1,#0 / x2,#0 / x3,#0 / w4,#1`；`10005b79c br x5` ⇒ **`await clock.sleep(for: .seconds(0.5))`** |
| 睡眠后恢复点 | `0x10005b7a0` | `ldr x0,[x23,#0x48]; bl 0x1009770d8 (swift_task_dealloc)`；`cbz x20` 错误分支 `bl 0x100976e14 (swift_errorRelease)`；`ldr x8,[x24,#0x8]; mov x0,x19; mov x1,x21; blr x8` ← **价值见证 destroy**（x24 = `[ctx+0x20]` = `ldur x8,[md,#-0x8]` = VWT，`[VWT+8]` = `valueWitness.destroy`，签名 `(value_ptr, metadata)`）；`10005b7f8 ldp x1,x2,[x23,#0x38]`；主路径 `swift_task_switch(0x10005b83c)`，错误路径 `swift_task_switch(0x1000c67e8)`（`10005b7fc adrp x0,0x1000c6000 ; add x0,x0,#0x7e8`） |
| **业务调用点** | `0x10005b83c` | `ldr x0,[x22,#0x30]; bl 0x100977030 (swift_release)`（放掉 `MainActor.shared`）；`bl 0x1009750d4 ($sScTss5NeverORszABRs_rlE11isCancelledSbvgZ)`；`tbnz w0,#0,0x10005b868`（已取消 → 跳过）；**`10005b860 ldr x20,[x22,#0x10]`（= &EbookReaderView）+ `10005b864 bl 0x100049a6c`**；`ldr x0,[x22,#0x28]; bl swift_task_dealloc`；`ldr x0,[x22,#0x8]; br x0` |

**伪代码（可直接实现）**
```swift
// view._saveTask = Task { @MainActor in
//     try? await Task.sleep(for: .seconds(0.5))        // ContinuousClock.sleep(for:)
//     guard !Task.isCancelled else { return }
//     self.<method 0x100049a6c>()                       // swiftself = EbookReaderView
// }
```
⇒ 该任务是「**延迟 0.5 s 的防抖（debounce）保存**」：`sleep` → 取消检查 → 调 `0x100049a6c`。

**2) 业务方法 `0x100049a6c`（`EbookReaderView`，自 swiftself x20，876 B，`0x100049a6c..0x100049dd8`）**

- 入口 `100049a90 mov x24,x20`（self 存 x24），先做两次 alloca（`bl 0x1000260c8(0x100b6d5e0, 0x10097a300)` 与 `bl 0x1009724e8 ($s10Foundation3URLVMa)`）。
- `100049b0c bl 0x1000a1a40`（`EbookReaderView` md）→ `100049b14 ldrsw x20,[x0,#0x48]` → 槽 14；随后 `bl 0x1009740e4 (State.wrappedValue.getter)` → `ldr x8,[x26,#0x30] … blr x8`（`getEnumTagSinglePayload`）→ `100049b4c cmp w0,#0x1 ; b.ne 0x100049b70`，否则 `bl 0x100029a38` 销毁后 `b 0x100049db8` ⇒ **`guard let <字段14> = self._xxx else { return }`**。
- 该方法内用到的 md 槽（`ldrsw [x25,#0xNN]`，字段号 = `(0xNN−0x10)/4`）：`0x48`=14、`0x3c`=11、`0x4c`=15、`0x58`=18、`0x18`=2、`0x9c`=35、`0x5c`=19、`0xe4`=53。
- 3 处 `SwiftUI.State.wrappedValue.setter`（`0x1009740f0`）：`100049d1c`、`100049eb0`、以及 `100049c74/100049d18` 段的 getter→setter 对 ⇒ **它是一个「读若干 `State` → 写若干 `State`」的同步状态收尾方法**。
- 外部调用：`100049ccc bl 0x10019c810`（参数 `x0=0x1000000000000039`, `x1=0x1009b29b0|0x8000000000000000`, `x2=0xD000000000000040`, `x3=0x1009b29f0|0x8…`, `x4=0,x5=0`）、`100049e5c bl 0x1002c85b8`、`100049f20 bl 0x10009ce30`、`100049eb8 bl 0x10003b9b8`、`100049c84 bl 0x100017b38`、`100049d94 bl 0x100030164`、`100049fc0 bl 0x100028350`。
- **结论**：`_saveTask` 的「业务体」= `0x100049a6c`（`EbookReaderView` 方法）。它内部**是否触及磁盘/序列化 API** 仍未逐条定名（见 §三 U-17-A）。

**3) 顺手澄清：`0x10005b884` 段（1.15 s + `withAnimation`）不是 `_saveTask`**

- `0x10005b884` 是**另一个** async 函数体的首恢复点（同样的 `str x3,[x22,#0x10]` + ContinuousClock + MainActor 模板），但它的下一个挂起点 `0x10005b93c` 用的是 `bl 0x100976130 ($ss8DurationV7secondsyABSdFZ)`，`d0 = 0x3FF2666666666666 = 1.15`（`10005b958 mov x8,#0x6666666666666666 ; 10005b95c movk x8,#0x3ff2,lsl48`），睡眠后 `0x10005ba5c` 走 `bl 0x10097439c ($s7SwiftUI9AnimationV7easeOut8durationACSd_tFZ)` + `bl 0x10097310c ($s7SwiftUI13withAnimationyxAA0D0VSg_xyKXEtKlF)`，并且经 GOT 槽 `0x100b1d958`（`('bind',2479,'_$sytN')`）取 `_$sytN` 后 **`add x3,x8,#8`**（`10005baa8..bab8`）作 `withAnimation` 的第 4 参。
- 由于 `0x1000b67ec` 的尾指令是 `b 0x10005b664`（不是 `0x10005b884`），**`_saveTask` 只走 0.5 s 那条**；1.15 s + `withAnimation(.easeOut)` 的这条是另一个延迟动画任务。
- 冲突点：后者的 `str x20,[x23,#0x50]` / `ldr x21,[x22,#0x50]` 是独立帧布局，说明二者是**两个不同 async 函数**（帧槽 `0x18/0x20/0x28/0x30/0x38/0x48/0x50` 复用但语义不同）。

---

## 二、更正

| # | 原结论（位置） | 新证据 | 改判 |
|---|---|---|---|
| **C1** | 补证16 §10 U-16-C：「`0x100b22220` 那个第 8 个上下文的落点（`stp x8,x20,[x22]`，`x22=[x19,#0xb0]` 指向的对象）未定名」 | `10005cc54..cc68`：`bl 0x1000260c8(0x100b6fda0, 0x10097ccd0)` → `str x0,[x19,#0xa8]`（**是元数据**）；`10005cc88..cc94`：`sub x8, sp, x8 ; str x8,[x19,#0xb0] ; mov sp, x8`（**栈 alloca 惯用法**，尺寸 = `ldr x9,[x8,#0x40]` 对齐后）；`10005d158 ldp x1,x22,[x19,#0xa8]`（x1=md, x22=缓冲）；`10005d15c stp x8,x20,[x22]`（闭包写缓冲偏移 0）；`10005d168 bl 0x10097709c` = `swift_storeEnumTagMultiPayload(buf, md, tag=0)` | `[x19,#0xb0]` **不是堆对象，是栈上枚举 alloca**；第 8 个上下文（`0x1000c2e3c`，ctx `0x100b22220`）落点是「枚举 case 0 的载荷前 16 B」，枚举类型 = 记录 `0x10097ccd0`（SwiftUI 视图类型串 `0x100a07f4e`）。⇒ U-16-C 的落点项闭合到「类型记录 + 偏移 + tag」级 |
| **C2** | 补证16 §1.4 表：集合 #2（`prepared+0x88`，0x50 B）元素字段只列了 `+0x00 String / +0x18 Int / +0x30 String / +0x40 Double` | `10005eea8 add x20,x19,#0x1c0` + `100016a74 ldr x8,[x22,#0x20]` + `100016a7c..a90`（Int 元数据 + `CustomStringConvertible` witness） | 元素 **`+0x20` = `Int`**（唯一被 `String(describing:)` 化的字段）；命名待证（`sourceToken` 语义上是「源标识/序号」） |
| **C3** | 补证16 §10 U-16-D：「dump `0x100016a10` 全文（0x60+ 字节）」，把它当作「B 路 fragment 派生」 | §一 闭-1：它是 `"jingye-source-" + String(describing: Int) [+ "-" + String]` 的**自造 scheme 串构造函数**，不是纯 fragment 派生 | 语义从「fragment 派生辅助」升级为「`jingye-source-<n>[-<fragment>]` 令牌构造」；入参第 2 项是 `String?`（nil = 第 2 字 0） |

| **C4** | 补证16 §7 的收尾判断：「`0x10005b7ec ldr x8,[x24,#8] ; blr x8` 处需回读 x24（VWT/闭包）来源」 | `10005b8ac ldur x8,[x0,#-0x8]`（md[−8]）+ `str x8,[x22,#0x20]`；恢复点 `10005b7d4 ldp x24,x19,[x23,#0x20]` → x24 = md[−8]、x19 = `[x23,#0x28]`（`swift_task_alloc` 缓冲）；`ldr x8,[x24,#8]` = **ValueWitnessTable+8 = `valueWitness.destroy`**，调用约定 `(x0 = 值地址, x1 = 元数据)`，与现场 `x0=x19, x1=x21(=[x23,#0x18]=md)` **逐项对上** | `blr x8` 是**价值见证 destroy（销毁 ContinuousClock 临时值）**，不是闭包/协议方法调用；补证16 把它列作「主路径调用」有误导 |
| **C5** | 补证16 §7 / §10 U-16-A 隐含：`0x10005b71c` 与 `0x10005b7a0` 同属一条「任务体」流程 | trampoline `0x1000b67ec` 尾指令 `b 0x10005b664`；`0x10005b664` 才是 `_saveTask` 的首恢复点，`0x10005b71c` 是它的第一个挂起点（`swift_task_switch(0x10005b71c)`）；而 `0x10005b884` 段（`Duration.seconds(1.15)` + `withAnimation(.easeOut)`）是**另一条** async 函数 | 任务体精确定位为 `0x10005b664 → 0x10005b71c → 0x10005b7a0 → 0x10005b83c`；`0x10005b884 → 0x10005b93c → 0x10005b9d8 → 0x10005ba5c` 属独立任务 |

---

## 三、未证实

| # | 项 | 现状（本轮进展） | 判据 / 下一步 |
|---|---|---|---|
| **U-17-A** | `0x100049a6c`（`EbookReaderView` 方法）内部到底「保存」了什么（是否落盘/序列化） | 已定位为 `_saveTask` 的唯一业务调用点（§一 闭-4），已知它读 md 槽 14/11/15/18/2/35/19/53 的 `State` 并做 3 次 `State.wrappedValue.setter`，入口 `guard let` 字段 14；外部调用 `0x10019c810`、`0x1002c85b8`、`0x10009ce30`、`0x10003b9b8`、`0x100017b38`、`0x100030164` 未定名 | ①`r320_typeref.py 0x1009d7e5c` 之外再解 `EbookReaderView` 全字段名，把槽 14/11/15/18/2/35/19/53 换成属性名；②dump `0x10019c810`/`0x1002c85b8` 判是否 UserDefaults/FileManager 写盘；③`100049ccc` 的 6 参现场（`0x1000000000000039` / `0x1000000000000040` 高位标记）需先解参数 ABI |
| **U-17-B** | `$sytN + 8`（原 U-16-B） | 新增第二处使用现场：`10005baa8 adrp/ldr x8=0x100b1d958` + `10005bab8 add x3,x8,#8` 作 `SwiftUI.withAnimation` 第 4 参（与 `Task<(),Never>` 场景无关的调用也这么用） | 符号 `_$sytN` 在 `syms.txt` 仍为 `*UND*`（定义在 dyld shared cache 的 libswiftCore）⇒ 本二进制不可静态证明 +8 的语义；需 macOS 侧 `dyld_shared_cache` |
| **U-17-C** | `_ConditionalContent/GeometryReader/ModifiedContent/ReadOnlyPDFView/ContinuousEPUBView/AccessibilityAttachmentModifier` 组成的具体 SwiftUI 视图类型（记录 `0x10097ccd0` → 串 `0x100a07f4e`，43 B，末 `…AEG_G`） | 已解出全部被引描述符（GOT bind 名见 §四），但完整 demangle 文本需 demangler | 用 `xcrun swift-demangle` 或在线 demangler 跑 `0x100a07f4e` 的 43 字节（hex 见 §四） |
| **U-17-D** | `ScP` 家族官方 demangle 文本（原 U-16-E） | 未动（本机无 demangler，`/usr/local/bin/swift` 在 iSH 内 `Exec format error`） | 需 macOS 侧 `xcrun swift-demangle '$sScP13userInitiatedScPvgZ'` 等 5 条 |
| **U-17-E** | `ContextDescriptorKind` 0x11/0x12 官方名（原 U-16-F） | 未动 | 查 Swift 6 ABI 文档（`Type`/`ExtendedType` 的 kind 值） |
| **U-17-F** | onMove 的「case → 全大写短串」switch 归属（原 U-16-G） | 本轮只新增字段事实：`ContinuousEPUBView.onMove` = 字段 12，类型 `(EbookLocation) -> Void` | 沿 `0x1000c67b0` 家族之外的 onMove 闭包体下钻；本轮时间不足 |
| **U-17-G** | `0x10002d510` 的 `w1` bit0 语义在 libswiftCore 侧的理论解释（为何要「保留/释放 `盒[0x98]`」） | 本轮已证**本二进制里 w1 恒 0**（§一 闭-3），`tbz` 分支永不执行 | 无反例存在，只能靠 SwiftUI `State._modify` 协程 ABI 文档解释；标为「静态等价于 w1=0 路径」 |
| **U-17-H** | `0x10003ae10` / `0x10004c934` 两个 `_searchReturnWindow` 写入点的调用者（谁在清 nil） | 本轮已给两个写入点现场（§一 闭-3 末尾），调用者未追 | 对 `0x10003ae10` / `0x10004c934` 跑 `r352_bl.py`（本轮未做） |

---

## 四、本轮脚本与命令（可复现）

| 文件（`/tmp/txtr/`） | 作用 |
|---|---|
| `r352_bl.py` | **本轮新增**：全文件 4B 对齐扫描 `BL`/`B`(imm26) 指向给定 target 的所有调用点，并用 `r176_fstarts.json` 标注所属函数。向量化 numpy（13 MB 一次装载，秒级） |
| `r352_16a10.txt` | `0x100016a10..0x100016b10` dump（64 行，§一 闭-1 原文） |
| `r352_save.txt` | `0x10005b6c0..0x10005b940` dump（144 行，`_saveTask` 帧） |
| `r352_async.txt` / `r352_async_ann.txt` | `0x10005b5fc..0x10005bcd8` dump（437 行）与 `r342_ann.py` 注解版（§一 闭-4） |
| `r352_work.txt` / `r352_work_ann.txt` | `0x100049a6c..0x10004a000` dump（356 行）与注解版（业务方法 `0x100049a6c`） |
| `r352_e498.txt` | `0x10005e498..0x10005e840` dump（232 行，第 8 个上下文对应的 `ViewBuilder` 闭包体） |

```bash
# 闭-1 / U-16-D
python3 /tmp/txtr/r326_dump.py 0x100016a10 0x100016b10
python3 /tmp/txtr/r352_bl.py  0x100016a10            # 7 个调用点
python3 /tmp/txtr/r342_ann.py /tmp/txtr/r352_16a10.txt
python3 -c "import pickle;F=pickle.load(open('/tmp/txtr/r171_fixups.pkl','rb'))['fix'];print(F[0x100b1cc78],F[0x100b1ccc8])"
#   → ('bind',2067,'_$sSiN') / ('bind',2077,'_$sSis23CustomStringConvertiblesWP')

# 闭-2 / U-16-C
python3 /tmp/txtr/r320_typeref.py 0x1009d7bf0        # LocalPublicationView 18 字段
python3 /tmp/txtr/r320_typeref.py 0x1009d7c58        # ContinuousEPUBView 18 字段
python3 -c "B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read();o=0x10097ccd0-0x100000000;print(B[o:o+0x10].hex())"
#   → 7eb20800 2b000000 a2b20800 2a000000   （两条 {rel32,len} 记录）
python3 /tmp/txtr/r342_ty.py 0x100a07f4e 0x100a07f7a  # 两条记录的 mangled 串解符号引用
python3 -c "import pickle;F=pickle.load(open('/tmp/txtr/r171_fixups.pkl','rb'))['fix'];[print(hex(s),F.get(s)) for s in (0x100b1b3a0,0x100b1b3b8,0x100b1ad68,0x100b1aed8,0x100b1b800)]"
#   → _ConditionalContent.Storage / _ConditionalContent / GeometryReader / ModifiedContent / AccessibilityAttachmentModifier

# 闭-3 / U-16-H
python3 /tmp/txtr/r352_bl.py 0x10002d510              # hits=0
python3 /tmp/txtr/r352_bl.py 0x10002d448              # 5 个调用点
python3 /tmp/txtr/r343_scanptr.py 0x10002d510         # hits=0（无数据段指针）
python3 /tmp/txtr/r326_dump.py 0x100037260 0x100037310
python3 /tmp/txtr/r326_dump.py 0x100038bd8 0x100038c80
python3 /tmp/txtr/r326_dump.py 0x10003ae08 0x10003aef0
python3 /tmp/txtr/r326_dump.py 0x10004c930 0x10004c9b0

# 闭-4 / U-16-A
python3 /tmp/txtr/r326_dump.py 0x1000b67ec 0x1000b6870   # trampoline，尾 b 0x10005b664
python3 /tmp/txtr/r326_dump.py 0x10005b5fc 0x10005bcd8
python3 /tmp/txtr/r326_dump.py 0x100049a6c 0x10004a000
python3 -c "
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()
for va in (0x10097c810,0x10097d418):
    rel,ln=struct.unpack_from('<iI',B,va-0x100000000); print(hex(va),'->',hex(va+rel),'len',ln)"
#   → 0x10097c810 -> 0x1000b67ec len 32 ; 0x10097d418 -> 0x1000ed234 len 128
```

**第 8 个上下文的 SwiftUI 视图类型串（原样 hex，43 B，供 demangler 用）**
```
0x100a07f4e: 02 51 34 11 00 79 02 13 2e 11 00 79 02 7d 2f 11 00 79 01 d3 fe fc ff
             02 9a 38 11 00 47 47 41 43 79 01 e8 fc fc ff 41 45 47 5f 47
```

---

## 五、统计

- **闭合 4 项**：闭-1 = U-16-D（`0x100016a10` = `"jingye-source-" + String(describing: Int) [+ "-" + String?]`，7 个调用点全列）；闭-2 = U-16-C 主项（`LocalPublicationView` / `ContinuousEPUBView` 各 18 字段属性名全表，7 个闭包上下文落到属性名 `onLoading/onReady/onNavigate/onError`）；闭-3 = U-16-H（`0x10002d510` 仅 5 个现场、`w1` 恒 0）；闭-4 = U-16-A 主项（`_saveTask` = 0.5 s `sleep` 后调 `0x100049a6c` 的业务方法）。
- **更正 5 项**（C1..C5）。
- **未证实 8 条**：U-17-A..U-17-H（其中 U-17-B/D/E/F/G 为原 U-16-B/E/F/G 的延续，U-17-A/C/H 为本轮新拆出的细项）。
- 本轮新增文件 8 个（`r352_*.py/txt`），全部在 `/tmp/txtr/`；未改动任何既有文件。

