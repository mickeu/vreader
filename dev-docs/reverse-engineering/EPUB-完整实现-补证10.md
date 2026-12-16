# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 10

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；Mach-O image base=`0x100000000`，本文地址均为 vaddr。已先复核补证 1–9。本轮将“动态 metadata offset”与可由静态指令闭合的路径严格分离；没有证据的结论均标记为**未证实**。

## 一、结论先行：padding 与 ReaderSettings 已由“空 xref”推进到真实加载/默认构造；但 EPUB 分页五元组的 d12/d11/d0 尚未与该设置值直接连线

### 1. `reader.settings.v1` / `reader.settings.byFormat.v1` 不是死字符串：两者都有实际代码构造与 Objective-C 消息发送

**事实。** 先前 `axt` 为空只是 r2 未识别 Swift small-string/地址拆分引用；实际 ADRP+ADD（且随后以 tagged String 桥接）如下。

* `reader.settings.byFormat.v1` 位于 `0x1009b9ab0`。在 `0x1001a5a64–0x1001a5a98`：

```asm
0x1001a5a64  adrp x8, 0x1009b9000
0x1001a5a68  add  x8, x8, #0xab0
0x1001a5a6c  sub  x8, x8, #0x20          ; x8 = 0x1009b9ab0
0x1001a5a70  orr  x1, x8, #0x8000000000000000
0x1001a5a7c  bl   Foundation...bridgeToObjectiveC(NSString)
0x1001a5a8c  mov  x0, x22
0x1001a5a90  mov  x2, x23
0x1001a5a94  mov  x3, x20
0x1001a5a98  bl   objc_msgSend
```

这里 `x1` 为该 key 形成的 NSString；之前 `0x1001a5a54` 已把 Swift dictionary 桥接成 `NSDictionary` 至 `x23`。该调用的接收者 `x22` 与参数序列尚未解析为 selector 名，故**不能写成具体的 `UserDefaults.setObject`**；但“按格式 profiles 字典和 key 已被实际交给 Objective-C 调用”是直接事实。

* `reader.settings.v1` 位于 `0x1009b9a90`。在加载函数 `0x1001ce9e8` 中：

```asm
0x1001cea1c  adrp x8, 0x1009b9000
0x1001cea20  add  x8, x8, #0xa90
0x1001cea24  sub  x8, x8, #0x20          ; x8 = 0x1009b9a90
0x1001cea28  orr  x1, x8, #0x8000000000000000
0x1001cea34  bl   Foundation...bridgeToObjectiveC(NSString)
0x1001cea48  mov  x0, x23
0x1001cea4c  mov  x2, x20
0x1001cea50  bl   objc_msgSend
0x1001cea58  bl   objc_retainAutoreleasedReturnValue
0x1001cea6c  cbz  x19, 0x1001ceb18
0x1001cea84  bl   Foundation...NSDictionary... ; 成功结果桥接为 Swift Dictionary
```

`x19==0` 时，`0x1001ceb18–0x1001ceb20` 将 dictionary 临时区清零；因此该函数显式处理“全局 key 无值/调用无对象”的分支。它后续把该 dictionary 中 `pageMode` 等键读出，见第 3 点。

**边界。** 本静态样本的 selector 指针表没有恢复该 `objc_msgSend` 的 selector 名；所以“是否为 `UserDefaults`、`objectForKey:`、`data(forKey:)` 或 app 内封装”仍为**未证实**。但是，“两 key 静态无引用”这一旧结论应撤销。

### 2. `ReaderSettings` 默认/加载函数已经定位，输出布局与字段 ABI 闭合

**事实。** `0x1001ccd34` 是把输入字典及 format 参数规范化后写出一个完整 `ReaderSettings` value 的函数；`x19` 为输出地址，尾部连续拷贝证据：

```asm
0x1001ce61c  ldp q0, q1, [sp, #0x1e0]
0x1001ce620  stp q0, q1, [x19, #0xa0]
0x1001ce624  ldrh w8, [sp, #0x200]
0x1001ce628  strh w8, [x19, #0xc0]
0x1001ce62c  ldp q0, q1, [sp, #0x1a0]
0x1001ce630  stp q0, q1, [x19, #0x60]
...
0x1001ce64c  ldp q1, q0, [sp, #0x140]
0x1001ce650  stp q1, q0, [x19]
```

