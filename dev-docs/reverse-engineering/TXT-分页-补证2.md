# 静页阅读 txt-reader 1.2.10：TXT 分页补证（第 2 轮）

**口径**：仅记录本轮从 `/tmp/txtr/Payload/txt-reader.app/txt-reader` 的 arm64 指令、Mach-O chained-fixups 原始字节及既有 `fieldmd` 可直接复核的事实。所有地址为 vaddr（`0x100000000 + fileoff`）。

## 先行结论

1. **ObjC selector xref 已破解且可复核**：`LC_DYLD_CHAINED_FIXUPS` 将选择器槽修复到 `__objc_methname`；已确认 `setDataSource:`、`setDoubleSided:`、`setViewControllers:direction:animated:completion:` 的实际 `objc_msgSend`。但本轮识别到的完整调用序列属于字符串明确为 `EPUBPagingController` 的 SwiftUI representable 路径，**不能移植为 TXT/`PageCurlPageController` 的证据**。
2. **UIPageViewController 的 page-curl 初始化仍未闭合到 TXT**。目标 init selector 已恢复到槽 `0x100b64d08`，但本轮找到的几个发送点 receiver 的 classref 未可靠解为 `UIPageViewController`；不得以 `w2=1` 声称 TXT 使用 `.pageCurl`。
3. 三签名构成/比较，页范围 cache 的 key/LRU/磁盘/generation，Swift field-offset vector 到实际 ivar offset，TXT 卷曲状态机、进度 relay、边距设置来源：**未证实**。本轮将检索范围与已经验证的突破方法落到下文，避免从字段名推实现。

---

## A. Chained fixups：选择器指针已实解

### A.1 解析事实

- Mach-O `LC_DYLD_CHAINED_FIXUPS` 位于 load-command 文件偏移 `0xef8`；命令数据为 `dataoff=0x00bb0000`、`datasize=0x25f18`（Python `struct.unpack_from('<IIII', ...)` 输出）。
- fixups header 的 `starts_offset=0x20`；segment starts 表中 `__DATA_CONST` 的 starts-in-segment 记录位于 `0x00bb0038`，指针格式值为 `6`。在本二进制的 rebase 节点，原始 64-bit word 的低 36 bit 加 image base 是目标 vaddr（本段目标均在 image 内）。
- 例：selector 槽 `0x100b64d08` 原字节（little endian 64-bit）为 `0x10000000ab6d8d`，解为 `0x100ab6d8d`；该地址的 NUL 终止文本是 `initWithTransitionStyle:navigationOrientation:options:`。这不是 r2 对未应用 reloc 的猜测，而是 chained rebase 原字节的解码。

### A.2 已恢复 selector slot 表

| slot（__objc_selrefs） | 原始 qword | 解出的 methname | methname vaddr |
|---|---:|---|---:|
| `0x100b64d08` | `0x10000000ab6d8d` | `initWithTransitionStyle:navigationOrientation:options:` | `0x100ab6d8d` |
| `0x100b64be0` | `0x10000000ab8929` | `setDataSource:` | `0x100ab8929` |
| `0x100b64ce0` | `0x10000000ab58ed` | `setDoubleSided:` | `0x100ab58ed` |
| `0x100b64be8` | `0x10000000ab900e` | `setViewControllers:direction:animated:completion:` | `0x100ab900e` |

### A.3 已证实的实际发送（但属 EPUB 命名路径）

函数 `0x10041c4a4` 的附近常量明确取 `str.EPUBPagingController`：`0x10041c4e8 adrp x1,str.EPUBPagingController`、`0x10041c4ec add x1,x1,0x450`。因此以下证据只可证明该 **EPUBPagingController 路径** 使用了 UIKit pager selectors，不能证明 TXT。

- `setDataSource:`：`0x10041c7f4 adrp x8,0x100b64000; 0x10041c7f8 ldr x1,[x8,0xbe0]` 装入 selector slot `0x100b64be0`；`0x10041c7fc mov x0,x23`（receiver）、`0x10041c800 mov x2,x20`（argument）、`0x10041c804 bl objc_msgSend`。故 x0/x2 的传递链明确。
- `setViewControllers:direction:animated:completion:`：`0x10041c8ec adrp x8,0x100b64000; 0x10041c8f0 ldr x1,[x8,0xbe8]` 装入 slot `0x100b64be8`；`0x10041c8f4 mov x0,x23`、`0x10041c8f8 mov x2,x20`、`0x10041c8fc mov x3,0`、`0x10041c900 mov w4,0`、`0x10041c904 mov x5,0`、`0x10041c908 bl objc_msgSend`。即该一次调用机器码实参为 `direction=0, animated=0, completion=NULL`；数组参数在 x2。**direction=0 的枚举语义本轮未引用 UIKit SDK 定义，故不写前/后翻。**
- `setDoubleSided:`：`0x10041c928 adrp x8,0x100b64000; 0x10041c92c ldr x1,[x8,0xce0]` 装入 slot `0x100b64ce0`；`0x10041c930 mov x0,x23; 0x10041c934 mov w2,1; 0x10041c938 bl objc_msgSend`。故这里确实传 boolean `1`。

