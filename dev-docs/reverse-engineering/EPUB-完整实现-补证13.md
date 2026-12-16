# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 13

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O）；镜像基址 `0x100000000`，下述均为 vaddr。方法：解析 Swift nominal/field descriptor，复核 cstring 中原始 JS，并用 r2 `bin.relocs.apply=true` 反汇编 `0x1000e1xxx–0x1000e4xxx` 的 async 任务、completion block 和任务替换路径。**结论边界：field descriptor 给出声明顺序，不等于实例物理 offset；未 dump 完成 metadata 的 offset vector，不能把动态 offset cache 擅自命名。**

## 一、EPUBPageController 全字段表：顺序、证据与可命名边界

### 1. 字段名/顺序已闭合；物理槽仍未证实

**事实。** `EPUBPageController` nominal type descriptor=`0x1009d814c`，metadata list 指针=`0x100ac526c`，field descriptor=`0x100aa3938`。`meta_all.json` 对该 descriptor 的原始解析给出 39 条 field record，顺序如下：

|index|字段名|严格可下的结论|
|---:|---|---|
|0|`section`|章节状态字段。|
|1|`requestedPage`|请求页字段。|
|2|`initialLocation`|初始定位字段。|
|3|`search`|搜索状态字段。|
|4|`configuration`|配置字段。|
|5|`viewport`|viewport 字段。|
|6|`safeArea`|安全区字段。|
|7|`resources`|资源字段。|
|8|`webView`|WebView 持有字段。|
|9|`task`|任务字段。|
|10|`timeout`|超时字段。|
|11|`appearanceTask`|外观任务字段。|
|12|`appearanceKey`|外观 key 字段。|
|13|`appearancePending`|外观待处理状态字段。|
|14|`snapshotPending`|快照待处理状态字段。|
|15|`curlSnapshot`|卷曲快照字段。|
|16|`activeNavigation`|活动导航字段。|
|17|`source`|源字段。|
|18|`stopped`|停止状态字段。|
|19|`frontPreview`|前景预览字段。|
|20|`isOnScreen`|在屏状态字段。|
|21|`renderGeneration`|渲染代际字段。|
|22|`spinner`|加载指示器字段。|
|23|`chapterTitleLabel`|章节标题 label 字段。|
|24|`page`|当前/操作页字段。|
|25|`count`|总页数字段。|
|26|`ready`|就绪状态字段。|
|27|`preservingVisiblePage`|可见页保持状态字段。|
|28|`needsFreshPage`|需刷新页状态字段。|
|29|`preparationTimedOut`|准备超时状态字段。|
|30|`hasTextSelection`|文本选择状态字段。|
|31|`onPrepared`|准备完成回调字段。|
|32|`onSelection`|选择回调字段。|
|33|`onSnapshotReady`|快照完成回调字段。|
|34|`onFailure`|失败回调字段。|
|35|`onInPlaceTurnFailure`|原地翻页失败回调字段。|
|36|`onTap`|点击回调字段。|
|37|`onSwipe`|滑动回调字段。|
|38|`curlPresentationActive`|卷曲展示激活状态字段。|

**依据（原始元数据）。** `meta_all.json` 条目：

```text
ptr=0x100ac526c, desc=0x1009d814c, fielddesc=0x100aa3938
fields=['section','requestedPage',...,'renderGeneration',...,'page','count',...,
'onSnapshotReady',...,'curlPresentationActive']
```

同名 C string 也位于：`requestedPage @0x1009b3559`、`curlSnapshot @0x1009b35d2`、`renderGeneration @0x1009b3610`、`onSnapshotReady @0x1009b36c8`。这不是字符串搜索猜名，而是 descriptor record 的顺序解析结果。

**未证实。** 39 项对应的 runtime byte offset vector 尚未取得。因此不能把 `0x100b70000+0x408/0x428/0x448/0x4a8/0x4b8` 等动态 offset cache 直接改名成上述任一 field，也不能给 `page/count/renderGeneration` 报字节槽号。

### 2. 可见对象字段访问的事实边界

