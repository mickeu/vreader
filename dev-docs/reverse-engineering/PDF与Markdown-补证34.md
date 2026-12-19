# 静页阅读反汇编取证 · PDF 与 Markdown 补证34（第 365 轮）

> 轮次：365。承接 `PDF与Markdown-补证33.md`（346）§三「未证实」5 条，逐条专攻（每条限时 ≤8 分钟）。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 函数边界取 `r176_fstarts.json`（30460 条）；导入符号槽取 `r358_binds.json` / `r171_fixups.pkl`；dump 用 `r326_dump.py`。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；分「已证实 / 强推断 / 未证实」。
> 成稿：起始约 00:00，定稿 00:22（约 22 分钟）。本轮 5 条：**闭合 2 条**（补证33 §三.3 语言字节写点、§三.4 跳表高位槽）、**强推断 1 条**（§三.2 x0=书文件 URL）、**未证实 1 条带新负证据**（§三.5 UUID/Date VWT）、**未证实 1 条加否定判据**（§三.1 T 类型名）；另有 **5 条更正**（§三）。

---

## 一、结论汇总

| 条目（补证33 §三） | 本轮结论 | 强度 |
|---|---|---|
| 4. `0x10018a4b0` 跳表 `0x25..0xff` 非零槽 | **闭合**：跳表只有 **36 字节**（`0x10097fbb0..0x10097fbd3`，`ldrb w11,[x9,x8]` + `add x10,x10,x11,lsl #2` + `br x10`，基址 `adr x10,0x10018a4e0`）。`0x24` 以上的字节**不是本表**：`0x10097fbb0+0x24 = 0x10097fbd4`，正是相邻函数 `0x10018a6a4` 的 **256×u16 跳表**（`ldrh w11,[x9,x8,lsl #1]`，`add x9,x9,#0xbd4`）——高位槽的「非零」= 那张 u16 表字节被误读。36 槽全表逐条解出（字符串已核对） | 闭合 |
| 5. `Foundation.UUID`/`Date` VWT | **未证实（负结果已钉死）**：二者元数据是 dyld 导入符号（GOT `0x100b196b8`/`0x100b19730` = `_$s10Foundation4DateVMa`/`_$s10Foundation4UUIDVMa`，stub `0x1009727c4`/`0x100972824`），`md[-8]` 只能运行期读；镜像内 96 个含这两字段的本地类型的静态元数据全是 `size=0 flags=0x00400000` 的 metadata pattern。VWT 规则用 3 个本地真 VWT 复验通过（`md[-8]`→VWT，`+0x40` size / `+0x48` stride / `+0x50` flags / `+0x54` extra） | 未证实 |
| 3. 316 §3-② 语言枚举字节写入点 | **闭合**：该字节 = `AppLanguageStore+0x10`（唯一实例，槽 `0x100bd8c48`，唯一分配点 `0x10018b0f4`）。**写点恰 3 处**：`0x10018b8a0`（`init` `0x10018b7d8`）、`0x10018b38c`（`selection` setter `0x10018b264`）、`0x10018b49c`（`withMutation` 闭包体 `0x10018b480`）。来源 = UserDefaults **字符串**（`0x10019b6bc` 字符串 switch，`0x24→0` 由 `csel` 折掉）或已存在的 `AppLanguage` 枚举值。**无「外部整数截断」路径** | 闭合 |
| 2. `0x1000083b0` 的 x0 | **强推断：书文件 URL**：URL 组合实为 `x0.deletingLastPathComponent()` → `+ "publication-v1"(isDirectory:true)` → `+ "publication.json"` → `Data(contentsOf:)` / 3×`Data.write(to:)`。先删一层再建目录 ⇒ `publication-v1/` 是 x0 所在目录的**兄弟**，只有 x0=书文件才「每书一份缓存」 | 强推断 |
| 1. stride 0x78 Hashable 结构 T 的类型名 | **未证实**（新增两条否定判据）：`0x1001c2ed0`（`Set<T>.insert` 特化体）与哈希助手 `0x10018c3f4`/`0x10018cae8` 内**无任何类型元数据/typeref/mangled 名引用**；构造点 15 槽是纯 8B `str` | 未证实 |

---

## 二、逐条证据

### 2.1（补证33 §三.1）stride 0x78 的 `Set<T>.insert` 特化体：**无本地符号 / 无元数据引用**，T 的类型名静态不可证（本轮新增两条否定判据）

**（a）`Set<T>.insert` 特化体 `0x1001c2ed0`（356 B，`r361_name`: `0x1001c2ed0..0x1001c3034`）没有取任何类型元数据**

```
1001c2ed0  stp x24,x23,[sp,#-0x40]!   … mov x22,x20 ; mov x24,x2 ; mov x21,x1 ; mov x19,x0
1001c2ef4  ldr x20, [x20]              ; Set 对象
1001c2ef8  mov x0, x1
1001c2efc  bl  0x10018c3f4             ; ★ 仅唯一的“算法性”调用（哈希）
1001c2f00  ldr x8, [x20, #0x10]        ; count
1001c2f04  mvn w9, w1 ; and x9,x9,#1 ; adds x8,x8,x9 … b.vs 0x1001c301c   ; count+clamp 溢出检查
1001c2f18  ldr x9, [x20, #0x18]        ; capacity|flags …
```
整个函数**没有任何 `swift_getTypeByMangledNameInContext` / 类型元数据访问器 / `__swift5_typeref` 取址**；`r361_name.py` 亦显示它没有 stub 引用。⇒ 「从这个函数反解 T 名」的路在这里断了（补证33 §三.1 曾提议走这条路）。

**（b）哈希助手 `0x10018c3f4`（48 B）只对元素内部字段做操作，未见类型名**

