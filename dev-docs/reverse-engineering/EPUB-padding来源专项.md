# 静页阅读（txt-reader 1.2.10）第102轮：EPUB padding 来源专项

> 取证目标：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`）；本文地址均为 vaddr。只陈述能以指令/数据流闭合的事实；所有未闭合项明确写为**未证实**。

## 一、结论：EPUB 五元组生产者、寄存器来源及精确公式

### 1. 生产者不是普通 ABI 的 Double 入参函数，而是 Swift async continuation；几何值来自 task frame 保存字段与运行时 offset 指向的对象

**事实。** 五元组生产代码位于 `0x1000e5620` 开始的 async continuation。函数序言并未保存 `d0`–`d7` 入参；相反，先从 task/context `x22` 取保存的对象、再由 runtime metadata offset 解引用：

```asm
0x1000e5650  ldr  x8,[x22,#0xa50]
0x1000e5654  ldr  x21,[x22,#0xa48]
0x1000e5658  add  x23,x21,x8
...
0x1000e577c  ldr  x8,[x22,#0xa80]
0x1000e5780  ldr  x9,[x22,#0xa50]
0x1000e5784  ldr  x23,[x22,#0xa48]
0x1000e5788  add  x9,x23,x9
0x1000e57a0  adrp x10,0x100b70000
0x1000e57a4  ldr  x10,[x10,#0x430]
0x1000e57a8  add  x10,x23,x10
0x1000e57ac  ldp  d9,d10,[x10]
```

**中文解释：** `x22` 是 continuation/task frame；`x23` 是从 frame 复原的对象。`d9,d10` 来自 `x23 + *(uint64_t*)0x100b70430`，不是该机器函数入口 `d` 寄存器传参。

### 2. `d11/d8` 的直接来源，以及 `d12` 的实际定义链

**事实。** 第二个动态 offset 槽供给四个 Double：

```asm
0x1000e5844  adrp x8,0x100b70000
0x1000e5848  ldr  x8,[x8,#0x438]
0x1000e584c  add  x8,x23,x8
0x1000e5850  ldp  d11,d0,[x8]        ; d11=slot[0], d0=slot[1]
0x1000e5854  ldp  d8,d1,[x8,#0x10]   ; d8=slot[2], d1=slot[3]
0x1000e5858  fcmp d0,d1
0x1000e585c  fcsel d0,d1,d0,ls       ; d0=min(slot[1],slot[3])
0x1000e5860  ldr  d13,[x22,#0x298]
0x1000e5864  fadd d0,d13,d0
0x1000e5868  fadd d0,d0,d0
0x1000e586c  fsub d0,d9,d0
0x1000e5870  fmov d12,1.0
```

随后 `d12` 仅在以下控制流中被重写：

```asm
0x1000e5874  fcmp d0,d12
0x1000e5878  b.ls 0x1000e58b4
0x1000e587c  cmp x19,1
0x1000e5880  b.ne 0x1000e5938
0x1000e5884  fsub d12,d9,d0
...
0x1000e58b4  cmp x19,1
0x1000e58b8  b.ne 0x1000e593c
0x1000e58bc  fmov d0,-1.0
0x1000e58c0  fadd d12,d9,d0
...
0x1000e5938  fmov d12,d0
...
0x1000e5988  fsub d12,d9,d0
```

**中文解释：** `d12` 的初始值是 `1.0`，后续是由 `d9`、`d13=[x22+0x298]`、动态 slot[1]/slot[3] 的最小值和控制流共同计算；其不是一个直接从 `ReaderSettings+0x40` 读出的寄存器，也不是函数 Double 入参。

**未证实。** 两个 global offset（`0x100b70430`、`0x100b70438`）在运行时的具体值及其归属字段没有由本静态样本命名；因此不能给 `d9/d10/d11/d8` 命名为 page size、safe area 或 settings。

### 3. 写入、消费者和公式闭合

**事实。** format 判断及五槽写入：

```asm
0x1000e5954  bl   _stringCompareWithSmolCheck...
0x1000e5a5c  tst  w21,#1
0x1000e5a60  fmov d0,24.0
0x1000e5a64  fmov d1,8.0
0x1000e5a68  fcsel d0,d1,d0,ne
0x1000e5a6c  fadd d11,d11,d13
0x1000e5a70  fmov d1,0.5
0x1000e5a74  fmul d12,d12,d1
0x1000e5a80  fadd d13,d8,d0
0x1000e5a84  mov  x0,x20
0x1000e5a88  bl   0x10023b9b0
0x1000e5a8c  fmov d8,d0
0x1000e5a90  mov  x0,x20
0x1000e5a94  bl   0x10009c7b8
0x1000e5a98  fadd d0,d13,d8
0x1000e5a9c  str  d9,[x22,#0x770]
0x1000e5aa0  str  d10,[x22,#0x778]
0x1000e5aa4  str  d12,[x22,#0x780]
0x1000e5aa8  str  d11,[x22,#0x788]
0x1000e5aac  str  d0,[x22,#0x790]
0x1000e5ab0  add  x20,x22,#0x770
0x1000e5ab4  bl   0x1000c96d4
```

消费者 `0x1000c96d4`：

```asm
0x1000c9744  ldp d0,d1,[x20,#0x10]
0x1000c9748  str d0,[x0,#0x30]   ; JS key: sidePadding
0x1000c976c  str d1,[x0,#0x60]   ; JS key: topPadding
0x1000c9798  ldr d0,[x20,#0x20]
0x1000c979c  str d0,[x0,#0x90]   ; JS key: bottomPadding
```

故已闭合：

```text
sidePadding   = 0.5 * d12_final
 topPadding   = d11_slot0 + d13_task298
bottomPadding = d8_slot2 + (8 或 24) + return(0x10023b9b0)
```

`0x10009c7b8` 在此调用后的 `d0` 未参与最终加法（`d8` 已在调用前保存为第一个 helper 的返回值），所以不得把第二个调用的返回值计入 `bottomPadding`。

## 二、safe-area 与 ReaderView 字段：本静态路径未建立读取边

### 1. ReaderView 的声明层字段位置属实

**事实。** `ReaderView` descriptor 为 `0x1009db8fc`，field descriptor 为 `0x100aa8c60`；metadata 解析记录字段顺序包括 `_readerPageSize`、`_measuredReaderPageSize`、`_readerContainerSize`、`_readerSafeAreaTop`、`_readerSafeAreaBottom`、以及 `_appliedReaderSettings`。既有 value-layout 取证将其 SwiftUI value 槽定位为：

```text
_readerPageSize +0x124
_measuredReaderPageSize +0x128
_readerContainerSize +0x12c
_readerSafeAreaTop +0x130
_readerSafeAreaBottom +0x134
_appliedReaderSettings +0x1a0
```

### 2. 没有 “ReaderView +0x130/+0x134 → EPUB continuation” 的直接指令证据

**事实。** EPUB producer 的已见输入操作数是：`[x23 + global[0x100b70430]]`、`[x23 + global[0x100b70438]]`、`[x22+0x298]`，见第一节原文；在 `0x1000e5620..0x1000e5ab4` 没有 `ldr/ldrsw [x?,#0x130]` 或 `[x?,#0x134]`。

**中文解释：** 所以无法把 `d11/d8/d13/d12` 静态归属到 `_readerSafeAreaTop/Bottom`。即使这些 ReaderView 字段确实存在，也尚未取得它们被该 EPUB task 捕获、复制到 `x23` 动态槽或 `x22+0x298` 的 store/load 连续链。

**未证实：** `_readerSafeAreaTop/Bottom` 是否影响 EPUB top/bottom padding；若影响，具体加法发生在 SwiftUI value capture、task 创建或动态 offset 指向的中间对象中，现有证据未定位。

## 三、pageSidePadding 与 applied settings：已证设置 ABI，未证流入 EPUB/TXT

### 1. `ReaderSettings.pageSidePadding` 的唯一已命名 value 槽是 `+0x40`

**事实。** ReaderSettings field descriptor `0x100aa5304` 的第 7 条是 `pageSidePadding:Sd`；copy 例程 `0x1001bc070` 原文：

```asm
0x1001bc0ac  ldr q0,[x20,#0x30]
0x1001bc0b0  str q0,[x19,#0x30]
0x1001bc0b4  ldr d0,[x20,#0x40]
0x1001bc0b8  str d0,[x19,#0x40]
```

设置加载/规范化则直接用 key：

```asm
0x1001cd110..0x1001cd12c  形成 "pageSidePadding"
0x1001cd130  fmov d0,d10
0x1001cd13c  mov x2,x23
0x1001cd140  bl 0x1001b4598
0x1001cd144  fmov d10,d0
```

helper `0x1001b45b4..0x1001b4698` 对空字典、缺键或转换失败返回输入 `d10`；其默认值完整前驱仍未闭合。

### 2. +0x40 没有流到 EPUB producer 的闭合证据

**事实。** 对 producer `0x1000e5620..0x1000e5ab4`，唯一浮点 load 是第一节所列动态槽和 `[x22,#0x298]`；没有 `ldr d?,[x?,#0x40]`，也没有已可归属 ReaderSettings value 的复制到这些槽的链。

**未证实：** `ReaderSettings.pageSidePadding → d12 → sidePadding`；同样未证 `pageSidePadding` 流入 TXT 的 CoreText 边距。`_appliedReaderSettings +0x1a0` 只是 ReaderView value 层已定位字段，尚无在 EPUB task 创建/参数设置处向该 continuation 传递的直接 `ldr`/`str` 证据。

### 3. 已定位但未闭合的候选调用/数据流集合

```text
ReaderSettings normalize/load 0x1001ccd34
  └─ key pageSidePadding -> helper 0x1001b4598 -> value+0x40
ReaderView _appliedReaderSettings value slot +0x1a0 (声明/布局)
  └─【缺：ReaderView build/body -> task capture 的 store/load】
EPUB async task continuation 0x1000e5620
  └─ x23 + global[0x100b70430/438] -> d9/d10/d11/d8
      └─ d12/d11/d0 -> task +0x780/+0x788/+0x790
          └─ 0x1000c96d4 -> JS side/top/bottomPadding
```

缺失的一环是：**将 ReaderView/ReaderSettings 或 safe-area value 写入 `x23` 两个 runtime-offset 槽、或写入 task frame `x22+0x298` 的 producer/capture 点。**

## 四、24/8 format 分支、边界与下一步

### 1. 24/8 的严格含义

**事实。** `0x1000e593c..0x1000e5958` 构造并比较 Swift small-string `"EPUB"` 与 `"TXT"`；`0x1000e5a5c..0x1000e5a68` 依据比较结果选择 `24.0` 或 `8.0`。选择结果立刻通过 `fadd d13,d8,d0` 进入最终 `bottomPadding`，见第一节。

**中文解释：** 24/8 是该 EPUB pagination continuation 的**按格式字符串比较分支所选 bottomPadding 加数**。它不是 pageSidePadding、不是 ReaderSettings 的默认值、也没有证据表明它等于 Chrome/UI/safe-area；其业务命名为“Chrome/默认边距”均属**未证实**。

### 2. JavaScript 最终用途

**事实。** pagination JS（C-string `0x1009b5630`）使用：

```javascript
const pageHeight=Math.max(canvasHeight-pageTop-pageBottom,1);
padding:0 ${sidePadding}px!important;
column-width:${Math.max(pageWidth-2*sidePadding,1)}px!important;
column-gap:${2*sidePadding}px!important;
```

因此 side 同时影响左右 CSS padding、column width 和 column gap；top/bottom 影响 page height。JS 的 `top=32`、`bottom=12` 是缺参 fallback，不能作为本 native producer 的数值来源。

### 3. 待验证与可执行下一步

1. 在运行态读取 `0x100b70430/438` 的 offset 值；对对应 `x23+offset` 四 Double 设硬件 watchpoint，捕获写者，才能为 `d9/d10/d11/d8` 定名。
2. 在 continuation `0x1000e57ac/5850/5854/5860/5aa4/5aa8/5aac` 前记录寄存器和 `x22/x23`，将实测值与 ReaderView safe-area、container/page size 及 ReaderSettings+0x40 对照。
3. 对 ReaderView `_appliedReaderSettings` 的真实 runtime address/offset 设 watchpoint，追到创建 `0x1000e5620` task 时的 capture 存储；静态上仅有 descriptor/value layout，尚不可替代运行态 offset。
4. 反向定位 `0x10023b9b0` 的函数边界和返回值语义；它是 bottomPadding 的最后一个未命名加数。