**事实。** 在异步 EPUB 任务 `0x1000e2e68`，receiver 存在于 `x20`；代码通过 cache 取动态 offset 而非 immediate：

```asm
0x1000e2e90  adrp x8,0x100b70000
0x1000e2e94  ldr  x8,[x8,#0x4b8]
0x1000e2e98  ldr  x21,[x20,x8]

0x1000e2ea4  adrp x8,0x100b70000
0x1000e2ea8  ldr  x8,[x8,#0x428]
0x1000e2eac  add  x19,x20,x8
...
0x1000e2ec4  adrp x8,0x100b70000
0x1000e2ec8  ldr  x8,[x8,#0x408]
0x1000e2ecc  ldr  x10,[x20,x8]
```

**中文解释。** 这是 Swift resilient class 的典型动态槽读取；能确认该任务读取 controller 的多个实例字段，不能仅以 cache 地址反推 field 名称。`x10` 随后被作为数组 index 比较（`tbnz bit63`、与 `[array+0x10]` count 比较），故它不是已经可命名的 `page` 或 `count` 证据。

---

## 二、renderGeneration / 对齐：JS 状态机、宿主 async、替换与取消

### 1. 40 次对齐循环完全在 JavaScript；不是 `0x1000e1xxx` 的 Swift for-loop

**事实。** 原始 JS C string 位于 `0x1009b3950`：

```javascript
window.jingyeViewportAlignment = generation;
const width = typeof viewportWidth === 'number' ? viewportWidth :
  (window.jingyeEPUBPageWidth || innerWidth);
const matchesViewport = () =>
  (typeof viewportWidth !== 'number' || Math.abs(innerWidth - viewportWidth) < 1) &&
  (typeof viewportHeight !== 'number' || Math.abs(innerHeight - viewportHeight) < 1);
for (let attempt = 0; attempt < 40; attempt++) {
  if (window.jingyeViewportAlignment !== generation) return false;
  if (!matchesViewport()) { await new Promise(resolve => setTimeout(resolve, 50)); continue; }
  if (Math.abs(scrollX - page * width) >= 1 || Math.abs(scrollY) >= 1) scrollTo(page * width, 0);
  await new Promise(resolve => setTimeout(resolve, 30));
  if (window.jingyeViewportAlignment !== generation) return false;
  if (matchesViewport() && Math.abs(scrollX - page * width) < 1 && Math.abs(scrollY) < 1) return true;
}
throw new Error('EPUB page viewport is not aligned');
```

**中文解释。** 每次执行先将 `jingyeViewportAlignment` 写为传入 `generation`；循环上限硬编码为 40。另一请求只要覆盖该 window 属性，旧请求在两处比较点均会 `return false`。其余分支为：viewport 不匹配等待 50ms；滚动后等待 30ms；viewport 与横纵 scroll 都在 1px 内时 `return true`；40 次耗尽时抛出精确文字 `EPUB page viewport is not aligned`。这是 generation 的**页面端覆盖/淘汰协议**。

**未证实。** JS 参数 `generation` 是否直接读自 `EPUBPageController.renderGeneration`、native 每次是递增还是重置/赋 UUID、`false` 是否回滚 `requestedPage/page`，均未由本轮指令闭合，不能写成事实。

### 2. Swift 宿主确实以 WKWebView + completion block 发出 async JS 调用

**事实。** `0x1000e1a68` 构造 Objective-C block，并在 `0x1000e1b90–0x1000e1b9c` 对对象消息发送；`x3` 是 block：

```asm
0x1000e1b54  adrp x8,0x10007c000
0x1000e1b58  add  x8,x8,#0x6b0              ; block invoke
0x1000e1b68  sub  x0,x29,#0x70
0x1000e1b6c  bl   _Block_copy
...
0x1000e1b88  adrp x8,0x100b64000
0x1000e1b8c  ldr  x1,[x8,#0xc40]            ; ObjC selector cell
0x1000e1b90  mov  x0,x22
0x1000e1b94  mov  x2,x19
0x1000e1b98  mov  x3,x20
0x1000e1b9c  bl   objc_msgSend
```