```
10018c400  mov x19, x0
10018c404  ldr x0, [x20, #0x28]        ; ★ 元素/对象 +0x28 的一个引用字段
10018c408  mov x1, x19
10018c40c  bl  0x100976010             ; （导入 stub，objc/swift 运行时helper）
10018c410  mov x1, x0 ; mov x0, x19
10018c420  b   0x10018cae8             ; tail-call 到本地哈希计算函数
```
（判读：`0x10018cae8` 才是真正的哈希混合体；`0x10018c3f4` 只负责从元素里取一个对象字段做 hash 输入。未在此 48 B 内出现任何名称/元数据字面量。）

**（c）本轮为「T 名不可静态证」补的两条判据**

1. `0x1001c2ed0` / `0x10018c3f4` / `0x10018cae8` 全程无类型元数据引用（上面 (a)(b) 的指令原文）。
2. 构造点（`0x10001ff90..0x100020004`，逐槽 `str x26/x22/x25,[x19,#0x330/#0x338/#0x340]` … `str x0,[x19,#0x3a0]`）也是**纯 8 字节槽搬运**，15 个槽全靠指针/标量三七二十一塞进去；`0x100020004 bl 0x1001c2ed0` 三个实参 `x0=x19+0x330`（元素栈块）、`x1=x26`、`x2=0x100977000(Set)`，**没有元数据/typeref 形参**。

⇒ 结论（保持**未证实**）：T 的类型名只能从 `__swift5_typeref`（构造者 0x10001xxxx 的字段记录）或 `r358_binds.json` 的 bind 名里反查，本轮两路都未命中；判据已缩小为「0x10001f000 区间内任何 `adrp+ldr` 命中 `__swift5_typeref` 的条目 → `swift_getTypeByMangledNameInContext` 上下文串」。→ 落 §四.1。

### 2.2（补证33 §三.2）`0x1000083b0` 的 x0：URL 组合为「父目录 + `publication-v1/` + `publication.json`」⇒ 强推断「书文件 URL」（不再支持「书目录 URL」）

**（a）函数边界（`r176_fstarts`）= `0x1000083b0..0x10000a3f4`，8260 B（0x2044）**；`r361_fncalls.py 0x1000083b0 0x10000a3f4` 的 URL 类调用全集：

| 站点 | callee | 语义 |
|---|---|---|
| `0x100008808` | `0x100972434 $s10Foundation3URLV25deletingLastPathComponentACyF` | 取**父目录** |
| `0x10000883c` | `0x1009723ec $s10Foundation3URLV22appendingPathComponent_11isDirectoryACSS_SbtF` | 追加 `"publication-v1"`，`w2=1`（isDirectory=true） |
| `0x100008878` | `0x1009723f8 $s10Foundation3URLV22appendingPathComponentACSSF` | 追加 `"publication.json"` |
| `0x100008b14` | `0x100972518 $s10Foundation4DataV10contentsOf7optionsAcA3URLVh_So20NSDataReadingOptionsVtKcfC` | `Data(contentsOf: 该 URL)` |
| `0x10000999c` / `0x100009cc0` / `0x10000a0f4` | `0x1009725fc $s10Foundation4DataV5write2to7options…` | 3 次 `Data.write(to:)` |
| 另有 | `JSONEncoder`（0x100971e34/1e28/1e1c×3）、`JSONDecoder`（0x100971dec/1de0/1dd4）、`0x10001f17c`×2（补证33 §1.35 的 NSFileManager+NSJSONSerialization）、`0x1009723c8 URL._bridgeToObjectiveC`×3 |

**（b）三段 URL 组合的原文（`r365_83b0.txt` 行 278–291、306）**

```
100008808  bl  0x100972434        ; x0(书 URL).deletingLastPathComponent()  → 父目录
10000880c  mov x0, #0x7570        ; "pu"
100008810  movk x0, #0x6c62,lsl16 ; "bl"
100008814  movk x0, #0x6369,lsl32 ; "ic"
100008818  movk x0, #0x7461,lsl48 ; "at"      → x0 = "publicat"
10000881c  mov x1, #0x6f69        ; "io"
100008820  movk x1, #0x2d6e,lsl16 ; "n-"
100008824  movk x1, #0x3176,lsl32 ; "v1"
100008828  movk x1, #0xee00,lsl48 ; 小串 flag 0xEE（len 14）
100008834  mov w2, #0x1           ; ★ isDirectory = true
10000883c  bl  0x1009723ec        ; → <父目录>/publication-v1/  （目录）
...
10000885c  add x8, x8, #0x8c0 ; 0x1009a98c0  → 常量串 "publication.json"（16 字节）
10000886c  mov x0, #0x10 ; movk x0,#0xd000,lsl48  ; String 头（len=0x10）
100008878  bl  0x1009723f8        ; → <父目录>/publication-v1/publication.json
```

**（c）推断链（为什么是「书文件 URL」而不是「书目录 URL」）**

1. 代码**先 `deletingLastPathComponent`，再建 `publication-v1/`** ⇒ 派生目录是 x0 所在目录的**兄弟**。若 x0 本身是「书的目录 URL」（如 `…/<book-id>/`），先删一层会落到 `…/` 再建 `…/publication-v1` ⇒ 多本书会**共用同一个**缓存目录，与「publication.json 里装的是这本书的解析产物（JSONEncoder 3 次写、`Data(contentsOf:)` 读回）」自相矛盾。
2. 若 x0 是**书文件 URL**（`…/<book-id>/book.epub` 之类），父目录 = `…/<book-id>/`，产出 `…/<book-id>/publication-v1/publication.json` ⇒ **每本书独立缓存**，与三次 `JSONEncoder.encode` + `Data.write(to:)` + `Data(contentsOf:)` 的「生成-读取-回写」模式自洽。
3. `x1` 的格式标签（`0x1000083dc mov x23,x0`、`0x1000083d8 mov x28,x1`；`0x10000887c and w8,w28,#0xff` 再按 0..5 分支成 `TXT/PDF/EPUB/MD/MOBI/AZW3`，补证33 §1.38）与"书侧 URL"同源；`0x1000083b0` 从不调 `URL.pathExtension` / `lastPathComponent`（`r361_fncalls` 的 URL 方法全集只有上面 5 个）⇒ **x0 本身从不被读**，只被取父目录。这与「x0 = 书的文件或其目录的锚点」一致，但**决定性证据在父目录这层**（见 1/2）。

