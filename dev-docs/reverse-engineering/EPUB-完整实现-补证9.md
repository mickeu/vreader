# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 9

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64），Mach-O image base `0x100000000`；下文均为 vaddr。先复核补证 1–8。本轮结论只采纳能由指令和数据流直接支撑的内容；“推算”和“未证实”明确分开。

## 一、ReaderSettings 持久化/默认值：静态边界仍在，但排除了伪锚点

### 1. 两个 settings key 的静态引用仍为空，不能伪造 UserDefaults/JSON 链

**事实。** 两个 C-string 及原始字节：

```text
0x1009b9a90  72 65 61 64 65 72 2e 73 65 74 74 69 6e 67 73 2e 76 31 00
             reader.settings.v1\0
0x1009b9ab0  72 65 61 64 65 72 2e 73 65 74 74 69 6e 67 73 2e 62 79 46
             6f 72 6d 61 74 2e 76 31 00
             reader.settings.byFormat.v1\0
```

对这两个地址运行 `r2 -q -e scr.color=false -e bin.relocs.apply=true -c 's <addr>; axtj'`，返回均为 `[]`。这不是“没有运行时使用”的证明，只证明现有静态 xref 不能把它们锚定到某条 `UserDefaults` / `JSONDecoder` 指令。

**未证实。** 目前没有 `reader.settings.v1` 或 `reader.settings.byFormat.v1` 到 `object(forKey:)`、`data(forKey:)`、`JSONDecoder.decode` 或相应写入 API 的直接数据流；因此读取失败时的 fallback、全局设置和按格式设置的优先级均未证实。

### 2. `ReaderSettings.pageSidePadding` 的 value ABI 仍严格为 `+0x40`，但不是默认值来源

**事实。** ReaderSettings value 的 assign-with-release 例程 `0x1001bc070`：

```asm
0x1001bc0ac  ldr q0, [x20, #0x30]
0x1001bc0b0  str q0, [x19, #0x30]
0x1001bc0b4  ldr d0, [x20, #0x40]
0x1001bc0b8  str d0, [x19, #0x40]
0x1001bc0bc  ldrb w8, [x20, #0x48]
```

补证 7 已从 field descriptor `0x100aa5304` 还原字段顺序：`characterSpacing`、`firstLineIndentCharacters` 后为 `pageSidePadding:Sd`。故 `value+0x40` 是 `pageSidePadding: Double`，这是 copy 流中的 ABI 事实。

**未证实。** `0x1001bc070` 是复制/释放语义，不是无参构造；`0x1001bc02c` 也是 plain copy。至今未获得“常量/立即数 Double、Bool、String → 新建 ReaderSettings value 对应槽”的函数及调用点，故 `pageSidePadding`、font、line spacing、page mode 和主题的默认值全部未证实。

### 3. 发现 EPUB 分页任务内的实际常量，但它们不属于 ReaderSettings 默认构造

**事实。** EPUB 分页异步任务的 continuation 代码 `0x1000e5620`，在调用五参数字典构造器 `0x1000c96d4` 前有：

```asm
0x1000e5a60  fmov d0, 24.00000000
0x1000e5a64  fmov d1, 8.00000000
0x1000e5a68  fcsel d0, d1, d0, ne
...
0x1000e5a9c  str d9,  [x22, #0x770]
0x1000e5aa0  str d10, [x22, #0x778]
0x1000e5aa4  str d12, [x22, #0x780]
0x1000e5aa8  str d11, [x22, #0x788]
0x1000e5aac  str d0,  [x22, #0x790]
0x1000e5ab0  add x20, x22, #0x770
0x1000e5ab4  bl  0x1000c96d4
```

而该分支此前以 `0x1000e5954` 的 format 比较为条件、在 `0x1000e5a5c` 对比较结果 `tst w21,#1`。这能证明：**此 EPUB task 路径会选择 24 或 8，再把所得 Double 写入该五元组的第 5 个槽（`+0x20`）**。

