# 静页阅读 txt-reader 1.2.10：TXT 分页补证（第 3 轮）

**口径**：素材为 arm64 可执行文件、`full.asm`、`cstring_addr.txt`、`fieldmd.txt`。地址均为 vaddr（image base `0x100000000`）。结论仅限可由相对指针、原始字节、指令和寄存器数据流复核者；字段名不替代实现证据。

## 1. 三签名：类型归属与数据类型已闭合；构成及重切/重绘分支未证实

### 已证实
- `__swift5_types` entry `0x100ac562c` 的 relative pointer 指向 class descriptor `0x1009db504`，类型名为 `Coordinator`；完整嵌套类型名来自 `0x1009bf0b0 _TtCV10txt_readerP33_ED8A40D0EE66C74C0CD293F5FB0B937B18TextReaderPageView11Coordinator`。descriptor `+16` 的 relative pointer 恰指向 field descriptor `0x100aa8430`，因此三签名确属 `TextReaderPageView.Coordinator`。
- 四字段依序 `layoutSignature,attributedSignature,attributedText,colorSignature`；type refs 解为 `String,String,NSAttributedString,String?`（`SS,SS,So18NSAttributedStringC,SSSg`）。
- class descriptor `0x1009db504` 的 method-descriptor 区前两项实现分别为 `0x1003a1c4c`、`0x1003a31e0`。`0x1003a1c6c` 实际执行 `bl 0x1003a5904` 后 `objc_allocWithZone`，保存/更新页面 controller 与状态；这是 Coordinator 相关实现，但没有读取三签名字段名的指令证据。

### 未证实
尚未从静态 descriptor 的 field-offset-vector word 解出此纯 Swift class 的运行期 ivar byte offsets；所以无法可靠给三签名逐项指定 load/store 地址，更不能声称 layout 变→重切、attributed 变→重建 attributed text、color 变→只重绘。字符串构成（字号、行距、字距、边距、颜色及格式串）、比较指令及后续动作均为**未证实**。检索范围：`__swift5_types` 全段、目标 class/field descriptors、`0x10039f000..0x1003e0000` 的 `ldrsw` field access 与 Coordinator helper/callers。已识别出的 `0x1003a1618..1650` 是四 word 值相等 helper，但没有目标 ivar offset 数据流，不能硬命名为签名比较。

## 2. 页范围缓存：类型与持久模型已闭合；key/LRU/磁盘/generation 未证实
- types entry `0x100ac5458` → class descriptor `0x1009d9910` → field descriptor `0x100aa6404`；五字段 `lock,diskLock,cache,keys,generations`。
- 持久页范围字段 `bookId,pageIndex,startOffset,length,styleSignature,layoutStartOffset,layoutEndOffset` 仍成立；cstring `0x1009bab60` 为 `BookStore.CachedPageRanges`，`0x1009bad70` 为 `txt_reader.CachedPageRanges`。
- 直接调用到 `0x100230ab8` 仅有 `0x100230aa0`，其前一 thunk 以 `0x100230a90..a9c` 从 x22 工作区取 x0..x3，w4=1。该区域另有 `0x10023176c..7b0` 和 `0x1002317f8..834` 的 generation/值比较形态，但未建立字段偏移归属，不能把它们命名为 `generations` 的失效算法。
- **未证实**：key 是否拼 `bookId+styleSignature`、keys 的集合/顺序、容量与淘汰常量、磁盘路径/格式、`generations` 精确比较。检索范围：缓存 field/type descriptors、`0x100230ab8..0x10023184c` 全函数、全部 cstring 中 `CachedPageRanges/.json/Application Support/Caches`、全量汇编。不能把其他书籍缓存的 JSON 名称移植为本类实现。

## 3. `.pageCurl`：UIPageViewController 初始化已闭合；三处均不是常量 1，TXT 路径未证实
- classref slot `0x100b66100` 原 qword `0x8010000000000c6a` 是 chained bind，ordinal `0xc6a` 对应 import `UIPageViewController`。三处 `0x10041c598/59c`、`0x1000d7f74/78`、`0x1000eec50/54` 均先 `ldr x0,[x8,#0x100]`，再分别 `0x10041c5a0/0x1000d7f7c/0x1000eec58 bl 0x10097691c`；stub 为 `objc_allocWithZone`。故 receiver class 明确是 UIKit `UIPageViewController`，不是 `EPUBPagingController` 类对象。
- init selector slot `0x100b64d08` 原 qword `0x10000000ab6d8d` → `0x100ab6d8d initWithTransitionStyle:navigationOrientation:options:`。三处机器实参：
  - `0x10041c5f8..610`: x0=x21、x1=该 sel、x2=x20、x3=0、x4=x23；x20 来自 `0x10041c4d0/4dc` 的 `ldrsb` 后查表，不是常量 1。
  - `0x1000d7f80..94`: x2=x23、x3=0、x4=x21；x23 为上游值。
  - `0x1000eec5c..70`: x2=x22、x3=0、x4=x19；x22 为上游值。
