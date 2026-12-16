# 静页阅读 1.2.10：EPUB 完整实现补证

> 取证范围：`txt-reader` arm64 Mach-O，vaddr=`0x100000000+fileoff`；`/tmp/txtr/full.asm`、字符串地址索引及 Swift 字段描述。仅把可由地址、指令、原始字节闭环者写成事实；其余标明未证实及检索范围。

## 当前状态

已通读 `EPUB-完整实现.md` 与反汇编规格 §3。接下来按分页参数、页数/定位脚本、章节状态、卷曲快照、进度提交、设置模型逐项核对并追加。

## 1. 分页几何参数：已定位参数字典和上游数值

* `0x1000c96d4` 是五键字典构造函数，最终 `0x1000c9818–0x1000c9820` 以 `w1=5` 完成字典；键名由立即数直接拼出。`0x1000c9744–0x1000c9748` 将 `[x20+0x10]` 写入 `sidePadding`，`0x1000c976c` 将 `[x20+0x18]` 写入 `topPadding`，`0x1000c9798–0x1000c979c` 将 `[x20+0x20]` 写入 `bottomPadding`，`0x1000c97c8–0x1000c97ec` 将 `[x20]` / `[x20+8]` 分别写入 `viewportWidth/Height`。
* **修正原报告的一处顺序**：立即数依次证明五键实际顺序为 sidePadding、topPadding、bottomPadding、viewportWidth、viewportHeight；top 是 `x20+0x18`，bottom 是 `x20+0x20`。故调用端不是把固定 `32/12` 写入字典，`32/12` 仅是 JS 缺参 fallback。
* `0x1000c9e4c` 的 `0x1000c9f2c–0x1000c9f48` 从第二个 weak 上下文解出 geometry；`0x1000c9f50` 调 `0x1000ca0ac`，返回的 `x20` 随后作为上述字典构造的几何来源。`0x1000ca028–0x1000ca040` 先经闭包 `0x1000f6870` 计算 `d0/d1`，再调 `0x1000ca45c`。`0x1000ca4fc–0x1000ca51c` 对 WebView 调用 `convertPoint:fromView:`（selref `0x100b64d40`），得到 `d11/d10` 后于 `0x1000ca5a4` 构造 `x/y` 字典。这里的 `d0/d1` 是页面尺寸（point），不是固定 32/12。
* 尚待闭合：几何结构中 side/top/bottom 三值与 ReaderSettings.pageSidePadding、safeArea 的精确计算表达式。

## 2. JS 原文与返回

* 页数脚本原始字符串仍位于 `0x1009b6500`；`0x1000c983c–0x1000c9904` 构造并拼接整个静态 JS。实际计数调用的参数闭包 `0x1000f68ec` 在 `0x1000ca664–0x1000ca68c` 被交给 `0x10097553c` 的 async-JS helper；完整脚本文本将附于末节。
* 原文以 `return count` 结束，因此 JS 最终值是 number；Swift 异步返回路径经 `0x1000ca6e0` 的 `0x1000ca884–0x1000ca948` 构造返回聚合，成功分支写入 `[x20+0xe8]` 中的值（`0x1000ca8e8–0x1000ca8f4`）。无 dict 包装。
* 定位脚本 `0x1009b3950` 在 `0x1000e14a8–0x1000e14e0` 被包装，`0x1000e1530–0x1000e1578` 进入 async-JS helper；另一调用路径是 `0x1000e1694–0x1000e17dc`。参数字典中 `page` 和 `generation` 由 `0x1000e1208–0x1000e1244` 写入，viewport width/height 由 `0x1000e12c4–0x1000e13c4` 写入。
* `0x1000e15cc–0x1000e162c`：有 error 时保存到 task 状态 `+0x218` 并转 `0x1000e19f4`；无 error 时转 `0x1000e18ec`。是否最终被 `onFailure` 呈现以及页面保留状态见后续。

## 3. 卷曲快照：EPUB 主 API 已证实

* selref `0x100b64c40 = takeSnapshotWithConfiguration:completionHandler:` 的直接调用点包括 EPUB 区域的 `0x1000c7e7c`、`0x1000c907c`、`0x1000ce0e0`、`0x1000d32cc`、`0x1000e06a0`、`0x1000e1b9c`、`0x1000e40f0`。
* 以 `0x1000c7954` 起的任务为例：`0x1000c79a4–0x1000c79b0` 取 `webView` 与 `viewport`；`0x1000c79d4–0x1000c79e0` 调 `WKSnapshotConfiguration.setAfterScreenUpdates(true)`；`0x1000c7a0c–0x1000c7a1c` 调 `setSnapshotWidth:`（`0x100975500` 将 `w0=40` 作为 CGFloat/NSNumber 桥接输入）；`0x1000c7e68–0x1000c7e7c` 对 WebView 发 takeSnapshot。`0x1000c7f7c–0x1000c8024` 对快照恢复任务做返回；error 分支与 generation 相等检查决定返回图像还是 nil。
* 另一真实 EPUB 快照路径 `0x1000c6f18–0x1000c6f2c` 调 `UIGraphicsImageRenderer.imageWithActions:`。全二进制 `renderInContext:` 仅调用于 `0x10042bc24`，不在 EPUB 控制器区，**EPUB curl 不能声称用 layer.render**。