**未证实。** 此处的 `d0` 还经过 `fadd d13,d8,d0`（`0x1000e5a80`）及 `bl 0x10023b9b0`/`bl 0x10009c7b8` 的返回值相加（`0x1000e5a84–0x1000e5a98`），故不能把 24/8 写成最终 `bottomPadding`，更不能写成 ReaderSettings 默认值。

## 二、padding 生产链：已推进到 EPUB task 内的五元组生产，但 settings/safe-area 归属尚未闭合

### 1. 五参数容器与 JS 字典消费者已闭合

**事实。** `0x1000c96d4` 构造 JavaScript dictionary；其 value loads：

```asm
0x1000c9744  ldp d0, d1, [x20, #0x10]
0x1000c9748  str d0, [x0, #0x30]  ; sidePadding
0x1000c976c  str d1, [x0, #0x60]  ; topPadding
0x1000c9798  ldr d0, [x20, #0x20]
0x1000c979c  str d0, [x0, #0x90]  ; bottomPadding
```

调用者 `0x1000e5a9c–0x1000e5ab4` 把连续五个 Double 放至 `x22+0x770..+0x790`，随后 `x20=x22+0x770` 调该函数。因此这一实际生产者中：

```text
x20+0x10 = [x22+0x780] = d12 → sidePadding
x20+0x18 = [x22+0x788] = d11 → topPadding
x20+0x20 = [x22+0x790] = d0  → bottomPadding
```

这是地址、寄存器和 store 对齐后的事实，不是按字段名猜测。

### 2. side/top/bottom 的计算片段可见，但源操作数尚未命名

**事实。** 同一 EPUB task 的计算：

```asm
0x1000e57ac  ldp d9, d10, [x23, x10]  ; 两个几何 Double，动态对象偏移
...
0x1000e5850  ldp d11, d0, [x8]        ; 两个 Double，动态对象偏移
0x1000e5854  ldp d8, d1, [x8, #0x10]  ; 两个 Double，动态对象偏移
0x1000e5858  fcmp d0, d1
0x1000e585c  fcsel d0, d1, d0, ls
0x1000e5860  ldr d13, [x22, #0x298]
0x1000e5864  fadd d0, d13, d0
0x1000e5868  fadd d0, d0, d0
0x1000e586c  fsub d0, d9, d0
```

并在 format 分支中：

```asm
0x1000e5a6c  fadd d11, d11, d13
0x1000e5a70  fmov d1, 0.50000000
0x1000e5a74  fmul d12, d12, d1
0x1000e5a80  fadd d13, d8, d0
0x1000e5a84  mov x0, x20
0x1000e5a88  bl  0x10023b9b0
0x1000e5a8c  fmov d8, d0
0x1000e5a90  mov x0, x20
0x1000e5a94  bl  0x10009c7b8
0x1000e5a98  fadd d0, d13, d8
```

这证明生产端不是把 JS fallback `32/12` 原封不动传入，而是有 native 几何/格式分支的浮点运算。

**未证实。** `d9/d10/d11/d12/d13/d8` 的源对象/动态 metadata offset 未获字段名；`0x10023b9b0`、`0x10009c7b8` 的返回值也未被语义还原。因此：

* `d12` 是否直接或间接来自 `ReaderSettings.value+0x40`：未证实；
* top/bottom 是否含 `safeAreaInsets`、状态栏、工具栏或固定阅读边距：未证实；
* `+0x790` 最终值是否纯 bottom padding：字典键映射已证实，但其精确公式未证实。

### 3. JS 端消费公式仍为唯一可命名的排版公式

**事实。** EPUB pagination JS C-string `0x1009b5630`：

```javascript
const pageTop = typeof topPadding === 'number' ? topPadding : 32;
const pageBottom = typeof bottomPadding === 'number' ? bottomPadding : 12;
const pageHeight = Math.max(canvasHeight - pageTop - pageBottom, 1);
padding:0 ${sidePadding}px!important;
column-width:${Math.max(pageWidth - 2 * sidePadding, 1)}px!important;
column-gap:${2 * sidePadding}px!important;
```