- 因而不能再写「w2=1 疑似 pageCurl」。已核对的三个 init 均无直接常量 1；`0x10041c4a4` 属 EPUB representable 路径（`0x10041c4e8/ec` 取 `EPUBPagingController` 文本）。卷曲 TXT Coordinator 声明的 `pageController` 确为 `UIPageViewController?`，但是否用 `.pageCurl` 承载 TXT 仍为**未证实**，本轮未在该 Coordinator 中定位到上述 init selector。

## 4. 卷曲状态机：prepared 容器类型已闭合；状态置位/跨章未证实
- 46-field descriptor `0x100aaa120` 属 `0x1009dc324` 的 Coordinator；metadata accessor `0x10042a134..144` 明确 `adrp/add x1,0x100b7f8c8; adrp/add x2,0x1009dc324; b 0x10002aad8`。
- `preparedFronts` 与 `preparedBacks` type refs 均指向 `0x100a8aeba`，原始 mangled `SDySS 02 80 d3 08 00 34page_So16UIViewControllerC10controllertG`，即 **`[String:(page:UIViewController,controller:UIViewController)]`**，不是数组。
- 其它精确类型：`queuedTapDirections` → `0x100a8aeb0` `[Int]`；`pendingColdTurn` 为 `(origin:String,direction:Int,isSwipe:Bool)?`；`pendingGestureTarget/unclaimedPanOrigin` 为 `(page:String,style:String)?`；`bookmarkPanOrigin` 为 `(page:String,style:String,transaction:Int)?`；`suspendedPagingGestures:[UIGestureRecognizer]`、`subordinatedGestureIDs:Set<UInt64>`。
- **未证实**：`isTapLocked/isInteracting` set/clear 地址、`frontPreparationScheduled/pendingColdTurn` 状态转移、字典填充点、上一/下一章及 `chapterStartOffset` 消费。检索范围：descriptor/type refs、`0x10042a148` 起的 Coordinator 区域、全量 `strb/ldrb` 与章节 descriptor。没有可信 offset→访问指令映射，未把任意 `strb` 归给上述 Bool。

## 5. 边距/首行：设置读取与 path 实参已部分闭合；最终 inset 未证实
- `task+0x58` 在 `0x100245518 str x0,[x19,#0x58]` 保存 path；x0 来自 `0x100245514 bl 0x100976424`（CGPathCreateWithRect stub）。此前 `0x100245500/504 fmov d0/d1,xzr`、`0x100245508 fmov d2,d9`、`0x10024550c fmov d3,d8`。即 path rect=`(0,0,d9,d8)`，此调用点**没有 inset**；宽高为上游寄存器，不能报固定常量。
- `reader.firstLineIndentCharacters` 在 `0x1001cd14c..15c` 经 `0x1009b9b10` bridge 为 NSString；同函数 `0x1001cd268..290` 处理 `firstLineIndentCharacters` (`0x1009b9b40`)。这是设置读取链，不等于已证明其被写入 layoutSignature。
- 同函数实际读取 `paragraphSpacing`：`0x1001cd0a4..c8`（`0x1009b9ad0`）；`characterSpacing`：`0x1001cd0d8..f8`（`0x1009b9af0`）。段距缺省/夹取证据：`0x1001cd074..090`，下限 2、上限 20、缺省 10；字距 helper 实参 `0x1001cd0e4/e8` 为 0、4。
- `canvasSize/baseOffset/textFrame` 仍只有 descriptor 级存在证据；`0x100245ddc` 的 path 尺寸生产者、首行段落样式写入点、具体 reader.margin 常量或 key 到分页参数的链路均**未证实**。绘制侧仍只能确认 `0x1003d5cc8..d8` 从 bounds 建全幅 path。