该 0xC2 字节 value 结构与补证 7 field descriptor（`0x100aa5304`，21 字段）以及复制例程 `0x1001bc070` 相符；后者明确：

```asm
0x1001bc0ac  ldr q0, [x20, #0x30]
0x1001bc0b0  str q0, [x19, #0x30]
0x1001bc0b4  ldr d0, [x20, #0x40]
0x1001bc0b8  str d0, [x19, #0x40]
```

故 `pageSidePadding` 的 ABI 位置仍是 `ReaderSettings + 0x40`，为 `Double`。

### 3. 加载函数确实读取并验证各项配置；pageMode 是可直接点名的实例

**事实。** `0x1001cea9c–0x1001ceb14` 在 `reader.settings.v1` 取得的 Dictionary 内搜索 literal `pageMode`，取得值后 dynamic cast：

```asm
0x1001ceaa4  mov x0, 0x6170; movk ...     ; "pageMode"
0x1001ceab8  bl   0x10018c2f4            ; Dictionary 查找
0x1001ceac0  ldr  x8, [x20, #0x38]
0x1001ceac4  add  x0, x8, x0, lsl #5
0x1001ceacc  bl   0x100029598
0x1001ceafc  bl   swift_dynamicCast
0x1001ceb00  tbz  w0, #0, 0x1001ceb54
0x1001ceb10  str  w8, [sp, #0x1c]         ; cast 成功标志
```

同一个构造/加载函数对 `fontSize` 读 `NSNumber.doubleValue`、验证 NaN/Inf 并夹限：

```asm
0x1001cce68–0x1001cce74  构造 "fontSize"
0x1001cced4               bl swift_dynamicCast
0x1001ccee8               bl objc_msgSend ; NSNumber doubleValue，d0 返回
0x1001ccf0c               fmov d0, 14.0
0x1001ccf10–0x1001ccf14  fcmp/fcsel       ; 下界 14
0x1001ccf18               mov x8, 0x4044000000000000
                               ; Double 40.0
0x1001ccf20–0x1001ccf28  fcmp/fcsel       ; 上界 40
```

**中文解释：** settings JSON/Dictionary 不是未经检验地灌入布局；该函数会把 `fontSize` 不合法/缺失值保留默认，合法值截到 `[14,40]`。

### 4. `pageSidePadding` 的设置键和规范化 helper 已定位，但不能从本段单独恢复默认常量

**事实。** `0x1001cd110–0x1001cd144` 构造 ASCII `pageSidePadding`，并调用通用 Double 查找/夹限 helper `0x1001b4598`：

```asm
0x1001cd110–0x1001cd12c  mov/movk x0,x1   ; "pageSidePadding"
0x1001cd130  fmov d0, d10
0x1001cd134  fmov d1, d2
0x1001cd138  fmov d2, d3
0x1001cd13c  mov  x2, x23                 ; dictionary
0x1001cd140  bl   0x1001b4598
0x1001cd144  fmov d10, d0
```

helper 的行为可由 `0x1001b45b4–0x1001b4688` 直接还原：dict 缺键/转换失败时返回 `d10`（默认）；成功时读取 `NSNumber.doubleValue` 到 `d9`，并以 `d11` / `d8` 作上下限选择：

```asm
0x1001b45b4  ldr x8, [x2,#0x10]
0x1001b45b8  cbz x8, 0x1001b4698          ; 空 dict -> d10
...
0x1001b4650  bl  objc_msgSend              ; d9 = number.doubleValue
0x1001b466c  fmov d0, d10                  ; 默认返回值
0x1001b4674  fcmp d9, d11
0x1001b4678  fcsel d0, d11, d9, ls
0x1001b467c  fcmp d0, d8
0x1001b4684  fmov d0, d8                   ; 大于上界 -> 上界
```