即 `pageHeight=max(canvasHeight-top-bottom,1)`，`columnWidth=max(pageWidth-2*side,1)`，`columnGap=2*side`。32/12 仅是 JS 缺参 fallback；本原生路径已构造完整五键 dictionary，不能把它们写为 native 默认配置。

## 三、改页/提交/进度持久化：metadata 与 closure 调用形态明确，EPUB → Writer 仍未闭合

### 1. `displayedPageID` 仍受运行时 field-offset vector 阻塞

**事实。** `PageCurlReaderView.Coordinator` metadata completion `0x10042a148`：

```asm
0x10042a2d4  mov x3, sp
0x10042a2d8  add x4, x19, #0x50
0x10042a2dc  mov x0, x19
0x10042a2e0  mov w1, #0x100
0x10042a2e4  mov w2, #0x2e
0x10042a2e8  bl  swift_updateClassMetadata2
```

`w2=46`，所以从 `metadata+0x50` 起的 46 项 offset vector 由 runtime 填充。补证 7 的 field descriptor 取证中，index 2 是 `displayedPageID: SS`，index 5/6 是 `isInteracting`/`isTapLocked`。

**未证实。** 没有运行时 dump 的 `vector[2]`，因而没有可把 `str/stp` 精确归属为 displayedPageID 写入的静态常量 offset；翻页成功提交与取消回滚 CFG 均未证实。不能用对象布局推算替代 runtime vector。

### 2. 可确认 closure 的通用 invoke 形态，但不能把它误认作 onCommitPreparedPage

**事实。** 在 EPUB 的 `0x1000e9b0c`，代码取一个 closure pair 后间接调用：

```asm
0x1000e9e60  ...
0x1000e9ee0  adrp x8, 0x100b70000
0x1000e9ee4  ldr  x8, [x8, #0x5f0]
0x1000e9ee8  add  x8, x20, x8
0x1000e9eec  ldp  x19, x20, [x8]
0x1000e9ef0  mov  x0, x20
0x1000e9ef4  bl   swift_retain
0x1000e9ef8  blr  x19
0x1000e9efc  mov  x0, x20
0x1000e9f00  bl   swift_release
```

这严格证明了：该对象动态 offset 所指槽保存 `(function, context)` 两字 closure，context 作为 `x0` 传给 `blr function`。

**未证实。** 该对象属于 `EPUBAutoScrollBridge.Coordinator` 的证据（相邻符号 `Target.tick`，见 `0x1000e9f30` 调回 `0x1000e9b0c`），不是 `PageCurlReaderView`；故这段**不能**认定为 `onCommitPreparedPage`。`PageCurlReaderView` 的 index-25 `onCommitPreparedPage` 仍只在 field descriptor `0x100aaa5b0` 有声明证据，未取得其 runtime slot、allocation/store 或 invoke。

### 3. ReaderProgressWriter 生产已知，EPUB dispatch 仍无证

**事实。** Writer singleton 构造/发布：

```asm
0x1001b99dc  bl  0x1001bbbe8       ; Writer metadata accessor
0x1001b99e0  ldr w1, [x0, #0x30]
0x1001b99e4  ldrh w2, [x0, #0x34]
0x1001b99e8  bl  swift_allocObject
0x1001b99ec  mov x20, x0
0x1001b99f4  bl  0x1001ba2fc
0x1001b99fc  str x20, [x8, #0xcf8] ; global 0x100bd8cf8
```

其初始化器含 lock 与 serial dispatch queue 的构造（补证 8），可证明独立持久化服务存在。

**未证实。** 对 EPUB/PageCurl/ContinuousEPUB/PagedEPUB 所在已定位 CFG，未得到 `0x100bd8cf8` 读点后到 Writer method 的 `bl/blr`，没有 queue block payload 与 EPUB page ID/position 的关联；也没有 onCommitPreparedPage invoke 到 Writer。因此“翻页提交必经 Writer”与“EPUB 进度已经落盘”均未证实。

### 4. 跨章状态机：只保留 descriptor 声明，不输出伪调用链

**事实。** Coordinator field descriptor 中已经有 `preparedFronts`、`preparedBacks`、`pendingColdTurn`、`pendingLogicalDirection`、`pendingGestureTarget`、`pendingGestureOrigin`、`transitionID` 等字段名（补证 6/7 原始 descriptor 解析）。

