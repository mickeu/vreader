# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 4

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，镜像基址 `0x100000000`）。地址均为 vaddr。结论只以指令、原始字节或 Swift metadata 的可复现记录为依据；未闭环者明确标为“未证实”。

## 已闭合（带证据）

### 1. EPUB WK snapshot 调用、completion block 与异步返回路径

**事实。** EPUB 代码地址簇内，`0x1000c7e68–0x1000c7e7c` 对 WebView 发出了 `takeSnapshotWithConfiguration:completionHandler:`：

```asm
0x1000c7e68  adrp x8, 0x100b64000
0x1000c7e6c  ldr  x1, [x8,#0xc40]     ; selref 0x100b64c40
0x1000c7e70  mov  x0, x19              ; receiver = WKWebView
0x1000c7e74  ldr  x2, [sp]             ; WKSnapshotConfiguration
0x1000c7e78  mov  x3, x25              ; copied completion block
0x1000c7e7c  bl   sym.imp.objc_msgSend
```

`0x100b64c40` 是 selector `takeSnapshotWithConfiguration:completionHandler:`。因此 EPUB 路径并非仅链接 API，而是真实调用 WK snapshot。

**completion invoke 地址。** 调用前的 block 构造：

```asm
0x1000c7e38  adrp x8, 0x10007c000
0x1000c7e3c  add  x8, x8, #0x6b0        ; invoke = 0x10007c6b0
0x1000c7e40  adrp x9, 0x100b23000
0x1000c7e44  add  x9, x9, #0x228        ; descriptor
0x1000c7e48  stp  x8, x9, [x26,#0x10]
0x1000c7e4c  mov  x0, x26
0x1000c7e50  bl   sym.imp._Block_copy
```

故 `0x10007c6b0` 是这一 WK snapshot completion 的 invoke 地址。

**异步成功/失败续体。** snapshot await 恢复于 `0x1000c7ec4`，核心分流：

```asm
0x1000c7ef0  ldr x20,[x23,#0x30]        ; error
0x1000c7ef4  ldr x19,[x23,#0x220]       ; image/result holder
0x1000c7ef8  cbz x20,0x1000c7f30        ; error==nil → success
...
0x1000c7f14  str x20,[x23,#0x240]       ; failure: 保存 error
...
0x1000c7f38  ldr x8,[x23,#0x158]
0x1000c7f3c  str x8,[x23,#0x150]        ; success: 保存结果指针/值
0x1000c7f40  ldr x9,[x23,#0x210]
0x1000c7f44  str x9,[x23,#0x238]
```

解释：completion 的结果被 Swift async task 接收；有 error 与无 error 走不同续体状态。`x23` 是 task frame，尚不能命名其 `+0x150` 为 `curlSnapshot` 或 `frontPreview`。

### 2. 快照属性归属 `EPUBPageController`

**事实。** nominal type descriptor `0x1009d814c` 的 name relative pointer 解析为 `EPUBPageController`，field descriptor 为 `0x100aa3938`。字段顺序含：

```text
snapshotPending, curlSnapshot, activeNavigation, source, stopped,
frontPreview, isOnScreen, renderGeneration, ...,
onSnapshotReady, onFailure, onInPlaceTurnFailure
```

原始 descriptor 起始字节：

```text
0x1009d814c  50 00 01 80 14 f1 ff ff fc 4e fa ff d4 11 71 ff
```

结合第 1 节的真实 WK snapshot 发起指令，只能严格得出：EPUB 页面类定义了快照 pending/产物/回调状态，且 EPUB 路径真实调用 WK snapshot。

### 3. `EPUBBackPageController.front/mirror` 归属

**事实。** class descriptor `0x1009d8194` 解析为 `EPUBBackPageController`，field descriptor `0x100aa3b1c` 两项依次为 `front`、`mirror`。

```text
0x1009d8194  50 00 00 80 cc f0 ff ff 14 4f fa ff 3c 17 71 ff
```