**（d）裁定**：**强推断 = 书文件 URL**（较补证33「两可」收窄；仍列 §四.2 一条残线：需要设备侧一次目录样本 `/…/<id>/publication-v1/publication.json` 与书文件同级来实证）。

### 2.3（补证31 §3.2 / 补证33 §三.3）语言枚举字节 `AppLanguageStore+0x10` 的全部写点 = 3 个，来源全为 String / 枚举值，**无整数截断路径** —— 闭合

**（a）先定「那个字节」：`AppLanguageStore` 的 `@Observable` 存储字段 `+0x10`（1 字节）**

- 唯一实例槽：`0x100bd8c48`（`0x10018b11c adrp x8,0x100bd8000 / 0x10018b120 str x0,[x8,#0xc48]`，写者 `0x10018b0f4` = 单例惰性初始化器）。
- 唯一分配点 `0x10018b0f4`（0x3c B）：
```
10018b100  mov  x0, #0x0
10018b104  bl   0x10018baf4   ; AppLanguageStore 元数据访问器
10018b108  ldr  w1, [x0, #0x30]   ; 元数据 +0x30（…）
10018b10c  ldrh w2, [x0, #0x34]
10018b110  bl   0x100976ca0   ; swift_allocObject(md, w1, w2) → 新实例
10018b118  bl   0x10018b7d8   ; init
10018b120  str  x0, [x8, #0xc48]  ; 单例槽
```
  ⇒ **全世界只有一个实例**，所以「该字节的所有写点」= 对这个实例 `+0x10` 的所有 `strb`。

**（b）写点全表（在 `0x10018a..0x10018c` 区间按 `strb wN,[xM,#0x10]` 扫出 3 处，逐条读上下文；`AppLanguageStore` 成员边界取 `r176_fstarts.json`）**

| # | 站点 | 宿主函数 | 指令原文 | 写入值来源 |
|---|---|---|---|---|
| W1 | `0x10018b8a0` | `0x10018b7d8`（`init()`，0xe8 B） | `strb w8,[x20,#0x10]` | `w8 ← 0x10019b6bc(字符串索引)`，**且 0x24 已被折成 0** |
| W2 | `0x10018b38c` | `0x10018b264`（`selection` setter，0x21c B） | `strb w20,[x19,#0x10]` | `w20 ← 入参 x0`（枚举值，调用方传入） |
| W3 | `0x10018b49c` | `0x10018b480`（`withMutation` 闭包体，0x110 B） | `strb w1,[x0,#0x10]` | `w1 ← [x20,#0x18]`（闭包上下文里捕获的新值字节，来自 W2 的 x0） |

**（c）W1 的完整数据流（`0x10018b7d8` 关键行）**

```
10018b7fc  ldr  x0, [x8, #0x20]       ; +0x100b66020 = _OBJC_CLASS_$_NSUserDefaults（或 +standardUserDefaults）
10018b800  bl   0x10097697c           ; objc_opt_self
10018b808  ldr  x1, [x8, #0x8f0]      ; +0x100b648f0 = selref
10018b80c  bl   0x100976964           ; objc_msgSend（取值，返回 NSString?）
10018b814  bl   0x100976a54           ; Swift 桥接（NSString? → String?）
10018b818  mov  x19, x0               ; 取到的串（或 nil）
...
10018b88c  mov  x1, x21
10018b890  bl   0x10019b6bc           ; ★ String → 索引（_findStringSwitchCaseWithCache，未命中返回 0x24）
10018b894  and  w8, w0, #0xff
10018b898  cmp  w8, #0x24
10018b89c  csel w8, wzr, w0, eq       ; ★ 0x24 → 0（.system）
10018b8a0  strb w8, [x20, #0x10]      ; ★ W1
```
⇒ 外部来源**只是 `UserDefaults` 里的字符串**（选择器槽 `0x100b648f0`，与补证31 §1.3② 的 "app.interfaceLanguage" 取值一致），经 `0x10019b6bc` 的**字符串 switch** 映射成 0..0x24，再 `csel` 把 0x24 夹到 0。**没有任何「外部整数 → UInt8 截断」**。

**（d）W2/W3 的数据流**

- `0x10018b264` 头部：`10018b27c mov x19,x20 / 10018b280 mov x20,x0` → 入参 `x0` = 新枚举值。随后 `ldrb w0,[x19,#0x10]`（旧值）+ `bl 0x10018a4b0` 与 `bl 0x10018a4b0(x20)` 比较两者的语言码串（`10018b2a8..10018b2b0`），若**不同**才走 `0x10018b2d8 tbnz w23,#0x0,0x10018b38c` → W2 落盘，并继续 `withMutation`（`10018b348: adrp x2,0x10019c000; add x2,x2,#0xb94` → 闭包 `0x10019cb94` → `bl 0x10018b480` → W3）。
- `0x10019cb94`（0x14 B）原文：`10019cb9c ldr x0,[x20,#0x10] / 10019cba0 ldrb w1,[x20,#0x18] / 10019cba4 bl 0x10018b480` —— 新值字节就是 0x10018b30c/0x10018b310 写进上下文的那一字节（`sturb w20,[x8,#-0x8]`）。
- W2 的 3 个调用方（`r352_bl.py 0x10018b264`）：`0x10018b254`（thunk `0x10018b240`：`10018b250 ldrb w0,[x0]`）、`0x10019cb20`（thunk `0x10019cb0c`：`10019cb1c ldrb w0,[x0]`）、`0x100337b14`（`0x100337a88`：`100337b10 mov x0,x19`，`x19 = 入参 x1`，即 SwiftUI 侧选择闭包送进来的 `AppLanguage` 值）。