该 block invoke=`0x1000e1bcc`：错误非空时 `swift_errorRetain` 后 `resume.throwing`，结果对象非空时 `objc_retain` 后 `resume.returning`，二者皆空时构造 error tag 9 后走 throwing：

```asm
0x1000e1be0  cbz x1,0x1000e1c14
0x1000e1bec  bl  swift_errorRetain
0x1000e1c0c  bl  resume.throwing...
...
0x1000e1c14  cbz x0,0x1000e1c50
0x1000e1c1c  bl  objc_retain
0x1000e1c3c  bl  resume.returning...
```

**中文解释。** 调用形式严格证明：宿主构造 ObjC completion block，并把 value/error 通过 Swift throwing continuation 恢复。结合同一区域 `WKWebView.WebKit.allocator` 调用（`0x1000e2794`）以及后续源代码字符串构建，可确认这里属于 EPUB WebView async 桥接；但 selector cell 未在本轮解成文字，故不把该单条 `objc_msgSend` 超范围命名为特定 `evaluateJavaScript:` 重载。

### 3. 对齐结果/异常进入 task continuation；失败最终进入 on-failure 类回调，但槽名未闭合

**事实。** continuation 的恢复清理路径中，task error 位于 `[frame+0x30]`。在 `0x1000e2814–0x1000e2854`，非零错误调用 `swift_willThrow`，存入 `[frame+0x1f8]` 并跳续体；无错误则对 result 做后续处理：

```asm
0x1000e2814  ldr x20,[x24,#0x30]
0x1000e2818  cbz x20,0x1000e2858
0x1000e2828  bl  swift_willThrow
0x1000e283c  str x20,[x24,#0x1f8]
...
0x1000e2858  ldp x19,x20,[x24,#0x1d0]
```

另在 `0x1000e1e4c` 的 error completion：从 weak owner 取强引用，并先判两枚 byte 状态；若允许报告，则置一 byte 为 1，取 localizedDescription，并调用 `0x1000e1f70`：

```asm
0x1000e1e70  add x0,x20,#0x10
0x1000e1e88  bl  swift_unknownObjectWeakLoadStrong
...
0x1000e1ec0  ... ldr x8,[...,#0xbd0]
0x1000e1ec8  mov w9,#1
0x1000e1ecc  strb w9,[x0,x8]
0x1000e1ef0  bl  Error...localizedDescription
0x1000e1efc  bl  0x1000e1f70
```

`0x1000e1f70` 在 receiver `x20` 上取 closure pair 后 `blr x22`/`blr x22`（第一回调返回 Bool，返回 false 时再调第二回调）：

```asm
0x1000e20c4  add x8,x20,x8
0x1000e20c8  ldr x22,[x8]
...
0x1000e20e4  blr x22
...
0x1000e2108  add x8,x20,x8
0x1000e210c  ldr x22,[x8]
...
0x1000e2128  blr x22
```

**结论。** 对齐 JS 的异常通过 throwing continuation 进入原生 task；原生 error path 确有 weak owner、状态 gate、错误文本和最多两层动态 closure 通知。**未证实**这些 closure 分别就是 descriptor 中的 `onFailure` / `onInPlaceTurnFailure`，因为未取得其 runtime offset 对照；同理，`return false` 的 Bool 成功值如何分支和是否写 `page/requestedPage` 未证实。

### 4. 任务替换与取消：存在实际 cancel 调用；是否为 `task/appearanceTask` 字段未证实

**事实。** `0x1000e1f70` 读取同一 owner 两个动态 pointer 槽，非零时各执行 `cancel...yF`，随后清零/置状态并继续新请求：

```asm
0x1000e1fe4  ... ldr x8,[...,#0x450]
0x1000e1fec  ldr x24,[x20,x8]
0x1000e1ff8  cbz x24,0x1000e2024
0x1000e2018  bl  cancel...yF
...
0x1000e2024  ... ldr x8,[...,#0x458]
0x1000e202c  ldr x24,[x20,x8]
0x1000e2030  cbz x24,0x1000e205c
0x1000e2050  bl  cancel...yF
0x1000e205c  strb wzr,[x20,x26]
0x1000e206c  strb w9,[x20,x8]
```