**未证实。** 此时寄存器 `d10/d2/d3` 的完整前驱跨越数百条指令和多分支；虽然 `d10` 最终成为 `pageSidePadding` 写入 value 的来源，但本轮没有得到一条“固定 Double 立即数/rodata → d10 → `+0x40`”的不歧义链。因此 pageSidePadding 的**默认数值**不写死。

### 5. EPUB 任务内 d12/d11/d0 的确定来源与公式

**事实。** EPUB 分页 continuation `0x1000e57a0–0x1000e5ab4` 的 data flow 已可精确标出：

```asm
0x1000e57a0  adrp x10, 0x100b70000
0x1000e57a4  ldr  x10, [x10,#0x430]
0x1000e57a8  add  x10, x23, x10
0x1000e57ac  ldp  d9,d10,[x10]             ; 五元组槽 0/1

0x1000e5844  adrp x8, 0x100b70000
0x1000e5848  ldr  x8,[x8,#0x438]
0x1000e584c  add  x8,x23,x8
0x1000e5850  ldp  d11,d0,[x8]
0x1000e5854  ldp  d8,d1,[x8,#0x10]
0x1000e5858  fcmp d0,d1
0x1000e585c  fcsel d0,d1,d0,ls             ; min(d0,d1)
0x1000e5860  ldr  d13,[x22,#0x298]
0x1000e5864  fadd d0,d13,d0
0x1000e5868  fadd d0,d0,d0
0x1000e586c  fsub d0,d9,d0
...
0x1000e5884  fsub d12,d9,d0                ; 仅该条件分支
```

**中文解释：** `d11` 是动态 metadata offset `global[0x100b70438]` 指向对象中第一个 Double；`d12` 并非一开始直接从设置字段载入：先经 `d9`、min、`d13`、分支计算，至少在 `0x1000e5884` 被改写。故补证 9 所称“d12 源对象未命名”仍成立，并可更精确为“动态 offset `0x100b70430/438` 控制的对象字段”。

format 分支的数值和用途也闭合到寄存器级：

```asm
0x1000e5a5c  tst  w21,#1
0x1000e5a60  fmov d0,24.0
0x1000e5a64  fmov d1,8.0
0x1000e5a68  fcsel d0,d1,d0,ne            ; 比较结果选择 8 或 24
0x1000e5a6c  fadd d11,d11,d13
0x1000e5a70  fmov d1,0.5
0x1000e5a74  fmul d12,d12,d1
0x1000e5a80  fadd d13,d8,d0
0x1000e5a84  bl   0x10023b9b0
0x1000e5a94  bl   0x10009c7b8
0x1000e5a98  fadd d0,d13,d8
0x1000e5a9c  str  d9, [x22,#0x770]
0x1000e5aa0  str  d10,[x22,#0x778]
0x1000e5aa4  str  d12,[x22,#0x780]
0x1000e5aa8  str  d11,[x22,#0x788]
0x1000e5aac  str  d0, [x22,#0x790]
0x1000e5ab4  bl   0x1000c96d4
```

结合 `0x1000c9744/76c/798` 的消费者映射：`+0x10=sidePadding`、`+0x18=topPadding`、`+0x20=bottomPadding`，得到严格事实：

* `d12` 经 `×0.5` 后写入 sidePadding；
* `d11+d13` 写入 topPadding；
* `d0=(d8+(8或24))+return(0x10023b9b0)` 写入 bottomPadding；
* `24/8` 是**bottomPadding 路径的加数**，不是 ReaderSettings 默认值，也不是可直接命名的 safe area 数值。

**未证实。** 该动态对象的字段名、`d13=[x22+0x298]`、两个被调函数返回值，均未与 `ReaderSettings+0x40` 或 UIKit `safeAreaInsets` selector 建立直接证据。因此“d12=pageSidePadding”与“d11/d0=安全区”都仍为**未证实**。

## 二、EPUB 跨章与 EPUB→Writer：本轮未得到所需调用边；不能用组件名替代状态机证据

### 1. spine/章节路径和章末越界切换：未证实

**事实。** 二进制含 OPF XPath：`0x1009d4dc0` 为 `/opf:package/opf:readingOrder|/opf:package/opf:spine`，`0x1009d5770` 为 `/opf:package/opf:spine/opf:itemref`；这些仅证明应用具备 OPF spine 解析资源。