**未证实。** 未取得翻到章末时的 spine index/相邻章节获取调用，或“准备失败→下一章”的明确 `bl` 链；字段命名不能替代 CFG。跨章切换调用链未闭合。

## 四、EPUBBackPageController：类字段声明与一条运行时异步几何闭环；init/loadView/front-mirror 装配及 transform 仍未证实

### 1. 类 descriptor 和 front/mirror 字段是事实

**事实。** `EPUBBackPageController` type descriptor 在 `0x1009d8194`；其 field descriptor relative pointer 解到 `0x100aa3b1c`。原始 fieldmd header：

```text
0x100aa3b1c  8e4a f6ff c449 f6ff 0700 0c00 0200 0000
                                      stride=12, count=2
```

两个 record 的 name relative pointer 分别解析为紧邻 C-string：

```text
0x1009b3759  front\0
0x1009b375f  mirror\0
```

故该类声明了两个成员 `front`、`mirror`，count=2 可由 field descriptor 原始头部验证。

### 2. `0x1000e9b0c` 是自动滚动 bridge 的 tick 回调链，不能移花接木为 BackPageController

**事实。** `0x1000e9f30` 的符号注释为 `...Target.tick`，其核心调用：

```asm
0x1000e9f54  add x0, x0, x8
0x1000e9f58  bl  swift_unknownObjectWeakLoadStrong
...
0x1000e9f74  mov x0, x21
0x1000e9f78  bl  0x1000e9b0c
```

`0x1000e9b0c` 对 WK/scroll 对象做坐标、frame/height 运算，例如：

```asm
0x1000e9d78  fmov d0, d9
0x1000e9d7c  fmov d1, d10
0x1000e9d80  fmov d2, d11
0x1000e9d84  fmov d3, d12
0x1000e9d88  bl   CGRectGetHeight
...
0x1000e9df4  fmov d1, d8
0x1000e9df8  mov w2, #0
0x1000e9dfc  bl objc_msgSend
```

并存在 closure completion `blr x19`（见第三节）。这是 EPUB 自动滚动桥接回调的已证实链，**不是** EPUBBackPageController 的 init/loadView 证据。

### 3. BackPageController 装配/镜像 transform：未证实

**未证实。** 未找到可确指为 `EPUBBackPageController` 的对象 allocation、其 `front/mirror` runtime offsets 的 store、`loadView` selector/vtable 条目，亦未得到调用 `CGAffineTransform`/`CATransform3D` 或 UIKit `setTransform:` 的可归属 CFG。因此以下都不能下结论：

* front、mirror 的具体 UIKit 类型；
* init 或 loadView 何处创建/附着二者；
* mirror 是否执行镜像 scale、rotation 或 3D transform；
* 该控制器是否直接参与跨章翻页。

### 待验证项与下一步建议

1. **动态 metadata dump：** 在 Coordinator accessor 后读 `metadata+0x50+4*i`（至少 i=2/5/6/18/19），用真实 offset 回搜 `displayedPageID` 的 store 与 rollback 分支。
2. **ReaderSettings：** 对 settings key 形成的运行时 String/bridge 断点或 `UserDefaults` selector breakpoint，捕获实际 key；对无参 init 返回 value 的所有 field store 取样，才能报告默认值。
3. **padding：** 在 `0x1000e5a9c/aa0/aa4/aa8/aac` 前记录 d9/d10/d12/d11/d0，并向前追 `d12` 与 `ReaderSettings+0x40` 的实际内存值；同时观察 safe-area getter，避免以算式形状猜来源。
4. **commit→Writer：** 给 PageCurlReaderView index-25 slot 的 function/context pair 设写/执行监控；捕获 `blr` 后追 x0–x3 与 `0x100bd8cf8` 读点/dispatch block。
5. **BackPageController：** 以 descriptor `0x1009d8194` 的 runtime metadata 和两个 field offsets 为锚，捕获 front/mirror store，再审计同一对象方法内的 layer/view transform selector。