### A.4 init selector：已找到发送但未确认 receiver class

- `0x10041c5f8 adrp x8,0x100b64000; 0x10041c5fc ldr x1,[x8,0xd08]` 装入 slot `0x100b64d08`，随后 `0x10041c600 mov x0,x21; 0x10041c604 mov x2,x20; 0x10041c608 mov x3,0; 0x10041c60c mov x4,x23; 0x10041c610 bl objc_msgSend`。
- 同型调用还见 `0x1000d7f80..794` 及 `0x1000eec5c..70`；后者的机器码为 `x2=x22, x3=0, x4=x19`。
- 以上调用符合 selector ABI 的参数寄存器位置，但本轮没有将 `x21`/`x0` 的 alloc classref 链可靠解到 `UIPageViewController`。并且 `0x10041c4e8` 的附近类型文本为 `EPUBPagingController`。结论只能是：**该 selector 被真正发送，目标调用路径并非已证实的 TXT 路径；transitionStyle 值未证实。**

---

## B. 分页函数入口与两处 caller：补强的寄存器证据

### B.1 `0x100245ddc` 的参数保存

函数序言：

```asm
0x100245dfc  stp x2,x4,[x29,-0xb0]
0x100245e00  mov x19,x3
0x100245e04  stur x1,[x29,-0xb8]
0x100245e08  mov x22,x0
```

这证实该函数至少接收 x0..x4，且 x0/x1/x2/x4 立即落栈、x3 保存到 x19。它不能单独命名为 `TextPaginator` 方法。

### B.2 caller `0x1002236a0`

```asm
0x100223690 mov x1,x22
0x100223694 mov x2,x23
0x100223698 mov x3,x20
0x10022369c mov w4,0x40
0x1002236a0 bl 0x100245ddc
```

调用前 x0 来自 `0x10022368c ldur x0,[x29,-0x90]`。`x1/x2` 由此前 Foundation range 返回值 `x22/x23` 带来；`x3=x20`，而 `x20` 在 `0x100223678 ldur x20,[x29,-0x88]` 取出。故可复核的调用实参是 `(x0=stack[-0x90], x1=x22, x2=x23, x3=stack[-0x88], w4=0x40)`。**这些值的业务命名（path / attributed / offset / range）未证实。**

### B.3 caller `0x10035e508`

```asm
0x10035e4e4 mov x0,x28
0x10035e4e8 mov x1,x23
0x10035e4ec mov x3,x23
0x10035e4f0 bl Foundation._bridgeToObjectiveC
0x10035e4f4 mov x20,x0
0x10035e4f8 mov x1,x24
0x10035e4fc mov x2,x19
0x10035e500 mov x3,x23
0x10035e504 mov w4,0x40
0x10035e508 bl 0x100245ddc
```

其中 `x0` 在 bridge 后为 `x28` 对应的 Objective-C bridge 对象；调用传入 `(x0=bridge(x28),x1=x24,x2=x19,x3=x23,w4=0x40)`。`x24/x19` 是 `0x10035e4b8 bl _NSRange...` 的返回 x0/x1，故本 caller 的 x1/x2 是该 range helper 的返回对。**函数总体业务语义（章节加载或字号重排）未证实。**

### B.4 仍已证实的分页内部资料流

既有报告结论不变：`0x100245518 str x0,[x19,0x58]` 保存由 `CGPathCreateWithRect` 得到的 path；`0x1002455f8 ldr x0,[x19,0x98]` 后 `0x100245608 bl CTFramesetterCreateWithAttributedString`；`0x100245614 mov x1,x25; 0x100245618 mov x2,0; 0x10024561c ldr x3,[x19,0x58]; 0x100245624 bl CTFramesetterCreateFrame`。cursor 被 `0x100245524 mov x25,0` 初始化。

`TextPaginator` 的 descriptor/vtable 未解析成功，故 `0x100245ddc` **归属未证实**；检索范围为 `__swift5_types`、类型串 `0x1009bac20` 与 `0x100245ddc` 两条直接 `bl`。

---

## C. 三签名与重切/重绘：未证实

### 已知硬证据

`fieldmd` descriptor `0x100aa8430` 的四个 field names 是 `layoutSignature, attributedSignature, attributedText, colorSignature`。这是声明级证据，不是 offset 或调用图证据。

### 未证实项与检索范围

以下全部未证实：各 signature 的生成字段（字号、行距、字距、缩进、边距、canvas 尺寸、文本色、背景色）、比较分支、比较后是重分页还是仅重绘、任何写入点。

本轮检索/解析范围：`0x100aa8430` descriptor、全文汇编对分页函数与 draw 函数的复核、Macho chained-fixup 对 ObjC selectors 的解析。尚未获得该 Swift 类型的 class metadata 中 field-offset vector 地址及数值，所以不能将任意 `ldr/str [xN,#imm]` 归属于这四字段。

