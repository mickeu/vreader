# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 8

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；镜像基址 `0x100000000`，以下地址均为 vaddr。本轮先复核补证 1–7；只把指令可达的数据流写为事实。`推算`与`未证实`严格分离。

## 一、ReaderSettings：持久化键、value ABI 与默认值边界

### 1. 两个设置键存在，但静态地址不是直接 xref 锚

**事实。** C-string 区原始字节如下：

```text
0x1009b9a90: 72 65 61 64 65 72 2e 73 65 74 74 69 6e 67 73 2e 76 31 00
             reader.settings.v1\0
0x1009b9ab0: 72 65 61 64 65 72 2e 73 65 74 74 69 6e 67 73 2e 62 79 46
             6f 72 6d 61 74 2e 76 31 00
             reader.settings.byFormat.v1\0
```

这证明程序文本中定义了全局设置和按格式设置两个键名。r2 的 `axtj @ 0x1009b9a90/0x1009b9ab0` 返回空；故本轮**没有**把任意 `UserDefaults`/JSON 调用认定为这两个键的读写点。

### 2. ReaderSettings 的 `pageSidePadding` ABI offset 复核为 +0x40

**事实。** `ReaderSettings` value 的 assign-with-release 例程 `0x1001bc070` 中：

```asm
0x1001bc0ac  ldr q0,[x20,#0x30]
0x1001bc0b0  str q0,[x19,#0x30]
0x1001bc0b4  ldr d0,[x20,#0x40]
0x1001bc0b8  str d0,[x19,#0x40]
0x1001bc0bc  ldrb w8,[x20,#0x48]
```

结合补证 7 已由 field descriptor 解出的字段顺序（`+0x30 characterSpacing: Double`、`+0x38 firstLineIndentCharacters: Double`、`+0x40 pageSidePadding: Double`），可严格确定：**`pageSidePadding` 是 value `+0x40` 的 8-byte Double**。此段为复制，不是默认构造。

同一函数继续显示后续 ABI 槽：

```asm
0x1001bc0dc  ldp x8,x9,[x20,#0x50] ; String value
0x1001bc0ec  ldr d0,[x20,#0x60]
0x1001bc0f4  ldrb w8,[x20,#0x68]
```

这进一步说明该 struct 至少到 `+0xc1`；不可将 `+0x48` 以后的相邻字段误并进 padding。

### 3. 无参默认构造 / JSON 解码默认值：未证实

**事实。** `0x1001bc02c` 是纯 bitwise copy：

```asm
0x1001bc02c  ldr q0,[x1]
0x1001bc030  str q0,[x0]
...
0x1001bc054  ldp q0,q1,[x1,#0x90]
0x1001bc058  ldr q2,[x1,#0xb0]
```

`0x1001bc070` 则在 String 槽写入后调用 `swift_bridgeObjectRelease`，是 assign/destroy 语义；二者都不产生配置默认常量。

**未证实。** 本轮未得到：

* `reader.settings.v1` 或 `reader.settings.byFormat.v1` 到 `UserDefaults`/decoder 的直接数据流；
* `ReaderSettings.init()` 或 `init(from:)` 中把 immediate/常量 Double、Bool、String 写入全新 value 的 CFG；
* `pageSidePadding` 的 native 默认数值。

故不得把 EPUB JS 的 `sidePadding`、`topPadding=32`、`bottomPadding=12` fallback 当作 `ReaderSettings` 默认值。

## 二、Coordinator displayedPageID：元数据动态 offset 的事实边界

### 1. 46 项 field-offset vector 仍是运行时填充，静态常量不能替代

**事实。** `PageCurlReaderView.Coordinator` metadata completion `0x10042a148`（补证 7 已取证）向 Swift runtime 传入 count=46 与 `metadata+0x50`：

```asm
0x10042a2d8  add x4,x19,#0x50
0x10042a2e0  mov w1,#0x100
0x10042a2e4  mov w2,#0x2e
0x10042a2e8  bl swift_updateClassMetadata2
```

field descriptor 的 index 2 是 `displayedPageID: SS`，index 5/6 分别是 `isInteracting: Sb`、`isTapLocked: Sb`。因此真实 byte offset 必须在 metadata 完成后的 vector 中读取；静态 field descriptor 本身没有 instance offset。

**事实。** 唯一可命名、已在初始化代码实际加载的早段 offset cache 是 index 0/1：

```asm
0x10042a608  ldr q0,[x26]
0x10042a610  ldr x8,[x8,#0x8f8]  ; cache value 0x08
0x10042a614  str q0,[x21,x8]
0x10042a61c  ldr x9,[x26,#0x10]
0x10042a624  ldr x8,[x8,#0x900]  ; cache value 0x18
0x10042a62c  str x9,[x21,x8]
```