随后新 UUID 经 writable dynamic slot 的 value witness 写入：

```asm
0x1000e207c  mov x8,x23
0x1000e2080  bl  Foundation.UUID...init
0x1000e208c  add x0,x20,x24
0x1000e20a0  ldr x8,[x25,#0x28]
0x1000e20b0  blr x8
```

**中文解释。** 原生侧不是只依赖 JS `alignment` 覆盖：在启动新一轮前，它实际取消两个既有 task-like 引用，然后重置/置位状态并写入一个新 UUID 值。由于 dynamic slot 与 `EPUBPageController` 字段 index 尚未对应，不能断言被取消的就是 `task`、`appearanceTask`，也不能断言 UUID 就是 `renderGeneration`；这些均为**未证实**。

---

## 三、count/page、快照回调与 curlSnapshot：已闭合事实及缺口

### 1. count 的页面端计算已证；native count setter 未证实

**事实。** 分页 JS（cstring `0x1009b6500`）返回：

```javascript
const count = Math.max(1, Math.ceil((contentRight - 1) / pageWidth));
const extent = document.createElementNS('http://www.w3.org/1999/xhtml', 'div');
extent.id = 'jingye-epub-extent';
extent.style.cssText = `position:absolute!important;left:${count * pageWidth - 1}px!important;top:0!important;width:1px!important;height:1px!important;opacity:0!important;pointer-events:none!important;`;
document.documentElement.appendChild(extent);
return count;
```

**中文解释。** 当前章节总页数在 JS 中确定为 `max(1, ceil((contentRight-1)/pageWidth))`；透明 extent 的 left 为 `count*pageWidth-1`，用于避免 WebKit 对末页 scroll 的 clamp。

**未证实。** 未取得“JS NSNumber count completion → EPUBPageController 已命名 `count` 槽”的 store。`count` descriptor index=25 的名称可证，物理 offset/写入点不可证；禁止把本段 JS 返回值直接说成已落入该字段。

### 2. page 的定位消费已证；page 的原生写入点未证实

**事实。** 两段定位脚本明确消费 `page`：

```javascript
// 0x1009b48d0
scrollTo(page * (window.jingyeEPUBPageWidth || innerWidth), 0); return true;

// 0x1009b3d20
window.jingyeViewportAlignment = generation;
getSelection()?.removeAllRanges();
window.jingyeHadSelection = false;
scrollTo(page * (window.jingyeEPUBPageWidth || innerWidth), 0); return true;
```

`0x1009b3950` 的对齐脚本亦使用 `page*width`。因此 Web document 中章节内翻页的最终落点为横向 `scrollTo(page*width,0)`。

**未证实。** 原生的 `EPUBPageController.page`（descriptor index=24）何时由翻页手势/预取/恢复写入，以及 `requestedPage → page` 是否有提交或失败回滚，均未定位。不得由 JS 参数名反推 native store。

### 3. curlSnapshot/frontPreview/onSnapshotReady：本轮未闭合 setter 或 invoke

**事实。** descriptor 仅证明 `curlSnapshot`=index 15、`frontPreview`=index 19、`onSnapshotReady`=index 33。已有 snapshot async 链的 completion block 在 `0x1000c7cd4` 初始化 continuation，success 将 image 从 `[task+0x158]` 移到 `[task+0x150]`：

```asm
0x1000c7d14  str x8,[x22,#0x38]
0x1000c7d20  stp x22,x8,[x22,#0x10]
...
0x1000c7f38  ldr x8,[x23,#0x158]
0x1000c7f3c  str x8,[x23,#0x150]
```

其可见完成端释放 task-frame image：

```asm
0x1000c7c9c  ldr x8,[x21,#0x150]
0x1000c7ca0  str xzr,[x21,#0x238]
0x1000c7ca8  bl  objc_release_x8
```

**结论。** 本轮继续未找到 `receiver + 已命名 curlSnapshot/frontPreview dynamic offset` 的 retain/store，也未找到 `onSnapshotReady` closure pair load 后 `blr`。所以：

