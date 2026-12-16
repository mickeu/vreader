# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 6

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；镜像基址 `0x100000000`。本轮按 Swift nominal type descriptor 的 field descriptor 条目顺序，以及 class metadata completion 的 field-offset vector 规则重解码，严格区分：字段**名称表**在 `0x100aaa120`、运行时写入的**偏移向量**在完成 metadata `+0x50`，二者不能混淆。

## 一、Coordinator 46 字段：已闭合的 descriptor 顺序、offset-vector 写入与命名 offset

### 1. field descriptor 的字段名顺序已逐条解码

**事实。** `Coordinator` nominal descriptor 为 `0x1009dc324`；其 `+0x10` 的相对指针 `0x000cddec` 指向 field descriptor `0x100aaa120`。其头部原始字节为：

```text
0x100aaa120: 66 0d fe ff 4a 04 f4 ff 07 00 0c 00 2e 00 00 00
                                      ^^^^ field-record stride=12, count=46
```

每个 12-byte record 的 `+8` 是 field-name 相对指针。直接按 `i=0...45` 的 record 顺序解析，得到（只列本轮任务要求和紧邻关键项）：

| descriptor index | record | name | 字段类型编码（record `+4` 所指） |
|---:|---|---|---|
| 0 | `0x100aaa130` | `parent` | `@...` 引用/组合类型 |
| 1 | `0x100aaa13c` | `pageController` | `So20UIPageViewControllerCSg` |
| 2 | `0x100aaa148` | `displayedPageID` | `SS` |
| 3 | `0x100aaa154` | `displayedSortKey` | `Si` |
| 4 | `0x100aaa160` | `styleCacheKey` | `SS` |
| 5 | `0x100aaa16c` | `isInteracting` | `Sb` |
| 6 | `0x100aaa178` | `isTapLocked` | `Sb` |
| 18 | `0x100aaa208` | `preparedFronts` | `SDySS...`（Dictionary） |
| 19 | `0x100aaa214` | `preparedBacks` | `SDySS...`（Dictionary） |
| 35 | `0x100aaa2d4` | `transitionID` | 可选/组合 Swift 类型编码 |
| 39 | `0x100aaa304` | `curlDimmingView` | UIKit 引用 |
| 40 | `0x100aaa310` | `curlDimmingActive` | `Sb` |

例如 `displayedPageID` 的名称地址由 `0x100aaa148 + 8 + signext32(*(0x100aaa150))` 得到 `0x100a98bcf`，字节为 ASCII `displayedPageID\0`；`preparedFronts` 同理解析到 `0x100a98cee`，`preparedBacks` 到 `0x100a98cfd`。这是原始 descriptor 数据，不是字符串模糊命中。

### 2. 完成 metadata 的 field-offset vector 的起点、元素数和名字对齐规则已闭合

**事实。** `Coordinator` metadata accessor `0x10042a134–0x10042a144` 调用 `swift_getSingletonMetadata`；completion `0x10042a148` 调用：

```asm
0x10042a2d4  mov x3, sp
0x10042a2d8  add x4, x19, #0x50
0x10042a2dc  mov x0, x19
0x10042a2e0  mov w1, #0x100
0x10042a2e4  mov w2, #0x2e          ; 46
0x10042a2e8  bl  swift_updateClassMetadata2
```

`w2=46` 与上述 field descriptor `count=46` 一致；`x4=x19+0x50` 是传给 runtime 的 field-offset vector 地址。因此 vector 的第 `i` 项必须与 descriptor 第 `i` 条字段记录对应；它不位于 nominal descriptor 后面的 vtable/其它尾随数据。

**事实。** 静态缓存中存在由该 metadata 生成代码读取的已解析 offset：

```text
0x100b7f8f8 = 0x08
0x100b7f900 = 0x18
0x100b7f938 = 0x08
0x100b7f940 = 0x10
0x100b7f948 = 0xd2
0x100b7f950 = 0xd8
0x100b7f958 = 0xe8
0x100b7f960 = 0xf0
0x100b7f968 = 0xf8
```

这些值由指令加载后参与 `receiver + offset`，而非未经引用的常数。例如：