它们对应补证 7 已命名的 `parent=+0x08`（16 bytes）及 `pageController=+0x18`（1 pointer）。

### 2. displayedPageID 的布局只能作筛选推算，不能闭合提交/回滚

**推算（附依据，非事实）。** 若以对象头 16 bytes、`parent` 16 bytes、`pageController` 8 bytes 及 `String` 16 bytes 顺序排布，`displayedPageID` 会位于后续 8-byte 对齐槽；Bool 5/6 又会位于其后的紧凑区。这只能用于排除明显不合尺寸的 `strb/str/stp`，因为 superclass/resilient layout 和私有字段类型会改变实际偏移。

**未证实。** 尚未取得运行态 `metadata+0x50 + 4*i` 中 i=2、5、6、18、19 的 words；也未找到读取这些 word 后、可反向固定到 `displayedPageID` 的 store。因此：

* 翻页成功对 `displayedPageID` 的写入：**未证实**；
* 取消/失败分支恢复旧 ID 的写入：**未证实**；
* 与 `isInteracting` / `isTapLocked` 的精确 CFG 顺序：**未证实**。

## 三、onCommitPreparedPage、ReaderProgressWriter 与 EPUB 持久化链

### 1. onCommitPreparedPage 仍停在声明证据

**事实。** `PageCurlReaderView` field descriptor 为 `0x100aaa474`，records 自 `0x100aaa484`，stride 12，count 26；末项地址为：

```text
0x100aaa484 + 25 * 12 = 0x100aaa5b0
```

该项字段名解析为 `onCommitPreparedPage`，类型编码开头为 `y`（Swift closure/function）。index 24 是 `onMissingAdjacentPage`，不是同一回调。

**未证实。** descriptor record 不携带 closure invoke 地址。本轮未从 index-25 的运行时 offset 找到 closure pair（function/context）store，也未找到取 pair 后的 `blr`。故 setter、invoke 以及它们到 EPUB 阅读器的调用链都不能声称已定位。

### 2. ReaderProgressWriter 的实例构造与单例发布已闭合

**事实。** `ReaderProgressWriter` accessor 是 `0x1001bbbe8`，其 descriptor 指向 `0x1009d8da8`：

```asm
0x1001bbbe8  adrp x1,0x100b73000
0x1001bbbec  add  x1,x1,#0x408
0x1001bbbf0  adrp x2,0x1009d8000
0x1001bbbf4  add  x2,x2,#0xda8
0x1001bbbf8  b    0x10002aad8
```

metadata completion 明确要求 3 个 field offset：

```asm
0x1001bbc3c  add x3,sp,#8
0x1001bbc40  add x4,x19,#0x50
0x1001bbc48  mov w1,#0x100
0x1001bbc4c  mov w2,#3
0x1001bbc50  bl swift_updateClassMetadata2
```

单例初始化函数 `0x1001b98b0` 真实调用该 accessor、按 metadata 分配实例、执行初始化、再发布：

```asm
0x1001b99d8  mov x0,#0
0x1001b99dc  bl 0x1001bbbe8
0x1001b99e0  ldr w1,[x0,#0x30]
0x1001b99e4  ldrh w2,[x0,#0x34]
0x1001b99e8  bl swift_allocObject
0x1001b99ec  mov x20,x0
0x1001b99f0  mov x0,x19
0x1001b99f4  bl 0x1001ba2fc
0x1001b99f8  adrp x8,0x100bd8000
0x1001b99fc  str x20,[x8,#0xcf8]
```

这修正并替代补证 7 中“相邻 accessor 不可当 Writer 构造”的限制：**Writer 的确在 `0x1001b98b0` 构造，并存入全局 `0x100bd8cf8`。**

**事实。** 初始化器 `0x1001ba2fc` 为该对象设置两个类字段：先 `objc_allocWithZone`/`objc_msgSend` 获得 lock 类对象并按动态 field offset 保存，随后创建 serial dispatch queue：

```asm
0x1001ba3d8  adrp x8,0x100b65000
0x1001ba3dc  ldr x0,[x8,#0xf50]
0x1001ba3e0  bl objc_allocWithZone
0x1001ba3e8  ldr x1,[x8,#0x548]
0x1001ba3ec  bl objc_msgSend
0x1001ba3f0  str x0,[x19,x21]
...
0x1001ba4cc  orr x1,x27,#0x8000000000000000
0x1001ba4d0  mov x0,#0x1b
0x1001ba4ec  bl OS_dispatch_queue...allocator...
0x1001ba4f4  str x0,[x19,x8]
```

析构 `0x1001bbc78` 对两个动态 offset 槽调用 destroy helper：

