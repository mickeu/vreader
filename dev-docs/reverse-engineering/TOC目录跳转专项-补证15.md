# TOC 目录跳转专项 · 补证 15（第 334 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证14.md`（第 330 轮）§5「未证实」U-1..U-12。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（覆盖 `__TEXT,__text` 0x100004000..0x100971bf4 + `__stubs` 到 0x100977348，**超出该范围（__const 等）本轮改用直接 read+objdump**）。
> 本轮脚本前缀 `r334_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 334 轮（TOC 目录跳转专项 补证 15）。
- 主攻（按本轮任务书，两件 + 一件判据）：
  1. `EbookLocation` 完整字段表（desc / FieldDescriptor / 布局）+ `BookFormat` 7 个 case 名。
  2. LPV 处理器本体：`0x10005f0ac`（onError）、`0x10005e840`（onNavigate，**本轮未做，见未证实**）、`0x10002d448`/`0x10002d510`（A 段 State 盒）、`0x1000c8334` 入参现场、D 段三次 GOT 载入、`_saveTask` 任务闭包链（`0x10097c810` → `0x1000b67ec` → `0x10005b664` → `0x10005b71c`）。
  3. `ScP` 类型名判据。

---

## 0. 结论先行

| # | 项 | 结论 | 关键地址 / 依据 |
|---|---|---|---|
| **1** | **`EbookLocation`（U-1，闭合）** | 描述符 `0x1009d737c`（flags `0x51`，Parent → 模块 `txt_reader`，Name → `0x100979365`="EbookLocation"，AccessFunction → `0x1000269f0`，Fields → `0x100aa1f30`，**NumFields=5**，FieldOffsetVectorOffset=2 ⇒ 字段槽 `md+0x10+4*i`）。5 个字段：**`section: Int` / `fraction: Double` / `chapterFraction: Double?` / `fragment: String?` / `pdfPoint: CGPoint?`**（全部 `flags=0x2`=`var`）。 | §1.2 |
| **2** | **`EbookLocation` 精确布局（U-1，闭合）** | `+0x00 section(8)` / `+0x08 fraction(8)` / `+0x10 chapterFraction 载荷(8)+tag@+0x18` / `+0x20 fragment:String?(16)` / `+0x30 pdfPoint:CGPoint? 载荷(16)+tag@+0x40` ⇒ **size = 0x41，stride = 0x48**。与 `0x100028350` 的逐字段拷贝（`ldr q0,[x0]`/`ldr x8,[x0,#0x10]`/`ldrb [x0,#0x18]`/`ldp [x0,#0x20]`/`ldr q0,[x0,#0x30]`/`ldrb [x0,#0x40]` = 正好 0x41 B）**逐字节吻合**。 | §1.3 |
| **3** | **`0x10001b9c4` 是 `EbookLocation.==`（合成的 Equatable）** | 它不是「只比四个字段」：`+0`Int、`+8`Double、`+0x18`/`+0x10` = chapterFraction 的 Optional tag + 载荷、**`+0x20`/`+0x28` = fragment 的 String 两个字（含 `bl 0x100975ea8` 小串比较）**、**`+0x40`/`+0x30`/`+0x38` = pdfPoint 的 tag 与两个 Double**。⇒ 5 个字段全比。 | §1.4 |
| **4** | **`BookFormat` 7 case（U-10，闭合）** | 枚举 desc `0x1009d9118`（flags `0x52`），Name → `0x1009816db`="BookFormat"，FieldDescriptor `0x100aa5410`（Kind=2、recSize=12、NumFields=7、每条 `trel=0` 无载荷）⇒ **7 个 case 全空、tag 顺序 = 记录顺序**：`0 txt / 1 pdf / 2 epub / 3 markdown / 4 mobi / 5 azw / 6 azw3`。⇒ 补证 14 「rawValue 1 ⟺ PDF（推断）」**升级为事实**（tag 1 就是 `.pdf`）。 | §2 |
| **5** | **`_state`（原 U-1 的旁证，闭合）** | `EbookReaderView._state`（字段 15，槽 `md+0x4c`）= **`SwiftUI.State<EbookReadingState>`**；`EbookReadingState`（desc `0x1009d7728`，3 字段）= `printCompatibilityVersion: Int?` / **`location: EbookLocation`** / `bookmarks: Array<…>`；布局 `Int?@0`、**`EbookLocation@0x10`（0x41/stride 0x48）**、`Array@0x58` ⇒ size 0x60。⇒ `State<T>` 尺寸 = 8 + stride(T)，`State<EbookReadingState>` = **0x68** 与 §1.5 里 `ldp q0,q1,[x8,#0x40]`…共 0x68 B 的复制**吻合**；B 段比较 = **`view._state.wrappedValue.location == loc`**（取 value+0x10 起 0x41 B）。 | §3 |
| **6** | **LPV.onError 目标 `0x10005f0ac`（U-3 之一，闭合）** | 32 条指令：`bl 0x1000b7a60`(EbookPreviewView md) → `ldrsw x8,[x0,#0x28]` = 槽 6 = **字段 6 `_errorMessage: State<String?>`**；把 `(x0,x1)` 两字（Swift `String`）存栈当 newValue、`swift_bridgeObjectRetain(x1)`；拷该字段 24 B（= 8 头 + String? 16，与 `State<T>`=8+stride(T) 一致）；`bl 0x1000260c8(0x100b6ec40,0x10097db80)`（记录 `…79 53 53 53 67 47 00` = `State<String?>`）→ `bl 0x1009740f0`（`SwiftUI.State.wrappedValue.setter`，x0=newValue 缓冲, x1=md, x20=swift self）。⇒ **`previewView._errorMessage = msg`**（入参是一个 String 的两字，不是 any Error）。 | §4 |
| **7** | **`0x1000c8334` = `swift_task_create` 的类型化包装（U-4，闭合）** | 本体读 `0x10097508c`(`$sScPMa`) + `0x100975080`(`$sScP8rawValues5UInt8Vvg`= `rawValue: UInt8` 取器) 抽优先级低 8 位，拼 `0x1c00`；`swift_allocObject(0x100b220770,0x20,7)` 造 `{+0x10 = x3, +0x18 = x4}` 的转接上下文；`bl 0x1009770cc` = **`swift_task_create`**（stubmap，5 参：x0=options/优先级、x1=初始串行执行器或 0、x2=`$sytN`+8、x3=`0x10097d370`/`0x10097d378`（`{rel32,len}` 记录，rel→`0x1000f6018`）、x4=上下文）。⇒ D 段 `bl 0x1000c8334(0,0,alloca#2,0x10097c810,ctx)` 的 5 个入参逐一落实（§6）。 | §6 |
| **8** | **D 段三次 GOT 载入（U-12，闭合）** | `x8=[0x100b1d958]=_$sytN`（`add x1,x8,#0x8`）、`x2=[0x100b1d700]=_$ss5NeverON`、`x3=[0x100b1d708]=_$ss5NeverOs5ErrorsWP`，紧跟 `mov x0,x20; bl 0x1009750bc`(`$sScT6cancelyyF` = `Task.cancel()`)。**不是「只吃 x0 的冗余载入」**：这三个正是 `Task<Success=Void, Failure=Never>` 的泛型实参（`$sytN`=`()` 的类型元数据、`$ss5NeverON`=`Never` 的元数据、`$ss5NeverOs5ErrorsWP`=`Never: Error` 协议一致性见证表），Swift 泛型方法调用契约里 x1/x2/x3 承载它们。⇒ 横向验证：全量扫 `bl 0x1009750bc` 共 **173 个调用点全部**是同一 trio（0 例外，见 §7.1）；同族符号 `$ss5NeverON`/`$ss5NeverOs5ErrorsWP` 的 mangling 就是 `Never` 的元数据与 `Never: Error` 见证表。 | §7.1 |
| **9** | **`ScP` = `_Concurrency.TaskPriority`（U-2，闭合）** | 判据：同族 stub 名 `$sScP13userInitiatedScPvgZ`（`.userInitiated`，返回 `ScP` **自身**）、`$sScP7utilityScPvgZ`（`.utility`）、`$sScP8rawValue`+`s5UInt8V`+`vg`（**`rawValue: UInt8` 取器** — 注意串里 `rawValues5UInt8V` 的 `s` 属于类型 `Swift.UInt8` 的模块缩写，不是属性名复数）。三点合计只匹配 `_Concurrency` 里的 **`TaskPriority`**（`RawRepresentable`、`rawValue: UInt8`、静态 `userInitiated`/`utility`）。⇒ `$sScPMa`=TaskPriority 元数据访问器，`ScPSg`=`Optional<TaskPriority>`；D 段 `storeEnumTagSinglePayload(buf,1,1)` = 把 `Optional<TaskPriority>` 置 nil，`getEnumTagSinglePayload(buf,1,md)` 判「有没有指定优先级」。 | §7.2 |
| **10** | **`_saveTask` 任务闭包链（U-6，部分闭合）** | `0x10097c810` **不是代码**（`__TEXT,__const`，是一张 `{rel32,len}` 记录表：`0x10097c810` → `0x1000b67ec`）。真实链路：`swift_task_create` 的 function = `0x10097d370` 记录 → **`0x1000f6018`**（`swift_task_alloc` + `br` 转发）→ `0x10097d348` 记录 → **`0x1000ed128`**；真正读 `[ctx+0x10]/[ctx+0x18]` 的闭包入口是 **`0x1000b67ec`**（0x88 B）→ 尾调 **`0x10005b664`**（async 序幕：`ContinuousClock` md、`swift_task_alloc`、`MainActor.shared` + `unownedExecutor`、`bl 0x100977114`=`swift_task_switch`）→ 任务体 **`0x10005b71c`**（0x84 B）。 | §8 |

---

## 1. `EbookLocation`：描述符、字段表、布局（闭合 U-1）

### 1.1 描述符定位

做法：在二进制里搜 ASCII `EbookLocation` → 唯一命中 `0x100979365`（`__swift5_reflstr` 区，前后邻居 `EbookPublication`/`CGSize`/`EbookPreviewView`）；再全文件扫「4 字节有符号相对量 + 自身地址 == 0x100979365」的引用点 → 唯一命中 `0x1009d7384`。TypeContextDescriptor 的 `Name` 字段位于 `desc+8`，故 **desc = 0x1009d737c**。

`r271_enum.py 0x1009d737c` 输出（原文）：

```
flags = 0x00000051  -> kind=17 (Tuple)  IsGeneric=0 IsUnique=1
raw[0:8]: 51 00 00 00 e4 fe ff ff
Parent rel=-284 -> 0x1009d7264   Name rel=-385055 -> 0x100979365 = 'EbookLocation'
   parent desc name -> 0x1009792d2 = 'txt_reader'
AccessFunction rel=-10160536   Fields rel=830372 -> FD 0x100aa1f30
NumFields=5  FieldOffsetVectorOffset=2 (vec@md+0x8)
```

- `0x1009d737c +0x0c`（AccessFunction 字段地址 0x1009d7388）+ (-10160536) = **`0x1000269f0`**（`EbookLocation` 元数据访问器）。
- `0x1009d738c` 处 rel=+830372 → **`0x100aa1f30`**（FieldDescriptor）。
- `FieldOffsetVectorOffset = 2` ⇒ FOV 基址 `md + 8*2 = md+0x10` ⇒ **第 i 个字段的偏移槽在 `md+0x10+4*i`**（与 补证 14 对本二进制所有 struct 的结论一致）。
- 说明：本二进制的 ContextDescriptor.kind 取值是 **struct=0x11、enum=0x12**（本书 §2 的 BookFormat 为 0x12，EbookLocation/EbookReadingState/Book 均为 0x11）。`r271_enum.py`/`r320_typeref.py` 自带的 KIND 表把 17/18 标成 `Tuple`/`Function`，属旧 ABI 编号，标注名**与二进制不符**（官方名待验证，列入 U-C）。

### 1.2 FieldDescriptor `0x100aa1f30` 逐条（`r264_fields.py` + `r320_typeref.py` 双跑）

头：`c4 86 f4 ff | 00 00 00 00 | 00 00 | 0c 00 | 05 00 00 00` ⇒ mangledTypeName rel=-751932、super=0、**Kind=0**、**RecordSize=12**、**NumFields=5**。记录起点 `fd+16 = 0x100aa1f40`。

| # | rec 地址 | flags | name | name 串地址 | 类型原文（raw） | 类型 | 字段槽 |
|---|---|---|---|---|---|---|---|
| 0 | `0x100aa1f40` | 0x2 | `section` | `0x100a929d6` | `Si` | `Swift.Int` | `md+0x10` |
| 1 | `0x100aa1f4c` | 0x2 | `fraction` | `0x100a929de` | `Sd` | `Swift.Double` | `md+0x14` |
| 2 | `0x100aa1f58` | 0x2 | `chapterFraction` | `0x100a929e7` | `SdSg` | `Optional<Swift.Double>` | `md+0x18` |
| 3 | `0x100aa1f64` | 0x2 | `fragment` | `0x100a929f7` | `SSSg` | `Optional<Swift.String>` | `md+0x1c` |
| 4 | `0x100aa1f70` | 0x2 | `pdfPoint` | `0x100a92a00` | `02 57 14 0c 00`（typeref **0x02=Context/Indirect**，rel32 `0x000c1457`，基准 `0x100a5cfc1`）→ `0x100b1e418`（GOT 槽 → `0x1009d73b8`）+ `Sg` | `Optional<CGPoint>` | `md+0x20` |

- `flags=0x2`：FieldRecordFlags 的 `IsVar` 位（`IsLet=1<<0`、`IsVar=1<<1`）⇒ 5 个字段全是 `var`。
- `Sg` = **Optional 的 sugar 缩写**：本轮反证（`r331_fieldmd.json` 全量统计，`Sg` 出现 332 次、`Sq` 0 次），样本：`SiSg`(Int?)、`SSSg`(String?)、`So12WKNavigationCSg`(WKNavigation?)、`yycSg`((()->())?)、`ShySiGSg`(Set<Int>?)、`SdSg`(Double?)。⇒ 本二进制里可选类型一律用 `Sg`。
- `pdfPoint` 的 `r320_typeref.py` 原话：`[ 4] pdfPoint  DESC(CGPoint kind=17)Sg`。
- 与补证 14 的差异：补证 14 §1.5 只把 `+0x10`/`+0x18` 描述成「第二个 Double + 一个 Bool 标志」——**实为 `chapterFraction: Double?` 的载荷 + Optional tag**（见 §1.4 更正 C1）。

### 1.3 布局推导与「0x48 B 复制」的逐字节吻合

Swift 布局（全为 8 字节对齐）：

| 偏移 | 字段 | 类型 | 占字节 | 说明 |
|---|---|---|---|---|
| `+0x00` | `section` | `Int` | 8 | |
| `+0x08` | `fraction` | `Double` | 8 | |
| `+0x10` | `chapterFraction` | `Double?` | 载荷 8（`0x10..0x18`）+ tag 1（`0x18`） | Double 无多余住户 ⇒ 需 tag；stride 16 ⇒ 下一字段落到 `0x20` |
| `+0x20` | `fragment` | `String?` | 16（两字） | String 有额外住户 ⇒ 无 tag，16 B |
| `+0x30` | `pdfPoint` | `CGPoint?` | 载荷 16（两个 Double `0x30`/`0x38`）+ tag 1（`0x40`） | CGPoint 无多余住户 |
| — | — | — | **size = 0x41，stride = 0x48** | 末字段 stride 24 ⇒ 总 stride `0x30+0x18 = 0x48` |

**实证（一）：`0x100028350`（EbookLocation 的复制器）逐条**

```
100028360  ldr  q0, [x0]            ; src +0x00..+0x10  (section + fraction)
100028364  str  q0, [x1]
100028368  ldr  x8, [x0, #0x10]     ; chapterFraction 载荷
10002836c  ldrb w9, [x0, #0x18]     ; chapterFraction tag
100028370  strb w9, [x1, #0x18]
100028374  str  x8, [x1, #0x10]
100028378  ldp  x9, x8, [x0, #0x20] ; fragment 两字
10002837c  stp  x9, x8, [x1, #0x20]
100028380  ldr  q0, [x0, #0x30]     ; pdfPoint 载荷（CGPoint = 2×Double）
100028384  ldrb w9, [x0, #0x40]     ; pdfPoint tag
100028388  strb w9, [x1, #0x40]
10002838c  str  q0, [x1, #0x30]
100028390  mov  x0, x8              ; x8 = fragment 的第 2 字（_object）
100028394  bl   0x100976d18         ; swift_bridgeObjectRetain
```

拷贝覆盖 `+0x00..+0x41`，**恰好 0x41 B**，且 tag 位置 `+0x18`/`+0x40`、字符串两字 `+0x20/+0x28`、两个 Double `+0x30/+0x38` 与上表一一对应 ⇒ 布局表闭合。（上一轮记作「0x41+ B」，本轮精确到 0x41。）

**实证（二）**：补证 14 记 onMove 把 `EbookLocation*`（x26）按 0x48 B 复制（`100036260 mov x0,x26; 100036264 bl 0x100028350`）——0x48 是 **stride**（对齐后的 72），size 0x41。

### 1.4 `0x10001b9c4` = `EbookLocation.==`（5 字段全比）

```
10001b9c4  ldr x8,[x0]      ; +0x00 section
10001b9c8  ldr x9,[x1]
10001b9cc  cmp x8,x9 ; 10001b9d0 b.ne → 0x10001ba90 (返回 false)
10001b9d4  ldr d0,[x0,#0x8] ; 10001b9d8 ldr d1,[x1,#0x8] ; fcmp ; b.ne → false   ; +0x08 fraction
10001b9e4  ldrb w9,[x0,#0x18] ; 10001b9e8 ldrb w8,[x1,#0x18]
10001b9ec  tbz w9,#0x0,0x10001b9f8    ; self.tag == 0 → 比载荷（另一侧 tag 也必须 0）
10001b9f0  cbnz w8,0x10001ba0c        ; 两侧都 some → 跳到 0x10001ba0c 继续（后面会先比 +0x10）
10001b9f4  b  0x10001ba90            ; 一侧 some 一侧 none → false
10001b9f8  ldr d0,[x1,#0x10] ; 10001b9fc ldr d1,[x0,#0x10] ; fcmp ; csinc w8,w8,wzr,eq ; tbnz → false
10001ba0c  ldr x8,[x0,#0x28]         ; fragment._object
10001ba10  ldr x3,[x1,#0x28]
10001ba14  cbz x8,0x10001ba74        ; 一侧 nil
10001ba18  cbz x3,0x10001ba90        ; 另一侧非 nil → false
10001ba1c  ldr x9,[x0,#0x20] ; 10001ba20 ldr x2,[x1,#0x20] ; cmp ; 10001ba2c cmp x8,x3 ; b.eq → 0x10001ba78
10001ba34  … 10001ba54 bl 0x100975ea8 ; _stringCompareWithSmolCheck（小串快速比较）
10001ba78  ldrb w9,[x0,#0x40] ; 10001ba7c ldrb w8,[x1,#0x40]   ; pdfPoint tag
10001ba80  tbz w9,#0x0,0x10001ba8c ; 10001ba84 tbz w8,#0x0,ax90 ; b 0x10001bab8
10001ba98  ldr d0,[x0,#0x30] ; 10001ba9c ldr d1,[x1,#0x30] ; fcmp ; b.ne → false   ; CGPoint.x
10001baa8  ldr d0,[x0,#0x38] ; 10001baac ldr d1,[x1,#0x38] ; fcmp ; b.ne → false   ; CGPoint.y
```

⇒ **`0x10001b9c4` 就是 `EbookLocation` 的合成 `==`（Equatable）**，比到 `+0x40` 才结束。补证 14 §1.5 记「只比 +0/+8/+0x10/+0x18」是**读段截断**（当时只 dump 到 0x10001bab8 之前），本轮补全（更正 C1）。

---

## 2. `BookFormat` 枚举 7 个 case（闭合 U-10）

`Book.format`（Book 字段 19，槽 `md+0x5c`）的 typeref：记录 `0x1009ead52` = `02 b5 d2 12 00 …`（间接），落到 GOT → `0x1009d9118`。

`r271_enum.py 0x1009d9118` + `r264_fields.py`：

```
flags = 0x00000052   Parent → 0x1009d7264 (txt_reader)   Name → 0x1009816db = 'BookFormat'
AccessFunction rel=-8412688 → 0x1001d3314      Fields rel=836328 → FD 0x100aa5410
FieldDescriptor 0x100aa5410: Kind=2  RecordSize=12  NumFields=7   (hdr: 42 59 f4 ff | 00×4 | 02 00 | 0c 00 | 07 00 00 00)
```

| tag | rec 地址 | flags | trel | case 名（`__swift5_reflstr`） | 串地址 |
|---|---|---|---|---|---|
| 0 | `0x100aa5420` | 0 | 0 | `txt` | `0x100a95355` |
| 1 | `0x100aa542c` | 0 | 0 | **`pdf`** | `0x100a95359` |
| 2 | `0x100aa5438` | 0 | 0 | `epub` | `0x100a9535d` |
| 3 | `0x100aa5444` | 0 | 0 | `markdown` | `0x100a95362` |
| 4 | `0x100aa5450` | 0 | 0 | `mobi` | `0x100a9536b` |
| 5 | `0x100aa545c` | 0 | 0 | `azw` | `0x100a95370` |
| 6 | `0x100aa5468` | 0 | 0 | `azw3` | `0x100a95374` |

- 7 条记录 `trel=0`（无载荷，即 7 个 case 全是「无关联值」case），且 `Kind=2`（enum）。
- Swift 的 enum Case 在 FieldDescriptor 里按**声明顺序**排列；无载荷枚举的 tag 就等于这个顺序 ⇒ **tag→case 名映射如上表**。
- 与 onMove（`0x100035fa8..0x100036074`）里的 smol 串阶梯逐项对齐：`0→"TXT"`、`1→(直接进 PDF 分支)`、`2→"EPUB"`、`3→"MD"`、`4→"MOBI"`、`5→"AZW"`、`其它→"AZW3"`。
  ⇒ **`tag == 1` 就是 `.pdf`**；补证 14 §1.3 的「rawValue 1 ⟺ PDF（推断）」**升级为事实**（依据：case 名 `pdf` 在 FieldDescriptor 第 2 条 = tag 1）。
- 阶梯返回的是**全大写**短串（`"TXT"/"EPUB"/"MD"/"MOBI"/"AZW"/"AZW3"`），而 case 名是小写（`txt/epub/markdown/…`），且 `markdown` 显示成 `"MD"` ⇒ 阶梯**不是** `rawValue`，而是某个「把 case 映射为短扩展名/展示名」的 `switch`（属性名未证实，见 U-D）。这一点同时否定补证 14 的措辞「`view.book.format.rawValue`」——**该处实际是格式名计算属性**（更正 C2）。

---

## 3. `EbookReaderView._state` 的真实类型（`EbookReadingState`）

`r320_typeref.py 0x1009d7d74`（EbookReaderView，70 字段）关键两行：

```
[15] _state        BIND(_$s7SwiftUI5StateVMn)yDESC(EbookReadingState kind=17)G
[46] …  [47] …
```

- 字段 15 的类型 = **`SwiftUI.State<EbookReadingState>`**（记录 `0x10097bed0`：`02 35 0e 13 00 79 02 4f cf 12 00 47 00`，即 typeref + `y` + `<EbookReadingState 的 typeref>` + `G`）。
- `EbookReadingState` 描述符由字符串 `EbookReadingState`（唯一命中 `0x10097a420`）反查：Name 引用点 `0x1009d7730` ⇒ **desc = 0x1009d7728**（flags `0x51`，Parent → `txt_reader`，AccessFunction → `0x10002a2a0`，Fields → `0x100aa2464`，**NumFields=3**，FOV=2）。
- 3 个字段（`r320_typeref.py 0x1009d7728`）：

| # | name | 类型原文 | 类型 |
|---|---|---|---|
| 0 | `printCompatibilityVersion` | `SiSg` | `Optional<Int>` |
| 1 | `location` | `DIRECT@0x1009d737c` | **`EbookLocation`** |
| 2 | `bookmarks` | `Say` + `DIRECT@0x1009d7830` + `G` | `Array<?>` |

- 布局：`Int?` @0（9 B，stride 16）⇒ 下一字段对齐到 **0x10**；`EbookLocation` @0x10（size 0x41 / stride 0x48）⇒ 0x10+0x48 = **0x58**；`Array` @0x58（8 B）⇒ **size 0x60**。
- 与 B 段现场逐条对上（`0x100036158..0x1000361a4`）：
  - `ldp q0,q1,[x8,#0x40]` + `stp → x19+0x350`、`ldr x9,[x8,#0x60]` + `str → x19+0x370`、`ldp q0,q1,[x8]` → `x19+0x310`、`ldp q1,q0,[x8,#0x20]` → `x19+0x330` ⇒ 从 `view._state` 复制 **0x68 B**（0x00..0x68 全覆盖）。
    ⇒ 0x68 = 8（State 头）+ 0x60（`EbookReadingState`）⇒ **`SwiftUI.State<T>` 尺寸 = 8 + stride(T)**（与 §4 的 24 B = 8 + 16、以及 State<Int> 16 B = 8+8 一致）。
  - getter（x8 = 结果缓冲 `x19+0x2a0`、x20 = self = `x19+0x310`）之后，从 **`x19+0x2b0`（= value+0x10）** 起拷 0x30 B 到 `x29-0xb0`、从 `x19+0x2d0`（value+0x30）拷 0x20 B 到 `x29-0x90`、`ldrb [x19,#0x2f0]`（value+0x50）到 `x29-0x70` ⇒ 拷的是 **`value+0x10` 起 0x41 B**，正是 `EbookReadingState.location`。
  - 然后 `sub x0,x29,#0xb0; mov x1,x26; bl 0x10001b9c4` ⇒ `bl` 的就是 `EbookLocation.==`。
  ⇒ B 段语义精确化：**`if view._readerReady && view._state.wrappedValue.location != loc { view._openingPageHasChanged = true }`**。

（另：`EbookPreviewView._location`（字段 5）= `State<EbookLocation>`，`r320_typeref.py 0x1009d7e5c` 输出 `[ 5] _location BIND(State)yDESC(EbookLocation kind=17)G`，与本节的 `EbookLocation` 描述符同一目标。）

---

## 4. LPV 三处理器之一：`0x10005f0ac`（onError 目标，闭合 U-3 的一半）

`r326_dump.py 0x10005f0ac 0x10005f130`（32 条，`span=132 expect=33` 即 32 条指令 + 1 条 ret 未列）：

```
10005f0ac  sub  sp, sp, #0x60
10005f0b0/0b4/0b8  保存 x22/x21/x20/x19/x29/x30
10005f0c0  mov  x19, x2        ; x2 = 捕获的 EbookPreviewView（跳板 0x1000c2ad4 传进来的）
10005f0c4  mov  x20, x1        ; x1 = 入参第 2 字（String._object）
10005f0c8  mov  x21, x0        ; x0 = 入参第 1 字（String._countAndFlags）
10005f0cc  mov  x0, #0x0
10005f0d0  bl   0x1000b7a60    ; EbookPreviewView 元数据访问器
10005f0d4  ldrsw x8, [x0, #0x28]   ; ★ 槽 6： (0x28-0x10)/4 = 6 → 字段 6
10005f0d8  add  x8, x19, x8
10005f0dc  ldr  x9, [x8, #0x10]    ; 24 B State 副本 的第 3 字
10005f0e0  ldr  q0, [x8]           ; 16 B
10005f0e4  str  q0, [sp, #0x10]
10005f0e8  str  x9, [sp, #0x20]
10005f0ec  stp  x21, x20, [sp]     ; newValue = (x0,x1) = Swift String 两个字
10005f0f0  mov  x0, x20
10005f0f4  bl   0x100976d18        ; swift_bridgeObjectRetain(String._object)
10005f0f8/0fc  adrp/add x0 → 0x100b6ec40   ; 类型元数据缓存槽
10005f100/104  adrp/add x1 → 0x10097db80   ; 记录（raw: 02 bb eb 0b 00 79 53 53 53 67 47 00 → "…ySSSgG"）
10005f108  bl   0x1000260c8        ; → State<String?> 的元数据
10005f10c  mov  x1, x0             ; x1 = md
10005f110  mov  x0, sp             ; x0 = newValue 缓冲
10005f114  add  x20, sp, #0x10     ; x20 = swiftself = 上面那 24 B State 副本
10005f118  bl   0x1009740f0        ; SwiftUI.State.wrappedValue.setter
10005f11c..128  收栈返回
```

**结论**：
- 字段 6 = **`EbookPreviewView._errorMessage: State<String?>`**（`r320_typeref.py 0x1009d7e5c` 的 `[ 6] _errorMessage BIND(_$s7SwiftUI5StateVMn)ySSSgG`，同一槽 `md+0x28`）。
- 24 B 的字段副本 = 8（`State` 头）+ 16（`String?` 两字）⇒ 与 §3 的 `State<T>` = 8 + stride(T) 一致。
- 入参是 **一个 Swift `String` 的两个字**（不是 `any Error`）：`swift_bridgeObjectRetain` 只对第 2 字（`_object`）调用，正是 String 复制的标准动作。
- ⇒ `LPV.onError = { [previewView] msg in previewView._errorMessage = msg }`。
- 调用契约小注：`0x1009740f0`（`$s7SwiftUI5StateV12wrappedValuexvs` 的通用化跳板）在本二进制里统一按 **x0 = newValue 缓冲、x1 = 类型元数据、x20 = swiftself（State 本体地址）** 被调用（同一模式见 B 段 `100036200 add x0,x19,#0x230 … mov x1,x27 ; bl 0x1009740f0`）。

**未做**：`0x10005e840`（onNavigate 目标，0x86c B／439→约 550 条指令）本轮**未展开**（时间用在主攻 1 与任务链上），仍留 U-A。

---

## 5. A 段：`0x10002d448`（盒构造）与 `0x10002d510`（commit 闭包）

### 5.1 `0x10002d448`（0xc8 B）逐条

```
10002d458  mov  x21, x0         ; x21 = 入参（A 段传 x19+0x310 = 一份 16 B 的 State 副本）
10002d45c  mov  w0, #0x110      ; 272 B
10002d460/464  adrp/ldr → GOT[0x100b1da18]   ; 判 allocator hook
10002d46c  mov  w1, #0x3b36 ; 10002d470 bl 0x100976d6c  ; swift_coroFrameAlloc(0x110, 0x3b36)
10002d478  bl   0x1009768a4     ; 否则 malloc(0x110)
10002d47c  mov  x19, x0
10002d480  str  x0, [x21]       ; ★ 把新盒指针写回入参 State 槽的第 0 字
10002d484  mov  x0, #0x0 ; 10002d488 bl 0x1000a1a40   ; EbookReaderView md
10002d48c  ldrsw x8, [x0, #0xcc]  ; ★ 槽 47 = EbookReaderView._searchReturnWindow
10002d490  add  x8, x20, x8       ; x20 = 入参 swiftself = &EbookReaderView
10002d494..4b0  把该字段 0x38 B 拷到 盒+0xd0..+0x108   (4 组 stp/str)
10002d4b4..4c0  同一份 0x38 B 再拷一次到 盒+0x00..+0x38
10002d4c4  bl   0x100977048     ; swift_retain(x0 = 字段 +0x30 那个字)
10002d4c8  mov  x0, x20 ; 10002d4cc bl 0x100976d18  ; swift_bridgeObjectRetain(字段 +0x28 那个字)
10002d4d0..4e0  bl 0x1000260c8(0x100b7d130, 0x10097bf18)  ; 字段 47 的类型元数据
10002d4e4  str  x0, [x19, #0x108]           ; 盒+0x108 = 类型元数据
10002d4e8  add  x8, x19, #0x70              ; getter 结果缓冲 = 盒+0x70
10002d4ec  mov  x20, x19                    ; swiftself = 盒
10002d4f0  bl   0x1009740e4                 ; State.wrappedValue.getter(self=盒, result=盒+0x70)
10002d4f4/4f8  adrp/add x0 → 0x10002d510
10002d4fc  add  x1, x19, #0x70
10002d500..508  收栈返回 (x0 = 0x10002d510, x1 = 盒+0x70)
```

⇒ 事实层面：**分配 0x110 B 盒；把 `view._searchReturnWindow`（字段 47，0x38 B）拷两份（`+0x00` 与 `+0xd0`）；retain 其中两个字；把字段 47 的类型元数据存 `+0x108`；调一次 `State.wrappedValue.getter`（self = 盒，结果写 `盒+0x70`）；返回 `(fn=0x10002d510, ctx=盒+0x70)`（一个 2 字 thick 闭包）。**
推测（标注）：盒本身充当一份「局部 State 镜像」：`盒+0x00` 是 `State._value`，`+0x38`/`+0xa0` 是提交区，`+0xd0` 是暂存区，`+0x108` 是类型元数据，`+0x70` 既是 getter 结果又是闭包上下文起点。

### 5.2 `0x10002d510`（0xbc B）逐条

```
10002d524  ldr  x19, [x0]        ; ★ x19 = *(x0) = 盒指针（x0 = A 段 x19+0x310 的 State 副本）
10002d528  mov  x20, x19
10002d52c  ldp  q0, q1, [x19, #0xd0]   ; 暂存区 0x20 B
10002d530  str  q0, [x20, #0x38]!      ; → 盒+0x38（x20 变成 盒+0x38）
10002d534  mov  x8, x19
10002d538  ldr  q0, [x8, #0x70]!       ; 盒+0x70（x8 变成 盒+0x70）
10002d53c  mov  x23, x19
10002d540  str  q0, [x23, #0xa0]!      ; → 盒+0xa0（x23 变成 盒+0xa0）
10002d544  ldp  x8, x0, [x19, #0x90]   ; x8 = 盒[0x90]（元数据）, x0 = 盒[0x98]（可选引用）
10002d548  ldp  x21, x24, [x19, #0x100]  ; x21 = 盒[0x100], x24 = 盒[0x108]（类型元数据）
10002d54c  ldp  x9, x22, [x19, #0xf0]    ; x9 = 盒[0xf0], x22 = 盒[0xf8]
10002d550  stur q1, [x19, #0x48]         ; 暂存区后 0x10 B → 盒+0x48
10002d554  stp  x9, x22, [x19, #0x58]
10002d558  str  x21, [x19, #0x68]
10002d55c  ldr  q0, [x19, #0x80] ; 10002d560 str q0, [x19, #0xb0]   ; 盒+0x80 → 盒+0xb0
10002d564  stp  x8, x0, [x19, #0xc0]     ; 盒[0x90]/[0x98] → 盒[0xc0]/[0xc8]
10002d568  tbz  w1, #0x0, 0x10002d598   ; ★ w1 bit0 == 0 → 跳过额外 retain
10002d56c  bl   0x100976d18     ; (w1&1)!=0 分支：swift_bridgeObjectRetain(x0 = 盒[0x98])
10002d570  mov x0, x23 ; 10002d574 mov x1, x24 ; 10002d578 bl 0x1009740f0  ; State.wrappedValue.setter(x0=盒+0xa0, x1=盒[0x108], x20=self=盒+0x38)
10002d57c  mov x0, x22 ; 10002d580 bl 0x100976d00   ; swift_bridgeObjectRelease(盒[0xf8])
10002d584  mov x0, x21 ; 10002d588 bl 0x100977030   ; swift_release(盒[0x100])
10002d58c  ldr x0, [x19, #0x98] ; 10002d590 bl 0x100976d00  ; 仅该分支：swift_bridgeObjectRelease(盒[0x98])
10002d594  b   0x10002d5b4
10002d598  mov x0, x23 ; 10002d59c mov x1, x24 ; 10002d5a0 bl 0x1009740f0  ; w1&1==0 分支：同一个 setter，不做额外 retain
10002d5a4..5b0  swift_bridgeObjectRelease(盒[0xf8]) ; swift_release(盒[0x100])
10002d5b4  mov x0, x19
10002d5b8..5c4 收栈
10002d5c8  b   0x1009767b4     ; ★ 尾调 free(盒)
```

⇒ 事实层面：**把 `盒+0xd0` 起的暂存区搬到 `盒+0x38`、把 `盒+0x70` 搬到 `盒+0xa0`、把 `盒+0x80` 搬到 `盒+0xb0`、把 `盒+0x90/0x98` 搬到 `盒+0xc0/0xc8`；随后 `SwiftUI.State.wrappedValue.setter(newValue=盒+0xa0, md=盒[0x108], self=盒+0x38)`；释放两个旧引用；最后 `free(盒)`。`w1` 的 bit0 只影响「是否对 `盒[0x98]` 多做一次桥接 retain、以及是否多释放一次」。**
- 解释（推断，标注）：这套是「一次性 commit 闭包」——它把构造期算好的值（`盒+0xd0..` 区）提交进 State（`盒+0x38` 作为 State 本体），成功后自毁（`free`）。
- A 段调用现场（`0x1000360b0..0x1000360e4`，本轮复核）：
  ```
  1000360b0  bl   0x10002d448        ; → x0 = 0x10002d510, x1 = ctx(盒+0x70)
  1000360b4  mov  x28, x0            ; x28 = 闭包 fn
  1000360b8  ldr  x8, [x1, #0x28]    ; ★ ctx+0x28 = 盒+0x98（可选引用）：为空则不调限流器
  1000360bc  cbz  x8, 0x1000360f8    ; 空 → 直接 blr x28（1000360f8: add x0,x19,#0x310 ; mov w1,#0 ; blr x28）
  1000360c0  mov  x20, x1            ; swiftself = ctx → 给下面的 0x1001a5010
  1000360c4  cmp  x21, #0x1 ; 1000360c8 csinc x2, x21, xzr, gt   ; x2 = max(pageCount, 1)
  1000360cc  mov  x0, #0x0 ; 1000360d0 mov x1, x27               ; 代次=0 ; loc.index
  1000360d4  bl   0x1001a5010        ; 6.0 个百分点限流判据 → Bool
  1000360d8  mov  x20, x0            ; x20 = Bool 结果（★ 不是 swiftself；0x10002d510 不使用 x20 作 swiftself，只用 x0/w1）
  1000360dc  add  x0, x19, #0x310
  1000360e0  mov  w1, #0x0
  1000360e4  blr  x28                ; 0x10002d510(&State 副本, 0)
  1000360e8  tbnz w20, #0x0, 0x100036104   ; 限流命中 → 跳过重建
  1000360ec  mov  x20, x24 ; 1000360f0 bl 0x100043bfc               ; 否则重建/落盘
  ```
  ⇒ 更正：x20 在 `blr x28` 处已被 `mov x20,x0` 复写成 Bool 结果，`0x10002d510` **不读 x20**（其本体只出现 `mov x20,x19` 之类的局部用法），所以「swiftself 被破坏」的疑虑不成立。

---

## 6. `0x1000c8334`（0x29c B）= `swift_task_create` 的类型化包装（闭合 U-4）

入口：x0 → x25、x1 → x21、x2 → x22、x3 → x23、x4 → x19（D 段实参 = `0, 0, alloca#2, 0x10097c810, ctx`）。

```
1000c8368..8380  bl 0x1000260c8(0x100b6e2f0, 0x10097b470)   ; 记录 = "ScPSg" = Optional<TaskPriority>
1000c8384..83a8  取 VWT+0x40(Size) → ___chkstk_darwin → alloca(x20)
1000c83ac..83bc  bl 0x100029c5c(x0=x22, x1=x20, x2=cache, x3=rec) ; VWT+0x10 initializeWithCopy：把入参 x2 的 Optional<TaskPriority> 拷进 alloca
1000c83c0/3c4    bl 0x10097508c        ; $sScPMa = TaskPriority 元数据访问器 → x24
1000c83d0        ldr x8,[x27,#0x30]    ; VWT+0x30 = getEnumTagSinglePayload
1000c83d4..83e0  blr x8 (x0=x20, w1=1, x2=x24)  → x26 = tag
1000c83e8        mov x0,x19 ; bl 0x100977048   ; swift_retain(ctx)
1000c83f0        cmp w26,#0x1 ; b.ne 0x1000c8418
   tag==1（nil）: 1000c83f8..840c bl 0x100029a38 (VWT+0x08 destroy) 销毁 alloca；w24 = 0x1c00
   tag!=1（有值）: 1000c8418 bl 0x100975080  ; $sScP8rawValues5UInt8Vvg = TaskPriority.rawValue 取器
                   1000c8420 ldr x8,[x27,#0x8] ; VWT+0x08 destroy → blr x8
                   1000c8430 mov w24,#0x1c00 ; 1000c8434 bfxil x24,x26,#0,#8   ; ★ w24 低 8 位 = 优先级 rawValue
1000c8438        ldp x27,x26,[x19,#0x10]   ; ctx+0x10 = MainActor.shared, ctx+0x18 = 协议见证表
1000c8440        ... swift_unknownObjectRetain / swift_release(ctx)
1000c8450..8470  swift_getObjectType → bl 0x100975008 ($sScA15unownedExecutorScevgTj Actor.unownedExecutor) → (x20,x26) 两字执行器
1000c8474        cbz x21, 0x1000c84d4     ; ★ D 段 x21=0 → 走这条
1000c8478..8488  另一支：bl 0x100974b34 ($sSS11utf8CStrings5ContiguousArrayVys4Int8VGvg) ; x25 = 结果 ; x28 = 结果+0x20
1000c848c..84a0  swift_allocObject(0x100b220798, 0x20, 7)
1000c84a4        stp x23, x19, [x0, #0x10]   ; 上下文 +0x10 = x3, +0x18 = x4
1000c84d4        … bl 0x100029a38 (destroy 入参的 Optional<TaskPriority>)        ← ★ D 段实际路径
1000c84ec..84fc  swift_allocObject(0x100b220770, 0x20, 7)
1000c8504        stp x23, x19, [x0, #0x10]
1000c8508        cbz (x26|x20) → 执行器为空则 x1=0，否则把 16 B 执行器结构放到栈上 x1=&…
1000c8594/8598  ldr x8,[0x100b1d958]   ; = _$sytN（`()` 的类型元数据）
1000c859c/85a0  add x3 = 0x10097d370   ; ★ 传下去的 function 是 __TEXT,__const 的 {rel32,len} 记录
1000c85a4        add x2, x8, #0x8      ; x2 = $sytN + 8
1000c85a8        mov x0, x24           ; x0 = 0x1c00 | priority
1000c85ac        bl 0x1009770cc        ; ★ swift_task_create（stubmap 实测）
1000c85b0..    收栈返回（x0 = 新 Task）
```

- `0x1009770cc` 的 stub 字节 `30 0d 00 f0 | 10 d2 40 f9 | 00 02 1f d6`（adrp/ldr/br），`stubmap.json[0x1009770cc] = swift_task_create`。
- 关键旁证：`0x10097d370` / `0x10097d378` 落在 `__TEXT,__const`（`0x100979200 + 0x2f503`），**不是代码**。它们是 8 B 记录 `{i32 rel32 到函数起始, u32 0x20}`：`0x10097d370 + (-8942424) = 0x1000f6018`（`r176_fstarts` 命中）、`0x10097d380 + (-8942652) = 0x1000f5f44`。全量扫 `bl 0x1009770cc` 共 **63** 个调用点；抽检另一处 `0x10005844c`（同族包装 `0x100058...`）：`100058430/434 ldr x8,[0x100b1d958]`($sytN)、`10005843c add x2,x8,#0x8`、`mov x0,x24`、`mov x3,x21`（寄存器传函数/记录指针）、`mov x4,x19` ⇒ **5 参形态一致、x2 恒为 `$sytN+8`**。
- ⇒ **`0x1000c8334(x0, x1, x2, x3, x4)` = 「`Task<…>(priority: x2, operation: x3 with context x4)`」的通用化包装**：`x2` 是 `Optional<TaskPriority>`，`x3/x4` 被打进一个 0x20 B 转接上下文，最后交给 `swift_task_create`。D 段调用 = `Task(priority: nil, operation: <fn=0x10097c810, ctx=ctx>)`，并把返回的 `Task` 写回 `view._saveTask`。
- `0x100975098` 起的 stdlib thunk 区（0x100975000..0x100975150）也顺带确认了本节用到的所有符号名（`$sScPMa`/`$sScMMa`/`$sScT6cancelyyF`…）。

---

## 7. D 段三次 GOT 载入（U-12，闭合）与 `ScP`（U-2，闭合）

### 7.1 D 段现场（本轮重跑 `0x100036434..0x1000365b4`）

```
100036434  ldrsw x8,[x25,#0x7c]        ; 槽 27 = _saveTask
100036438  add  x8,x24,x8
10003643c  ldp  x9,x28,[x8]            ; 16 B State 副本（State 头 8 + Optional<Task> 8）
100036440  str  x9,[x19] ; 100036444 stp x9,x28,[x19,#0xf0]
100036448..458  bl 0x1000260c8(0x100b6ec50, 0x10097be80)
100036468  bl   0x1009740e4            ; State.wrappedValue.getter
10003646c  ldr  x20,[x19,#0x80]        ; 旧 Task（0 = 无）
100036470  cbz  x20,0x1000364a0
100036474/478  adrp/ldr x8 ← [0x100b1d958] = _$sytN
10003647c/480  adrp/ldr x2 ← [0x100b1d700] = _$ss5NeverON
100036484/488  adrp/ldr x3 ← [0x100b1d708] = _$ss5NeverOs5ErrorsWP
10003648c  add  x1, x8, #0x8           ; x1 = $sytN + 8
100036490  mov  x0, x20
100036494  bl   0x1009750bc            ; $sScT6cancelyyF = _Concurrency.Task.cancel()
100036498  mov  x0, x20 ; 10003649c bl 0x100977030   ; swift_release(旧 Task)
```

**U-12 的答案**：这三次载入是 `Task<Void, Never>.cancel()` 的**泛型实参三件套**，不是死代码：
- `_$sytN` = `()`（Void）的类型元数据；`+0x8` 偏移是编译器对「元数据取址」的写法（同一 `$sytN+8` 在 `0x1000c8334` 里当 `swift_task_create` 的 `futureResultType` 传入，见 §6 的 `1000c85a4`）。
- `_$ss5NeverON` = `Swift.Never` 的类型元数据（`O`=enum 名义类型，`N`=metadata）。
- `_$ss5NeverOs5ErrorsWP` = `Swift.Never : Swift.Error` 的 **协议见证表**（`WP` = witness table for protocol）。
- 横向验证：全量扫 `bl 0x1009750bc` 共 **173** 个调用点，**每一个**前面都是完全相同的三件套（例：`0x10002f808..0x10002f828`、`0x1000358d8..0x1000358f8`、`0x100043e7c..0x100043e9c`），0 例外 ⇒ 这是 `Task.cancel()` 的标准调用序列。
- 顺带：`_saveTask` 的类型记录 `0x10097be80` = `02 9f ec 0b 00 | 79 | 53 63 54 ("ScT") | 79 | 79 74 ("yt" = Void) | <typeref → Never> | 47 | 53 67 ("Sg" = Optional) | 47 | 00` ⇒ **`SwiftUI.State<Task<Void, Never>?>`**，与上面的三件套自洽。

### 7.2 `ScP` = `_Concurrency.TaskPriority`

判据（全部来自 `stubmap.json` 的实符号名 + 本二进制内的调用现场）：

| 符号 | 拆解 | 结论 |
|---|---|---|
| `$sScPMa` | `Sc`=`_Concurrency`、`P`=类型名缩写、`Ma`=metadata accessor | 类型 `ScP` 的元数据访问器 |
| `$sScP13userInitiatedScPvgZ` | `13userInitiated`（13 字符） + 返回 `ScP` + `vgZ`（静态取值器） | `ScP.userInitiated: ScP` |
| `$sScP7utilityScPvgZ` | 同上 | `ScP.utility: ScP` |
| `$sScP8rawValues5UInt8Vvg` | `8rawValue`(8 字符) + `s5UInt8V`(Swift.UInt8 名义类型) + `vg` | `ScP.rawValue: Swift.UInt8` 取器 |

- 三点只匹配 `_Concurrency` 中的 **`TaskPriority`**（`RawRepresentable` 且 `rawValue: UInt8`，并有 `userInitiated`/`utility` 等静态值）。
- 现场自洽：`0x1000c83cc..0x1000c8434` 用 `ScPSg`（`Optional<TaskPriority>`）+ `VWT+0x30 getEnumTagSinglePayload(buf,1,md)` 判「是否给了优先级」、用 `rawValue` 取器把 rawValue 塞进 `w24` 的低 8 位，并把 `0x1c00` 作为高位（task options/优先级编码）。
- D 段：`$sScPMa` → `VWT+0x38 storeEnumTagSinglePayload(alloca#2, 1, 1)` = 把 `Optional<TaskPriority>` 置 **nil**（「不指定优先级」）。
- **判据留痕**：`_Concurrency.TaskPriority` 是 stdlib 符号，其 demangle 结果无法在本机用工具验证（`/usr/local/bin/swift` 是 iOS 可执行文件，iSH 里 `Exec format error`：`timeout: failed to run command '/usr/local/bin/swift': Exec format error`）。因此上述映射属「按 mangling 规则逐字符解析 + 三处符号交叉 + 调用现场自洽」的强推断；**stdlib 官方全名（含模块前缀）保留在未证实 U-B**，但「`ScP` 带 `rawValue: UInt8`、静态 `userInitiated`/`utility`、被当 Optional 用」这些**二进制事实是已证**。

---

## 8. `_saveTask` 任务闭包链：`0x10097c810` 到底是什么（U-6 部分闭合）

### 8.1 `0x10097c810` 不是函数

- `full.asm` 只覆盖 `__TEXT,__text`（`0x100004000..0x100971bf4`）+ `__stubs`（到 `0x100977348`）；`0x10097c810` 落在 `__TEXT,__const`（`0x100979200..0x1009c8703`）。
- 直接读字节 + `objdump -D -b binary -m aarch64 --adjust-vma=0x10097c810`：全部是数据（`.inst 0xff739fdc ; undefined` 之类），邻居是 `EbookPrepared` / `EbookPre...` / `EPUBManifest...` / `EbookPreviewView` 等反射串。
- 该表是 8 B 一格的**相对指针记录**：`{i32 rel32（基准=自身）, u32 附加字段}`，rel32 一律指向函数起始（`r176_fstarts` 命中）：

| 记录地址 | rel32 | 目标函数 | 第 2 字 |
|---|---|---|---|
| `0x10097c810` | -9199652 | `0x1000b67ec`（0x88 B） | 0x20 |
| `0x10097c818` | -9592076 | `0x100056b0c`（0xe4 B） | 0x240 |
| `0x10097c820` | -9196892 | `0x1000b72c4` | 0x20 |
| `0x10097d348` | -8978976 | `0x1000ed128` | 0x20 |
| `0x10097d370` | -8942424 | `0x1000f6018`（0x70 B） | 0x20 |
| `0x10097d378` | -8942432 | `0x1000f6018` | 0x20 |
| `0x10097d380` | -8942652 | `0x1000f5f44`（0xb0 B） | 0x20 |
| `0x10097d418` | -8978916 | `0x1000ed234` | 0x80 |

### 8.2 四级链路

```
swift_task_create(function = 记录 0x10097d370, context = {+0x10=0x10097c810, +0x18=ctx})
  └─ 目标 0x1000f6018（0x70 B，task 入口转发器）
       1000f6034  ldp x21, x20, [x20, #0x10]   ; x21 = 记录指针 0x10097c810，x20 = 原 ctx
       1000f6038..6044  adrp/add x23 → 0x10097d348 ; ldr w0,[x23,#4] ; bl 0x1009770c0 (swift_task_alloc)
       1000f605c  ldrsw x9, [x23]             ; rel32
       1000f6060  add x3, x9, x23             ; → 0x1000ed128
       1000f6064..6070  mov x0,x19 ; x1,x2 = 原两字
       1000f6084  br  x3                       ; 转发到 0x1000ed128
  └─ 0x1000b67ec（0x88 B，真正读闭包捕获的入口）
       1000b6808  mov x19, x0
       1000b6810  bl 0x1000a1a40              ; EbookReaderView md
       1000b6814..6820  VWT+0x50 Flags → 算内联偏移 x24
       1000b6824  ldp x21, x23, [x20, #0x10]  ; x21 = MainActor.shared，x23 = 见证表
       1000b6828/682c  ldr w0,[0x10097c80c]   ; 取 async 帧尺寸常量
       1000b6830  bl 0x1009770c0              ; swift_task_alloc
       1000b6838/6844  stp x22, 0x1000c63ac, [x0]   ; 帧链
       1000b6848  add x3, x20, x24            ; ★ 捕获的 EbookReaderView（内联在闭包上下文里）
       1000b684c..6858  x0=x19, x1=x21, x2=x23
       1000b6870  b  0x10005b664              ; 尾调
  └─ 0x10005b664（0xb8 B，async 序幕）
       10005b67c  str  x3, [x22, #0x10]       ; 存 &EbookReaderView
       10005b684  bl   0x100975a7c            ; $ss15ContinuousClockVMa（ContinuousClock）
       10005b6a0  bl   0x1009770c0            ; swift_task_alloc(n)
       10005b6a8  bl   0x10097505c            ; $sScMMa  (MainActor)
       10005b6c0  bl   0x100975050            ; $sScM6sharedScMvgZ (MainActor.shared)
       10005b6e0  bl   0x100026200            ; 协议见证表缓存
       10005b6ec  bl   0x100975008            ; $sScA15unownedExecutorScevgTj（Actor.unownedExecutor）
       10005b718  b    0x100977114            ; swift_task_switch(0x10005b71c, executor, …)
  └─ 0x10005b71c（0x84 B，任务体）
       10005b730  ldr x8, [x22, #0x28]
       10005b734  bl  0x100975fa4             ; $ss5ClockPss010ContinuousA0VRszrlE10continuousADvgZ = ContinuousClock.continuous
       10005b738..74c  ldr w9,[0x10097d418] ; add x1,x9,x8  → 0x1000ed234 ; bl swift_task_alloc
       10005b760  stp x22, 0x10005b7a0, [x0]
       10005b768..77c  x8 = 0x06F05B59D3B20000 (= 500 000 000 000 000 000) → x0 = x8
       10005b780..78c  x1=x2=x3=0, w4=1, x5=目标(0x1000ed234) ; br x5
```

- **结论（事实）**：`0x10097c810` 是「async 函数指针记录」，其函数体是 `0x1000b67ec`；`0x1000b67ec` 把闭包捕获的 `EbookReaderView`（内联在上下文内）+ `MainActor.shared`/见证表 一起交给 `0x10005b664`；`0x10005b664` 是新版编译器生成的 **async 序幕**，`swift_task_switch` 到 MainActor 后进入任务体 `0x10005b71c`；任务体里先用 `ContinuousClock.continuous`，再带一个 5e17 的常量尾调 `0x1000ed234`，随后继续 `0x10005b7a0`（下一次恢复点）。
- ⇒ **`_saveTask` 任务体 = 「挂到 MainActor 上、以 ContinuousClock 计时的异步保存流程」**，入口链已定名到函数级；`0x1000ed234` / `0x1000ed128` / `0x10005b7a0` 的具体内容**未展开**（未证实 U-E）。
- 常量 0x06F05B59D3B20000 = 500000000000000000；若按 `Duration` 的 attoseconds 解释 = 0.5 s（**推断**，未证实 U-F）；也可能是别的语义（比如位模式常量）。

---

## 9. 更正

| # | 位置 | 更正内容 | 证据 |
|---|---|---|---|
| **C1** | 补证 14 §1.5 / §0 第 3 行（「`+0x10` 第二个 Double、`+0x18` 一个 Bool 标志；`0x10001b9c4` 只比四个字段」） | 实为 **`chapterFraction: Double?`（载荷 `+0x10`、Optional tag `+0x18`）**；且 `0x10001b9c4` 并不止于 `+0x18`，它一直比到 `+0x40`：`+0x20/+0x28` = `fragment: String?`（含 `bl 0x100975ea8` 小串比较）、`+0x30/+0x38` = `pdfPoint` 的两个 Double、`+0x40` = 其 tag。⇒ 该函数 = `EbookLocation.==`（5 字段全比）。 | §1.4（`10001ba0c..10001ba7c`、`10001ba98..10001bab4`） |
| **C2** | 补证 14 §1.3 / §1.4（「`ldrb w8,[x24,x8]` = `view.book.format.rawValue`」） | 该字节是 **`BookFormat` 的 tag（case 序号）**，不是 String/Int 的 rawValue；随后那条「case → 全大写短串」的阶梯是某个把 case 映射到 `"TXT"/"PDF"/"EPUB"/"MD"/"MOBI"/"AZW"/"AZW3"` 的 `switch`（属性名未证实）。依据：`BookFormat` 的 7 个 case 名全为小写（`txt/pdf/epub/markdown/mobi/azw/azw3`），而阶梯返回的是全大写串且 `markdown→"MD"`；FieldDescriptor 的 7 条 `trel=0` 只说明无关联值（raw value 本身不落在 FieldDescriptor 里）。 | §2 |
| **C3** | 补证 14 §1.5（`view._state` 类型未定，只按 0x68 B 复制） | `_state` = **`SwiftUI.State<EbookReadingState>`**，`EbookReadingState` 3 字段（`printCompatibilityVersion: Int?` / `location: EbookLocation` / `bookmarks: Array<…>`），`location` 在 value 的 `+0x10`；B 段比较 = `state.location == loc`。`State<T>` 尺寸 = **8 + stride(T)**（State<Int>=16、State<String?>=24、State<EbookReadingState>=0x68 三处自洽）。 | §3 |
| **C4** | 补证 14 §1.4（「`blr x28` 时 swiftself = ctx，x20 被 `mov x20,x0` 破坏」的暗示） | `0x10002d510` **不读 x20**（本体只把它当普通寄存器：`mov x20,x19` / `str q0,[x20,#0x38]!`），只吃 `x0`（State 副本地址）与 `w1`（bit0 分支标志）。 | §5.2 |
| **C5** | 补证 14 §1.7（「`bl 0x1000c8334(0,0,alloca#2,0x10097c810,ctx)` 启动任务」中的 x3 语义） | `0x10097c810` **不是函数指针**，而是 `__TEXT,__const` 的 async 函数指针记录；`swift_task_create` 的 function 实参是另一条记录 `0x10097d370`/`0x10097d378`（→ `0x1000f6018`）。`0x1000c8334` 的第 3 参被放进转接上下文 `+0x10`。 | §6、§8 |
| **C6** | 补证 14 §0 第 6 行（「`bl 0x1009750bc` … x1/x2/x3 是泛型实参（推测）」） | 由推测**升级为已证**：173/173 个 `Task.cancel()` 调用点都带同一 trio（`$sytN+8` / `$ss5NeverON` / `$ss5NeverOs5ErrorsWP`）；`_saveTask` 的类型记录 `0x10097be80` 明写 `State<Optional<Task<Void, Never>>>`。 | §7.1 |
| **C7** | 补证 14 §0 第 2 行（「枚举 0..5 映射 … 其它→"AZW3"」） | 实际 **7 个 case**（0..6）：`txt/pdf/epub/markdown/mobi/azw/azw3`；"其它→AZW3" 只是编译器把「最后一个 case」放到 `else` 分支的代码生成结果（7 例全覆盖，无「其它」）。 | §2 |

---

## 10. 未证实 / 下一步

| # | 项 | 现状 | 下一步 |
|---|---|---|---|
| **U-A** | `0x10005e840`（onNavigate 目标，0x86c B）本体 | 本轮**未做**（时间给了主攻 1/2 的其余部分）。已知它是 `EbookPreviewView` 的方法，x0 = 实参，x20 = &捕获的 EbookPreviewView。 | `r326_dump.py 0x10005e840 0x10005f0ac` + `r330_ann.py`；重点看它是否写 `_location`（字段 5，`State<EbookLocation>`，槽 `md+0x24`）。 |
| **U-B** | `ScP` 的 stdlib 官方全名 | 已证「带 `rawValue: UInt8`、静态 `userInitiated`/`utility`、VWT 当 Optional 用」；`TaskPriority` 是按 mangling 规则解析的结论，本机无可用 demangler 复核（`/usr/local/bin/swift` 在 iSH 里 `Exec format error`）。 | 在 macOS 侧用 `xcrun swift-demangle '$sScPMa' '$sScP8rawValues5UInt8Vvg'` 复核；或在 `/tmp/txtr/r228_demangler.cpp` 基础上交叉编译一个 CLI（本轮未做）。 |
| **U-C** | 本二进制 ContextDescriptor 的 kind 数值含义（struct=0x11、enum=0x12） | 观测自 3 处 struct（EbookLocation/EbookReadingState/Book/CGPoint）与 1 处 enum（BookFormat）；`r271_enum.py`/`r320_typeref.py` 的旧 KIND 表把它们标成 Tuple/Function。 | 用 `Class`（若有）与 `Optional` 各取一个描述符对照；或查 Swift 6 ABI 的 `ContextDescriptorKind`。 |
| **U-D** | onMove 里那条「case → 全大写短串」的 `switch` 属于哪个属性 | 只证 case 名（小写）与返回串（大写、`markdown→"MD"`）不一致。 | 找 `BookFormat` 的其它访问器（`AccessFunction → 0x1001d3314` 之外的同族小函数），或查 `0x100b6e...`/名字串附近是否有 `ext`/`displayName` 之类的 reflstr。 |
| **U-E** | `0x1000ed128`、`0x1000ed234`、`0x10005b7a0`（任务链下游）与 `0x1000c63ac` | 只知道它们被 `0x1000f6018` / `0x10005b71c` 尾调或作为帧链常量。 | 依次 dump；`0x10005b7a0` 应是任务体的第二个恢复点（保存动作本体）；`0x1000ed234` 是带 5e17 常量的 async 函数（很可能是 `Task.sleep`）。 |
| **U-F** | 任务体常量 `0x06F05B59D3B20000` 的语义 | 十进制 500000000000000000；按 `Duration` attoseconds 解 = 0.5 s（推断）。 | dump `0x1000ed234`，看它是 `Duration`（16 B：seconds+attoseconds）还是单字（nanoseconds: UInt64）；注意 `br x5` 前只设了 x0 一个字 ⇒ 更像单字参数。 |
| **U-G** | `0x10002d448`/`0x10002d510` 的盒各偏移语义（0x00 / 0x38 / 0x70 / 0xa0 / 0xb0 / 0xc0 / 0xd0 / 0x108） | 已给逐条搬运事实，但每个偏移「是什么字段」未逐一定名（本轮给的是推断）。 | 找 `field 47 _searchReturnWindow` 的类型（记录 `0x10097bf18` → 解出趋型描述符）后按其字段表对号入座。 |
| **U-H** | §7.2 中 `$sytN + 8` 为何 +8 | 同一写法在 `0x1000c8334` 也出现（`add x2,x8,#0x8`）。推测 GOT 里存的是该元数据符号地址，+8 跳过头字（kind/flags）。 | 读 `__DATA_CONST.__got` 0x100b1d958 槽的绑定目标与 `__TEXT` 里 `$sytN` 符号对象的布局。 |
| **U-I** | 补证 13/14 遗留（flags bit6 官方名、Class 高位 flags、`0x100026be8` 118 处 bl 分类、CEV 两处构造定名、LPV 构造现场 4 个闭包上下文去向） | 本轮未碰，**原样留待**。 | 见补证 13 §6 / 补证 14 §5 U-7、U-8。 |

---

## 11. 本轮脚本与文件（`/tmp/txtr/`，前缀 `r334_`）

| 文件 | 作用 |
|---|---|
| `r334_onerror.txt` | `0x10005f0ac..0x10005f130` dump（32 条，§4 原文） |
| `r334_d510.txt` | `0x10002d510..0x10002d5cc` dump（§5.2 原文） |
| `r334_d448.txt` | `0x10002d448..0x10002d510` dump（§5.1 原文） |
| `r334_asec.txt` | `0x100036078..0x100036110` dump（A 段调用现场复核） |
| `r334_c8334.txt` | `0x1000c8334..0x1000c85d0` dump（§6 原文，166 行） |
| `r334_dsec.txt` | `0x100036434..0x1000365b4` dump（D 段复核，95 行） |
| `r334_taskentry.txt` | `0x1000f5f44..0x1000f6200` dump（含 `0x1000f6018` 转发器） |
| `r334_body.txt` / `r334_body2.txt` / `r334_save.txt` | `0x1000b67ec` / `0x10005b71c` / `0x10005b664` 三段闭包链 dump |
| `r334_clo.bin` / `r334_thunk.bin` | `0x10097c810` / `0x10097d370` 原始字节（证明是 `__TEXT,__const` 数据） |

复算命令（全部只读、单条 < 60 s）：

```
python3 /tmp/txtr/r271_enum.py   0x1009d737c 0x1009d9118 0x1009d7728
python3 /tmp/txtr/r264_fields.py 0x1009d737c 0x1009d7728
python3 /tmp/txtr/r320_typeref.py 0x1009d737c        # EbookLocation 5 字段类型
python3 /tmp/txtr/r320_typeref.py 0x1009d9118 2>/dev/null || python3 /tmp/txtr/r264_fields.py 0x1009d9118
python3 /tmp/txtr/r320_typeref.py 0x1009d7728        # EbookReadingState 3 字段
python3 /tmp/txtr/r320_typeref.py 0x1009d7e5c        # EbookPreviewView 8 字段
python3 /tmp/txtr/r320_typeref.py 0x1009d8f2c        # Book 27 字段（format = 字段 19）
python3 /tmp/txtr/r331_fieldmd.py                    # 生成 r331_fieldmd.json（Sg=Optional 统计用）
python3 /tmp/txtr/r330_symref.py 0x10097bed0 0x10097be80 0x10097db80
python3 /tmp/txtr/r326_dump.py 0x10005f0ac 0x10005f130
python3 /tmp/txtr/r326_dump.py 0x100036078 0x100036110
python3 /tmp/txtr/r326_dump.py 0x100036434 0x1000365b4
python3 /tmp/txtr/r326_dump.py 0x1000c8334 0x1000c85d0
python3 /tmp/txtr/r326_dump.py 0x100028350 0x1000283a8    # EbookLocation 复制器
python3 /tmp/txtr/r326_dump.py 0x10001b9c4 0x10001bab8    # EbookLocation.==
```
（`0x10097c810`/`0x10097d370` 不在 full.asm 覆盖范围内，用 `dd`/python 读字节后 `objdump -D -b binary -m aarch64 --adjust-vma=<vaddr>`。）

---

## 12. 本轮闭合小结

- **闭合 6 项**：U-1（EbookLocation 5 字段 + 布局 + `==` 全字段）、U-2（`ScP`=TaskPriority 的二进制判据）、U-4（`0x1000c8334` = swift_task_create 包装 + 5 个入参）、U-10（BookFormat 7 case + tag 1 = pdf）、U-12（三次 GOT 载入 = `Task<Void,Never>.cancel()` 泛型实参，173/173 横向验证）、U-3 的一半（`0x10005f0ac` = 写 `_errorMessage`）。
- **部分闭合 2 项**：U-6（`0x10097c810` 是 const 记录 → `0x1000b67ec` → `0x10005b664` → `0x10005b71c`），U-11/U-5（`0x10002d448`/`0x10002d510` 逐条 + 盒偏移事实，语义留推断）。
- **更正 7 项**（C1..C7）。
- **新增/留存未证实 9 项**（U-A..U-I）。