**（e）结论**：该字节 3 个写点，来源分别是 (1) `UserDefaults` **字符串** → `0x10019b6bc` 字符串 switch（0x24→0）；(2)(3) 一个**已存在的 `AppLanguage` 枚举值**（来自 UI 选择 / KeyPath 观察去抖 thunk）。**不存在**从外部整数截断成 UInt8 的写入点 ⇒ 补证31 §3.2 的担心（"理论上可以塞进 0x24"）**证否**：0x24 只能作为 `0x10019b6bc` 的「未命中」返回值出现，已在 W1 的 `csel` 被折成 0；即便是 `0x10018a4b0` 那条未过滤的入口（`0x10018b08c` 等），其入参也来自这三个写点之后的 `ldrb`。**闭合。**

### 2.4（补证33 §三.4）`0x10018a4b0` 的跳表只有 36 项；`0x24..0xff` 是邻表别名 —— 闭合

**（a）派发点原文（`0x10018a4b0`，r176 边界 `0x10018a4b0..0x10018a6a4`，0x1f4 B）**

```
10018a4b0  mov   x8, x0
10018a4b4  mov   x1, #0xe600000000000000     ; 小串：flag 0xE | len 6（默认返回 "system"）
10018a4b8  mov   x0, #0x7973                 ; "sy"
10018a4bc  movk  x0, #0x7473, lsl #16        ; "st"
10018a4c0  movk  x0, #0x6d65, lsl #32        ; "em"  → x0 = "system"
10018a4c4  and   x8, x8, #0xff
10018a4c8  adrp  x9, 0x10097f000
10018a4cc  add   x9, x9, #0xbb0              ; ★ 表基址 = 0x10097fbb0
10018a4d0  adr   x10, 0x10018a4e0            ; ★ 跳转基址
10018a4d4  ldrb  w11, [x9, x8]               ; ★ 1 字节表项（0..255，单位 4 B）
10018a4d8  add   x10, x10, x11, lsl #2
10018a4dc  br    x10
```

- `0x10018a4b4` 预置 = 默认出口（`system`）。slot `0x00` → 表项 `8` → `0x10018a4e0+0x20 = 0x10018a500`，该处 raw 字 `0xd65f03c0` = `ret`，直接返回预置的 `"system"`。

**（b）表长度 = 36：`0x10097fbb0 + 0x24 = 0x10097fbd4` 正是下一个函数的表基址**

下一个函数 `0x10018a6a4`（r176 的下一个函数起点）自身也是跳表派发：

```
10018a6a4  mov   x8, x0
10018a6a8  mov   x1, #0xe6ad
10018a6ac  movk  x1, #0x8796, lsl #16
10018a6b0  movk  x1, #0xac00, lsl #48        ; 默认出口（中文串，见 §2.4d）
10018a6b4  mov   x0, #0xaee7
10018a6b8  movk  x0, #0xe480, lsl #16
10018a6bc  movk  x0, #0x93bd, lsl #32
10018a6c0  movk  x0, #0xb8e4, lsl #48
10018a6c4  and   x8, x8, #0xff
10018a6c8  adrp  x9, 0x10097f000
10018a6cc  add   x9, x9, #0xbd4              ; ★ 表基址 = 0x10097fbd4（u16 表：ldrh）
10018a6d0  adr   x10, 0x10018a6e0
10018a6d4  ldrh  w11, [x9, x8, lsl #1]       ; ★ 每项 2 字节 → 表占 0x10097fbd4..0x10097fdd3
10018a6d8  add   x10, x10, x11, lsl #2
10018a6dc  br    x10
```

⇒ `0x10097fbb0`（36 字节）+ `0x10097fbd4`（512 字节）首尾相接、**不重叠**：`0x10097fbb0+0x24 == 0x10097fbd4`（算术恒等，非巧合）。
⇒ `0x10018a4b0` 的表只有 `0x00..0x23` 这 36 项（枚举 36 case），**`0x24` 以上根本没有本题的表项**。补证31 §1.3③ 读到「`slot 0x24` → `0x10018a4e0`（zh-Hans）」「`0x26=30`、`0x28=108`、`0x2e=71`…」全是**把邻函数的 u16 表字节当成本表项**的结果。

**（c）逐槽证明：高槽字节 = 邻表 u16 项的低/高字节**

| fn1 槽 | 字节地址 | 字节 | 归属 |
|---|---|---|---|
| `0x24` | `0x10097fbd4` | `0x00` | fn2 u16 表 entry 0 = `0x0000` 低字节 |
| `0x25` | `0x10097fbd5` | `0x00` | fn2 entry 0 = `0x0000` 高字节 |
| `0x26` | `0x10097fbd6` | `0x1e` | fn2 entry 1 = `0x001e` 低字节 |
| `0x28` | `0x10097fbd8` | `0x6c` | fn2 entry 2 = `0x006c` 低字节 |
| `0x2a` | `0x10097fbda` | `0x78` | fn2 entry 3 = `0x0078` 低字节 |
| `0x34` | `0x10097fbe4` | `0xc1` | fn2 entry 8 = `0x00c1` 低字节 |
| `0xfe` | `0x10097fcae` | `0x00` | fn2 entry 109 = `0x0000` 低字节 |
| `0xff` | `0x10097fcaf` | `0x00` | fn2 entry 109 = `0x0000` 高字节 |

（脚本 `r365_jtab_final.py` 内联在 `r365_jtab_final.txt` 的生成器里；用 `u16(0x10097fbd4 + 2*((s-0x24)//2)) >> (8*((s-0x24)%2)) & 0xff` 与 `B[0x10097fbb0+s]` 逐字节相等。）

所以「135 非零 / 121 零槽」这个统计本身没错（256 字节里 135 个非零），但**语义上 256 槽并不存在**：`0x24..0xff` 是另一张表的 220 个字节，解出来的「落点」（`0x10018a690`=`hr` 块的 `mov w0` 中段、`0x10018a7e4`=`Deutsch` 块…）全是**半条指令的垃圾入口**，不可达、无意义。