```asm
0x10042a60c  adrp x8, 0x100b7f000
0x10042a610  ldr  x8, [x8,#0x8f8]       ; 0x08
0x10042a614  str  q0, [x21,x8]
0x10042a620  adrp x8, 0x100b7f000
0x10042a624  ldr  x8, [x8,#0x900]       ; 0x18
0x10042a62c  str  x9, [x21,x8]
```

将 vector 顺序与 descriptor 前两项对齐，得到：`parent = +0x08`，`pageController = +0x18`。这也与两条实际 store 的尺寸吻合（`parent` 为 16-byte 组合值，`pageController` 为对象引用）。

### 3. 本轮可严格命名的后部 offsets

**事实。** 构造函数 `0x10042a5fc` 中，`x21` 是新建的 Coordinator（随后作为 `objc_msgSendSuper2` receiver）；四个缓存 offset 的具体使用如下：

```asm
0x10042a6e4  ldr x8,[x25,#0x950]          ; 0xd8
0x10042a6e8  add x8,x21,x8
0x10042a6ec  stp xzr,xzr,[x8]             ; *(x21+0xd8)=16-byte zero

0x10042a6f4  ldr x24,[x19,#0x958]         ; 0xe8
... Objective-C alloc/init ...
0x10042a70c  str x0,[x21,x24]             ; *(x21+0xe8)=object

0x10042a714  ldr x24,[x28,#0x960]         ; 0xf0
... Objective-C alloc/init ...
0x10042a730  str x0,[x21,x24]             ; *(x21+0xf0)=object

0x10042a738  ldr x24,[x8,#0x968]          ; 0xf8
... Objective-C alloc/init ...
0x10042a754  str x0,[x21,x24]             ; *(x21+0xf8)=object
```

**未证实：** 当前静态材料中未取得已完成 metadata 实例内 `+0x50` 起 46 个 vector 元素的运行时 dump，亦未取得每个 cache cell 初始化时对 vector index 的可见引用。因此不能把 `0xd8/0xe8/0xf0/0xf8` 以“严格的 descriptor-index 证据”绑定为 `preparedFronts`、`preparedBacks` 或后面的某个字段；更不能据此命名为 `displayedPageID`、`renderGeneration`、`transitionID`、`isInteracting`、`isTapLocked` 或 `displayed`。

不过，**可以排除**它们是前列的 `displayedPageID / isInteracting / isTapLocked`：`displayedPageID` 的 descriptor index 为 2，两个 Bool 分别为 5、6，而这四个后部槽包含 16-byte zero 或 ObjC 对象存储；这只是类型/布局排除，不构成其正向命名。

### 4. displayedPageID 提交、取消/回滚 CFG：仍未闭合

`displayedPageID` 的 descriptor 记录与 `String` 类型 `SS` 已确证（`0x100aaa148`），但本轮没有取得其运行时 byte offset，故无法对“以该 offset 为锚”的全 binary load/store 结果做可靠归属。

**结论：未证实。** 没有可引用的 `str/stp` 同时满足“Coordinator receiver + 已命名 displayedPageID offset”；也没有获得从翻页完成路径进入该 store、以及取消路径将其恢复/不提交的 CFG。不得宣称翻页完成已提交 displayedPageID，亦不得宣称已有取消回滚。

---

## 二、snapshot image：success continuation 的真实去向

### 1. success 分支将 image 从 continuation 返回槽转移到 task-frame `+0x150`

**事实。** `0x1000c7ec4` 恢复函数先以 `x23=[x22]` 取得 async task frame；错误位于 `[x23+0x30]`：

```asm
0x1000c7ef0  ldr x20,[x23,#0x30]
0x1000c7ef8  cbz x20,0x1000c7f30        ; 无 error = success
...
0x1000c7f30  mov x0,x19
0x1000c7f34  bl  swift_release
0x1000c7f38  ldr x8,[x23,#0x158]
0x1000c7f3c  str x8,[x23,#0x150]
0x1000c7f40  ldr x9,[x23,#0x210]
0x1000c7f44  str x9,[x23,#0x238]
...
0x1000c7f58  ldp x1,x2,[x23,#0x188]
0x1000c7f5c  adrp x0,0x1000c7000
0x1000c7f60  add x0,x0,#0xf7c
0x1000c7f78  b swift_task_switch
```