## 6. 页码→进度：两个开关的读取已闭合；页对象读取及百分比未证实
- `reader.showReadingStatusBar`：`0x1001cd62c..63c` 形成 cstring `0x1009b9b80`；`0x1001cd648..650` 发送 `[x25,#0xf98]` 中 selector；经 `0x1001cd658..6b8` 解 Any/Bool cast，成功路径 `0x1001cd6c0 ldrb w8,[sp,#0x70]`，缺省 `0x1001cd6e0 mov w8,#1`。
- `reader.showReadingProgress`：`0x1001cd770..780` 形成 `0x1009b9bc0`；`0x1001cd78c..794` 发同一 selector；`0x1001cd7fc` 继续 Bool cast。它们是设置模型读取/解码点。
- `PageCurlPageController` 的 `pageID:absoluteStartOffset:pageView` 类型精确为 `String:Int:UIView`。其字段读取、pageIndex→offset 查询、阅读进度文本/百分比公式仍**未证实**；检索过字段/类型串、`absoluteStartOffset/pageID` 与 `ReaderProgressWriter/ReaderNativeProgressSlider` 相关 cstring，但未建立 field offset 到指令的可靠归属。

## 方法与边界说明
- 本轮确证 `fieldOffsetVectorOffset` 是 word 数；但纯 Swift class descriptor 相邻排布紧密，若只把静态邻接 words 当业务偏移会越界读到 method descriptors。报告不发布这种伪偏移表。下一步应解 class metadata initializer/accessor 产生的完整运行期 metadata，再对 `ldrsw [metadata,#offset]` 建 field→xref。
- 三签名的「谁重切/谁只重绘」、缓存 CRUD/淘汰、卷曲 Bool 状态机及页码→进度仍是缺口；没有拿弱相关 helper 或字符串存在性补造结论。


## 7. 对既有“Coordinator 方法实现”说法的纠正：`0x1003a1c4c` / `0x1003a31e0` 不是其主体

### 已复核并纠正
第 3 轮原文把 class descriptor `0x1009db504` method-descriptor 的实现写作 `0x1003a1c4c`、`0x1003a31e0`，并将后续 `0x1003a1c6c`、`0x1003a3200` 的主体连同前者描述为 Coordinator 相关实现；这个表述不严谨，现予以收紧：

- `0x1003a1c4c..68` 的指令是独立短 thunk：`adrp/add x0,0x100b68bd0; bl 0x10097697c; mov x1,#0; ret`。`0x1003a1c6c` 才是紧随其后的另一函数入口（新序言 `sub sp,sp,#0x1a0`）。因此不能把 `0x1003a1c6c` 的 `objc_allocWithZone` 等动作归因于 `0x1003a1c4c`。
- 同样，`0x1003a31e0..1fc` 是短 thunk（`adrp/add x0,0x100b68d48; bl 0x10097697c; mov x1,#0; ret`）；`0x1003a3200` 以新序言起始，是另一函数。
- 所以，这两个 thunk 至多是对应 Swift method descriptor 的 metadata/accessor entry；**不能作为三签名读写、比较、失效分支的证据**。原第 3 轮“`0x1003a1c6c` 实际执行 … 是 Coordinator 相关实现”的那句撤回。

## 8. 三签名与重切/重绘：本轮无可归属的新访问点（仍未证实）

- 已复核 `0x1003a1d14..d98`：它把 `[x21,#0x130]`、`[x21,#0x140]` 的 pair 写往由全局 metadata 槽 `0x100b7c6c8/6d0` 给出的 `x20+offset`，每次伴随对象 retain/release 调用；但该 `x20` 由 `objc_allocWithZone` 后产生，且没有已证实的“此对象就是 `TextReaderPageView.Coordinator`”链，不能借相邻代码给四 signature 命名。
- 已复核 `0x1003a1e30..e54`：两次 Objective-C setter send 的实参是 `w2=0`；没有 signature 字符串比较或 `CTFramesetterCreateFrame` 调用。
- 因而三个签名的写入/读取点、签名拼接格式、相等/不等分支、以及“重切 vs 只重绘”仍均为**未证实**。检索范围扩展至 `0x1003a1c4c..1f30`、`0x1003a31e0..32b8`；未发现能把对象基址和 `0x100aa8430` 的四字段相连的指令链。

## 9. `reader.showReadingStatusBar` / `reader.showReadingProgress`：读取的精确共同模式（补强）