**（d）邻函数 `0x10018a6a4` 的身份（附带事实）**：它是**语言名（本族语）映射器**，36 项 u16 表解出的块里有 `Deutsch`（`0x10018a7e4`）、`English`（`0x10018a890`）、`Nederlands`（`0x10018a788` 起的块 `mov x1,#0x7364…`）、并调用 `0x10019c810`（本地化助手，`0x10018a72c bl 0x10019c810`）。这条与本题无关，只用于证明「邻表属于另一个真实函数」。

**（e）36 槽完整表（`slot` / 表项字节 / 落点 / 块原始字 / 解出的串）**——脚本 `r365_jtab.py` + `r365_jtab2.out`；`ret` 缺行由 raw 字 `0xd65f03c0` 回补：

| slot | 字节 | 落点 | 块的 raw 字（4 B×n） | 串 |
|---|---|---|---|---|
| 0x00 | 8 | `0x10018a500` | `d65f03c0` | `"system"`（入口预置） |
| 0x01 | 0 | `0x10018a4e0` | `d2fce001 d28d0f40 f2a905a0 f2cdcc20 f2e00e60 d65f03c0` | `zh-Hans`（7 字符 x0=`0x00736e61482d687a`） |
| 0x02 | 42 | `0x10018a588` | `d2fc4001 528dcca0 d65f03c0` | `en` |
| 0x03 | 48 | `0x10018a5a0` | `d2fce001 d28d0f40 f2a905a0 f2cdcc20 f2e00e80 d65f03c0` | `zh-Hant`（x0=`0x00746e61482d687a`） |
| 0x04 | 27 | `0x10018a54c` | `d2fc4001 528e6ca0 d65f03c0` | `es` |
| 0x05 | 66 | `0x10018a5e8` | `d2fca001 d28e8e00 f2a845a0 f2c00a40 d65f03c0` | `pt-BR`（5 字符） |
| 0x06 | 77 | `0x10018a614` | `d2fc4001 528d2d00 d65f03c0` | `hi` |
| 0x07 | 54 | `0x10018a5b8` | `d2fc4001 528c8d20 d65f03c0` | `id` |
| 0x08 | 86 | `0x10018a638` | `d2fc4001 528c2d40 d65f03c0` | `ja` |
| 0x09 | 33 | `0x10018a564` | `d2fc4001 528ded60 d65f03c0` | `ko` |
| 0x0a | 83 | `0x10018a62c` | `d2fc4001 528e4cc0 d65f03c0` | `fr` |
| 0x0b | 24 | `0x10018a540` | `d2fc4001 528cac80 d65f03c0` | `de` |
| 0x0c | 30 | `0x10018a558` | `d2fc4001 528eae40 d65f03c0` | `ru` |
| 0x0d | 74 | `0x10018a608` | `d2fc4001 528d2ec0 d65f03c0` | `vi` |
| 0x0e | 18 | `0x10018a528` | `d2fc4001 528d0e80 d65f03c0` | `th` |
| 0x0f | 45 | `0x10018a594` | `d2fc4001 528e8d20 d65f03c0` | `it` |
| 0x10 | 15 | `0x10018a51c` | `d2fc4001 528d8dc0 d65f03c0` | `nl` |
| 0x11 | 60 | `0x10018a5d0` | `d2fc4001 528ece60 d65f03c0` | `sv` |
| 0x12 | 80 | `0x10018a620` | `d2fc4001 528c2c80 d65f03c0` | `da` |
| 0x13 | 98 | `0x10018a668` | `d2fc4001 528c4dc0 d65f03c0` | `nb` |
| 0x14 | 63 | `0x10018a5dc` | `d2fc4001 528d2cc0 d65f03c0` | `fi` |
| 0x15 | 71 | `0x10018a5fc` | `d2fc4001 528d8e00 d65f03c0` | `pl` |
| 0x16 | 95 | `0x10018a65c` | `d2fc4001 528e4c20 d65f03c0` | `ar` |
| 0x17 | 101 | `0x10018a674` | `d2fc4001 528cad00 d65f03c0` | `he` |
| 0x18 | 39 | `0x10018a57c` | `d2fc4001 528e6c60 d65f03c0` | `cs` |
| 0x19 | 36 | `0x10018a570` | `d2fc4001 528d8ca0 d65f03c0` | `el` |
| 0x1a | 110 | `0x10018a698` | `d2fc4001 528ead00 d65f03c0` | `hu` |
| 0x1b | 9 | `0x10018a504` | `d2fc4001 528dee40 d65f03c0` | `ro` |
| 0x1c | 104 | `0x10018a680` | `d2fc4001 528d6e60 d65f03c0` | `sk` |
| 0x1d | 107 | `0x10018a68c` | `d2fc4001 528e4d00 d65f03c0` | `hr` |
| 0x1e | 89 | `0x10018a644` | `d2fc4001 528d8e60 d65f03c0` | `sl` |
| 0x1f | 57 | `0x10018a5c4` | `d2fc4001 528e4e80 d65f03c0` | `tr` |
| 0x20 | 92 | `0x10018a650` | `d2fc4001 528e6da0 d65f03c0` | `ms` |
| 0x21 | 21 | `0x10018a534` | `d2fc4001 528d6ea0 d65f03c0` | `uk` |
| 0x22 | 12 | `0x10018a510` | `d2fc4001 528e8ca0 d65f03c0` | `et` |
| 0x23 | 6 | `0x10018a4f8` | `d2fc4001 528ecd80 d65f03c0` | `lv` |

小串编码核对（与既有规则一致）：`x1` 高字节 `0xE0|len`，`x0` 字节序列 = UTF-8 正文；2 字符块 = `mov x1,#0xe200000000000000`（`0xd2fc4001`）+ `mov w0,#<2 字节>` + `ret`，3 指令；7 字符 = 1×`mov x1` + 1×`mov x0` + 3×`movk x0` + `ret`，6 指令。全 36 槽与 `0x10019b728`（String→raw 反向表，补证31 §1.2）**双向一致**（raw 0x01↔zh-Hans … 0x23↔lv）。