这仅证明背页控制器保存前表面与镜像表面引用；不证明 init/loadView、镜像 transform 轴或表面 UIView 类型。

### 4. `ReaderSettings` 的 struct 及字段清单

**事实。** descriptor `0x1009d8e38` 的 flags 原始字为 `51 00 00 00`（Swift struct descriptor），name relative pointer 解析为 `ReaderSettings`；field descriptor `0x100aa5304` 有 21 项：

```text
fontSize, fontFamily, lineSpacing, paragraphSpacing, usesTXTSpacing,
characterSpacing, firstLineIndentCharacters, pageSidePadding, keepScreenOn,
showReadingStatusBar, showReadingProgress, nightMode, pageMode, backgroundHex,
nightBackgroundHex, dayBackgroundDesign, nightBackgroundDesign, dayTextHex,
nightTextHex, dayTextMatchesBackground, nightTextMatchesBackground
```

原始 descriptor 前 64 字节：

```text
0x1009d8e38  51 00 00 00 28 e4 ff ff 45 7c fa ff d4 33 7e ff
0x1009d8e48  bc c4 0c 00 15 00 00 00 02 00 00 00 51 00 01 00
0x1009d8e58  0c e4 ff ff 38 7c fa ff 04 3c 7e ff 0c c4 0c 00
0x1009d8e68  0b 00 00 00 02 00 00 00 50 a7 19 00 6c a7 19 00
```

### 5. Curl coordinator / PageCurlReaderView 的状态字段

**事实。** `0x1009dc324` 的 type name 为 `Coordinator`，field descriptor `0x100aaa120` 包含：

```text
displayedPageID, displayedSortKey, styleCacheKey, isInteracting, isTapLocked,
... preparedFronts, preparedBacks, frontPreparationScheduled, pendingColdTurn,
pendingLogicalDirection, pendingGestureTarget, pendingGestureOrigin,
... nativeTransitionActive, ... needsForegroundPagerRebuild, ... transitionID,
... suspendedPagingGestures, ... curlDimmingView, curlDimmingActive,
nightCurlDimmingAlpha
```

原始 descriptor：

```text
0x1009dc324  50 00 01 80 e0 00 00 00 84 33 fb ff 04 de a4 ff
0x1009dc334  ec dd 0c 00 36 e2 00 00 03 00 00 00 39 00 00 00
```

同簇 `PageCurlReaderView`（descriptor `0x1009dc408`）字段表含 `onCommitPreparedPage`。这确认类型设计拥有显示 ID、交互锁、预备正反页、转场 ID 与已准备页提交回调。

### 6. `_readingOffset` / `ReaderProgressWriter` 的类型归属

**事实。** `StoredBookModel` descriptor `0x1009d8d1c` 的 field descriptor `0x100aa4d1c` 中，第 25 项（zero-based 24）是 `_readingOffset`。`ReaderProgressWriter` descriptor `0x1009d8da8` 的 field descriptor `0x100aa4eb0` 字段为 `directory/journalLock/queue`。

```text
0x1009d8d1c  50 00 01 80 44 e5 ff ff 8f 7c fa ff 68 4b 7d ff
0x1009d8da8  50 00 01 80 b8 e4 ff ff a0 7c fa ff 34 2e 7e ff
```

这排除了“仅为孤立字符串”的可能：偏移字段与进度 writer 确为 Swift 类型字段。

## 未证实

