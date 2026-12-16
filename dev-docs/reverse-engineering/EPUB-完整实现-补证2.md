# 静页阅读 txt-reader 1.2.10：EPUB 完整实现补证（二）

> 启动即落盘；仅记录可由 ARM64 指令、原始字节、字符串地址或既有已落地报告直接支持的事实。镜像基址：`0x100000000`；若引用文件偏移，`fileoff = vaddr - 0x100000000`。
>
> 状态：正在补证。

## 1. 分页 JS 参数：Swift 调用端、字典与几何来源

### 1.1 五键 arguments 字典已闭合

**事实。** `0x1000c96d4` 构造一个五项字典；`0x1000c9818: mov w1,#5; 0x1000c9820: bl 0x100976cc4` 是项数=5的收束调用。键名以 ARM64 little-endian 立即数拼装，值从 `x20` 指向的连续五个 `Double` 槽读取：

| JS key | 指令/值来源 |
|---|---|
| `sidePadding` | `0x1000c9714–0x1000c9738` 拼出 `sidePadding`；`0x1000c9744: ldp d0,d1,[x20,#0x10]`，`0x1000c9748: str d0,[x0,#0x30]`，故值=`[x20+0x10]` |
| `topPadding` | `0x1000c974c–0x1000c9768` 拼出；`0x1000c976c: str d1,[x0,#0x60]`，故值=`[x20+0x18]` |
| `bottomPadding` | `0x1000c9770–0x1000c9794` 拼出；`0x1000c9798: ldr d0,[x20,#0x20]` / `0x1000c979c: str d0,[x0,#0x90]` |
| `viewportWidth` | `0x1000c97a0–0x1000c97c4` 拼出；`0x1000c97c8: ldp d0,d1,[x20]` / `0x1000c97cc: str d0,[x0,#0xc0]` |
| `viewportHeight` | `0x1000c97d0–0x1000c97e4` 拼出；`0x1000c97ec: str d1,[x0,#0xf0]` |

因此 `0x1000c96d4` 可还原为：

```swift
func makePaginationArguments(_ g: /* 5×Double */) -> [String: Any] {
  ["sidePadding": g.side, "topPadding": g.top, "bottomPadding": g.bottom,
   "viewportWidth": g.width, "viewportHeight": g.height]
}
```

这里的函数返回的确切 Swift 类型、`x20` 的静态类型/字段名未由符号恢复，故伪码类型标为未证实；五个 key—槽位映射为事实。

### 1.2 这五个 Double 的上游：得到页面局部坐标，但 settings/safe-area 公式未闭合

**事实。** `0x1000c9f54: bl 0x1000ca0ac` 的返回值若非零被写入 `x20`（`0x1000c9f58–0x1000c9f5c`），随后调用上述 `0x1000c96d4`（既有补证定位 `0x1000c9f50–0x1000c9f5c`）。`0x1000ca0ac` 的控制流在 `0x1000ca45c` 进入几何工作：

* `0x1000ca4fc–0x1000ca51c` 取 `x23`（WebView 对象）与 `x24`（来源 view），并把 `d9,d8` 作为 point 参数调用 `0x100976964`；既有 selector 表将该调用识别为 `convertPoint:fromView:`。
* 返回 `d0,d1` 后，`0x1000ca520: fmov d11,d0`、`0x1000ca524: fmov d10,d1`；`0x1000ca564–0x1000ca5a0` 逐字写 `x/y` 两项 dictionary（字节键 `0x78='x'`、`0x79='y'`），其 value 是 `d11/d10`。

由此只能确认分页几何产生链经过 WebView 的坐标转换，且分页参数不是在 `0x1000c96d4` 内硬编码 `32/12`。

**未证实（检索范围：`full.asm` 的 `0x1000c9e4c–0x1000ca6dc`、所有 `reader.*` C-string、`fieldmd.txt`）：**`side/top/bottom` 是如何由页面 bounds、safe-area、状态栏或 ReaderSettings 的 margin 算出；`x20+0x10/+0x18/+0x20` 是否有对应 Swift 字段名；其数值是否曾等于 `32/12`。故不得把 JS fallback `32/12` 写成 Swift 默认设置。

### 1.3 JS 侧默认值（仅 JS 缺参 fallback）