**裁定**：补证33 §三.4「跳表 0x25..0xff 的非零槽」**闭合为负**（不是待解 case）；补证31 §3.3（「不能把跳表=只有 0x00..0x23 有效当已证事实」）**可以定论**：该函数对 raw ≥ 0x24 无定义路径（枚举 raw 值域 0..0x23 封闭，编译器不再插 default 分支）。

### 2.5（补证33 §三.5 / 补证31 §1.5）`Foundation.UUID` / `Foundation.Date`：VWT 指针与 size 在镜像内不存在 —— 维持未证实（本轮给了负证据与规则核对）

**（a）两个类型元数据是 dyld 导入符号（bind），不在镜像**

| GOT 槽（`r358_binds.json`） | 符号 | 元数据访问器 stub | stub 原始字 |
|---|---|---|---|
| `0x100b196b8` | `_$s10Foundation4DateVMa` | `0x1009727c4` | `f0000d30 f9435e10 d61f0200`（`adrp x16` / `ldr x16,[x16,#…]` / `br x16`） |
| `0x100b19730` | `_$s10Foundation4UUIDVMa` | `0x100972824` | `f0000d30 f9439a10 d61f0200` |

⇒ `md` 值只有运行期可得，`md[-8]`（VWT 指针）、`VWT+0x40`（size）、`+0x48`（stride）、`+0x50`（flags）在镜像里**没有任何字节可读**。

**（b）全镜像里带 `Foundation.Date` / `Foundation.UUID` 字段的本地类型 = 96 个，其静态元数据全是「size=0 的 metadata pattern」**

`r365_dateuuid.py`（扫 `__swift5_types` 0x100ac5118..+0x1158 的 1110 条描述符，用 `r255_layout` 的字段表 join）：

```
含 Date/UUID 字段的类型: 96    其中 metadata pattern(size=0): 55
其余 41 个是 class / 泛型实例化 / 无静态 metadata（meta_of 返回 None）
```

抽两个 sample（`r255_layout.dump`）：

```
== EbookBookmark   FD=0x100aa25c0 numFields=4  metadata=0x100b6d8f8
   VWT=0x100b6d880 size=0 stride=0 flags=0x00400000 extraInh=0x0 align=1     ← pattern（靠 completion 运行期算）
   [ 0] id         «_$s10Foundation4UUIDVMn»[bind]
   [ 3] createdAt  «_$s10Foundation4DateVMn»[bind]
== EbookPageTurnRequest  FD=0x100aa2bf4 numFields=2  metadata=0x100b6e0d8
   VWT=0x100b6e060 size=0 stride=0 flags=0x00400000                           ← pattern
   [ 0] id «_$s10Foundation4UUIDVMn»[bind]
```

⇒ 编译期无法给任何含这两个类型的本地结构定布局（`flags 0x00400000` = 「需 completion」的 pattern），复查了补证31 §1.5 的 `0x10002b3f8`（`EbookBookmark` 的 `swift_initStructMetadata` 站点）链——一致：**运行期才 layout**。

**（c）与既有 VWT 规则核对（用镜像内 3 个真静态 metadata 复验规则本身）**

| 类型 | md | VWT=md[-8] | +0x40 size | +0x48 stride | +0x50 flags | +0x54 extraInh |
|---|---|---|---|---|---|---|
| `EbookLocation` | `0x100b1e7f8` | md[-8]=`0x20000000b1e790` → `0x100b1e790` | **65** (0x41) | **72** (0x48) | `0x02030007` | `0x7ffffffe` |
| `EPUBPrintSource` | `0x100b1edc8` | md[-8]=`0x20000000b1ed60` → `0x100b1ed60` | **80** (0x50) | **80** (0x50) | `0x02030007` | `0x7fffffff` |
| `EbookPublication` | `0x100b1e6a8` | md[-8]=`0x20000000b1e640` → `0x100b1e640` | **144** (0x90) | **144** (0x90) | `0x02030007` | `0x7fffffff` |

规则复验通过：`md[-8]` → VWT，`+0x40` size、`+0x48` stride、`+0x50` 32-bit flags（低 8 位 = align-1：`0x07` → 8 B 对齐，与 `EbookLocation` 是 `{float64, int, double, double, UInt8?}` 之类 8 对齐自洽）、`+0x54` extraInhabitantCount；`EbookLocation` 的 `0x41/0x48/0x02030007/0x7ffffffe` 与补证31 §1.5 的 TypeLayout `0x10097aa58` **逐字吻合**。

**（d）结论**：`UUID`（推 size 16 / stride 16）与 `Date`（推 size 8 / stride 8）的 VWT 依然**不可静态证**；但本轮把「为什么不可」钉成了两条硬证据：(i) `md` 是外部 bind 符号（`_$s10Foundation4{Date,UUID}VMa`，GOT 槽 0x100b196b8 / 0x100b19730）；(ii) 镜像里 96 个含这两类字段的类型的静态元数据是 size=0 的 pattern，`EbookBookmark` 的 FOV 只在 `swift_initStructMetadata` 运行期算出。**补证31 §1.5 的推断（offset 1=0x10 / offset 2=0x58 依赖 UUID≤16 B；offset 3=0x68、总 size 0x70 依赖 Date=8 B）原样保留。**

---

## 三、更正前轮