**未证实。** 对全量反汇编、元数据及字符串索引检索，未找到 `contentForSpineItem` 可定位符号/字符串，亦未取得“当前 spine index 比较章节 page count → index ± 1 → 读取下一 item href → 传给 webview/page controller”的连续 CFG。因此：

* 翻到 EPUB 章末是否自动切下一 spine item；
* spine 索引存放在哪个对象字段；
* item 的 `href` 如何变成章节文件 URL；
* 章末边界用 page index、scroll offset 还是 JS 回调判定；

均为**未证实**。不能由 OPF XPath 与 UI 中 `Previous Chapter` 字串（`0x1009b2be0`）推导上述调用链。

### 2. ReaderProgressWriter 全局读取点存在，但 EPUB/闭包到 Writer 的边仍未闭合

**事实。** Writer singleton 发布槽为 `0x100bd8cf8`（补证 9）；本轮用 ADRP+LDR 指令扫描得到所有实际读取入口，例如：

```asm
0x100151f5c  adrp x8,0x100bd8000
0x100151f60  ldr  x20,[x8,#0xcf8]
0x100151f6c  ldr  x21,[x20,x8]            ; Writer 动态 queue offset
0x100151fbc  bl   dispatch_sync

0x1001b656c  adrp x8,0x100bd8000
0x1001b6570  ldr  x24,[x8,#0xcf8]
0x1001b657c  ldr  x19,[x24,x8]
0x1001b6630  bl   dispatch_sync
```

这严格证实 Writer 操作经其 serial queue 发生。

**未证实。** 已定位的 EPUB/`PageCurlReaderView` 代码区（含 `0x1000e5000–0x1000ea1cc`、`0x1000f5c98–0x1000f6120`）未出现 ADRP+LDR 解析到 `0x100bd8cf8`，也没有通过可识别 wrapper 间接调用上述 Writer 读取点。故“EPUB 翻页 closure → ReaderProgressWriter”及“EPUB 进度必落盘”的调用边均仍未证实。

## 三、onCommitPreparedPage 与 displayedPageID：closure invoke 已闭合到 PageCurl 协调器对象；具体业务 closure 生产者和 displayedPageID 提交/回滚仍受 runtime offset 阻塞

### 1. PageCurl 侧确有一个动态 closure slot 的读取、调用、销毁完整序列

**事实。** `0x1000f5c98` 中，从协调器 `x20` 的 runtime offset 槽取 closure：

```asm
0x1000f5d34  adrp x8,0x100bd8000
0x1000f5d38  ldr  x8,[x8,#0xbe8]           ; runtime field offset
0x1000f5d3c  add  x8,x0,x8
0x1000f5d40  ldr  x21,[x8]                 ; function
0x1000f5d48  ldr  x20,[x8,#8]              ; context
0x1000f5d50  mov  x0,x20
0x1000f5d54  bl   swift_retain
0x1000f5d58  mov  x0,x19                   ; 一个 Bool/byte 输入
0x1000f5d5c  blr  x21
0x1000f5d64  mov  x0,x21
0x1000f5d68  mov  x1,x20
0x1000f5d6c  bl   0x10009ce30              ; closure pair release/destroy
```

前置 `0x1000f5d00–0x1000f5d0c` 对 `x20 + global[0x100b705a8]` 做 weak-load，随后把输入 byte 写到被 weak-load 对象的动态字段 `global[0x100bd8bd8]`。这是一条真实的 PageCurl 协调器回调链，而非补证 9 中误排除的 AutoScroll bridge。

### 2. 该槽与 `onCommitPreparedPage` 的字段身份：未证实

**事实。** `PageCurlReaderView` descriptor（`0x1009dc408`，field descriptor `0x100aaa474`）声明第 25 个字段名为 `onCommitPreparedPage`；但 struct field offsets 由 Swift runtime vector 提供，并未直接把 `0x100bd8be8` 这一 offset-global 绑定到第 25 项。

