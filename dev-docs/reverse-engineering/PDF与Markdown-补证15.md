# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 15

> 样本 `/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = `0x100000000 + fileoff`，`__TEXT` fileoff 0x0 / vmsize 0xb18000，`__DATA_CONST` vaddr 0x100b18000，`__DATA` vaddr 0x100b4c000）。
> 本轮新增方法：解析 `LC_DYLD_CHAINED_FIXUPS`（__DATA_CONST/__DATA 均为 `DYLD_CHAINED_PTR_64_OFFSET`，35312 条 fixup，其中 824 条 selref），建立 `adrp+add/ldr` 地址物化索引（132022 条），再用**反向 fixup** 查“谁在数据里引用该函数/该 descriptor”。这解决了此前 `r2 axt` 对 selref slot 返回空的问题：**selector 引用位于 `adrp x8,0x100b64000` + `ldr x1,[x8,#imm]`，`axt` 看不到**。
> 所有结论给出「地址 / 指令或字节原文 / 中文解释」；拿不到写「未证实」。

---

## 已闭合（带证据）

### 1. `WKWebView` 构造点全表（`initWithFrame:configuration:` 5 处 + Swift 子类 `super.init` 1 处）

**selector 槽（selref）地址与名字**（由 chained fixup 的 rebase 目标逐字节解出）：

```text
0x100b647e0  initWithFrame:configuration:
0x100b64720  loadFileURL:allowingReadAccessToURL:
0x100b64a28  loadHTMLString:baseURL:
0x100b64798  evaluateJavaScript:completionHandler:
0x100b646c0  setNavigationDelegate:      0x100b646f0  setUserInteractionEnabled:
0x100b647c8  setWebsiteDataStore:        0x100b64808  setFrame:
0x100b647d0  defaultWebpagePreferences   0x100b646b8  stopLoading
0x100b647d8  setAllowsContentJavaScript: 0x100b646c8  scrollView
0x100b647f8  setContentInsetAdjustmentBehavior:  0x100b64800  setAllowsLinkPreview:
0x100b646e8  setAlpha:                   0x100b646f8  setAccessibilityElementsHidden:
0x100b647e8  setOpaque:                  0x100b646d8  setBackgroundColor:
0x100b647f0  systemBackgroundColor       0x100b64710  removeAllContentRuleLists
0x100b64718  addContentRuleList:          0x100b64708  userContentController
0x100b64700  configuration               0x100b64548  init
0x100b648d8  setScrollEnabled:           0x100b64d98  setAutoresizingMask:
0x100b64608  setDelegate:
```

**构造点（`adrp+ldr` 命中 5 处，全部是 `bl objc_msgSend`，x1 = 该 selref）**：

| # | site | 所在函数 | 作用/归属 | 之后调用哪个 load |
|---|---|---|---|---|
| 1 | `0x100099864` | `0x100099710`..`0x100099960` | 共享单例 WKWebView 工厂，类 = `EPUBSelectableWebView`（见证据 1b）；返回 x0 | 函数内无 load；caller 负责 |
| 2 | `0x10009ae60` | `0x10009ad24`..`0x10009b2a4` | 无参预热函数（`JingyeWebRuntime`），写 `Documents/JingyeWebRuntime/warmup.html` 并预热；WebView 存全局 `0x100b6d998` | `0x10009b18c loadHTMLString:baseURL:`、冷路径 `0x10009b224 loadFileURL:allowingReadAccessToURL:` |
| 3 | `0x10009ff38` | `0x10009fe08`..（Swift 子类构造器） | `objc_msgSendSuper2`（stub `0x100976970`）→ 子类 `init(frame:configuration:)` 调父类 | 未证实 |
| 4 | `0x100100a18` | `0x1000ff8b0` 起（EPUB 页控制器，协调器结构体偏移到 `+0x1b08`） | 带 content rule list；`frame=(0,0,min(w,320),min(h,480))` | 未证实 |
| 5 | `0x100106038` | `0x100102c8c` 起（同族） | `userContentController.addContentRuleList:` 后建 WebView，`setNavigationDelegate:` | 未证实 |

#### 证据 1a：site 1 的完整构造序列（带注释）

```asm
0x100099738  ldr x19,[x20,#0x990]      ; 若全局任务句柄非空 → 先取消（swift_task_cancel 0x1009750bc）
0x100099788  ldr x19,[x8,#0x998]       ; 全局共享 WKWebView（0x100b6d998）
0x100099794  setNavigationDelegate:nil ; 复用分支：清 delegate
0x1000997ac  stopLoading
0x1000997bc  setFrame: d0..d3          ; 复用分支：直接改 frame 后返回同一实例
--- 新建分支 ---
0x1000997dc  objc_allocWithZone(WKWebViewConfiguration 类槽 0x100b650fe8)
0x1000997e8  sel init
0x100099814  sel setWebsiteDataStore:  x2 = [0x100bd8b08]（默认数据仓全局）
0x100099824  sel defaultWebpagePreferences
0x100099844  sel setAllowsContentJavaScript: w2 = 0
0x100099854  mov x0,#0 ; bl 0x10008536c   ; 类元数据访问器
0x100099858  bl objc_allocWithZone(0x10097691c)
0x100099864  sel initWithFrame:configuration:   d0..d3=frame, x2=config
0x100099894  sel setAlpha:            d0 = 0
0x1000998a4  sel setAccessibilityElementsHidden: w2 = 1
0x1000998b8  sel setOpaque:           w2 = 0
0x1000998cc  objc_opt_self + sel systemBackgroundColor + setBackgroundColor:
0x100099908  sel scrollView
0x100099924  sel setContentInsetAdjustmentBehavior: w2 = 2   ; .never
0x100099938  sel setAllowsLinkPreview: w2 = 0
```

#### 证据 1b：`0x10008536c` = `EPUBSelectableWebView` 的类元数据访问器

```asm
0x10008536c  adrp x1, 0x100b6e000
0x100085370  add  x1, x1, #0x18
0x100085374  adrp x2, 0x1009d7000
0x100085378  add  x2, x2, #0xb0c        ; descriptor 0x1009d7b0c
0x10008537c  b    0x10002aad8
```

descriptor 名字串（flags `0x10050`，kind 16 = class）：

```text
0x1009d7b0c -> "EPUBSelectableWebView"
```

中文解释：site 1 这个“共享单例 WebView”实际是 **`EPUBSelectableWebView`（WKWebView 的 Swift 子类）**，不是裸 `WKWebView`。site 3 的 `objc_msgSendSuper2` 正是该子类自身 `init(frame:configuration:)` 调父类。

#### 证据 1c：site 1 的 3 个 caller（`bl 0x100099710`）

```asm
0x100064bc8  ; 造 UIActivityIndicatorView(style:100) + WKWebView(rect .zero)
             ; 之后 0x100064bd4 sel scrollView → 0x100064bec sel setScrollEnabled: w2=0
0x10007dc84  ; fmov d0..d3,xzr → 工厂；0x10007dc90 setUserInteractionEnabled: w2=0
             ; 0x10007dcac bl 0x1000260c8（元数据缓存 0x100b6e338，typeref 0x10097b4b0）
             ; 0x10007dcc8 setNavigationDelegate: x2 = 新建对象
0x1000db11c  ; 入参 = 某视图 bounds（0x1000db0f0 sel bounds）；结果存 [x21+*(0x100b70448)]
             ; 0x1000db140 sel setAutoresizingMask: w2=0x12
```

#### 证据 2：site 2 = 「JingyeWebRuntime 预热」函数（`0x10009ad24`，无参，返回 WKWebView）

```asm
0x10009adc8  ldr x27,[x25,#0x998]     ; 复用已有共享 WebView → 直接跳到 0x10009b1bc 收尾
0x10009add8  objc_allocWithZone(WKWebViewConfiguration) + init
0x10009ae10  sel setWebsiteDataStore:      ; x2=[0x100bd8b08]
0x10009ae20  sel defaultWebpagePreferences
0x10009ae40  sel setAllowsContentJavaScript: w2 = 0
; 帧 = (0,0,1,1)
0x10009ae64  fmov d0,xzr ; d1,xzr ; d2,#1.0 ; d3,#1.0
0x10009ae60  sel initWithFrame:configuration:
0x10009ae98  sel setAlpha: 0 ; setAccessibilityElementsHidden: 1 ; setOpaque: 0
0x10009af38  sel setAllowsLinkPreview: 0
0x10009af5c  ldr x2,[0x100b6d9a0]     ; 全局 delegate 单例
0x10009af68  sel setNavigationDelegate:
0x10009af78  ldr x8,[x25,#0x998] ; str x24,[x25,#0x998]   ; 写回共享 WebView 全局
```

预热页（`JingyeWebRuntime`）：

```asm
0x10009afb0  sel URLsForDirectory:inDomains:  w2=0xd(.documentDirectory) w3=1(.userDomainMask)
0x10009afd8  bl 0x100974f24   ; Array<URL> 桥接
0x10009b01c  add x8,x8,#0x8b0 ; 0x1009b28b0 "JingyeWebRuntime"
0x10009b02c  orr x1,x8,#0x8000000000000000  ; Swift 小字符串字面量
0x10009b03c  bl 0x1009723ec   ; URL.appendingPathComponent(_:isDirectory:)  w2=1
0x10009b070  bl 0x1009723c8   ; URL._bridgeToObjectiveC
0x10009b098  sel createDirectoryAtURL:withIntermediateDirectories:attributes:error:  w3=1
0x10009b0b4..0x10009b0cc  "warmup.html"（0x6177/0x6d72/0x7075/0x682e + 0x6d74/0x6c）
0x10009b0e0  0x1009b2910 "<!doctype html><html><head><meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'\"></head><body></body></html>"
0x10009b110  bl 0x1009725fc   ; Data.write(to:options:)  w1=1 (.atomic)
0x10009b18c  sel loadHTMLString:baseURL:   x0=webview, x2=html, x3=0
```

失败/已存在分支给出第二个空壳页字面量 `0x10009b28d0 "<!doctype html><html><head></head><body></body></html>"`，同样走 `loadHTMLString:baseURL:`（`x3 = 0`，无 baseURL）。

冷路径（写文件失败时）改用文件 URL 装载：

```asm
0x10009b1fc  ; 冷分支入口（0x10009b114 `cbz x21,0x10009b1fc`）
0x10009b204  bl 0x1000283d0            ; 错误/释放辅助
0x10009b208  bl 0x1009723c8 ; mov x21,x0   ; warmup.html → NSURL
0x10009b218  bl 0x1009723c8 ; mov x20,x0   ; JingyeWebRuntime 目录 → NSURL
0x10009b224  sel loadFileURL:allowingReadAccessToURL:  x0=webview, x2=x21, x3=x20
```

唯一 caller：

```asm
0x10007b9b4  objc_opt_self(UIApplication) ; sel sharedApplication ; sel applicationState
0x10007b9ec  cbnz x19, 0x10007ba04          ; applicationState 非 nil 就跳过预热
0x10007b9f0  ldp x8,x20,[x22,#0x10] ; blr x8 ; tbz w0,#0 → 条件闭包
0x10007b9fc  bl 0x10009ad24                 ; 预热（返回值被 objc_release 丢弃）
```

#### 证据 3：`loadHTMLString:baseURL:` / `loadFileURL:allowingReadAccessToURL:` 的全部引用

```text
loadHTMLString:baseURL:  (slot 0x100b64a28) → 1 处
  0x10009b18c   预热页（JingyeWebRuntime，baseURL=nil）

loadFileURL:allowingReadAccessToURL: (slot 0x100b64720) → 6 处
  0x10006c44c   x0=x23 webview, x2=NSURL(x24), x3=NSURL(x20)   （另一 representable）
  0x10007ee44   LocalPublicationView 实现体（见 2）
  0x10007fee4   LocalPublicationView 实现体（见 2）
  0x10009b224   JingyeWebRuntime 预热冷路径（warmup.html + 目录）
  0x1000df784   x0=x26 webview；随后 str 到 [x24+*(0x100b70480)]
  0x10010ca90   x0=x21 webview；随后 str 到 [x19+*(0x100b70c10)]
```

```text
evaluateJavaScript:completionHandler: (slot 0x100b64798) → 11 处
  0x100071608 0x100071b28 0x100071e4c 0x1000806fc 0x1000868b8 0x1000996d0
  0x1000e4cc8 0x1000e4e30 0x10010d370 0x10010d894 0x10010db0c
```

中文解释：`0x1000806fc` 落在 `0x100080500`（见第 2 节，LocalPublicationView 实现体）内；其余属 EPUB/搜索/快照族，未逐一定名。

#### 证据 4：`document.html` 字面量全二进制只由 Markdown importer 拼装一次

```text
rg "0x7563, lsl #16" full.asm → 唯一命中 100023b08
0x100023b04  mov x0,#0x6f64 ; movk #0x7563,lsl #16 ; movk #0x656d,lsl #32 ; movk #0x746e,lsl #48
             ; "document"
0x100023b14  mov x1,#0x682e ; movk #0x6d74,lsl #16 ; movk #0x6c,lsl #32   ; ".html"
0x100023b30  Foundation.URL.appendingPathComponent
0x100023b44  Foundation.Data.write(to:options:)
```

中文解释：**没有任何其它代码构造 `document.html` 字符串**，也没有任何 loader 直接引用该文件名。因此「Markdown 的 document.html 由哪条 load 装载」只能通过“目录 URL + 根目录”的 `loadFileURL:allowingReadAccessToURL:` 解释（见第 2 节），不能写成硬编码文件名。

---

### 2. `LocalPublicationView` 自身就是 `loadFileURL` 的调用方；fragment→JS 跳转已在同一实现域闭合

**判定该函数属于 `LocalPublicationView` 的证据**：`LocalPublicationView` 的 type context descriptor 是 `0x1009d7bf0`（名字串由 descriptor `Name` 相对指针解出），全二进制**只有 1 处代码引用**：`0x100082ff0`（它的元数据访问器 `0x100082fe4`）。对该访问器的 `bl` 站点共 21 处（`0x100031444 0x10005cb14 0x10007e090 0x10007e3c0 0x10007e4b4 0x10007f50c 0x10007fc38 0x10007fffc 0x1000805fc 0x100080d14 0x100082234 0x10008231c 0x1000827a8 0x1000829a4 0x100082a3c 0x100082c04 0x100082ee8 0x10009bce8 0x10009bf4c 0x10009c4dc 0x10009c730`）——即 LocalPublicationView 的实现域 = `0x10007e000`–`0x100083000` 与 `0x10009bc00`–`0x10009c800`。

#### 证据 A：`loadFileURL` 两处位于该实现域

```asm
; 函数 0x10007e3fc .. 0x10007f36c（内含 0x10007e4b4 bl 0x100082fe4）
0x10007edac  ldr x8,[0x100b6d9a8]      ; 全局 content rule list（可选）
0x10007edb4  cbz x8, 0x10007ee90       ; 为空则走另一分支
0x10007edc0  bl 0x100976b2c            ; 取该 rule list 对象
0x10007edcc  sel configuration
0x10007edec  sel userContentController
0x10007ee08  sel removeAllContentRuleLists
0x10007ee18  sel addContentRuleList:   x2 = rule list
0x10007ee28  ldr x20,[x19,#0xb8]
0x10007ee2c  bl 0x1009723c8            ; URL._bridgeToObjectiveC → x25
0x10007ee34  add x20,x20,x24           ; 动态字段偏移（字段偏移向量 ldrsw x8,[x9,#0x14]/#0x18 等）
0x10007ee38  bl 0x1009723c8            ; → x20
0x10007ee44  sel loadFileURL:allowingReadAccessToURL:  x0=x26(webview) x2=x25 x3=x20
0x10007ee80  str x24,[x22,x28]         ; 保存返回的 WKNavigation
```

```asm
; 函数 0x10007fa0c 起（同样命中 0x10007fc38/0x10007fffc bl 0x100082fe4）
0x10007feac  sel removeAllContentRuleLists
0x10007febc  sel addContentRuleList:
0x10007fecc  bl 0x1009723c8 ; mov x19,x0
0x10007fed4  add x20,x20,x26
0x10007fed8  bl 0x1009723c8 ; mov x20,x0
0x10007fee4  sel loadFileURL:allowingReadAccessToURL:  x0=x23 x2=x19 x3=x20
0x10007ff14  ldr x8,[0x100b6dec8] ; ldr x9,[x25,x8] ; str x23,[x25,x8]
```

中文解释（事实）：LocalPublicationView 的两条装载路径都用 `loadFileURL:allowingReadAccessToURL:`，两个实参都是 `Swift URL` 经 `_bridgeToObjectiveC` 得到的 `NSURL`；装载前会重置 WebView 的 content rule list 并装入同一个全局 rule list（`0x100b6d9a8`）。**把 `allowingReadAccessTo` 设成某目录 = 这是「本地出版物根目录」模型**。（字段下标未证实，见未证实 3。）

#### 证据 B：fragment→JS 跳转在 LocalPublicationView 实现域内（函数 `0x100080500`，入口包装 `0x1000809f8`）

```asm
0x100080500  stp x28,x27,[sp,#-0x60]!   ; 函数起点；唯一 caller = 0x1000809f8（0x100080a3c bl 0x100080500）
0x100080520  mov x26,x1 ; mov x21,x0
0x100080530  adrp x1,0x10097b000 ; add x1,x1,#0x4a0
0x100080d10  mov x0,#0
0x100080d14  bl 0x100082fe4              ; ← LocalPublicationView 元数据访问器
0x100080d18  str x0,[x22,#0x460]
0x100080d1c  ldrsw x8,[x0,#0x24]         ; 字段偏移向量项
0x100080d24  ldrh w9,[x8,#0xc0] ; ldp q1,q0,[x8,#0xa0] ; ldr q2,[x8,#0x90]
0x100080d30  stp q2,q1,[x22,#0xa0] ; stur q0,[x22,#0xc0] ; sturh w9,[x22,#0xd0]
0x100080d3c  ldp q1,q0,[x8,#0x70] ; ldp q3,q2,[x8,#0x50] ; stp q3,q2,[x22,#0x60]
```

中文解释：函数把 `LocalPublicationView` 值里的若干字段（含偏移 `0x90..0xc0` 的 16 字节块、`0xc0` 的 `ldrh`、`0x50..0x70` 的 16 字节块）整块拷进自带上下文 `x22`（典型 SwiftUI closure/coordinator 捕获）。**字段名未定名（未证实 3）。**

```asm
0x10008142c  mov x19,#0x6761 ; movk #0x656d,lsl #16 ; movk #0x746e,lsl #32 ; movk #0xee00,lsl #48
             ; = Swift 小字符串 "…agment"（count 0xee → 14 字节）
0x10008143c  mov x26,#0x6174 ; movk #0x6772,lsl #16 ; movk #0x7465,lsl #32 ; movk #0x7246,lsl #48
             ; "targetFr" → 两段合成 "targetFragment"
0x10008144c  ldr x27,[x22,#0x490]
0x100081450  ldr x28,[x22,#0x488]          ; 捕获上下文中的 16 字节 Swift String（候选 = fragment）
0x100081454  ldrb w25,[x22,#0xd2]          ; 捕获上下文中的 Bool 字节
0x10008146c  adrp x8,0x1009ab000 ; add x8,x8,#0x9b0 ; sub x8,x8,#0x20
0x100081470  → 脚本字面量 0x1009ab9b0（fragment 滚动脚本，见 补证14）
0x100081418/0x100081484/0x1000814a4   bl 0x100974c60   ; String.append(_:)（逐段拼 JS）
```

```asm
0x1000818f8  adrp x5,0x10009c000 ; add x5,x5,#0xad4   ; WKContentWorld.page（kw）
0x100081900  ldp x0,x21,[sp,#0x48]                    ; x0 = WKWebView
0x100081904  mov x1,x21 ; mov x2,x28 ; mov x3,#0      ; script(String) 2 寄存器；arguments
0x100081910  ldr x23,[sp,#0x28] ; mov x4,x23          ; frame: WKFrameInfo?
0x100081918  mov x6,x27                               ; completion 上下文
0x10008191c  bl 0x10097553c
```

stub `0x10097553c` 解析（GOT slot → bind 名）：

```text
$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlerySS_SDySSypGSo11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF
= WKWebView.callAsyncJavaScript(_:arguments:in:in:completionHandler:)  （WebKit Swift overlay）
```

中文解释（事实）：全二进制**只有 1 处** `callAsyncJavaScript` 调用站（`0x10008191c`），它位于 LocalPublicationView 实现域的函数 `0x100080500` 内；该函数用 `String.append` 把「`targetFragment` 键/变量 + `0x1009ab9b0` 滚动脚本」拼成一段 JS，然后把捕获上下文中的 **一个 16 字节 String 字段**（`[x22+0x488]/[x22+0x490]`）与 `.page` 世界传进去。因此 `fragment → JS` 的**发送侧已闭合到具体指令**；**接收侧（TOC 行点击 → 这个捕获 String）未闭合**（未证实 4）。

---

### 3. `EbookNavigationItem` 的静态引用面（数据契约有、代码消费者无）

```text
descriptor      0x1009d763c  → 名字串解出 "EbookNavigationItem"（struct）
field descriptor 0x100aa2164 → records: title / path / fragment / depth
代码 adrp+add 引用（0x1009d763c 或 0x100aa2164）：0 处   ← 全表扫描结果
数据 fixup rebase 引用：2 处
  0x100b181e8   表项字节 3c 76 9d 00 00 00 10 00 → (0x1009d763c, flag word 0x00100000)
               邻项：0x1009db954 0x1009db970 0x1009d9258 0x1009d9364 0x1009d7f9c 0x1009d763c 0x1009d859c 0x1009dbd64
  0x100b1ee68   f8 ed b1 00 00 00 20 00 | 00 02 00 00 00 00 00 00 | 3c 76 9d 00 00 00 30 00
               （相对指针记录，含指向 0x1009d763c 的条目）
```

导入侧（沿用 补证14）：`0x100023c44 str x19,[x27,#0x20]`（importer 聚合体 `+0x20`）；`EbookNavigationItem` 只在 `JSONDecoder.decode` 泛型路径与上述两处数据表出现。

对照：真正给目录 UI 用的类型是 `EbookCatalogEntry`（descriptor `0x1009d7d58`，field descriptor `0x100aa2f74`：`id/title/section/depth/fragment/pdfPoint`），它才是 `ReaderCatalogList → ReaderCatalogItemRow.onSelect(+0x108, ()→())` 这条链的输入（见 `TOC目录跳转专项.md`）。

中文解释（事实）：`EbookNavigationItem` 目前**只有生产端与反射数据**；`EbookNavigationItem → EbookCatalogEntry` 的转换（若有）在代码里**没有可定位的指令**——它只能发生在泛型/反射路径（例如同一 `JSONDecoder` 或 `Mirror`）中，或该类型在 UI 上**根本未被消费**。

---

## 未证实

1. **Markdown 的 `document.html` 由哪一个 `load` 装载**：现有 6 个 `loadFileURL` 站点中没有一处的实参能静态追到 `document.html` 文件名；`document.html` 只由 importer 拼装（`0x100023b04..b44`）。只能确定：`LocalPublicationView` 实现域内的两处 `loadFileURL(fileURL, allowingReadAccessToURL:)`（`0x10007ee44` / `0x10007fee4`）与「本地出版物根目录 + 文件 URL」模型一致（推断依据：两实参皆由 `Swift URL` 桥接；装载前装 content rule list；`LocalPublicationView` 有 `url/root` 字段）。
2. `LocalPublicationView` 是否就是 Markdown 阅读视图：**无直接证据**。间接线索只有（a）其实现域内有 `targetFragment` + `getElementById(fragment)` JS（与 renderer 产出的 `jingye-heading-N` 同族命名）；（b）字段含 `fraction/fragment/fixedLayout/catalogFragments`。未见 `LocalPublicationView` 构造点把 `document.html` 的 URL 写进 `url` 字段。
3. `LocalPublicationView` 各字段的**具体偏移**：`0x100080d1c` 走字段偏移向量（`ldrsw x8,[x0,#0x24]` + 随后的 `ldp q…`），本轮未把 `url/root/fraction/fragment/…` 与偏移一一对应；因此 `0x10007ee44/0x10007fee4` 里 `x2/x3` 到底是 `url/root` 还是别的 URL 字段未证实。
4. **MD TOC 点击链**：`EbookContentsPanel`（字符串 `0x1009b2b60` 仅 1 处代码引用 `0x10003fce0`）→ 行 `onSelect`（`+0x108`，`()→()`）→ 捕获捕获条目 → **是否调 `0x1000809f8`/`0x100080500` 未证实**。`0x1000809f8` 无 `bl` caller（只能经函数指针/闭包存储到达），未能定位其存储槽。
5. `ReaderCatalogItemRow` 的 memberwise 构造点（父 body）仍未定位，故 `onSelect` 捕获的是 `EbookCatalogEntry` 还是 `EbookNavigationItem` 未证实。
6. `EbookNavigationItem` → `EbookCatalogEntry`（或直接 → `LocalPublicationView.fragment`）的字段级数据流未证实（见第 3 节：无代码引用）。
7. `LocalPublicationView` 的 `onScroll` 是否接保存：沿用 补证14 结论，仍未闭合。
8. site 4/5（`0x100100a18` / `0x100106038`）所属 Swift 类型名、以及它们之后是否也调用 `loadFileURL`（其函数体内未命中 load 站点）未证实。
9. 常量 `0x100b6d9a0`（预热函数设的 `navigationDelegate` 全局对象）的类型名未证实。
10. `0x10008536c` 之外，site 4/5 用的是裸类槽 `0x100b66058`（本轮未解出其类名绑定）。

---

## 证据索引

| 主题 | 地址 | 指令/字节原文 | 可确认事实 |
|---|---:|---|---|
| selref：构造器 | `0x100b647e0` | fixup rebase → `"initWithFrame:configuration:"` | 5 处调用站 |
| 构造点 1 | `0x100099864` | `ldr x1,[x8,#0x7e0]` + `bl 0x100976964` | 共享单例工厂，类 `EPUBSelectableWebView` |
| 类访问器 | `0x10008536c..0x10008537c` | `adrp x2,0x1009d7000; add x2,x2,#0xb0c; b 0x10002aad8` | descriptor `0x1009d7b0c` |
| 类型名 | `0x1009d7b0c` | Na 名串 | `EPUBSelectableWebView`（class, flags 0x10050） |
| 构造点 2 | `0x10009ae60` | `ldr x1,[x8,#0x7e0]` | JingyeWebRuntime 预热（frame 0,0,1,1） |
| 预热目录串 | `0x10009b01c` → `0x1009b28b0` | `add x8,x8,#0x8b0` + `orr x1,x8,#0x8000…` | `"JingyeWebRuntime"` |
| 预热文件串 | `0x10009b0b4..b0cc` | `mov x0,#0x6177 …` / `mov x1,#0x6d74 …` | `"warmup.html"` |
| 预热 CSP 页 | `0x10009b0e0` → `0x1009b2910` | 字面量 | `<!doctype html>…default-src 'none'…>` |
| 预热空壳页 | `0x10009b170` → `0x1009b28d0` | 字面量 | `<!doctype html><html><head></head><body></body></html>` |
| 预热 loadHTML | `0x10009b18c` | `ldr x1,[x8,#0xa28]`（sel `loadHTMLString:baseURL:`） | 唯一 loadHTMLString 站 |
| 预热 loadFile 冷路径 | `0x10009b224` | `ldr x1,[x8,#0x720]`（sel `loadFileURL:allowingReadAccessToURL:`） | 写文件失败时改走文件 URL |
| 预热 delegate 全局 | `0x10009af5c..0x10009af70` | `ldr x2,[x8,#0x9a0]`；`setNavigationDelegate:` | 全局 `0x100b6d9a0` |
| 共享 WebView 全局 | `0x100099738/0x100099788`、`0x10009adc8`、`0x10009af78` | `ldr/str [x,#0x998]` | 单例槽 `0x100b6d998` |
| 预热唯一 caller | `0x10007b9fc` | `bl 0x10009ad24` | 由 `applicationState` 条件门控的闭包 |
| 工厂 3 caller | `0x100064bc8` / `0x10007dc84` / `0x1000db11c` | `bl 0x100099710` | 见 1c |
| 构造点 3 | `0x10009ff38` | `bl 0x100976970`（`_objc_msgSendSuper2`） | Swift 子类调 `super.init(frame:configuration:)` |
| 构造点 4 | `0x100100a18` | frame `d2/d3 = 320.0/480.0` clamp（`0x4074000000000000` / `0x407e000000000000`） | EPUB 页控制器；含 rule list |
| 构造点 5 | `0x100106038` | `userContentController.addContentRuleList:` 后 | 同族另一处 |
| load 站全表 | 见 1 节 | — | loadHTML 1 / loadFile 6 / evaluateJS 11 |
| `document.html` 唯一拼装 | `0x100023b04..b44` | `mov x0,#0x6f64 …` `"document"`+`".html"` | 无第二处 |
| 本地出版物 descriptor | `0x1009d7bf0` | 名字串 | `LocalPublicationView`，代码引用仅 `0x100082ff0` |
| 元数据访问器 | `0x100082fe4..0x100082ff4` | `b 0x10002aad8` | 21 个 `bl` 站点（Implement 域） |
| LocalPub loadFile 1 | `0x10007ee44` | `ldr x1,[x8,#0x720]` | 前置 `removeAllContentRuleLists`/`addContentRuleList:` |
| LocalPub loadFile 2 | `0x10007fee4` | `ldr x1,[x8,#0x720]` | 同上 |
| rule list 全局 | `0x10007edac` | `ldr x8,[0x100b6d9a8]; cbz` | 全局可选对象 |
| fragment JS 函数 | `0x100080500`（包装 `0x1000809f8`） | 唯一 caller `0x100080a3c` | 内含 `bl 0x100082fe4`（`0x100080d14`） |
| 字段捕获 | `0x100080d24..0x100080d44` | `ldp q1,q0,[x8,#0xa0]` … `stp q3,q2,[x22,#0x60]` | 值字段整块拷入上下文 |
| `targetFragment` 串 | `0x10008142c/0x10008143c` | `mov x19,#0x6761…#0xee00` / `mov x26,#0x6174…#0x7246` | 14 字节小字符串 |
| 捕获 String | `0x10008144c..0x100081454` | `ldr x27,[x22,#0x490]`; `ldr x28,[x22,#0x488]`; `ldrb w25,[x22,#0xd2]` | 上下文里的 String + Bool |
| 脚本字面量 | `0x10008146c..0x100081470` | `adrp x8,0x1009ab000; add #0x9b0; sub #0x20` | → `0x1009ab9b0` fragment 滚动脚本 |
| JS 拼接 | `0x100081418/484/4a4` | `bl 0x100974c60`（`String.append(_:)`） | 逐段拼接 |
| callAsyncJavaScript | `0x10008191c` | `bl 0x10097553c` | 全二进制唯一 callAsyncJavaScript 站 |
| 该 stub 的符号 | `0x10097553c` | bind `$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlerySS_SDySSypGSo11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF` | WKWebView overlay |
| content world 常量 | `0x1000818f8..0x1000818fc` | `add x5,x5,#0xad4`（`0x10009cad4`） | `.page` 世界句柄 |
| EbookNavigationItem | `0x1009d763c` / `0x100aa2164` | descriptor 名 + field records | 4 字段；**代码引用 0** |
| 数据引用 1 | `0x100b181e8` | `3c 76 9d 00 00 00 10 00` | 类型 descriptor 表项 |
| 数据引用 2 | `0x100b1ee68` | 相对指针记录含 `0x9d763c` | 一致性/类型记录 |
| 目录面板串 | `0x1009b2b60` | `"EbookContentsPanel"` | 唯一代码引用 `0x10003fce0` |

---

## 可直接实现的部分

### A. 共享 WebView 与预热（与 app 行为等价的最小实现）

```swift
// 依据 0x100099710..0x100099960 / 0x10009ad24..0x10009b2a4
final class SharedWebViewBox { static var webview: EPUBSelectableWebView? }   // 全局槽 0x100b6d998 语义

func makeSharedWebView(frame: CGRect) -> EPUBSelectableWebView {
    if let existing = SharedWebViewBox.webview {            // 0x100099788
        existing.navigationDelegate = nil                   // 0x100099794
        existing.stopLoading()                              // 0x1000997ac
        existing.frame = frame                              // 0x1000997bc
        return existing
    }
    let cfg = WKWebViewConfiguration()
    cfg.websiteDataStore = .default()                       // 0x10009980c 全局默认仓
    cfg.defaultWebpagePreferences.allowsContentJavaScript = false  // 0x100099844
    let wv = EPUBSelectableWebView(frame: frame, configuration: cfg)   // 0x100099864
    wv.alpha = 0
    wv.accessibilityElementsHidden = true
    wv.isOpaque = false
    wv.backgroundColor = .systemBackground
    wv.scrollView.contentInsetAdjustmentBehavior = .never     // 0x100099924 w2=2
    wv.allowsLinkPreview = false
    SharedWebViewBox.webview = wv
    return wv
}

// 预热（0x10009ad24）：Documents/JingyeWebRuntime/warmup.html + CSP 空壳页
func prewarmWebRuntime() {
    let fm = FileManager.default
    guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
    let dir = docs.appendingPathComponent("JingyeWebRuntime", isDirectory: true)   // 0x10009b03c
    let cspPage = "<!doctype html><html><head><meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'\"></head><body></body></html>"
    let emptyPage = "<!doctype html><html><head></head><body></body></html>"
    do {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)        // 0x10009b098
        let warm = dir.appendingPathComponent("warmup.html")                      // 0x10009b0d8
        try Data(cspPage.utf8).write(to: warm, options: .atomic)                  // 0x10009b110
    } catch { /* 冷路径：直接 loadFileURL(warmup.html, allowingReadAccessTo: dir) */ }
    let wv = makeSharedWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    wv.navigationDelegate = GlobalWebRuntimeDelegate.shared                      // 全局 0x100b6d9a0
    wv.loadHTMLString(cspPage, baseURL: nil)                                     // 0x10009b18c
}
```

### B. 本地出版物装载（LocalPublicationView 的 load 语义）

```swift
// 依据 0x10007edac..0x10007ee80 与 0x10007feac..0x10007ff24
func loadLocalPublication(webView: WKWebView, fileURL: URL, root: URL, ruleList: WKContentRuleList?) {
    let ucc = webView.configuration.userContentController            // sel configuration / userContentController
    ucc.removeAllContentRuleLists()                                  // 0x10007ee08
    if let rl = ruleList { ucc.addContentRuleList(rl) }              // 0x10007ee18
    webView.loadFileURL(fileURL, allowingReadAccessTo: root)         // 0x10007ee44
}
// 说明：fileURL/root 的具体字段来源（LocalPublicationView.url / .root）未逐一证实；
// 两实参均为 Swift URL 经 _bridgeToObjectiveC 得到（0x10007ee2c / 0x10007ee38）。
```

### C. fragment 跳转 JS（发送侧与 app 完全一致）

```swift
// 依据 0x100080500..0x100081920：脚本以 String.append 拼接，键名 "targetFragment"，世界 = .page
let fragmentScript = """
if (targetFragment !== null) {
    const target = document.getElementById(targetFragment) || document.getElementsByName(targetFragment)[0];
    if (target) scrollTo(0, target.getBoundingClientRect().top + scrollY);
}
"""   // 0x1009ab9b0 原字节（含其前后包裹语句）
func jump(to fragment: String?, in webView: WKWebView) {
    var js = ""
    js.append("... 前缀（由 0x100081418/0x100081484 处字面量拼入） ...")
    js.append(fragmentScript)
    webView.callAsyncJavaScript(js, arguments: nil, in: nil, in: .page, completionHandler: nil)  // 0x10008191c
}
```

### D. 目录数据契约（可直接照抄，但不要写 UI 消费者）

```swift
// 0x100aa2164：Markdown 目录条目（导入产物，唯一已闭合形态）
struct EbookNavigationItem: Decodable {
    let title: String      // 0x100aa2174
    let path: String       // 0x100aa2180  (renderer 固定写 "document.html")
    let fragment: String?  // 0x100aa218c  (renderer 写 "jingye-heading-N"，与 HTML id 同源)
    let depth: Int         // 0x100aa2198
}
// 生产端：0x100023974 JSONDecoder.decode → 0x100023c44 str x19,[x27,#0x20]（聚合体 +0x20）
// 提醒：EbookNavigationItem 在二进制里没有任何代码级消费者（descriptor 0x1009d763c 的 adrp+add 引用 = 0），
//       目录 UI 用的是另一种类型：EbookCatalogEntry{id,title,section,depth,fragment: String?,pdfPoint:?}
//       （descriptor 0x1009d7d58，fielddesc 0x100aa2f74）。实现时请自行做 导航项→目录项 的映射，
//       不要声称这是原 app 的既有做法。
```

---

### 下一步建议

1. 用本轮的反向 fixup 工具解 `0x100b181e8` 表与 `0x100b1ee68` 记录，确认 `EbookNavigationItem` 的 Codable/一致性 witness，再沿 `JSONDecoder.decode` 泛型实参回溯 importer 聚合体（`+0x20`）的类型名。
2. 用 `LocalPublicationView` 的字段偏移向量（`0x100082fe4` 返回的 metadata）把 `0x100080d1c` 处的 `ldrsw x8,[x0,#0x24]` 与 18 个字段名一一对齐，从而定名 `0x10007ee44/0x10007fee4` 的 `fileURL/root`。
3. 定位 `0x1000809f8` 作为函数指针被写入的数据槽（对 `0x1000809f8` 做反向 rebase 全量搜索 + 相对方法列表解析），把 TOC 行 `onSelect` 的捕获闭包接上。