`0x1009b5630` 原始 C-string 明确：`pageTop = typeof topPadding === 'number' ? topPadding : 32`，`pageBottom = ... ? bottomPadding : 12`；`sidePadding` 无 fallback；宽高各 fallback 到 `innerWidth/innerHeight`。由于 1.1 已证实 Swift 这一路总是构造五键 dictionary，`32/12` 是脚本容错路径，**不是**已证实的 App 设置默认值。

## 2. 页数脚本：全文结论、Swift 返回槽

### 2.1 脚本计算与 extent（事实）

原始 C-string 入口 `0x1009b6500`。脚本先 `await setTimeout(...,30)`；文本路径以 TreeWalker 遍历可见、非空 `Text` 节点，逐 Range rect 调 `include(rect)`；媒体路径遍历 `img,svg,video,canvas,object,iframe,hr`，以 `getBoundingClientRect()` 纳入。`include` 仅收 `rect.width>0 && rect.height>0`，并执行：

```js
contentRight = Math.max(contentRight, rect.right + scrollX);
const count = Math.max(1, Math.ceil((contentRight - 1) / pageWidth));
```

它创建 XHTML `div#jingye-epub-extent` 并设：

```js
left: ${count * pageWidth - 1}px; top:0; width:1px; height:1px;
opacity:0; pointer-events:none;
```

随后 append 到 `document.documentElement`、强制 `getBoundingClientRect()`，最后 `return count`。所以给 Swift 的 JS 值是 number/integer count，不是 object/dictionary；extent 的目的可由 `left=count*pageWidth-1` 与页定位 `scrollTo(page*width,0)` 的数据关系直接证明：保证最后页目标 x 仍在可滚动 extent 内。

### 2.2 Swift completion 的成功/失败分流（事实到字段偏移）

计数 async-JS helper 的调用区由既有定位为 `0x1000ca664–0x1000ca68c`。completion 函数入口是 `0x1000ca6e0`。它先检查 task/取消状态；成功分支从 result 值对象取 payload：`0x1000ca898–0x1000ca8a8` 载入 `[x22 + dynamicOffset]` 到 `x25`，再 `0x1000ca8e8–0x1000ca8f4`：

```asm
0x1000ca8e8  adrp x8, 0x100b70000
0x1000ca8ec  ldr  x8, [x8,#0xe8]
0x1000ca8f0  ldr  x8, [x20,x8]
0x1000ca8f4  str  x8, [x19,x24]
```

即成功结果被写入 continuation/result aggregate 的动态字段；失败分支在 `0x1000ca7e0–0x1000ca848` 走另一 continuation resume。该段没有足够类型元数据把 `[x20+offset]` 命名为 `pageCount`，故“写入某个异步返回聚合槽”为事实，具体 Swift property 名未证实。

## 3. 定位：generation、40 次失败和 Swift 处理

### 3.1 定位字典与脚本入口（事实）

定位脚本字符串地址 `0x1009b3950`；`0x1000e14a8–0x1000e14b0` 以 `adrp/add` 装入该地址。其参数 dictionary 在 `0x1000e1208–0x1000e140c` 建立，收束 `0x1000e1408: mov w1,#4; 0x1000e140c: bl 0x100976cc4`：

* `0x1000e1208–0x1000e1224` 拼 `page` 并写入值 `x20`；
* `0x1000e1228–0x1000e1244` 拼 `generation` 并写入值 `x27`；
* `0x1000e12c4–0x1000e12d8` 拼 `viewportWidth`；
* `0x1000e1354–0x1000e1364` 拼 `viewportHeight`。

所以定位调用总参数为 `{page,generation,viewportWidth,viewportHeight}`；不存在 top/bottom/side 参数。

### 3.2 generation 维护点：JS 写入已证实，Swift 自增/来源未证实

`0x1009b3950` 的全文逻辑以 `window.jingyeViewportAlignment = generation;` 开始；循环开始及 scroll 后都比较该 global 与传入 `generation`，不等立即 `return false`。这确定 generation 是 JS **取消令牌/抢占代号**：新的定位 invocation 覆盖 global，旧 invocation 观察到不等后返回 false。

**未证实（检索范围：定位 caller `0x1000e1180–0x1000e1a30`、`full.asm` 中所有该 JS string 的 ADRP 命中）：**Swift 中 generation 的字段名、递增指令与何时创建新 generation；仅能确认它在上述字典中从寄存器 `x27` 传入。

### 3.3 40 次异常后的 Swift 路径（事实）

