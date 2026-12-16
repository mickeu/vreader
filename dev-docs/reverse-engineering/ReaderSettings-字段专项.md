# 静页阅读（txt-reader 1.2.10）第90轮：ReaderSettings 字段与设置应用专项

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`）。地址均为 vaddr。证据标准：每项均给出地址和指令/原始数据；未取得闭合链的一律标注**未证实**，不以名称或 UI 常识补全。

## 一、21 字段全表：descriptor、顺序、encoding 与 value 槽

### 1. descriptor 的记录格式与完整字段表

**事实。** `ReaderSettings` nominal descriptor 是 `0x1009d8e38`，其 field descriptor 为 `0x100aa5304`。后者开头原始 16 字节为：

```text
0x100aa5304: 3c 7d fb ff 00 00 00 00 00 0c 00 00 15 00 00 00
                                      ^^^^^^^^^^^^ ^^^^^^^^^^^
                                      recordSize=12  count=21
```

首条 record=`0x100aa5314`，每条 12 字节。记录中 `record+4` 是 mangled type encoding 的相对指针，`record+8` 是字段名的相对指针。例如第 0 条的原始 words：

```text
0x100aa5314: 00000002 fff452e2 fffefe71
0x100aa5318 + 0xfff452e2 = 0x1009ea5fa -> "Sd\0"
0x100aa531c + 0xfffefe71 = 0x100a9518d -> "fontSize\0"
```

`Sd` 为 Swift `Double`，`SS` 为 Swift `String`，`Sb` 为 Swift `Bool`。对非原始 Swift 基元的 mangled type 引用，以下表中保留其已由 descriptor/type metadata 命名出的类型，不伪称编码字节是可打印字符串。

|序号/record|字段名（解码地址）|type encoding / 类型|已闭合的 value 槽（若有）|
|---|---|---|---|
|0 `0x100aa5314`|`fontSize` `0x100a9518d`|`Sd`，Double|`+0x00`|
|1 `0x100aa5320`|`fontFamily` `0x100a95196`|`SS`，String|`+0x08..+0x17`（String pair）|
|2 `0x100aa532c`|`lineSpacing` `0x100a951a1`|`Sd`，Double|`+0x18`|
|3 `0x100aa5338`|`paragraphSpacing` `0x100a951b0`|`Sd`，Double|`+0x20`|
|4 `0x100aa5344`|`usesTXTSpacing` `0x100a951c1`|`Sb`，Bool|`+0x28`|
|5 `0x100aa5350`|`characterSpacing` `0x100a951d0`|`Sd`，Double|`+0x30`|
|6 `0x100aa535c`|`firstLineIndentCharacters` `0x100a951f0`|`Sd`，Double|`+0x38`|
|7 `0x100aa5368`|`pageSidePadding` `0x100a9520a`|`Sd`，Double|`+0x40`|
|8 `0x100aa5374`|`keepScreenOn` `0x100a9521a`|`Sb`，Bool|`+0x48`|
|9 `0x100aa5380`|`showReadingStatusBar` `0x100a95230`|`Sb`，Bool|`+0x49`|
|10 `0x100aa538c`|`showReadingProgress` `0x100a95250`|`Sb`，Bool|`+0x4a`|
|11 `0x100aa5398`|`nightMode` `0x100a95264`|`Sb`，Bool|`+0x4b`|
|12 `0x100aa53a4`|`pageMode` `0x100a9526e`|`SS`，String（不是已声明 `ReaderPageMode` enum）|`+0x50..+0x5f`|
|13 `0x100aa53b0`|`backgroundHex` `0x100a95277`|String（mangled nominal type 引用）|`+0x60..+0x67`（small String/bridge ABI 的观察结果）|
|14 `0x100aa53bc`|`nightBackgroundHex` `0x100a95290`|String（同上）|`+0x70..+0x7f`|
|15 `0x100aa53c8`|`dayBackgroundDesign` `0x100a952b0`|`ReaderBackgroundDesign`|`+0x80..+0x8f`|
|16 `0x100aa53d4`|`nightBackgroundDesign` `0x100a952d0`|`ReaderBackgroundDesign`|`+0x90..+0x9f`|
|17 `0x100aa53e0`|`dayTextHex` `0x100a952e6`|String（mangled nominal type 引用）|`+0xa0..+0xaf`|
|18 `0x100aa53ec`|`nightTextHex` `0x100a952f1`|String（mangled nominal type 引用）|`+0xb0..+0xbf`|
|19 `0x100aa53f8`|`dayTextMatchesBackground` `0x100a95300`|`Sb`，Bool|`+0xc0`|
|20 `0x100aa5404`|`nightTextMatchesBackground` `0x100a95320`|`Sb`，Bool|`+0xc1`|

**槽位依据（事实）。** 同一 value 的逐槽物理 store 在 `0x1001a591c–0x1001a5968`：

```asm
0x1001a591c  str d17,[x19]          ; +0x00
0x1001a5920  stp x1,x2,[x19,#8]     ; +0x08 String
0x1001a5924  stur q16,[x19,#0x18]   ; +0x18,+0x20 两个 Double
0x1001a5928  strb w0,[x19,#0x28]
0x1001a592c  str q7,[x19,#0x30]     ; +0x30,+0x38 Double
0x1001a5930  str d6,[x19,#0x40]
0x1001a5934–0x1001a5940  strb …,#0x48..#0x4b
0x1001a5944  stp x12,x13,[x19,#0x50]
…
0x1001a5960  str d0,[x19,#0xb8]
0x1001a5964–0x1001a5968  strb …,#0xc0/#0xc1
```

`pageSidePadding` 的单独复制证据亦在 `0x1001bc0b4–0x1001bc0b8`：`ldr d0,[x20,#0x40]; str d0,[x19,#0x40]`。

## 二、枚举、默认/合法范围与面板绑定

### 1. 已命名枚举及 rawValue（声明层）

**事实。** `ReaderPageMode` 的 field descriptor=`0x100aa4f0c`，header count=5（`0x100aa4f18=05 00 00 00`）；按 record order 的无 payload enum raw ordinal 为：`0=simulation, 1=cover, 2=translation, 3=scroll, 4=none`。项 record 分别为 `0x100aa4f1c/28/34/40/4c`。这只证明独立 enum 的 case 顺序。

**重要边界。** `ReaderSettings.pageMode` 自身 encoding 是 `SS`（见表），加载器也以 String 做 dynamic cast；故不能把上列 ordinal 当作已持久化 `pageMode` 字符串或 ABI 值。

**事实。** `ReaderFontFamily` descriptor=`0x100aa5d6c`，count=3：raw ordinal `0=system, 1=songti, 2=kaiti`（records `0x100aa5d7c/88/94`）。但 `ReaderSettings.fontFamily` 是 String（`SS`），不能证明设置保存为这些 ordinal。

**事实。** `ReaderBackgroundStyle` descriptor=`0x100aa5edc`，count=12：raw ordinal 依次为 `0=solid, 1=paper, 2=linen, 3=parchment, 4=bookPaper, 5=kraftPaper, 6=cottonPaper, 7=mist, 8=sand, 9=wood, 10=silk, 11=image`（records 自 `0x100aa5eec`、stride 12）。`ReaderBackgroundDesign` 则是四字段 struct：`style/intensity/photoStrength,imageID`，其 descriptor=`0x100aa5e9c`；因此日/夜 design 实际保存的是该 aggregate，不只是 style ordinal。

### 2. 解码默认与夹限：可闭合的项

**事实。** 字典→`ReaderSettings` 构造/规范化函数为 `0x1001ccd34`；输入 dict 在 `x23`，输出 value 在 `x19`，最后复制 `0xc2` 字节到输出：

```asm
0x1001ce61c–0x1001ce650  从 stack 的 +0x140..+0x200 分段 ldp/stp 至 [x19,#0..#0xc0]
0x1001ce628               strh w8,[x19,#0xc0]
```

`fontSize`：

```asm
0x1001cce68–0x1001cce78  形成 "fontSize"
0x1001cceed–0x1001ccef0  objc_msgSend 后 d8=d0（NSNumber doubleValue 调用位）
0x1001ccf0c               fmov d0,14.0
0x1001ccf18–0x1001ccf1c  x8=0x4044000000000000; fmov d12,x8  ; 40.0
0x1001ccf20–0x1001ccf28  fcmp/fcsel，结果回 d12
```

解释：可转换且有限的数被夹到 **[14,40]**；缺键/转换失败走 `0x1001ccfac/0x1001ccfb4` 后保留先前 `d12`。该片段没有单独给出 `d12` 的全支配初值，因此**fontSize 缺省数值未证实**。

`lineSpacing`：加载路径把缺失/转换失败设为 `d13=10.0`（`0x1001cd064`、`0x1001cd09c`）；成功值先下夹到 2（`0x1001cd074–0x1001cd07c`），再上夹到 20（`0x1001cd080–0x1001cd08c`）。故 **缺省 10，合法输出 [2,20]** 已证实。

`paragraphSpacing`：`0x1001cd0d4–0x1001cd0fc` 调 helper `0x1001b4598`，传入 `d0=d9`、下界 `0`、上界 `4`；`d9` 在函数开始由 format 分支选择 `0` 或 `2`：

```asm
0x1001cce34 fmov d0,xzr; 0x1001cce38 fmov d1,2.0
0x1001cce3c fcsel d9,d1,d0,ne
```

因 `w20&1` 的业务含义尚未命名，**该字段默认只能确定为 0 或 2（取决于未命名 format 条件），范围 [0,4]；不能写成统一默认值。**

`pageSidePadding`：`0x1001cd110–0x1001cd144` 明确形成 key `pageSidePadding`，并以 `d0=d10`、上下界 `d2/d3` 调 `0x1001b4598`。该 helper 对空字典/缺键/转换失败返回输入默认 `d10`（`0x1001b45b8 cbz → 0x1001b4698`，`0x1001b466c fmov d0,d10`）；但 d10 前驱依赖 format 分支，**默认数值与上下界未证实**。

`firstLineIndentCharacters`：`0x1001cd1b4–0x1001cd268` 中缺失/转换失败为 `d11=2.0`（`0x1001cd230`），随后夹到 **[0,2]**（`fcmp d11,0; fcsel` 及与 2 比较）。但紧接着 `0x1001cd270–0x1001cd294` 对另一个 key/参数再次产生 `d11`；仅凭摘出的局部无法严谨断言第二次就是同一字段最终值，故“最终 ReaderSettings 首行缩进范围”仍应标 **未完全证实**，仅上述 decode 子路径已证实。

其它 15 项（fontFamily、Bool、页面模式、背景/文字色和 design）：本轮确认其 dictionary 查找/dynamicCast 片段存在，但未逐项复原其默认 immediate 和所有验证分支，故默认值均为**未证实**。

### 3. 设置面板的字段声明与 UI 文字

**事实。** `ReaderSettingsPanel` field descriptor=`0x100aa9d70`，声明 `controlFontSize`、`pageSidePaddingRange`、`showsCharacterSpacing`、`_marginDraft`、`supportsTypography`、`supportsPageModes`、`supportsFirstLineIndent` 等成员；`ReaderSettingsSubpanel`=`0x100aa9c7c`，四字段正是 `fontFamily/lineSpacing/paragraphSpacing/pageMode`。这是面板存在相应绑定槽的 metadata 证据。

**事实。** 字符串表存在面板构件名/可见文案：

```text
0x1009c06b0 "ReaderFontDecrease"
0x1009c06d0 "ReaderFontSizeValue"
0x1009c06f0 "ReaderFontIncrease"
0x1009c0710 "ReaderLineSpacingPicker"
0x1009c0730 "ReaderParagraphSpacingPicker"
0x1009c0750 "ReaderPageModePicker"
0x1009c0770 "ReaderCharacterSpacingSlider"
0x1009c05f0 "Scroll vertically to read"
```

解释：字号减/当前值/加、行距与段距 picker、页面模式 picker、字距 slider 的 UI 资源均存在。**未证实**每次按钮点击的步长、picker option 到 `ReaderSettings` 写点、及字体选择实际是否经该 subpanel 保存。

## 三、持久化与按格式 profile

### 1. 全局读取、空值处理和 by-format 写入

**事实。** 全局 key 原始字符串在 `0x1009b9a90`：`reader.settings.v1\0`；按格式 key 在 `0x1009b9ab0`：`reader.settings.byFormat.v1\0`。

**事实。** 读取路径 `0x1001cea1c–0x1001cea84`：

```asm
0x1001cea1c  adrp x8,0x1009b9000
0x1001cea20  add  x8,x8,#0xa90
0x1001cea24  sub  x8,x8,#0x20             ; x8=0x1009b9a90
0x1001cea28  orr  x1,x8,#0x8000000000000000
0x1001cea34  bl Foundation...bridgeToObjectiveC(NSString)
0x1001cea48  mov x0,x23; mov x2,x20
0x1001cea50  bl objc_msgSend
0x1001cea58  bl objc_retainAutoreleasedReturnValue
0x1001cea6c  cbz x19,0x1001ceb18
0x1001cea84  ... NSDictionary -> Swift Dictionary bridge
```

解释：此 key 确实作为 NSString 交给 ObjC 消息，返回对象桥接为 Dictionary；`cbz x19` 分支处理无对象。**未证实**接收者/selector 的具体名，不能把它强命名为 `UserDefaults.object(forKey:)`。

**事实。** 按格式写路径为 `0x1001a5990`。该函数先经 `0x1001a3c28` 和 `0x1001c4908` 组装 dictionary，再桥接为 `NSDictionary`：

```asm
0x1001a5a54  bl Foundation...bridgeToObjectiveC(NSDictionary)
0x1001a5a64–0x1001a5a70  ADRP+ADD+SUB 得 x8=0x1009b9ab0
0x1001a5a7c  bl Foundation...bridgeToObjectiveC(NSString)
0x1001a5a84  ldr x1,[...,#0xf00]
0x1001a5a8c  mov x0,x22; mov x2,x23; mov x3,x20
0x1001a5a98  bl objc_msgSend
```

解释：`x22` 接收一个 ObjC 消息，参数中含桥接出的 `NSDictionary` 与 `reader.settings.byFormat.v1` NSString；按格式 profile 字典实际被送入持久化/存储对象的结论闭合。**未证实**selector，故不能写成确定的 `UserDefaults.set(_:forKey:)`。

### 2. profile 的外层结构与调用链

**事实。** `ReaderSettingsProfiles` nominal descriptor=`0x1009d9000`，field descriptor=`0x100aa563c`，唯一字段为 `profiles`。按格式写函数 `0x1001a5990` 从输入集合迭代取出每条 `0xc8` 字节 record：

```asm
0x1001a5bac  ldr x9,[x25,#0x38]
0x1001a5bb0  mov w10,#0xc8
0x1001a5bb4  madd x8,x8,x10,x9
0x1001a5bb8–0x1001a5bf8  分段复制该 record
```

随后建立 dictionary 并在 `0x1001a5a54` bridge 为 NSDictionary。故“profiles 是按格式的外层集合/字典 payload”有直接结构证据；但**format 的 key 类型、每项的 JSON/NS 编码细节及是否同时写全局 key，未证实**。

**事实。** 应用/保存调用片段在 `0x100140898–0x100140944`：

```asm
0x1001408a4  bl 0x1001ce790      ; 复制/规范化 ReaderSettings value
0x1001408ec  bl SwiftUI.State.wrappedValue...s
0x100140910  bl SwiftUI.State.wrappedValue...g
0x10014093c  mov x1,x19
0x100140940  bl 0x1001a5990      ; 以上述 profiles 写函数保存
```

解释：一次 SwiftUI State 更新后紧接按格式 profile 存储调用，设置应用→保存的边在此调用点闭合。

## 四、四格式消费与设置应用边界

### 1. EPUB：分页 CSS 消费已证；ReaderSettings 字段到参数容器尚未闭合

**事实。** EPUB pagination JS 位于 `0x1009b5630`（脚本内容），直接消费 `sidePadding/topPadding/bottomPadding`：

```javascript
const pageTop = typeof topPadding === 'number' ? topPadding : 32;
const pageBottom = typeof bottomPadding === 'number' ? bottomPadding : 12;
const pageHeight = Math.max(canvasHeight - pageTop - pageBottom, 1);
padding:0 ${sidePadding}px!important;
column-width:${Math.max(pageWidth - 2 * sidePadding, 1)}px!important;
column-gap:${2 * sidePadding}px!important;
```

**事实。** 原生 pagination continuation `0x1000e5a94–0x1000e5aac` 将五元组写到 `x22+#0x770..#0x790`；其中：

```asm
0x1000e5a74  fmul d12,d12,0.5
0x1000e5a9c  str d9, [x22,#0x770]
0x1000e5aa0  str d10,[x22,#0x778]
0x1000e5aa4  str d12,[x22,#0x780]
0x1000e5aa8  str d11,[x22,#0x788]
0x1000e5aac  str d0, [x22,#0x790]
0x1000e5ab4  bl  0x1000c96d4
```

结合 JS 参数消费者，`+0x780` 是 side padding、`+0x788` 是 top、`+0x790` 是 bottom。**未证实**`ReaderSettings+0x40 pageSidePadding` 流到 `d12` 的直接 load；不能因同名语义而称已连通。同理，fontSize/lineSpacing/paragraphSpacing/characterSpacing/firstLineIndent 到 EPUB CSS 的原生生产桥尚未闭合。

### 2. TXT：CoreText 分页存在；ReaderSettings→属性字典的字段级边未证实

**事实。** TXT CoreText 分页核心循环在 `0x100245530`，推进点 `0x100245ddc`；绘制相关函数为 `0x1003d5c50`（既有轮次复核）。这可证明 TXT 使用 CoreText 分页/绘制管线。

**未证实。** 本轮没有得到 `ReaderSettings` 的 `fontSize/lineSpacing/paragraphSpacing/characterSpacing/firstLineIndentCharacters/fontFamily` 任一物理槽 load，接到 `CTFont`、`CTParagraphStyle` 或 attributed-string 属性 dictionary 构造的连续指令链。因此“这些字段已经被 TXT CoreText 消费”不能写成事实；目前只可称二者分别存在。

### 3. PDF：PDFView 固定显示配置已证；ReaderSettings 字段消费未证实

**事实。** PDF 初始化路径 `0x1000783d4–0x100078420` 配置 PDFKit `PDFView`：`autoScales=YES`、`displayMode=1`、`displayDirection=0`（来自既有反汇编复核）。

**未证实。** 未发现 `ReaderSettings` 字段 load 进入 PDFView 配置；PDF 的上述模式常量也不能反推 `pageMode` 字段被消费。故字号、行距、边距、主题等 ReaderSettings 对 PDF 的作用范围均未证实。

### 4. Markdown：模板确在使用，但与 ReaderSettings 的动态注入未证实

**事实。** Markdown 模板在 `0x1009a9de0`，含固定 CSS：

```css
html{font-size:18px}
body{font-family:-apple-system,system-ui,sans-serif;line-height:1.7;
     margin:0 auto;padding:24px 20px 64px;max-width:760px;
     letter-spacing:0;background:Canvas;color:CanvasText}
```

并在 `0x1009a9dc0` 有 `renderReadOnlyMarkdown`。这证实 MD 是 HTML/CSS 模板渲染，而不是 TXT CoreText 或 PDFView。

**未证实。** 未取得从 `ReaderSettings` 到该模板的替换、CSS 拼接或 WKWebView 注入调用；不能把模板内 `18px/1.7/letter-spacing:0` 宣称为 ReaderSettings 默认值，亦不能认定 MD 消费 `fontSize/lineSpacing/characterSpacing/theme`。

### 5. 设置 UI 对应的最强可证结论

**事实。** `ReaderSettingsPanel`/`Subpanel` metadata 与 `0x1009c06b0–0x1009c0770` UI 字符串共同证明：字号、字体/行距/段距、翻页模式、字距，以及首行缩进/页边距的能力开关，均在设置面板的数据声明或资源层出现。

**未证实。** 下列细节仍缺逐点闭合：字号步进值；字体 selector 的 case→`fontFamily` 字符串；翻页模式每一行→`pageMode` 字符串；边距 slider 范围；面板控件的写回函数；以及上述设置对 TXT/EPUB/PDF/MD 各自重排或刷新时机。

---

## 不确定性与待确认项

1. `pageMode` 与 `fontFamily` 是 String 字段；虽然同名 enum 的 case/ordinal 已取到，实际保存字符串及其映射尚未取得，不能混用。
2. `fontSize`、`pageSidePadding` 的缺省常量未形成跨分支、全支配的数据流；不得据此写固定默认值。
3. `reader.settings.v1` 和 `reader.settings.byFormat.v1` 的 ObjC selector/接收者未恢复；已证“读/写消息使用该 key”，未证 API 就是 `UserDefaults`。
4. 四格式中，目前只有 EPUB padding CSS 与原生五元组、TXT CoreText、PDFView 配置、MD 模板分别可证；ReaderSettings 字段到各 renderer 的字段级数据流仍需用运行态 watchpoint 或继续反向追踪闭合。