1. **更正 补证31 §3.3 / 补证33 §三.4 的「跳表 0x25..0xff 还有非零槽」表述**：那不是「同一张表的额外 case」。`0x10018a4b0` 用 `ldrb w11,[x9,x8]`（表 `0x10097fbb0`）+ `add x10,x10,x11,lsl #2`，表只有 **36 字节**（`0x10097fbb0..0x10097fbd3`，对应枚举 raw 0x00..0x23）；`0x10097fbb0+0x24 = 0x10097fbd4` 正好是相邻函数 `0x10018a6a4` 的 `ldrh` 256×u16 表（`0x10097fbd4..0x10097fdd3`，`0x10018a6cc add x9,x9,#0xbd4` + `0x10018a6d4 ldrh w11,[x9,x8,lsl #1]`）。所以 slot ≥0x24 的字节 = 邻表字节；`slot 0x24 → 0x10018a4e0（zh-Hans）`、`0x26=30`、`0x28=108` 这些「落点」是半条指令的垃圾入口，**不可达**。补证31 §1.3③ 表中「slot 0x24 → entry 0 → 0x10018a4e0 ⇒ ★ zh-Hans（don't-care）」这条线**作废**（该结论的措辞「don't-care、不是 default」仍对，但原因不是「entry 0」，而是邻表字节）。
2. **更正 补证31 §1.3③ / §3.1「0x10018a4b0 对 raw ≥0x24 无 default、可能落 zh-Hans」的担心**：函数入口已预置 `x1=len6 / x0="system"`（`0x10018a4b4..0x10018a4c0`），slot 0 落 `0x10018a500 = ret` 返回 `"system"`；没有「default 落 zh-Hans」这件事。枚举 raw 值域 0..0x23 封闭（`0x10019b6bc` 返回 0x24 时被 `0x10018b89c csel w8,wzr,w0,eq` 折成 0，见 §2.3），故 raw ≥0x24 **不可达**。
3. **补充 补证33 §2.1 对 `EbookLocation`/`EPUBPrintSource` VWT 的「md[-8] 是指针」表述**：镜像里 `md[-8]` 是 **chained-fixup rebase**（裸值高 32 位 `0x20000000`，如 `EbookLocation` 的 `0x20000000b1e790` → `0x100b1e790`），不是明文 VA；解引用要先剥 0x20000000000 的 fixup 类型位（`r255_layout.vwt` 的 `dec()` 正是干这个）。
4. **更正 补证33 §1.38 里「`x0` 的 `deletingLastPathComponent` 之后补 `publication-v1` 是 `isDirectory: true`，因此可能是目录 URL」的悬置**：`isDirectory:true` 只修饰**新追加的** `publication-v1` 段，与 x0 本身的语义无关（`0x100008834 mov w2,#0x1`）。真正决定语义的是「先删一层」这一步（见 §2.2(c)）。
5. **口径补充（与补证33 的差异）**：补证33 §1.38 引用的函数名是「`0x100008358` 包装 + `0x1000080f8` 调用」——本轮核实 `0x1000083b0` 的函数边界并非 0x?小函数：`r176_fstarts` 显示 `0x1000083b0..0x10000a3f4`（**8260 B**），0x1000080f8 是另一个函数（0x260 B）。补证33 的数字仍成立（0x1000083b0 确实由 0x1000080f8 调），但**其函数长度需按 8260 B 看**，否则会漏掉 URL 组合/读写的大部分代码（本章 (a) 的 5 个 URL 调用、1 次 Data 读、3 次 Data 写都在 0x100008800 之后）。

---

## 四、未证实

1. **（补证33 §三.1）`Set<T>`/0x78 B Hashable 结构 T 的类型名** —— 仍不可证。本轮否定证据：`0x1001c2ed0`（insert 特化体，356 B）、`0x10018c3f4`（哈希助手 48 B：`ldr x0,[x20,#0x28]; bl 0x100976010; b 0x10018cae8`）里没有任何 `swift_getTypeByMangledNameInContext`/元数据访问器/typeref 取址；构造点 `0x10001ff90..0x100020004` 只是 15×8 B 槽 `str`。**下一步判据**：在 `0x10001f000..0x100020100` 区间找 `adrp+ldr` 命中的 `__swift5_typeref` 记录（指向 `swift_getTypeByMangledNameInContext` 的 mangled 串），或直接读该处 `__swift5_fieldmd` 的字段名（已证 `+0x68` 是 `Array<String>`、`+0x00` 是 8 B 值）。
2. **（补证33 §三.2）`0x1000083b0` 的 x0 语义** —— 强推断「书文件 URL」，缺一次设备侧路径实证。**下一步**：设备上取 `/…/<book-id>/publication-v1/publication.json` 的实际路径，与书文件（如 `…/<book-id>/*.epub`）比对是否同级；若是，即闭合。
3. **（补证33 §三.5）`Foundation.UUID` / `Foundation.Date` 的 VWT size/stride/flags** —— 不可静态证（§2.5）。**下一步**：设备 lldb：`p (char*)*(void**)((char*)$s10Foundation4UUIDVMa() - 8) + 0x40`；或直接读 lldb 的 `expression -l swift -- print(MemoryLayout<UUID>.size, MemoryLayout<Date>.size, MemoryLayout<EbookBookmark>.size)`。
4. **（新，低优先）`0x10018a6a4`（语言本族语名映射器，256×u16 表 `0x10097fbd4`，基址 `0x10018a6e0`）的语义未完全解**：前 36 槽已抽读，`0x02=English`、`0x0b=Deutsch`、`0x22=Eesti`、`0x10` 块的 `movk 0x6e61 → "Nederlands"`（0x10018a788）等命中；其余块是「指针型长串」（`adrp+add` 或 `movz/movk` 拼 >7 字符）未逐个命名。与本题无关，仅留档。
5. **（新，低优先）`0x10019cb94` 的 withMutation 调用方链**：`0x10019cb94` 不是被 `bl` 调用，而是作为闭包指针经 `0x10018b348 adrp x2,0x10019c000 / add x2,x2,#0xb94` 传给 `0x10018b368 bl 0x100972b3c`；`0x10019cb94` 的其余引用点未扫。

---