这严格证明：success 将先前 continuation 交付的对象槽 `[task+0x158]` 移至 `[task+0x150]`，再跳入任务调度恢复；它不是以 `EPUBPageController` 为基址的 store。

### 2. 之后的可见状态：先进行 cancellation 检查，非可直接命名的 page 属性 setter

`swift_task_switch` 的 continuation 入口为 `0x1000c7f7c`。其开头：

```asm
0x1000c7f98  ldr x21,[x22,#0x238]
0x1000c7f9c  bl  Never.bool...checkCancellationyyKFZ
0x1000c7fa0  ldr x19,[x22,#0x218]
0x1000c7fa4  cbz x21,0x1000c7fd8
```

即 success 后先检查 cancellation token，再分支执行资源释放/后续流程。此段没有以 `EPUBPageController` receiver 为基址的 `str`，也没有可验证的 `curlSnapshot/frontPreview/onSnapshotReady` setter。

`0x1000c81c0` 后的另一条分支开始构造 `EPUBSelectableWebView` 相关对象：

```asm
0x1000c81c8  ldr x24,[x22,#0x160]
0x1000c81d4  adrp x1, str.EPUBSelectableWebView
0x1000c81d8  add x1,x1,#0x440
...
0x1000c8228  str x0,[x22,#0x1c8]
```

接收者仍为 task frame `x22`，`[x22+0x1c8]` 是 frame 临时槽。**结论：snapshot image 的最终 EPUBPageController 消费/属性写点未证实。**现有证据只能闭合至 async task-frame 中转与 cancellation gate。

---

## 三、PageCurlReaderView 提交状态机、ReaderProgressWriter 链

### 1. onCommitPreparedPage 的真实 field descriptor entry 已定位，但没有闭合 invoke

**事实。** `PageCurlReaderView` descriptor 为 `0x1009dc408`，field descriptor 为 `0x100aaa474`；其头部：

```text
0x100aaa474: 18 0a fe ff 00 00 00 00 00 00 0c 00 1a 00 00 00
                                               stride=12, count=26
```

`onCommitPreparedPage` 是 field list index 25（0-based），其 record 位置：

```text
0x100aaa484 + 25 * 12 = 0x100aaa5b0
```

（field descriptor 的 records 从 `+0x10=0x100aaa484` 开始；此前 25 个字段为 pageMode...onMissingAdjacentPage）。这闭合的是**声明存在与 field list 的相对顺序**，不等同于 closure allocation 或 invoke 地址。

**未证实。** 在给定 `full.asm/blrefs/xrefs` 静态材料中，没有得到可从 `0x100aaa5b0` 反向关联到具体 closure context 分配、`invoke` 函数地址的证据；Swift closure 字段通常经 metadata-offset 间接存取，field descriptor 不保存 invoke 指针。因此没有把任何函数错误认定为 `onCommitPreparedPage` 的 invoke。

### 2. EPUB → ReaderProgressWriter 的直接 dispatch 仍不存在证据

已复核 `ReaderProgressWriter`：其 metadata accessor `0x1001bbbe8–0x1001bbbf8` 指向 descriptor `0x1009d8da8`，completion `0x1001bbbfc` 使用：

```asm
0x1001bbc40  add x4,x19,#0x50
0x1001bbc44  mov x0,x19
0x1001bbc48  mov w1,#0x100
0x1001bbc4c  mov w2,#3
0x1001bbc50  bl  swift_updateClassMetadata2
```

这只证明 Writer 是有 3 个实例字段的 Swift class（既有 field metadata：`directory / journalLock / queue`）。

**结论：未证实。** 本轮没有在 EPUB/PageCurlReaderView closure 或 Coordinator 翻页路径中得到：

* `bl` 到 ReaderProgressWriter 方法；
* 以 Writer class vtable/method table 取出并 `blr` 的可验证动态分发；
* 或同一提交函数内的已命名 `displayedPageID` store。

故 EPUB 进度提交链不能闭合，不能以“onCommitPreparedPage”名称外推为写盘/保存进度。

---

## 四、ReaderSettings 默认值与 EPUB padding 参数来源

### 1. ReaderSettings：字段清单已确认；具体默认值仍未证实

