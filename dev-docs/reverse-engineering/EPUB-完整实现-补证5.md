# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 5

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64，镜像基址 `0x100000000`（`vaddr = base + fileoff`）。本轮只补充补证 4 留下的缺口；未将元数据中的相邻 descriptor、vtable 或静态零初始化区误认作 field-offset vector。

## 已闭合（带证据）

### 1. WK snapshot completion 的真实职责：只把 `(UIImage?, NSError?)` 转交 Swift continuation

**事实。** `0x10007c6b0` 是发起 `takeSnapshotWithConfiguration:completionHandler:` 时复制 block 的 invoke；它本身不向 `EPUBPageController` 写任何属性。

```asm
0x1000c7e38  adrp x8, 0x10007c000
0x1000c7e3c  add  x8, x8, #0x6b0
0x1000c7e48  stp  x8, x9, [x26,#0x10]     ; block.invoke = 0x10007c6b0
...
0x10007c6c8  mov  x19, x2                 ; completion error
0x10007c6cc  mov  x20, x1                 ; completion image
0x10007c6d0  ldp  x23, x21, [x0,#0x20]    ; captured continuation fn/context
0x10007c6ec  mov  x0, x20
0x10007c6f0  mov  x1, x19
0x10007c6f8  blr  x23
```

原始关键字节：`f3 03 02 aa f4 03 01 aa 17 54 42 a9 ... 00 01 3f d6`。`x1/x2` 在 Objective-C block ABI 中分别为 image/error；invoke 将它们无变换传入捕获的函数指针 `x23`。随后仅有 retain/release（`0x10007c6d8–0x10007c720`）。因此 **completion invoke 没有 `str ..., [EPUBPageController + offset]`，也没有调用 page 属性 setter**。

同一 API 的 await 恢复点 `0x1000c7ec4` 证实 continuation 的分流：

```asm
0x1000c7ef0  ldr x20,[x23,#0x30]           ; error
0x1000c7ef8  cbz x20,0x1000c7f30
0x1000c7f14  str x20,[x23,#0x240]          ; error slot
...
0x1000c7f38  ldr x8,[x23,#0x158]
0x1000c7f3c  str x8,[x23,#0x150]           ; success continuation slot
0x1000c7f40  ldr x9,[x23,#0x210]
0x1000c7f44  str x9,[x23,#0x238]
```

这里 `x23` 是 async task frame，**不是** `EPUBPageController`。故 `+0x150/+0x238` 不能命名为 `curlSnapshot`、`frontPreview` 或 `onSnapshotReady`。

### 2. `Coordinator` 的 runtime class metadata 初始化已定位；真实动态偏移的读取方式已闭合（但字段名映射尚未闭合）

**事实。** `Coordinator` descriptor 是 `0x1009dc324`，其 name 相对指针（`+0x8` 的 `0xfffb3384`）解析到 `0x10098f6b0 = "Coordinator"`，field descriptor 是 `+0x10` 的 `0x000cddec`，即 `0x100aaa120`。其 class metadata completion function 是 `0x10042a148`；accessor 为：

```asm
0x10042a134  adrp x1,0x100b7f000
0x10042a138  add  x1,x1,#0x8c8              ; metadata cache cell
0x10042a13c  adrp x2,0x1009dc000
0x10042a140  add  x2,x2,#0x324              ; Coordinator descriptor
0x10042a144  b    0x10002aad8               ; swift_getSingletonMetadata
```

completion 向 Swift runtime 提交 46 个成员布局：

```asm
0x10042a2d4  mov x3,sp
0x10042a2d8  add x4,x19,#0x50
0x10042a2dc  mov x0,x19
0x10042a2e0  mov w1,#0x100
0x10042a2e4  mov w2,#0x2e                  ; 46
0x10042a2e8  bl  swift_updateClassMetadata2
```

该调用证明实际 field-offset vector 由 Swift runtime 写入由 `x19+0x50` 指向的完成 type metadata，而不在 nominal descriptor 后的固定字节中。

**事实。** 已能从生成代码看到这些完成后偏移被作为 64 位动态值加载、再用于对象访问。例如 coordinator 构造流程：

```asm
0x10042a6e0  adrp x25,0x100b7f000
0x10042a6e4  ldr  x8,[x25,#0x950]          ; cache word = 0xd8
0x10042a6e8  add  x8,x21,x8
0x10042a6ec  stp  xzr,xzr,[x8]             ; object+(0xd8), 写 16-byte nil

0x10042a6f0  adrp x19,0x100b7f000
0x10042a6f4  ldr  x24,[x19,#0x958]         ; cache word = 0xe8
0x10042a70c  str  x0,[x21,x24]             ; object+(0xe8)

0x10042a710  adrp x28,0x100b7f000
0x10042a714  ldr  x24,[x28,#0x960]         ; cache word = 0xf0
0x10042a730  str  x0,[x21,x24]             ; object+(0xf0)

0x10042a734  adrp x8,0x100b7f000
0x10042a738  ldr  x24,[x8,#0x968]          ; cache word = 0xf8
0x10042a754  str  x0,[x21,x24]             ; object+(0xf8)
```