这是同一设置解码函数内的两个独立 Bool 读取，且各自有缺省值 `true`，不是仅有字符串存在：

- status key 的短字符串引用在 `0x1001cd62c..63c` 形成，随后 `0x1001cd644 ldr x1,[x25,#0xf98]`、`0x1001cd648 mov x0,x28`、`0x1001cd64c mov x2,x21`、`0x1001cd650 bl 0x100976964` 发送 getter；`0x1001cd6bc tbz w0,#0,0x1001cd6e0` 判 cast 成功，成功取 `0x1001cd6c0 ldrb w8,[sp,#0x70]`，失败/缺值 `0x1001cd6e0 mov w8,#1`，并在 `0x1001cd6e4 str w8,[sp,#0x38]` 保存。
- progress key 的短字符串引用在 `0x1001cd770..780` 形成；getter 发送是 `0x1001cd788..794`；成功值读取 `0x1001cd804 ldrb w8,[sp,#0x70]`，失败/缺值 `0x1001cd824 mov w8,#1`，在 `0x1001cd828 str w8,[sp,#0x34]` 保存。
- 上述寄存器与分支只证明设置容器的取值、Any→Bool 转换以及默认 true；保存栈槽后如何流到状态栏/进度 UI、是否参与分页或三签名，仍为**未证实**。检索范围：`0x1001cd62c..828`；未从该块看到 `PageCurlPageController.absoluteStartOffset/pageID` load 或百分比计算。

## 10. 卷曲 Coordinator：一段可复核的尺寸变更门控，但与 `isInteracting/isTapLocked` 不可混同

函数 `0x10042a148` 内存在尺寸状态门控：

- `0x10042a868 ldr x8,[x24,#0x948]; 0x10042a86c ldrb w8,[x21,x8]; 0x10042a870 cmp w8,#1; 0x10042a874 b.ne 0x10042a94c`，随后要求 `d10>0` 和 `d11>0`（`0x10042a878..884`）。
- `0x10042a888 ldr x8,[x25,#0x950]; 0x10042a88c add x8,x21,x8` 取该对象某个两 Double 字段；`0x10042a890..8a4` 比较旧值与 d10/d11；不同时 `0x10042a8a8 stp d10,d11,[x8]` 写回。
- 此后 `0x10042a8b0..920` 拷贝一大块状态到栈，再以 `d10/d11` 调 `0x1001dd554`（`0x10042a920..92c`）。

**边界**：metadata 槽 `0x100b7f948/950` 在本轮没有映射回 `0x100aaa120` 的具体 field ordinal；故不能称前一个 Bool 是 `isInteracting` 或 `isTapLocked`，也不能称这对 Double 就是 `canvasSize`。它只证明某 Coordinator-like 对象具有“启用标志 + 正尺寸 + 变化才重建”的控制流；同样不是 prepared 字典填充、pendingColdTurn、跨章、或 TXT 分页的证据。

## 最终未闭合项与检索边界

1. **三签名**：未证实写/读/字符串格式/比较后动作。已扫 class/field descriptor、`0x10039f000..0x1003e0000` 的候选区域及上列函数；下一步必须从运行期 metadata 初始化结果恢复 `fieldOffsetVector` 的实际 offset，再做 `[object+offset]` xref。
2. **缓存**：key（含不含 styleSignature）、keys 容器、容量/LRU、磁盘路径/格式、generations 比较均未证实；已扫 type/field descriptor、`0x100230ab8..10023184c` 与 cstring 中 CachedPageRanges/缓存路径候选，未获得字段访问归属。
3. **TXT `.pageCurl`**：只证实 app 中有 UIPageViewController alloc/init 且三处 style 来自寄存器/查表而非立即数 1；未证实 TXT Coordinator 使用任何一处，因而未证实 TXT 使用 `.pageCurl`。
4. **卷曲状态机/跨章**：prepared 字典的精确类型已证实；`isTapLocked/isInteracting` 写清、字典填充、pendingColdTurn 转移、chapterStartOffset 消费及前后章路径均未证实。
5. **边距/首行与进度**：path 在 `0x100245500..518` 是 `(0,0,width,height)` 无 inset；设置读取、status/progress 默认 true 已证实；但 `canvasSize/baseOffset/textFrame` 的 field 访问、实际 inset/首行样式来源、pageID/absoluteStartOffset 的读取及页码→百分比公式仍未证实。