**未证实。** 不能仅因“它是 closure 且名字语义相近”把 `0x1000f5d5c` 写成 `onCommitPreparedPage` invoke；其 allocation/store 起点也尚未找到。需要运行时读出 PageCurlReaderView metadata offset vector，或捕获 SwiftUI representable 输入构造到 `0x1000f5e2c–0x1000f5e4c` 的 closure copy，才能命名该槽。

### 3. displayedPageID 的提交/回滚仍未证实；不采纳无动态值的布局猜算

**事实。** `PageCurlReaderView.Coordinator` metadata completion（补证 9）调用 `swift_updateClassMetadata2`，参数 `w2=46`；metadata `+0x50` 后的 46 项 offset vector 是 runtime 写入。`displayedPageID` 是该 descriptor 的 index 2。

本轮可见的回调中写的是：

```asm
0x1000f5d28  adrp x8,0x100bd8000
0x1000f5d2c  ldr  x8,[x8,#0xbd8]
0x1000f5d30  strb w19,[x0,x8]
```

这是一个**一字节动态字段**，而 `displayedPageID: SS` 是两个机器字的 Swift String，故该 store 不能是 displayedPageID 的写入。由此排除了一个伪候选。

**未证实。** 缺少 `vector[2]` 的运行时数值，未得到 String pair（两次 `str x` 或 `stp`）对相应动态 offset 的 store；同样没有成功提交分支与取消回滚分支。因此提交/回滚不能从“第 2 个字段”进行静态偏移推算。

## 四、EPUBBackPageController：init、镜像缩放、布局与出现时 front 赋值均有直接静态证据

### 1. `initWith...` 创建两个页面容器；其中一者设置 `scale(-1,1)`，镜像 transform 已证实

**事实。** `EPUBBackPageController` 的字段 descriptor 为 `0x100aa3b1c`，count=2，字段名为 `front`、`mirror`（补证 9）。本轮确定其 ObjC 方法区：`0x1000e94d8` 是带对象参数的初始化实现；`0x1000e9694` 是 `initWithCoder:`。

在 `0x1000e9504–0x1000e9530`：

```asm
0x1000e9504  adrp x23,0x100b70000
0x1000e9508  ldr  x24,[x23,#0x578]
0x1000e9514  bl   objc_allocWithZone
0x1000e9520  bl   objc_msgSend             ; init
0x1000e9524  str  x0,[x20,x24]             ; 第一个 ivar
0x1000e9528  ... ldr x8,[...,#0x570]
0x1000e9530  str  x21,[x20,x8]             ; 第二个 ivar
```

随后对第一个 ivar 指向 view：

```asm
0x1000e95cc  ldr  x23,[x23,#0x578]
0x1000e95d0  ldr  x0,[x20,x23]
0x1000e95dc  bl   objc_msgSend             ; 取其 view（selector 未恢复）
0x1000e95ec  fmov d0,-1.0
0x1000e95f0  fmov d1, 1.0
0x1000e95f4  bl   CGAffineTransformMakeScale
0x1000e95f8  ldp  q0,q1,[sp]
0x1000e9600  ldr  q2,[sp,#0x20]
0x1000e9610  mov  x2,sp
0x1000e9614  mov  x0,x22
0x1000e9618  bl   objc_msgSend             ; 向该 view 传 transform
```

这是严格的 `CGAffineTransformMakeScale(-1.0, 1.0)` 生成，且结果作为结构体参数传给此 view 的 Objective-C 消息。**因此：一个 BackPageController 子 view 被水平镜像是已证实事实。**

**字段名归属限制。** 两个 runtime ivar offsets 来自 `global[0x100b70578]` 和 `global[0x100b70570]`；尚无动态 offset vector 将“第一个 ivar”对应到 `front` 或 `mirror` 的直接编码。因此“被镜像者必定叫 mirror”是符合命名的**推算（依据：两字段名 `front/mirror` 加 `scale(-1,1)`）**，不可提升为事实。

### 2. 初始化器还将页面容器加入子视图并设置约束关系

**事实。** 紧接 transform 后：