对应静态缓存原始 qword（镜像未运行时已初始化部分）为：

```text
0x100b7f950: 0x00000000000000d8
0x100b7f958: 0x00000000000000e8
0x100b7f960: 0x00000000000000f0
0x100b7f968: 0x00000000000000f8
```

这比 descriptor 周边“看起来像数字”的数据可靠：它们被实际 `ldr` 取出后作为对象地址加数、并由 `str/stp` 消费。注意：该证据只闭合 **若干真实 byte offset 与动态间接访问模式**，未证明 `0xd8/0xe8/0xf0/0xf8` 分别属于 field list 中哪一个名字。

### 3. Coordinator 初始化确有预备容器的 nil 初值写入，但尚不能把该槽命名为 `preparedFronts/Backs`

上节 `0x10042a6e4–0x10042a6ec` 的 `stp xzr,xzr,[x21+0xd8]` 是确定的 16 字节零写入。结合 field metadata 中确有 `preparedFronts`、`preparedBacks`，只能确认该 Coordinator 初始化了一个 16-byte 值/引用对为空；字段名称和是否为两个 prepared 容器之一仍未证实。禁止据此宣称“前后页预加载已闭环”。

### 4. Page curl 主控制器创建路径与尺寸下限公式

**事实。** Coordinator 构造函数 `0x10042a5fc` 后创建 UIKit 控制器对象，最终把对象返回；对象的内部逻辑对容器 CGRect 尺寸实行最小值 1 的归一化：

```asm
0x10042aee8  bl   CGRectGetWidth
0x10042aeec  fmov d11,1.0
0x10042aef0  fcmp d0,d11
0x10042aef4  fcsel d10,d11,d0,ls            ; width=max(width,1)
0x10042af08  bl   CGRectGetHeight
0x10042af0c  fcmp d0,d11
0x10042af10  fcsel d1,d11,d0,ls             ; height=max(height,1)
```

这可直接实现为：

```swift
let safeWidth = max(bounds.width, 1)
let safeHeight = max(bounds.height, 1)
```

其上下文是 `Coordinator` 初始化期间的 page-curl UIKit 配置；不把它误表述为 EPUB 文本 padding 算式。

### 5. ReaderProgressWriter 的 accessor 及 class metadata update 参数已复核

`ReaderProgressWriter` descriptor 为 `0x1009d8da8`，name 相对指针到 `0x100980a50 = "ReaderProgressWriter"`，metadata accessor 为 `0x1001bbbe8`：

```asm
0x1001bbbe8  adrp x1,0x100b73000
0x1001bbbec  add  x1,x1,#0x408              ; cache cell
0x1001bbbf0  adrp x2,0x1009d8000
0x1001bbbf4  add  x2,x2,#0xda8              ; descriptor
0x1001bbbf8  b    0x10002aad8               ; swift_getSingletonMetadata
```

class metadata completion `0x1001bbbfc`：

```asm
0x1001bbc40  add x4,x19,#0x50
0x1001bbc44  mov x0,x19
0x1001bbc48  mov w1,#0x100
0x1001bbc4c  mov w2,#3
0x1001bbc50  bl  swift_updateClassMetadata2
```

据 field descriptor `0x100aa4eb0` 的既有解析，三个实例字段为 `directory / journalLock / queue`。这是 Writer 存在真实 Swift 类元数据和三字段布局的证据；**本轮仍未找到来自 EPUB 翻页 closure 的 `bl` 到其方法或可验证 witness/vtable dispatch**，故 EPUB 进度提交链未闭合。

## 未证实