**事实。** `ReaderSettings` descriptor `0x1009d8e38` 指向 field descriptor `0x100aa5304`。field descriptor header：

```text
0x100aa5304: 3c 7d fb ff 00 00 00 00 00 00 0c 00 15 00 00 00
                                               stride=12, count=21
```

21 条顺序包括：`fontSize`、`fontFamily`、`lineSpacing`、`paragraphSpacing`、`usesTXTSpacing`、`characterSpacing`、`firstLineIndentCharacters`、`pageSidePadding`、`keepScreenOn`、`showReadingStatusBar`、`showReadingProgress`、`nightMode`、`pageMode`、`backgroundHex`、`nightBackgroundHex`、`dayBackgroundDesign`、`nightBackgroundDesign`、`dayTextHex`、`nightTextHex`、`dayTextMatchesBackground`、`nightTextMatchesBackground`。

**未证实。** 未发现一个已证实的 `ReaderSettings` 无参 initializer 调用点：即把常量 Double/Bool/enum 实参写入返回 slot 后返回完整 value 的函数。尤其不得把 `0x1001bc228` 一类 metadata-offset 驱动的 value witness copy/destroy 代码当成 initializer。因此：

* `fontSize` 默认值：未证实；
* `lineSpacing` 默认值：未证实；
* `firstLineIndentCharacters` 默认值：未证实；
* `pageSidePadding` 默认值：未证实；
* `pageMode/theme/background` 默认值：未证实。

### 2. EPUB JS 的 side/top/bottom 参数消费已确认，生产点未确认

**事实。** cstring `0x1009b5630` 包含 EPUB pagination JS；原文关键部分：

```javascript
const pageTop = typeof topPadding === 'number' ? topPadding : 32;
const pageBottom = typeof bottomPadding === 'number' ? bottomPadding : 12;
const pageHeight = Math.max(canvasHeight - pageTop - pageBottom, 1);
...
body { ...
  margin:${pageTop}px 0 ${pageBottom}px!important;
  padding:0 ${sidePadding}px!important;
  column-width:${Math.max(pageWidth - 2 * sidePadding, 1)}px!important;
  column-gap:${2 * sidePadding}px!important;
}
```

这是明确的**消费端公式**：

```text
pageHeight = max(canvasHeight - topPadding - bottomPadding, 1)
columnWidth = max(pageWidth - 2*sidePadding, 1)
columnGap = 2*sidePadding
```

也明确了仅当 caller 未传数字时，JS fallback 为 `top=32`、`bottom=12`；它们不是 ReaderSettings 或 safe-area 的已证实默认值。

**未证实。** 本轮未取得 native bridge 中 `x20+0x10/+0x18/+0x20`（side/top/bottom 传参槽）的生产函数和数据流；不能证明 sidePadding 来自 `ReaderSettings.pageSidePadding`，亦不能证明 top/bottom 加入 safe-area。必须将“JS fallback 值”与“native 生产值”严格区分。

## 总结与待验证

1. **本轮新闭合：**Coordinator field descriptor 的 46 字段严格顺序、`metadata+0x50` 为 46 项 field-offset vector 的 runtime 填充目标，以及 vector 前两项经实际 store 可命名为 `parent=+0x08`、`pageController=+0x18`。同时确认 `displayedPageID` 是 index 2 的 `String`、`isInteracting/isTapLocked` 是 index 5/6 的 Bool、prepared 字典是 index 18/19。
2. **没有伪闭合：**由于未 dump 完成 metadata 的 46 项 vector，后部 `0xd8/0xe8/0xf0/0xf8` 暂不得命名；displayedPageID 提交/回滚、snapshot 最终 page setter、onCommitPreparedPage invoke、Writer 写盘 dispatch、settings defaults、padding 原生生产链均为未证实。
3. **下一步：**在运行态调用 `0x10042a134` 后 dump returned metadata `+0x50` 的 46 个 word；以 index 2/5/6/18/19/35 得到的真实 offsets 对全 binary 的动态-offset cache loads 做 CFG xref。对 snapshot 则从 task-switch resume continuation 的实际恢复符号/任务 frame resume 表继续追，而不是把 frame 临时槽误作 controller 属性。