```asm
0x1001bbc8c  ldr x8,[x8,#0x4a0]
0x1001bbca0  add x0,x20,x8
0x1001bbcac  bl 0x100029a38
0x1001bbcb4  ldr x8,[x8,#0x4a8]
0x1001bbcb8  add x0,x20,x8
0x1001bbcc4  bl 0x100029a38
```

结合 descriptor 三字段 `directory/journalLock/queue`（补证 7），可严格确定 Writer 是含目录、锁、队列的持久化服务；这里不依赖“名字猜测”。

### 3. EPUB 回调 → Writer dispatch：未证实

**未证实。** 本轮的确闭合了 Writer 单例生产，但没有取得下列任一边：

1. `onCommitPreparedPage` closure invoke 到 Writer 方法 `bl`；
2. EPUB 相关 closure 中从 `0x100bd8cf8` 取 Writer 后的 method dispatch；
3. Writer queue 上的工作块带有 EPUB page ID/position；
4. `displayedPageID` store 与该队列 dispatch 的先后关系。

所以“EPUB 翻页完成必然经 onCommitPreparedPage 写入 ReaderProgressWriter”仍为**未证实**，不得由 Writer 已存在及已全局发布倒推。

## 四、padding 原生生产链、EPUB 背页控制器与剩余闭环

### 1. native padding 三参数生产链：仍未证实；消费公式不变

**事实。** 补证 7 已从 EPUB pagination JS（`0x1009b5630`）提取：

```javascript
const pageTop = typeof topPadding === 'number' ? topPadding : 32;
const pageBottom = typeof bottomPadding === 'number' ? bottomPadding : 12;
const pageHeight = Math.max(canvasHeight - pageTop - pageBottom, 1);
padding:0 ${sidePadding}px!important;
column-width:${Math.max(pageWidth - 2 * sidePadding, 1)}px!important;
column-gap:${2 * sidePadding}px!important;
```

故 JS 消费关系为：

```text
pageHeight  = max(canvasHeight - topPadding - bottomPadding, 1)
columnWidth = max(pageWidth - 2*sidePadding, 1)
columnGap   = 2*sidePadding
```

**未证实。** 虽已精确锚定 `ReaderSettings.pageSidePadding = value+0x40`，本轮仍未找到原生 bridge 将它写到先前观察到的参数容器 `x20+0x10`，也未找到 `x20+0x18/+0x20` 的 top/bottom 来源。因此下列命题全部仍未证实：

* `sidePadding ← ReaderSettings.pageSidePadding`；
* top/bottom 来自 safe-area；
* top/bottom 是否叠加状态栏、阅读控件或主题边距；
* native 实参是否覆盖 JS fallback 32/12。

### 2. EPUBBackPageController：front/mirror 字段声明可证，init/loadView/transform 不可证

**事实。** 类名及紧邻字段字符串原始布局：

```text
0x1009b3730  "_TtC10txt_reader22EPUBBackPageController\0"
0x1009b3759  "front\0"
0x1009b375f  "mirror\0"
```

这证明 `EPUBBackPageController` 声明了名为 `front`、`mirror` 的成员；它是 front/mirror 装配存在的声明层证据。

**未证实。** 本轮没有得到该类 nominal descriptor 的 metadata accessor、其 `init`/`loadView` 的入口，或 `front`/`mirror` 的 instance offset store；也没有取得 `CGAffineTransform`、`CATransform3D` 的构造/设置指令在该类 CFG 中的证据。因此不能宣称：

* `front`、`mirror` 的具体 UIKit 类；
* `loadView` 装配了二者；
* 对 mirror 施加 scale/rotation/3D transform；
* back page 实现了真实镜像翻转。

### 3. 下一步（按能闭环的顺序）

1. **运行态 metadata dump：** 调用 Coordinator accessor 后读取 `metadata+0x50..+0x50+46*4`，固定 index 2/5/6/18/19 offsets；以真实 offset 反搜 store，才可审计 commit/cancel CFG。
2. **闭包 watchpoint：** 对 `PageCurlReaderView` index-25 slot 设置写 watchpoint，记录 function/context pair；在 invoke 的 `blr` 捕获后追 `x0..x3` 到 Writer 或阅读器状态。
3. **Writer queue block：** 对 `0x100bd8cf8` 读点及 Writer queue 的 `dispatch_async` block invoke 做动态回溯，验证 payload 是否包含 EPUB 进度。
4. **padding 断点：** 对 ReaderSettings value `+0x40` 的读点和 bridge 参数容器 `+0x10/+0x18/+0x20` 的写点同时采样；以数据流、而非 JS fallback，判定 side/top/bottom 来源。
5. **BackPageController：** 从 ObjC class list/Swift descriptor 定位 accessor 后 dump field-offset vector，先锁 `front/mirror` store，再检查同 CFG 是否发出 transform setter。