1. **field-offset name mapping 未闭合。**虽已锁定 Coordinator metadata completion、并实证对象访问偏移 `0xd8/0xe8/0xf0/0xf8`，尚未从 runtime 实例的最终 metadata dump、offset-vector 顺序解码或带名称 accessor 取得一一映射。因此不得称任何一个是 `displayedPageID`、`renderGeneration`、`transitionID`、`isInteracting`、`isTapLocked`、`preparedFronts`、`preparedBacks` 或 `displayed`。
2. **翻页提交/取消状态机未闭合。**尚未获得写入已命名 `displayedPageID` 的 `str`，也未获得 `onCommitPreparedPage` 的 invoke 对 `ReaderProgressWriter` 的直接 dispatch。不能声称翻页完成提交、取消回滚已经由二进制证明。
3. **snapshot 最终 page 属性写点未证实。**completion invoke 已证明只恢复 continuation；async frame `+0x150/+0x238/+0x240` 不能等同于 `EPUBPageController` 字段。`curlSnapshot`、`frontPreview` 与 `onSnapshotReady` 的命名写点仍未取得。
4. **ReaderSettings 默认值未证实。**`ReaderSettings` descriptor `0x1009d8e38` 的 `+0xc -> 0x1001bc218` 只是 value witness/metadata 相关函数入口；本轮展开的 `0x1001bc228` 等函数是字段值复制/销毁逻辑（例如由 metadata offset 表 `ldrsw` 后 `ldr/str`），不是无参默认 initializer。因此 fontSize、lineSpacing、firstLineIndentCharacters、pageSidePadding、pageMode 与 theme/background 的具体默认值仍不得填写。
5. **EPUBBackPageController init/loadView/transform 未证实。**未获得 `front/mirror` 的构造和 CATransform/CGAffineTransform 的具体 store；继续保持未证实。
6. **side/top/bottom padding 算式未证实。**唯一获得的是 curl 容器尺寸 `max(width,1)/max(height,1)`，不能外推为 EPUB 排版 padding。

## 证据索引

| 主题 | 地址 / 原始指令 | 结论边界 |
|---|---|---|
| Snapshot block 构造 | `0x1000c7e38–0x1000c7e50` | invoke 为 `0x10007c6b0` |
| Snapshot completion | `0x10007c6c8–0x10007c720` | `(image,error)` 原样转交 continuation；无 page 属性写入 |
| Snapshot await resume | `0x1000c7ef0–0x1000c7f5c` | error/success 写 task frame，不是 page 实例 |
| Coordinator descriptor/accessor | `0x1009dc324`；`0x10042a134–0x10042a144` | descriptor 和 singleton metadata 访问器 |
| Coordinator metadata update | `0x10042a2d4–0x10042a2e8` | Swift runtime 更新 46-field class metadata |
| 实际动态偏移访问 | `0x10042a6e0–0x10042a754` | `0xd8/0xe8/0xf0/0xf8` 是真实对象 byte offsets（未命名） |
| Curl 尺寸钳制 | `0x10042aee8–0x10042af10` | `max(width,1)`、`max(height,1)` |
| Writer accessor/update | `0x1001bbbe8–0x1001bbbf8`；`0x1001bbc40–0x1001bbc50` | Writer 类型元数据与 3-field update |
| ReaderSettings 非默认函数 | `0x1001bc228–0x1001bc380` | metadata offset 驱动的值复制，不是默认值构造 |

## 可直接实现的部分

以下只实现已闭合的机制；字段名、进度写入时机、取消/回滚策略必须由自有设计决定：

```swift
// 1. 与原二进制一致的 snapshot continuation 语义
func takeSnapshot(_ webView: WKWebView,
                  _ configuration: WKSnapshotConfiguration) async throws -> UIImage {
    try await withCheckedThrowingContinuation { c in
        webView.takeSnapshot(with: configuration) { image, error in
            if let error { c.resume(throwing: error); return }
            guard let image else { c.resume(throwing: SnapshotError.empty); return }
            c.resume(returning: image)
        }
    }
}

// 2. 已证实的 curl 布局尺寸归一化
let curlSize = CGSize(width: max(hostBounds.width, 1),
                      height: max(hostBounds.height, 1))

// 3. 预备状态初始为空（自有命名；不可宣称与原字段名一一对应）
var preparedPair: (AnyObject?, AnyObject?) = (nil, nil)
```

### 下一步建议

1. 在可运行环境 attach 后调用 `Coordinator` metadata accessor，dump 返回 metadata 的 `+0x50` 后 field-offset vector，并用 field descriptor 的严格顺序对齐；随后只对已映射偏移做全二进制 `ldr/str/ldp/stp` 反搜。
2. 从 `0x1000c7ec4` success continuation 后续（`0x1000c7f30` 分支继续的 async state）追到 task frame 中 image 被消费的位置，找以 `EPUBPageController` receiver 为基址的最终 setter/store。
3. 以 `PageCurlReaderView` 的 `onCommitPreparedPage` field descriptor entry 为起点，反查 closure 分配、invoke 地址和 `ReaderProgressWriter` dispatch；仅在同一函数内取得明确 writer call 或已命名 displayed ID store 后关闭状态机。
4. 找 `ReaderSettings` 的实际无参构造调用点（应出现 Double/Bool/enum immediate 和返回 slot 写），不要再将 value witness copy/destroy 函数当 initializer。