```asm
0x1000e961c–0x1000e962c  对 x20 取 view 到 x22
0x1000e963c  ldr x2,[x20,x23]              ; 先前第一个 ivar
0x1000e9648  mov x0,x22
0x1000e964c  bl  objc_msgSend
```

该消息将 ivar 容器作为参数传给控制器 view（selector 表未恢复）。从 Objective-C 调用约定及先前 view 获取链，可证实它们发生父子 view 装配；但不把 selector 名强写成 `addSubview:`。

### 3. `viewDidLayoutSubviews` 将控制器 view 的 bounds/frame 应用给一页容器

**事实。** `method.txt_reader.EPUBBackPageController.viewDidLayoutSubviews` 位于 `0x1000e9718`：先 `objc_msgSendSuper2` 调父类，再取得控制器 view 的 CGRect，并传给一个 ivar 对象：

```asm
0x1000e9750–0x1000e9758  objc_msgSendSuper2
0x1000e9760  ldr x8,[...,#0x578]
0x1000e9764  ldr x20,[x19,x8]             ; 第一个 ivar
0x1000e9770  mov x0,x19; bl objc_msgSend   ; 取 controller view
0x1000e9788  bl objc_msgSend               ; CGRect 返回 d0..d3
0x1000e9794–0x1000e97a0  fmov d8..d11,d0..d3
0x1000e97b0  mov x0,x20
0x1000e97b4–0x1000e97c0  d0..d3=原 CGRect
0x1000e97c4  bl objc_msgSend
```

这足以证明 BackPageController 在 layout 后把自身 view 的矩形同步到一个子页面对象。具体 selector（`frame`、`bounds`、`setFrame:` 等）因 ObjC selector 指针未解析而保持**未命名**。

### 4. `viewWillAppear:` 把 front 页面内容设置给该容器，至少有一次对象传递

**事实。** `method...viewWillAppear:` 在 `0x1000e97ec`。其关键对象流：

```asm
0x1000e9830  ldr x8,[...,#0x578]
0x1000e9838  ldr x0,[x20,x8]               ; 第一个 BackPage ivar
0x1000e983c  ldr x8,[...,#0x570]
0x1000e9844  ldr x8,[x20,x8]               ; 第二个 BackPage ivar
0x1000e9848–0x1000e9850  ldr x2,[x8,x9]    ; 从第二者取对象
0x1000e9854  ...
0x1000e985c  bl objc_msgSend                ; x0=第一者，x2=第二者提供对象
```

这证明 `viewWillAppear:` 中“第二个 BackPage 成员所持对象”被传入“第一个成员”的方法，符合 back/front 页面准备的结构；但 selector 和两个 offset 到字段名的对应未获恢复，故不能断言具体为 `front.view = mirror...`。

### 待验证项与下一步建议

1. **padding 源头：** 运行时读 `global[0x100b70430]`、`global[0x100b70438]` 实际偏移，并在 `0x1000e57ac/5850/5854/5a74/5a98` 断点记录寄存器；同时监视 `ReaderSettings+0x40`。只有发现 load→`d12` 的寄存器传播，才能闭合 sidePadding 来源。
2. **settings 宿主/写 API：** 在 `0x1001cea50`、`0x1001a5a98` 前解析 `x0` 类及 `x1` selector，或对 `NSUserDefaults`/持久化封装断点；确认该 Objective-C 消息究竟是读、写还是自定义 store。
3. **跨章：** 对 EPUB chapter 末页执行时记录所有持有 OPF item/href 的对象，重点捕获 index 增减后到 `WKWebView loadFileURL`/HTML 注入的路径。
4. **commit→Writer：** 运行时将 PageCurl metadata index-25 offset 与 `0x100bd8be8` 对比；在 `0x1000f5d5c` 的 `blr` 后追入目标，再对 `0x100bd8cf8` 设置读监控。
5. **displayedPageID：** dump Coordinator metadata `+0x50 + 4*2`，以真实 offset 搜索两字 String store，并捕获取消/完成两条控制流。
6. **BackPage 字段命名：** dump `EPUBBackPageController` 两个 ivar offset，与 `0x100b70570/578` 对照，即可把已证实的镜像 view 精确归属 `front` 或 `mirror`。