## 五、本轮新脚本清单（均 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r365_jtab2.py` | ★ 解 `0x10018a4b0` 36 项 **ldrb** 跳表（`0x10097fbb0`，基址 `0x10018a4e0`）+ 邻函数 `0x10018a6a4` 的 256 项 **ldrh** 表（`0x10097fbd4`）；**自补 full.asm 缺失的 `ret`（raw `0xd65f03c0`）**；打印 slot/字节/落点/解出的小串，并证明 `T1+0x24 == T2` 与高槽别名。先跑 `python3 r326_dump.py 0x10018a4e0 0x10018a900 > r365_jtab_body.txt`。 |
| `r365_jtab.py` / `r365_jtab2.out` / `r365_jtab_final.txt` | 第一版（未补 ret 的粗版）/ 补 ret 后的 256 槽全表 / 36 槽+别名 demo 输出 |
| `r365_dateuuid.py` | ★ 扫 `__swift5_types`（`0x100ac5118`，长 `0x1158`，共 1110 条描述符）里字段类型含 `Foundation.Date`/`UUID` 的本地 nominal 类型（96 个），join `r255_layout.dump` 得 metadata pattern / VWT；用于证明两类没有镜像内 VWT |
| `r365_sel.txt` | `0x10018b264`（selection setter）全量 dump（写点 `0x10018b38c` 的上下文） |
| `r365_83b0.txt` | `0x1000083b0..0x10000a3f4` 全量 dump（8260 B；URL 组合 / 3×Data.write / Data(contentsOf:) 原文） |
| `r365_seg.bin` / `r365_seg2.bin` | `0x10018a4b0..0x10018a920` / `0x10018a6a4..0x10018ab00` 原始段（给 `objdump -D -b binary -m aarch64 --adjust-vma=…` 看带 ret 的原文） |

复算命令：
```
cd /tmp/txtr
# ① 跳表（item 4）
python3 r326_dump.py 0x10018a4e0 0x10018a900 > r365_jtab_body.txt
python3 r365_jtab2.py | head -45
# ② UUID/Date VWT 负结果（item 5）
python3 r365_dateuuid.py | head -30        # 96 个命中类型；55 个 size=0 pattern
python3 - <<'EOF'
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read();BASE=0x100000000
def u64(a): return struct.unpack_from('<Q',B,a-BASE)[0]
def u32(a): return struct.unpack_from('<I',B,a-BASE)[0]
for nm,md in (('EbookLocation',0x100b1e7f8),('EPUBPrintSource',0x100b1edc8),('EbookPublication',0x100b1e6a8)):
    raw=u64(md-8); vwt=BASE+(raw&0xFFFFFFFFF)
    print(nm,hex(raw),hex(vwt),u64(vwt+0x40),u64(vwt+0x48),hex(u32(vwt+0x50)),hex(u32(vwt+0x54)))
EOF
# ③ 语言字节写点（item 3）
rg -N 'strb\s+w\d+,\s*\[x\d+,\s*#0x10\]' full.asm | rg '^10018[abc]'   # 3 处：0x10018b38c / 0x10018b49c / 0x10018b8a0
python3 r326_dump.py 0x10018b7d8 0x10018b8c0 | tail -20              # init 的 csel 0x24→0
python3 r352_bl.py 0x10018b264                                         # setter 3 个调用方
python3 r326_dump.py 0x10019cb94 0x10019cbb0                           # withMutation 闭包体入口
python3 r326_dump.py 0x10018b0f4 0x10018b130                           # 唯一分配点
# ④ x0 语义（item 2）
python3 r326_dump.py 0x1000083b0 0x10000a3f4 > r365_83b0.txt
python3 r361_fncalls.py 0x1000083b0 0x10000a3f4 | rg 'bl ' | rg 'URL|Data|JSON|1f17c'
# ⑤ T 名否定判据（item 1）
python3 r326_dump.py 0x1001c2ed0 0x1001c2f20
python3 r326_dump.py 0x10018c3f4 0x10018c424
python3 r326_dump.py 0x10001ff50 0x100020030
```

---

## 六、下轮可接残线

1. **T 的类型名（§四.1）**：在 `0x10001f000..0x100020200` 找 `__swift5_typeref` 记录 → `swift_getTypeByMangledNameInContext` 的 mangled 串；或用 `r275_meta.py` 的 `desc_name` 反查该区间 `typeref` 指向的描述符名（已知 T 有字段 `+0x00`(8B)、`+0x28`(被 `0x10018c3f4` 取用)、`+0x68 Array<String>`、`+0x78` 总长）。
2. **x0 语义（§四.2）**：机器侧一条 `find /… -name publication.json` 样本即可闭合；或继续追 `0x10005acfc` 闭包上下文 `[x22,#0x110]/[x22,#0x118]`（`0x10005ace4 stp x0,x3,[x22,#0x110]`）里 x0/x3 的写入者。
3. **UUID/Date VWT（§四.3）**：需设备 lldb（dyld shared cache），本环境无解；若将来拿到 cache，直接 `md[-8] → VWT +0x40/+0x48/+0x50` 三读即闭。
4. **`0x10018b264` 的「旧码 == 新码则跳过写入」分支**（`0x10018b2a8..0x10018b2b0 ccmp/b.eq 0x10018b37c`）：已确认为「比较 `0x10018a4b0(old)` 与 `0x10018a4b0(new)`」，但 `0x10018b37c` 那条「相等则不写」的路径是否同时更新 UserDefaults（`0x10018b3a4` 段的 `stringForKey/setObject`）本轮未逐行核。
5. **`0x10018a6a4` 本族语名映射器**：256 项 u16 表前 36 槽已抽读，其余槽与长串命名未做（与 PDF/Markdown 主线无关）。

---

*本轮耗时：约 22 分钟（00:00 起 → 00:22 定稿）。闭合 2 条（§三.4 跳表、§三.3 语言字节写点）、强推断 1 条（§三.2 x0）、未证实 2 条（§三.5 VWT、§三.1 T 类型名）；5 条更正、6 个新落盘文件。*