**下一步可执行方法**：解析 `__swift5_types` 中 relative/indirectable context descriptor；以 descriptor 指针等于 `0x100aa8430` 的 class context 为锚，读取 class descriptor 的 `fieldOffsetVectorOffset` 与 `numFields`，运行时 metadata 的 offset vector 再映射至每个 field。只有取得该表后，才可对具体 offset 的 load/store 作 xref。

---

## D. ReaderPageRangeMemoryCache / ReaderPaginationJobs：未证实实现层

### 已证实

- 类型名：`0x1009bac40 _TtC10txt_reader26ReaderPageRangeMemoryCache`；值类型名 `0x1009bac90 ...MemoryCache.Value`；jobs actor 类型名 `0x1009bacf0 _TtC10txt_reader20ReaderPaginationJobs`。
- field descriptor `0x100aa6404` 的 header bytes 中 record-size=`0x0c`、field-count=`5`，字段名为 `lock,diskLock,cache,keys,generations`。
- 页范围持久记录 descriptor `0x100aa5190` 含 `bookId,pageIndex,startOffset,length,styleSignature,layoutStartOffset,layoutEndOffset`。

### 未证实

cache key 是否拼入 styleSignature，keys 容器类型、内存容量、LRU/淘汰、磁盘实体/文件名/JSON/CoreData、generations 的比较及失效路径、ReaderPaginationJobs.jobs 的容器/并发责任均未证实。

检索范围：上述 3 个 descriptor、类型 strings、full.asm。缺口仍是 class metadata field-offset vector → 实体偏移 → `ldr/str` xref；仅凭字段名不推断算法。

---

## E. 卷曲状态机、跨章、页码进度：未证实

### 已证实声明级字段

- `0x100aaa120` 的 46-field descriptor 有 `isInteracting,isTapLocked,preparedFronts,preparedBacks,frontPreparationScheduled,pendingColdTurn,...,nativeTransitionActive`。
- `0x100aaa358` 的页对象字段是 `pageID,absoluteStartOffset,pageView`。
- 章节 descriptor `0x100aa5114` / `0x100aa57cc` 含 `chapterStartOffset`。
- `reader.showReadingStatusBar` 与 `reader.showReadingProgress` 字符串确存在于 `__cstring`：分别 `0x1009b9b80` 与 `0x1009b9bc0`。

### 未证实

尚未将上述任何字段映射为具体 ivar offset，故无法诚实声称：`isTapLocked/isInteracting` 的置位/清除点；prepared front/back 的实际容器、生产/消费；`frontPreparationScheduled/pendingColdTurn/transitionID/nativeGeneration` 转移；上一/下一章及 `chapterStartOffset` 消费；`absoluteStartOffset/pageID` 读取；UI 进度文字/百分比来源；两个 reader.* key 的读取点。`PagePositionRelay` 类型串本轮仍未找到。

检索范围：`fieldmd` 中上述 descriptors，cstring 中上述 keys，full.asm 直接文本地址检索，以及本轮 selector fixup 扫描。Swift 属性名不会在机器码中成为直接地址引用，故下一步仍必须先取得 field offsets。

---

## F. textFrame/canvasSize/baseOffset、首行与边距：未证实来源

`0x100aa8348` descriptor 的 18 fields 确含 `textFrame,canvasSize,baseOffset`。已知 draw 路径 `0x1003d5cc8..d0` 取 view bounds，再 `0x1003d5cd4 mov x0,0; 0x1003d5cd8 bl CGPathCreateWithRect`；这只证明该 draw 调用用 bounds 建 path，不证明 canvasSize/baseOffset 的生产来源。

`reader.firstLineIndentCharacters`（`0x1009b9b10`）、`paragraphSpacing`（`0x1009b9ad0`）、`characterSpacing`（`0x1009b9af0`）均只完成字符串存在性确认。首行、上下/左右边距是否读这些 key或使用固定常量，**未证实**；本轮未取得 `0x100aa8348` 的 field-offset vector及 xref，故不存在可报告的常量值。

---

## 待验证与下一步（按闭合优先级）

1. 写一个完整 Swift metadata parser：`__swift5_types`→type context→field descriptor pointer→class descriptor 的 field-offset-vector relative offset；至少覆盖 `0x100aa8430/6404/aaa120/aa8348`。
2. 由每类的实际 object offsets 扫 `full.asm` 的 `ldr/str/ldrb/strb`，先闭合 signature 的写/比较分支和卷曲 boolean 的置位清除。
3. 对 fixup parser 扩展 bind ordinal table，解 classref；这样可把 init selector 的 receiver 精确判为 UIPageViewController 或排除。随后只在 TXT type/call chain 内报告 transitionStyle。
4. 对 `0x1002236a0`、`0x10035e508` 各自函数反向恢复 Swift 调用上下文；在签名、章节模型与分页参数汇合处判定其业务入口，不能按地址臆测“章节加载/字号变化”。