1. **真实 Swift instance field byte offset vector。**本轮核验 class descriptor 周边数据后，未得到可安全作为 field offset vector 的连续小整数向量；错误解释会产生 `0x80100000` 等明显非对象偏移值。因此 `renderGeneration`、`displayedPageID/isInteracting/isTapLocked/preparedFronts/preparedBacks/transitionID`、`_readingOffset` 的真实对象字节偏移均未证实。
2. **翻页完成 → `displayedPageID` 提交。**虽存在 `displayedPageID` 和 `onCommitPreparedPage`，未取得目标字段 `str` 或 completion→提交 closure 的可验证调用链。
3. **取消/回滚。**`transitionID`、`pendingGestureOrigin/Target`、`nativeTransitionActive` 只是状态字段名；未取得 completion 比对、失败回写或回滚 store。
4. **preparedFronts/preparedBacks 的对象及跨章节含义。**无相邻 spine 选择/加载的 `bl` 链，不能称“前后章节预加载”。
5. **ReaderSettings 默认值。**fontSize、lineSpacing、firstLineIndentCharacters、pageSidePadding、pageMode、theme/background 的默认值全部未证实。JS `top=32/bottom=12` 仅是缺参 fallback。
6. **`curlSnapshot/frontPreview/onSnapshotReady` 的写点。**WK API→completion invoke→task resume 已闭合，但 task `+0x150/+0x240` 尚未映射到 EPUB 页属性，命名字段的真实 store/call 未证实。
7. **EPUBBackPageController init/loadView 与 transform。**只确认 `front/mirror` 元数据；未有装配函数或 `CGAffineTransform`/`CATransform3D` store。
8. **padding 算式。**已知分页五元组传参槽位，但没有 `side/top/bottom` 的数值生产 `fadd/fsub` 链；与 settings/safe-area 的关系未证实。

## 证据索引

| 主题 | 地址 / 原始证据 | 可确认事项 |
|---|---|---|
| WK snapshot 调用 | `0x1000c7e68–0x1000c7e7c` | receiver/config/block 后 `objc_msgSend` |
| selector ref | `0x100b64c40` | `takeSnapshotWithConfiguration:completionHandler:` |
| completion invoke | `0x1000c7e38–0x1000c7e50` | invoke=`0x10007c6b0`，随后 `_Block_copy` |
| completion resume | `0x1000c7ef0–0x1000c7f44` | error 分流；成功保存结果、失败保存 error |
| EPUB 页面 metadata | `0x1009d814c` / `0x100aa3938` | snapshot/render/onSnapshot 字段归属 |
| 背页 metadata | `0x1009d8194` / `0x100aa3b1c` | `front/mirror` |
| Settings metadata | `0x1009d8e38` / `0x100aa5304` | 21 项设置字段 |
| Curl coordinator metadata | `0x1009dc324` / `0x100aaa120` | displayed/lock/prepared/transition 字段 |
| Progress metadata | `0x1009d8d1c` / `0x100aa4d1c`；`0x1009d8da8` / `0x100aa4eb0` | `_readingOffset`、writer 字段归属 |

## 可直接实现的部分

仅移植已经闭合的 WK snapshot async 模式，不假称为原 App 属性写入顺序：

```swift
func captureEPUBSnapshot(_ webView: WKWebView,
                         configuration: WKSnapshotConfiguration) async throws -> UIImage {
    try await withCheckedThrowingContinuation { continuation in
        webView.takeSnapshot(with: configuration) { image, error in
            if let error { continuation.resume(throwing: error) }
            else if let image { continuation.resume(returning: image) }
            else { continuation.resume(throwing: SnapshotError.emptyResult) }
        }
    }
}
```

调用者可以在成功后维护自有 snapshot 缓存、失败后进入错误分支；不能依本报告将缓存命名为原 App 的 `curlSnapshot/frontPreview`，也不能实现其翻页提交/回滚或 settings 默认值。

### 下一步建议

1. 解析 runtime metadata accessor 初始化后的 field-offset vector，或对运行时实例观察，取得最终 offset；不可再把 descriptor 后的 vtable/metadata 误作偏移表。
2. 从 `0x10007c6b0` 反汇编 completion invoke，并追 capture-dispose/helper，定位 image 最终写入哪个 EPUB 页属性。
3. 定位 `PageCurlReaderView.onCommitPreparedPage` closure invoke；只有发现对 `displayedPageID` 的 store 或 writer dispatch，才报告提交/取消状态机。
4. 解码 `ReaderSettings` 的 initializer / `init(from:)` method descriptors，筛选“常量 → struct return slot”，逐字段恢复默认值。