JS 逐字行为：至多 40 次；viewport 不匹配先等 50ms；需要 scroll 时 `scrollTo(page*width,0)` 后等 30ms；成功 `return true`；被新 generation 取代 `return false`；最终 `throw Error('EPUB page viewport is not aligned')`。

Swift completion 的错误分支已可定位：既有补证恢复 `0x1000e15cc–0x1000e162c`，有 error 保存至 task 状态 `+0x218`，然后跳 `0x1000e19f4`；无 error 转 `0x1000e18ec`。因此“抛异常被该 async task 接收并写入 +0x218 后进入 failure continuation”是事实。

**未证实：**`0x1000e19f4` 之后是否重试、调用 `onFailure`、显示 UI、保留/回滚页；在已检索窗口没有可安全命名的 Book/EPUB controller store。因此不能声称有重试或错误提示。

## 4. 卷曲快照：实际 API 和时机

### 4.1 已排除 `layer.render(in:)` 作为 EPUB curl 实现

`takeSnapshotWithConfiguration:completionHandler:` 的 selref 是 `0x100b64c40`；直接调用点位于 EPUB 控制器代码窗：`0x1000c7e7c`、`0x1000c907c`、`0x1000ce0e0`、`0x1000d32cc`、`0x1000e06a0`、`0x1000e1b9c`、`0x1000e40f0`。这已超过“仅导入能力”，证明 EPUB 路径实际调用 WKWebView snapshot。

以 `0x1000c7954` 起的任务为例，既有指令回溯：`0x1000c79a4–0x1000c79b0` 取 WebView 与 viewport；`0x1000c79d4–0x1000c79e0` 设置 `WKSnapshotConfiguration.afterScreenUpdates = true`；`0x1000c7a0c–0x1000c7a1c` 设置 snapshot width；`0x1000c7e68–0x1000c7e7c` 发 `takeSnapshot`。另一个 EPUB 图像组合通路在 `0x1000c6f18–0x1000c6f2c` 调 `UIGraphicsImageRenderer.imageWithActions:`。

反证：全二进制中 `renderInContext:` 唯一直接调用为 `0x10042bc24`，不在上述 EPUB 地址簇，故 EPUB curl **不能**表述为 layer.render 实现。

### 4.2 可证的状态/回调与时机边界

C-string 连续字段：`0x1009b35c2 snapshotPending`、`0x1009b35d2 curlSnapshot`、`0x1009b35f0 frontPreview`、`0x1009b36c8 onSnapshotReady`；背页类 `0x1009b3730 _TtC10txt_reader22EPUBBackPageController`，其 `front`/`mirror` 在 `0x1009b3759/0x1009b375f`。这与 4.1 的真实 WK snapshot calls 合起来证明：EPUB 页维护快照等待/产物/就绪回调，且背面对象持 front/mirror。

**未证实：**哪个具体快照 call 写 `curlSnapshot` 还是 `frontPreview`，`onSnapshotReady` 被调用的 BL/closure 地址，snapshot 是在 willTransition、页面初次 ready、旋转还是预加载触发。已检索 `0x1000c6e00–0x1000e4100` 仅能证明多处调用，而未恢复 Swift closure 字段写入；不得伪造时序。

## 5. 跨章、预加载、提交/回滚

**事实边界。** 卷曲 coordinator 字段连续在 `0x1009c0b5c–0x1009c0e70`：`displayedPageID`、`displayedSortKey`、`isInteracting`、`isTapLocked`、`preparedFronts`、`preparedBacks`、`frontPreparationScheduled`、`pendingColdTurn`、`pendingLogicalDirection`、`pendingGestureTarget`、`pendingGestureOrigin`、`nativeTransitionActive`、`needsForegroundPagerRebuild`、`transitionID`、`suspendedPagingGestures`。这确证其具备展示身份、预备正反面、冷转场、目标/原点、原生转场状态与 transition ID 的存储。

**未证实（检索范围：`full.asm`、上述字段 C-string、`UIPageViewController` selector/import）：**前/后章按钮或滑动越界分支、相邻 spine item 的预加载条件、`transitionID` 与 completion 的对比/取消、`displayedPageID/displayedSortKey` 的成功提交指令和取消回滚指令。字段存在不等于提交/回滚算法，故本报告不输出伪状态机。

## 6. EPUB 进度持久化