* completion 后写 `curlSnapshot`：**未证实**；
* completion 后写 `frontPreview`：**未证实**；
* 调用 `onSnapshotReady`：**未证实**。

不能因三者共存于 descriptor 而假定 snapshot completion 必然完成这三步。

---

## 四、复用/预取结论、可实现伪代码与待验证

### 1. 复用/预取：字段接口存在，策略与实例复用未证实

**事实。** `EPUBPageController` 声明有 `task/timeout/appearanceTask/appearancePending/snapshotPending/curlSnapshot/frontPreview/needsFreshPage/preparationTimedOut/onPrepared/onSnapshotReady/onInPlaceTurnFailure`；`EPUBPagingController` 与 PageCurl 侧另有 prepared 前后缓存字段（既有补证）。这只能证明该对象簇暴露加载、外观、快照、准备及失败接口。

**未证实。** 本轮没有得到 `EPUBPageController` 的 alloc/init → 入队 → 相邻页预热 → 回收旧实例的连续 CFG，也没有“复用池容量、prefetch 数量、prepare/reuse 方法”的命名调用边。故“controller 已复用”及“预取相邻页”均未证实。

### 2. 已证范围内可实现的对齐伪代码

```c
// JS: 0x1009b3950，generation 来自调用参数；native field 关联未证实。
async bool alignPage(page, generation, optional viewportW, optional viewportH) {
    window.jingyeViewportAlignment = generation;
    width = viewportW ?? window.jingyeEPUBPageWidth ?? innerWidth;
    for (attempt = 0; attempt < 40; ++attempt) {
        if (window.jingyeViewportAlignment != generation) return false;
        if (!viewportMatchesWithin1px(viewportW, viewportH)) { await sleep(50ms); continue; }
        if (abs(scrollX-page*width) >= 1 || abs(scrollY) >= 1)
            scrollTo(page*width, 0);
        await sleep(30ms);
        if (window.jingyeViewportAlignment != generation) return false;
        if (viewportMatchesWithin1px(viewportW, viewportH) &&
            abs(scrollX-page*width) < 1 && abs(scrollY) < 1) return true;
    }
    throw Error("EPUB page viewport is not aligned");
}
```

原生侧已证行为仅可表达为：构造 block → ObjC 异步消息 → throwing continuation 恢复 → 异常时进入动态 error closure；新请求之前取消两个旧 task-like 引用。不能补写为 `renderGeneration += 1`、`task.cancel()` 或 `page=requestedPage`，因为相应槽名对齐尚未取得。

### 3. 待验证项与下一步建议

1. **运行态 dump EPUBPageController metadata。** 找其 metadata accessor/完成函数，读取 `metadata+0x50` 起 39 个 field-offset word；将 index 1、8、9、11、15、19、21、24、25、31、33、34、35 精确回填。之后对 `0x100b70000` cache 的首次初始化做 CFG 反搜，才能命名 `0x408/428/448/450/458/4a8/4b8`。
2. **hook JS bridge。** 在 WKWebView 的 `evaluateJavaScript:completionHandler:`（及 async bridge）处记录 script、`page`、`generation`、completion result/error；可直接确认 `0x1009b3950` 的 native caller和 false/error 分支。
3. **watchpoint 四个核心槽。** 对已获取的 `renderGeneration/requestedPage/page/count` 实例 offset 设置 watchpoint，采样翻页、旋转、尺寸变化、关闭章节；特别区分 native 新 UUID 写入是否等于 render generation。
4. **snapshot 链。** 对 `curlSnapshot/frontPreview/onSnapshotReady` 的真实槽分别 watch；在 `0x1000c7cd4` image completion、`0x1000c8188` 下游 async、以及 closure pair `blr` 处截获，避免将 task-frame `+0x150` 错当属性 setter。
5. **复用/预取。** 记录 controller alloc/deinit、`onPrepared` store/invoke、相邻页面访问时的 `section/page`，才能证明是否存在 reuse queue 与具体 prefetch 距离。