**已证实的有限事实：**Book 模型相关原始字段 `_readingOffset` 在 `0x1009b99a6`；`ReaderProgressWriter` 类名在 `0x1009b9a10`，同时有 `directory`、`journalLock`；持久化通道字符串 `ReaderProgressJournal`/`reader.progress-persistence` 在 `0x1009b9da0/0x1009b9dc0`。这证明应用含有阅读偏移字段和独立 progress writer/journal。

**未证实：**EPUB 页变动中哪一函数写 `Book.progress` 或 `_readingOffset`、调用 `ReaderProgressWriter` 的入口、落盘节流/失败回滚。检索范围为 `full.asm`、`cstring_addr.txt` 的 `ReaderProgressWriter|readingOffset|progress` 命中和 `fieldmd.txt`；无可把 caller 与 EPUB 地址簇闭合的 BL 链。不能由同一可执行文件中同时存在类名和字段名推定调用关系。

## 7. `reader.settings.v1`：可恢复字段与默认值边界

### 7.1 存储 key 和模型字段（事实）

持久化 key：`0x1009b9a90 reader.settings.v1`、`0x1009b9ab0 reader.settings.byFormat.v1`。同一连续字符串簇给出 model/编码字段：`0x1009b9ad0 paragraphSpacing`、`0x1009b9af0 characterSpacing`、`0x1009b9b40 firstLineIndentCharacters`、`0x1009b9b60 showReadingStatusBar`、`0x1009b9ba0 showReadingProgress`、`0x1009b9c00 nightBackgroundHex`、`0x1009b9c40 backgroundAppearanceVersion`、`0x1009b9c60 dayBackgroundDesign`、`0x1009b9c80 nightBackgroundDesign`、`0x1009b9ce0 dayTextMatchesBackground`、`0x1009b9d00 nightTextMatchesBackground`。另有 user-defaults 风格 key `reader.firstLineIndentCharacters` (`0x1009b9b10`)、`reader.showReadingStatusBar` (`0x1009b9b80`)、`reader.showReadingProgress` (`0x1009b9bc0`)、`reader.lightBackgroundHex` (`0x1009b9be0`)、`reader.nightBackgroundHex` (`0x1009b9c20`)、`reader.dayTextHex` (`0x1009b9ca0`)、`reader.nightTextHex` (`0x1009b9cc0`)。

UI 字符串证明设置面有字号、行距、段距、页模式、字距、边距：`ReaderFontSizeValue 0x1009c06d0`、`ReaderLineSpacingPicker 0x1009c0710`、`ReaderParagraphSpacingPicker 0x1009c0730`、`ReaderPageModePicker 0x1009c0750`、`ReaderCharacterSpacingSlider 0x1009c0770`、`ReaderMarginSlider 0x1009c0790`；翻页选项文字在 `0x1009c0570/0x1009c05b0/0x1009c05f0/0x1009c0630/0x1009c0670`（slide/tap/vertical/swipe/curl）。

### 7.2 init 默认值：未证实

`fontSize`、`lineHeight`、margin/pageTurn/theme 的 Codable coding key 与 `init` 默认常量，均**未证实**。上述设置 UI 文案和字符串字段不能反推出数值、枚举 raw value、默认 theme 或 Codable model。检索范围：`cstring_addr.txt`（所有 reader/settings/Reader* 命中）、`fieldmd.txt`、`full.asm` 的相关字符串 ADRP；没有已恢复的 settings init 函数及其 `fmov/mov` 常量—字段写入闭环。唯一可报告的数值默认仍是 §1.3 JS 的 `top=32,bottom=12` 缺参 fallback，且明确不等同 settings 默认。

## 待验证 / 下一步

1. 用 r2/Capstone 对 `ReaderProgressWriter` 的 class metadata、Swift method descriptors 做 xref，再以 `_readingOffset` 的 ADRP/内存访问反推 EPUB caller。
2. 对 `0x1000e19f4` 后完整函数窗口做 CFG，找 `+0x218` error 的消费 closure，闭合定位失败后的 UI/重试行为。
3. 从 `0x1000c7e7c` 等 snapshot completion block 捕获 Swift closure allocate/store，定位 `curlSnapshot/frontPreview/onSnapshotReady` 的真实写点与转场时机。
4. 以 `displayedPageID`、`transitionID` 的 metadata field offset 为锚，搜索 load/store，恢复完成/取消分支；未取得前不宣称跨章预载或回滚。
5. 针对 `reader.settings.v1` 的 UserDefaults 解码函数逆向，先恢复 CodingKeys、再核验 init 默认常量；不得由 UI 标签补数值。
