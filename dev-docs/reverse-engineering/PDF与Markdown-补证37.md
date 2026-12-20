# 静页阅读反汇编取证 · PDF 与 Markdown 补证37（第 411 轮 A 支）

> **点名来源**：`PDF与Markdown-补证36.md` §四 未证实 1–5。
> **本轮只做 5 条**：① `0x10019cc70` 完整语义（同族本地化助手，与 `0x10019c810` 的差别）；② `0x10019b728` 函数体与角色；
> ③ 7 个「`x4` 来自 `ldur/ldp`」站点的第三参真值；④ `0x100b72a78` 为何经全局变量读取；⑤ `.lproj/.strings` 资源一行判定。
> **未碰**：EPUB / TXT 分页 / 卷曲 / 设置应用链 / 进度写入 / 返回书架 / TOC / 阅读位置恢复 / 杂项 / 签名 / 安装 / 设备操作；未联网。

---

## 〇、方法（可复算，全部落 `/tmp/txtr/`，前缀 `r411a_`）

| 步骤 | 命令 | 结果 |
|---|---|---|
| 定界（唯一可信源） | `python3 -c "…r176_fstarts.json…"` | `0x10019cc70` = **`0x10019cc70..0x10019ce7c`**（`0x20c` = 524 B = 131 个 4B 槽，`r326_dump` 数出 **130 条指令**，差的 1 条即被 `full.asm` 漏掉的 `ret`）；`0x10019b728` = **`0x10019b728..0x10019c810`**（`0x10e8` = 4328 B = 1082 槽，`r326_dump` 数出 **1081 条**）；相邻函数 `0x10019c810..0x10019cb08`、`0x10019b2f4..0x10019b6bc`、`0x10018bd98..0x10018c264`、`0x10018aafc..0x10018acdc`、`0x10018c6c0..0x10018c738` 边界不变 |
| dump | `python3 r326_dump.py <lo> <hi> > r411a_*.txt` | 分段均 ≤ `0x1000`：`0x10019cc70..0x10019ce7c`（1 段，`r411a_cc70.txt`）、`0x10019b728..0x10019c728` + `0x10019c728..0x10019c810`（2 段，`r411a_b728_a/b.txt`，合并 `r411a_b728.txt`）。未用 `r197_dump2/r261_dump/r214_fast` |
| 注解 | `python3 r402b_ann.py <lo> <hi> > r411a_*.ann.txt` | 逐行 `bl/b/cond` 打 `r368_stubmap.json` 符号名（`r411a_cc70.ann.txt` 130 行；`r411a_b728.ann.txt` 1081 行） |
| 地址身份 | `python3 r402b_meta.py <addr…>` | `__objc_selrefs` / GOT bind / `__DATA,__data` 原始 u64 |
| fixup 复核 | **`python3 r411a_chain.py <addr…>`（本轮新写，修正 `r402b_chain.py` 两处 bug）** | 见 §三.2：旧脚本把 `page_start==0`（合法：链从页内偏移 0 开始）当无效跳过，导致「页内所有槽都不在链上」的假阴性 |
| 调用点普查 | `python3 r402b_sites.py 0x10019cc70` / `0x10019b728` | `r411a_sites_cc70.out` = **45 站点，全 `bl`**；`r411a_sites_b728.out` = **1 站点**（`0x10018abcc`，属 `0x10018aafc`） |
| 资源核对 | `find Payload -iname '*.lproj' -o -iname '*.strings'` + `plistlib` 解二进制 plist | 35 个 `.lproj`、34 个 `Localizable.strings`（缺 `zh-Hans.lproj`），`en.lproj/Localizable.strings` 解出 **458 键** |

关键 stub 身份（`r368_stubmap.json`，逐条命中）：

| 地址 | 符号（mangled） | 中文含义 |
|---|---|---|
| `0x100972830` | `_$s10Foundation6LocaleV10identifierACSS_tcfC` | `Foundation.Locale.init(identifier: String)` |
| `0x100972938` | `_$s10Foundation6LocaleVMa` | `Locale` 类型元数据访问器 |
| `0x10097292c` / `0x100972908` / `0x100972914` / `0x1009728f0` / `0x1009728d8` / `0x1009728c0` / `0x100972854` / `0x100972920` / `0x1009728e4` / `0x1009728cc` / `0x100972860` | `Locale.language` / `Language.languageCode` / `Language.script` / `Locale.region` / `Script.identifier` / `Region.identifier` / `LanguageCode.identifier` / `Language` 类型元数据 / `Script` 元数据 / `Region` 元数据 / `LanguageCode` 元数据 | `0x10019b728` 用到的 Locale 解析族 |
| `0x100974990` | `_$sSS10FoundationE6format6locale9argumentsS2Sh_AA6LocaleVSghSays7CVarArg_pGhtcfC` | **`String.init(format:locale:arguments:)`**（同族另有 `0x10097499c` = `init(format:locale:_:)` 变参版、`0x1009749a8` = `init(format:_:)`，本二进制里三者在册） |
| `0x100976f40` | `_swift_getTypeByMangledNameInContext2` | 具名类型元数据解析（`0x1000260c8` 是它的缓存 thunk） |
| `0x100976f64` | `_swift_getWitnessTable` | 协议见证表 |
| `0x100976fac` | `_swift_initStaticObject` | 静态数组对象初始化 |
| `0x100976cc4` | `_swift_arrayDestroy` | 数组销毁 |
| `0x100b19f28`（GOT） | **BIND `___chkstk_darwin`**（`r411a_chain.py` 解出，ordinal 617 / lib_ord 7） | 栈探针；`blr x16` 且 `x8 = size` 就是它（`cc70`、`b728` 都出现） |

---

## 一、结论汇总表

| 点名项 | 结论 | 闭合度 |
|---|---|---|
| **1. `0x10019cc70` 完整语义** | **`func LF(_ a: String, _ b: String, _ args: [CVarArg]) -> String` —— 本地化「格式化」版助手**：`let fmt = L(a, b, "")`（调 `0x10019c810`，第三参空）→ 再取一次当前生效语言码 `0x10018aafc(...)` → `Locale(identifier: code)`（**永远有值**，做了 `storeEnumTagSinglePayload(buf, 0, 1)` 的「有载荷」标记）→ `String(format: fmt, locale: locale, arguments: args)`（Foundation `0x100974990`）。**与 `0x10019c810` 的差别不是「多语言表/多 bundle」，而是「多一个 `[CVarArg]` 变参数组 + locale 显式注入 + 走 `String(format:)`」**；两者共用同一 `AppLanguageStore`/同一 `[String:NSBundle]` 路线（本函数内部**没有**第二次查 `0x100b72a70` 字典） | **闭合**（签名/参数/两条数据流/45 站点全证） |
| **2. `0x10019b728` 函数体** | **`func rawSlot(_ code: String) -> UInt8` —— 语言标识符 → 36 槽索引（1..35，`0x24`=36=不认）**：把入参字符串喂 `Locale(identifier:)`，用 Foundation 拆出 `languageCode` / `script` / `region`，再与 **35 个语言码小串字面量**逐一比较（`zh` 特判：`script=="Hans"`→1、`script=="Hant"`→3、无 script 时用**静态地区表 `["TW","HK","MO"]`**（`0x100b6aed0`，count=3）命中→3 否则→1）；`languageCode` 为 nil（`getEnumTagSinglePayload` 判 `.none`）→ 立刻 `mov w0,#0x24`。**它只在 `0x10018aafc` 里的唯一站点 `0x10018abcc` 被调用，不在 `0x10018bd98`（字典初始化器）里**；与 `0x10018a4b0`（索引→语言码）互为逆表 | **闭合**（1081 条指令全读、返回表 35 项逐项落地、站点全证） |
| **3. 7 个 `x4` 来自 `ldur/ldp` 的站点** | **7/7 第三参 = 空串（判定闭合）**，且逐站点给出 `x4` 的真实来源与「入口条件」：6 个站点的尾块**唯一入边是 `cbz`（被测值为 0 才跳进来）**，因此进入该块时 `x4` 必为 0；1 个站点（`0x100317454`）在 `ldp x4,x1,[x29,#-0xe0]` 之后有 `cbnz x1, 0x10031745c`，**落下即 `hi==0` ⇒ 空串**；`0x1002d828c` / `0x10036feec` 的 `x4` 是 `[x19,#0x130]` / `[x19,#0x2a0]` 字段加载（无 `hi` 半字参与），但同块内 `x5` 被显式置 0 且在 `0x10030b748` 那条路径上另有 `mov x4,#0`（编译器把两条路径都归一到空串） | **闭合**（站点→入边→值） |
| **4. `0x100b72a78` 为何经全局读取** | **结论：该槽是编译器为 `@Observable` 合成的 `_$observationRegistrar` 存储属性发出的「字段偏移全局量（field-offset global）」，不是 dyld 延迟绑定、不是跨 TU 可写常量（镜像 raw=0、用修正版链遍历器复核**不在任何 chained-fixup 链上**、全镜像**无写点**）⇒ 运行期恒 0 ⇒ `add x20, self, xN` 恒等于 `self`。** 全镜像 `adrp 0x100b72000 / ldr xN,[x8,#0xa78]` 的**读点 26 个，分属 25 个函数**，这 25 个函数**全部**调用 `AppLanguageStore` 家族（`0x10018aafc` / `0x10018a4b0` / `0x10018a6a4` / `0x10018a044`），即全部是同一个类的 `@Observable` 访问器/`withMutation` 闭包 ⇒ 该槽**专用于该单例类** | **事实层闭合**；「为何偏移是 0（而不是 0x20）」= **未证实**（静态无解，需 lldb） |
| **5. `.strings` 资源** | **资源在二进制外（App 包内）且可解**：`Payload/txt-reader.app/` 下 **35 个 `.lproj`**（ar, cs, da, de, el, en, es, et, fi, fr, he, hi, hr, hu, id, it, ja, ko, lv, ms, nb, nl, pl, pt-BR, ro, ru, sk, sl, sv, th, tr, uk, vi, zh-Hans, zh-Hant）、**34 个 `Localizable.strings`**（**只有 `zh-Hans.lproj` 没有** `Localizable.strings`，它只有 `Localizable.stringsdict`）、35 个 `InfoPlist.strings`、34 个 `Localizable.stringsdict`；`en.lproj/Localizable.strings`（Apple 二进制 plist）**458 键**，代码侧反推的 4 个键全在：`tab.Library→"Library"`、`tab.Records→"Records"`、`tab.Settings→"Settings"`、`privacy.localData→"Imported TXT, EPUB, PDF, and Markdown files and reading data are processed and stored on your device, without automatic…"`、`System Default→"System Default"` | **一行判定已完成**（并顺带闭合补证36 §四-5） |

**本轮硬数字**：`0x10019cc70` 45 个站点（全 `bl`，**38 个不同宿主函数**）；`0x10019b728` 1 个站点（`0x10018abcc` ⊆ `0x10018aafc`）；`0x100b72a78` 26 个全局槽读点 / 25 个宿主函数 / 0 个写点 / 0 个 fixup；`.lproj` 35 / `Localizable.strings` 34 / en 458 键。

---

## 二、逐条证据

### 2.1（点名 1）`0x10019cc70`：本地化「格式化」助手（闭合）

#### (a) 边界与全文（130 条，`r411a_cc70.txt` / `r411a_cc70.ann.txt`）

边界 `0x10019cc70..0x10019ce7c`（`0x20c`，131 槽 / 130 条指令，缺 1 条 = 被 `full.asm` 漏掉的 `ret`）。全文逐行（已打 `r368_stubmap.json` 符号名，去掉 `<__text+…>` 噪声）：

```
10019cc70  stp x28,x27,[sp,#-0x60]!          ; 保存 x19..x28
10019cc74  stp x26,x25,[sp,#0x10]
10019cc78  stp x24,x23,[sp,#0x20]
10019cc7c  stp x22,x21,[sp,#0x30]
10019cc80  stp x20,x19,[sp,#0x40]
10019cc84  stp x29,x30,[sp,#0x50]
10019cc88  add x29,sp,#0x50
10019cc8c  sub sp,sp,#0x10
10019cc90  mov x19,x4        ; ← 第 3 个「参数」= x4（单个寄存器，见 (b)）
10019cc94  mov x20,x3        ; ← 第 2 个 String 的高字  → b=(x2,x3)
10019cc98  mov x22,x2
10019cc9c  mov x23,x1        ; ← 第 1 个 String 的高字  → a=(x0,x1)
10019cca0  mov x24,x0
10019cca4  adrp x0,0x100b6d000 ; add x0,x0,#0x430     ; 类型缓存槽 0x100b6d430
10019ccac  adrp x1,0x100979000 ; add x1,x1,#0x5f0     ; 类型上下文 0x1009795f0
10019ccb4  bl 0x1000260c8                              ; 缓存版 swift_getTypeByMangledNameInContext2 → 元数据
10019ccb8  ldur x8,[x0,#-0x8]                          ; ValueWitnessTable
10019ccbc  ldr  x9,[x8,#0x40]                          ; ★ VWT[0x40] = size（按 Swift 6.x VWT 布局）
10019ccc0  add  x8,x9,#0xf ; 10019ccc4 and x8,x8,#~0xf ; 需分配字节数（16 对齐）
10019ccc8  adrp x16,0x100b19000 ; ldr x16,[x16,#0xf28] ; GOT → ___chkstk_darwin（栈探针）
10019ccd0  blr  x16
10019ccd4  mov  x9,sp ; 10019ccd8 sub x21,x9,x8 ; 10019ccdc mov sp,x21   ; x21 = 栈上临时槽（地址）
10019cce0  mov  x0,x24 ; 10019cce4 mov x1,x23 ; 10019cce8 mov x2,x22 ; 10019ccec mov x3,x20
10019ccf0  mov  x4,#0x0 ; 10019ccf4 mov x5,#0x0                     ; ★ 第三参 = 空串
10019ccf8  bl   0x10019c810                     ; ★ 调三参本地化助手 → (x23,x22) = fmt
10019ccfc  mov  x23,x0 ; 10019cd00 mov x22,x1
10019cd04  adrp x8,0x100b6a000 ; 10019cd08 ldr x8,[x8,#0x930]  ; *0x100b6a930 == -1 ?
10019cd0c  cmn  x8,#0x1 ; 10019cd10 b.ne 0x10019ce64           ; 已初始化 → 跳到收尾
10019cd14  adrp x8,0x100bd8000 ; 10019cd18 ldr x27,[x8,#0xc48]  ; x27 = AppLanguageStore.shared
10019cd1c  adrp x0,0x10097f000 ; 10019cd20 add x0,x0,#0xda8 ; 10019cd24 bl 0x100976e98  ; swift_getKeyPath(\.selection)
10019cd28  mov  x24,x0
10019cd2c  adrp x8,0x100b72000 ; 10019cd30 ldr x28,[x8,#0xa78]  ; ★ x28 = *(0x100b72a78) = 0（点名 4）
10019cd34  stur x27,[x29,#-0x58]
10019cd38  adrp x0,0x100b7f000 ; 10019cd3c add x0,x0,#0x1a0    ; 0x100b7f1a0 = 备忘缓存槽
10019cd40  adrp x1,0x10018b000 ; 10019cd44 add x1,x1,#0xaf4    ; 0x10018baf4 = AppLanguageStore 元数据访问器
10019cd48  adrp x2,0x10097f000 ; 10019cd4c add x2,x2,#0xd88    ; 0x10097fd88 = Observable 一致性描述符
10019cd50  bl   0x100026200                                    ; 缓存 thunk → swift_getWitnessTable
10019cd54  mov  x25,x0
10019cd58  sub  x0,x29,#0x58
10019cd5c  add  x20,x27,x28                                    ; ★ x20 = self + 0（ObservationRegistrar 的 swiftself）
10019cd60  mov  x1,x24 ; 10019cd64 mov x2,x25
10019cd68  bl   0x100972b48                                    ; ObservationRegistrar.access(_:keyPath:)
10019cd6c  mov  x0,x24 ; 10019cd70 bl 0x100977030              ; swift_release(keyPath)
10019cd74  ldrb w24,[x27,#0x10]                                ; ★ self.selection（1 字节枚举 raw）
10019cd78  adrp x0,0x10097f000 ; 10019cd7c add x0,x0,#0xdd0 ; 10019cd80 bl 0x100976e98  ; keyPath(\.languages)
10019cd84  mov  x26,x0
10019cd88  stur x27,[x29,#-0x58]
10019cd8c  sub  x0,x29,#0x58 ; 10019cd90 add x20,x27,x28 ; 10019cd94 mov x1,x26 ; 10019cd98 mov x2,x25
10019cd9c  bl   0x100972b48                                    ; ObservationRegistrar.access(_:keyPath:)
10019cda0  mov  x0,x26 ; 10019cda4 bl 0x100977030
10019cda8  ldr  x20,[x27,#0x18]                                ; ★ self.languages（[String]）
10019cdac  mov  x0,x20 ; 10019cdb0 bl 0x100976d18              ; swift_bridgeObjectRetain
10019cdb4  mov  x1,x24 ; 10019cdb8 bl 0x10018aafc              ; ★ code = resolveLanguage(languages, selection)
10019cdbc  mov  x24,x0 ; 10019cdc0 mov x25,x1
10019cdc4  mov  x0,x20 ; 10019cdc8 bl 0x100976d00              ; release(languages)
10019cdcc  mov  x8,x21                                        ; ★ x8 = x21 = 间接返回槽（resilient 结果走 x8）
10019cdd0  mov  x0,x24 ; 10019cdd4 mov x1,x25
10019cdd8  bl   0x100972830                                    ; ★ Locale(identifier: code) → 写入 [x21]
10019cddc  mov  x0,#0x0 ; 10019cde0 bl 0x100972938            ; Locale 类型元数据（x0 = md）
10019cde4  mov  x3,x0                                          ; x3 = metadata（VWT 调用约定）
10019cde8  ldur x8,[x0,#-0x8] ; 10019cdec ldr x8,[x8,#0x38]    ; ★ VWT[0x38] = storeEnumTagSinglePayload
10019cdf0  mov  x0,x21 ; 10019cdf4 mov w1,#0x0 ; 10019cdf8 mov w2,#0x1
10019cdfc  blr  x8                                             ; ★ 给 Optional<Locale> 打「有载荷」标
10019ce00  mov  x0,x23 ; 10019ce04 mov x1,x22                 ; format: String
10019ce08  mov  x2,x21                                        ; locale: Locale?（按地址传）
10019ce0c  mov  x3,x19                                        ; arguments: [CVarArg]（阵列对象 1 字）
10019ce10  bl   0x100974990                                    ; ★ String(format:locale:arguments:)
10019ce14  mov  x19,x0 ; 10019ce18 mov x20,x1                 ; 结果 (x0,x1) = String
10019ce1c  mov  x0,x22 ; 10019ce20 bl 0x100976d00             ; release(fmt)
10019ce24  adrp x1,0x100b6d000 ; 10019ce28 add x1,x1,#0x430
10019ce2c  adrp x2,0x100979000 ; 10019ce30 add x2,x2,#0x5f0
10019ce34  mov  x0,x21 ; 10019ce38 bl 0x100029a38             ; destroy 临时槽（VWT[0x08]）
10019ce3c  mov  x0,x19 ; 10019ce40 mov x1,x20
10019ce44  sub  sp,x29,#0x50
10019ce48  ldp  x29,x30,[sp,#0x50] ; 10019ce4c ldp x20,x19 ; 10019ce50 ldp x22,x21 ; 10019ce54 ldp x24,x23
10019ce58  ldp  x26,x25,[sp,#0x10] ; 10019ce5c ldp x28,x27,[sp],#0x60
10019ce7c  ret                                                  ; （被 full.asm 漏掉，按 r176 边界补回）
10019ce64  adrp x0,0x100b6a000 ; 10019ce68 add x0,x0,#0x930
10019ce6c  adrp x1,0x10018b000 ; 10019ce70 add x1,x1,#0xf4
10019ce74  bl   0x100977018                                    ; swift_once(&pred, 0x10018b0f4=AppLanguageStore.shared 初始化器)
10019ce78  b    0x10019cd14
```

（`0x10019ce64..0x10019ce78` 是 `swift_once` 慢路径，位置在返回块之后，属尾随冷块，与 `0x10019c810` 的 `0x10019cad8` 同构。）

#### (b) 参数签名（闭合）

- **x0/x1 = 第 1 个 Swift String（`a`）**：`10019cca0 mov x24,x0` / `10019cc9c mov x23,x1`，随后原样 `mov x0,x24; mov x1,x23` 传进 `0x10019c810`。
- **x2/x3 = 第 2 个 Swift String（`b`）**：`10019cc98 mov x22,x2` / `10019cc94 mov x20,x3`。
- **x4 = 唯一「新」参数**：`10019cc90 mov x19,x4`，而后 `10019ce0c mov x3,x19` → 直接作 `String(format:locale:arguments:)` 的 `arguments:`（**`[CVarArg]` 阵列对象，单字指针**）。**没有第 5 个参数**（无 `mov xN,x5`）。
- **返回值**：`(x0,x1)` = 单个 Swift String（`10019ce3c/ce40` 装回 `x0/x1` 后 `ret`）。
- 判据：3 个 String 的成对用法（只有 `a`、`b` 成对；第三组 `x4/x5` 在 `0x10019cce0..0x10019ccf4` 被显式写 `0/0` = **空串**），以及 `0x100974990` 的符号签名 `format: String, locale: Locale?, arguments: [CVarArg] -> String`（mangled 里 `6format6locale9arguments` 三个 label 齐备 + `Says7CVarArg_pG` = `Array<CVarArg>`）。

⇒ **`func LF(_ a: String, _ b: String, _ args: [CVarArg]) -> String`**（3 参数、5 寄存器、无 swiftself、无 varargs、无 nil）。

#### (c) 语义伪代码（可直接实现）

```swift
// 0x10019cc70 —— App 自研「本地化格式化助手」，自由函数
func LF(_ a: String, _ b: String, _ args: [CVarArg]) -> String {
    // ① 先取「本地化模板」：第三参恒为空串 ⇒ 查表键 = b（英文原句）
    let fmt: String = L(a, b, "")            // 0x10019c810；a=中文源串, b=英文默认值兼查表键
    // ② 再取「当前生效语言码」（与 L 内部同一条链路，编译器没做 CSE，重复取了一次）
    let store = AppLanguageStore.shared      // 0x100bd8c48
    _ = store.selection                      // ObservationRegistrar.access(\selection, kp 0x10097fda8)
    _ = store.languages                      // ObservationRegistrar.access(\languages, kp 0x10097fdd0)
    let code = resolveLanguage(store.languages, store.selection)   // 0x10018aafc
    // ③ 语言码 → Locale（不可失败 → Optional 必为 .some）
    let locale: Locale? = Locale(identifier: code)                 // 0x100972830
    // ④ Foundation 格式化
    return String(format: fmt, locale: locale, arguments: args)     // 0x100974990
}
```

**三点实现要点**：
1. `String(format:locale:arguments:)` 的 `locale` **恒为 `.some(Locale(identifier: code))`**，不是 `nil`：`10019cde8 ldr x8,[x8,#0x38]` 取 VWT 的 `storeEnumTagSinglePayload`，`10019cdf4 mov w1,#0x0` / `10019cdf8 mov w2,#0x1` 表示「`whichCase = 0`、`numEmptyCases = 1`」⇒ 按 Swift 单载荷枚举 ABI，**`0` 即「非空案（有载荷）」**（空案才是 1..numEmptyCases）。因此 `Locale(identifier:)` 的结果被保留。
2. `%d` 之类的占位符由 `String(format:)` 解释 —— **这就是它与 `0x10019c810` 的本质差别**：`0x10019c810` 只做「选串」，`0x10019cc70` 做「选串 + 格式化」；语言/locale 数据源完全相同（`0x10019cc70` 内部**没有**引 `0x100b72a70` 字典，那个只在 `0x10019c810` 里）。
3. 格式化失败/无对应 `.lproj` 时的行为是 `L` 的回退（返回 `b`，即英文原句）——`LF` 自己不做任何回退，`fmt` 已是 `L` 的产物。

#### (d) 调用点普查（45 站点，全 `bl`，**闭合**）

命令：`python3 /tmp/txtr/r402b_sites.py 0x10019cc70 > r411a_sites_cc70.out`（末行 `# sites=45`）。

| 统计项 | 值 |
|---|---|
| 站点数 | **45**（45 个 `bl`，**0 个尾调 `b`**） |
| 宿主函数数 | **38**（45 站点落在 38 个不同 fstart；6 个宿主各 2–3 站：`0x1000539b0`(3)、`0x10030490c`(2)、`0x1002e4ed4`(2)、`0x100271dc8`(2)、`0x100150fbc`(2)、`0x1000e3d2c`(2)，其余 32 站各 1 宿主） |
| 第 3 参形态 | 全部 `x4 = 数组对象`（站点前 1~3 条指令里可见 `mov x4, xN` / `ldr x4, […]` / `ldp x4, …`），`x5` **不参与**（`0x10019cc70` 只读 x4） |
| 间接调用 | **0**（无 `blr`；全 45 条都是直接 `bl 0x10019cc70`） |

**45 条站点里 `a`/`b` 都是「带占位符的模板串」**：扫描器输出的 `imm64=…` 常量按小端直读即可看到 `%d`（`6425`）、`%.2f`、`%@` 之类。例（`0x10003079c`，属 `0x100030594`，取自 `full.asm`）：

```
100030758  mov  x0,#0xace7 ; movk x0,#0x20ac,lsl#16 ; movk x0,#0x6425,lsl#32 ; movk x0,#0x2f20,lsl#48
100030768  mov  x1,#0x2520 ; movk x1,#0x2064,lsl#16 ; movk x1,#0xa1e9,lsl#32 ; movk x1,#0xafb5,lsl#48
           → x0 = 0x2f20_6425_20ac_ace7, x1 = 0xafb5_a1e9_2064_2520
           → (a 的 15 字节 = x0 的 8 字节 ‖ x1 的低 7 字节，高字 0xAF → 计数 15、UTF-8 标 0xA)
              e7 ac ac | 20 | 25 64 | 20 | 2f | 20 | 25 64 | 20 | e9 a1 b5
           → a = "第 %d / %d 页"
100030778  mov  x2,#0x6150 ; movk x2,#0x6567,lsl#16 ; movk x2,#0x2520,lsl#32 ; movk x2,#0x2064,lsl#48
100030788  mov  x3,#0x666f ; movk x3,#0x2520,lsl#16 ; movk x3,#0x64,lsl#32  ; movk x3,#0xed00,lsl#48
           → b = "Page %d of %d"（13 B ASCII，高字 0xED → 计数 13、ASCII 标 0xE）
100030798  mov  x4,x21          ; arguments = 该函数内的 [CVarArg] 阵列（前面 0x100030744 bl 0x10002fe8c 拿到的数）
10003079c  bl   0x10019cc70
```

其他代表性站点（同形态，`a` 为中文模板、`b` 为英文模板，`%d`/`%@` 占位符可见于 `imm64` 字节）：
- `0x100053c5c`（宿主 `0x1000539b0`）：`imm64 0x2f20642520ac0000` → 含 `%d`、`/`；
- `0x100053cf8`（同宿主）：`imm64 0x206e6f6974630000` → `"ction"` 片段（`…action` 类文案）；
- `0x1001ae71c`（宿主 `0x1001ae56c`）：`imm64 0x2072657470610000` → `"apter"`（`…apter %d` 类，章/节计数）；
- `0x1002e50d4` / `0x100271f10`：`0x6174732066310000` → `"1f sta"`（`"… %.1f stars"` 类）；
- `0x100299ee0`：`0x642520646e750000` → `"und %d"`；
- `0x1003aebe0` / `0x1003b7e1c`：`0x736d657469200000` → `" item"` + `0xb9a1e920` → `" %d 句"`（含 `%d`）。

⇒ **`0x10019cc70` 是全 App 的「带参数文案」唯一入口**：45 处全在动态文案（页码/章节/星级/条目计数/隐私声明等），与 `0x10019c810`（465 站点，静态文案）分工清晰、**互不重叠**（`0x10019cc70` 只出现在这 45 个宿主，且这 45 个宿主都靠它做 `%d` 排版）。

#### (e) 两个 callee thunk 的身份（闭合）

```
1000260c8  stp x20,x19,[sp,#-0x20]! ; … ; ldr x0,[x0] ; cbnz x0,ret
1000260e0  ldr x9,[x1] ; asr x8,x9,#32 ; add x0,x1,w9,sxtw ; mov x1,x8 ; mov x2,#0 ; mov x3,#0
1000260f8  bl 0x100976f40 (_swift_getTypeByMangledNameInContext2) ; str x0,[x19] ; … ret
```
⇒ **`0x1000260c8` = `swift_getTypeByMangledNameInContext2` 的「按槽记忆」thunk**（x0 = 8 字节缓存槽地址，x1 = 指向「长度|相对偏移」描述符的指针）。`cc70`、`b728` 用它取 `Locale` / `Language` / `Locale?` 等 resilient 类型元数据；`L`（`0x10019c810`）用 `0x100026200`（缓存版 `swift_getWitnessTable(x2, fn(0xff), 0)`，给 `AppLanguageStore: Observable` 一致性见证）。

```
100029a38  … ; mov x0,x1 ; mov x1,x2 ; bl 0x1000260c8 ; mov x1,x0
100029a54  ldur x8,[x0,#-0x8] ; ldr x8,[x8,#0x8] ; mov x0,x19 ; blr x8 ; … ret
```
⇒ **`0x100029a38(valuePtr=x0, typeref=x1, ctx=x2)` = 「按 (typeref,ctx) 取元数据后调 VWT 槽 0x08」的销毁 thunk**（`cc70` 用它销毁栈上 `Optional<Locale>` 临时槽；`b728` 用它销毁 3 个 Optional（`LanguageCode`/`Script`/`Region`）临时槽，故 `b728` 里出现 3 次）。

---

### 2.2（点名 2）`0x10019b728`：语言标识符 → 36 槽索引的「归一化助手」（闭合）

#### (a) 边界 / 规模

| 项 | 值 |
|---|---|
| 边界（`r176_fstarts.json`） | **`0x10019b728..0x10019c810`**（`0x10e8` = 4328 B = 1082 槽） |
| 指令数 | **1081**（缺 1 条 = 末尾 `ret`，`full.asm` 口径） |
| 前一个函数 | `0x10019b2f4..0x10019b6bc`（`0x3c8`，`Dictionary(uniqueKeysWithValues:)` 特化，补证36 §2.1(d) 已记） |
| 后一个函数 | `0x10019c810..0x10019cb08`（三参本地化助手 `L`） |
| 入参 | **`(x0, x1)` = 单个 Swift String（语言标识符）**：`10019b748 mov x20,x1` / `10019b74c mov x21,x0`，随后 `10019b8a0..10019b8ac` 原样喂给 `Locale(identifier:)` |
| 返回 | **`w0` = 单字节（UInt8 语义）**：全函数所有出口都汇到 `0x10019bcf4`（收尾 `sub sp,x29,#0x50 / ldp…`，末尾 `ret` 被 `full.asm` 漏掉），出口前统一 `mov w0,#imm` |
| 站点 | **1 个**：`0x10018abcc`（`r411a_sites_b728.out` 末行 `# sites=1`，宿主 `0x10018aafc`） |
| 是否在 `0x10018bd98` 里 | **否**（`0x10018bd98` 的 `bl` 目标里没有 `0x10019b728`；后者全镜像只有上面 1 个站点） |

#### (b) 结构：三段

**段 1（`0x10019b728..0x10019b8f8`）—— 6 次栈上临时槽 + `Locale` 解析**

```
10019b728  stp x28,x27,[sp,#-0x60]! ; … ; 10019b744 sub sp,sp,#0x40
10019b748  mov x20,x1 ; 10019b74c mov x21,x0            ; 保存入参 String
10019b750  adrp x0,0x100b72000 ; add x0,x0,#0xb78       ; 缓存槽 0x100b72b78
10019b758  adrp x1,0x10097f000 ; add x1,x1,#0xe20       ; 类型上下文 0x10097fe20
10019b760  bl 0x1000260c8                                ; → 类型元数据（Region?）
10019b764  ldur x8,[x0,#-0x8] ; ldr x9,[x8,#0x40]        ; VWT[0x40] = size
10019b76c..77c  add x8,x9,#0xf ; and x8,x8,#~0xf ;
               adrp x16,0x100b19000 ; ldr x16,[x16,#0xf28] ; ___chkstk_darwin
               blr x16
10019b780..78c  mov x9,sp ; sub x8,x9,x8 ; stur x8,[x29,#-0x78] ; mov sp,x8   ; 槽 #1（Region?）
…        （同型重复 5 次：缓存槽 0x100b72b80/0x100b72b88/…、上下文 0x10097fe28/0x10097fe30/…）→ 槽 #2..#6
10019b7d0  mov x0,#0x0 ; 10019b7d4 bl 0x100972920      ; Locale.Language 元数据
10019b7dc..820  用其 VWT[0x40] 再开 2 个槽（x26、x28）  ; Language / Language 临时
10019b860  mov x0,#0x0 ; 10019b864 bl 0x100972938      ; Locale 元数据
10019b86c..894  再开 1 个槽（x23）                      ; Locale 临时
10019b898  mov x0,x20 ; bl 0x100976d18                 ; retain（入参）
10019b8a0  mov x8,x23 ; mov x0,x21 ; mov x1,x20
10019b8ac  bl 0x100972830                              ; ★ Locale(identifier: 入参) → [x23]
10019b8b0  mov x8,x28 ; mov x20,x23 ; 10019b8b8 bl 0x10097292c   ; locale.language → [x28]
10019b8bc  mov x8,x27 ; mov x20,x28 ; 10019b8c4 bl 0x100972908   ; language.languageCode → [x27]（Optional）
10019b8c8  ldr x21,[x19,#0x8]                          ; VWT 槽（释放用）
10019b8cc  mov x0,x28 ; mov x1,x25 ; 10019b8d4 blr x21  ; 释放 language 临时
```

**段 2（`0x10019b8d8..0x10019b934`）—— `languageCode` 为 nil 立刻判「不认」**

```
10019b8d8  mov x0,#0x0 ; 10019b8dc bl 0x100972860     ; LanguageCode 元数据
10019b8e8  ldr x8,[x19,#0x30]                          ; VWT[0x30]（Optional 判定）
10019b8ec  mov x0,x27 ; mov w1,#0x1 ; mov x2,x28
10019b8f8  blr x8                                      ; getEnumTagSinglePayload(opt, 1)
10019b8fc  cmp w0,#0x1
10019b900  b.ne 0x10019b934                            ; 有值 → 进入比较段
10019b904  adrp x1,0x100b72000 ; add x1,x1,#0xb88      ; 销毁临时槽 #…
10019b918  bl 0x100029a38                              ; destroy thunk
10019b91c  ldr x8,[x24,#0x8] ; … ; 10019b928 blr x8    ; 释放 Locale 临时
10019b92c  mov w0,#0x24 ; 10019b930 b 0x10019bcf4      ; ★ 不认：返回 0x24（= 36）
```

**段 3（`0x10019b934..0x10019c80c`）—— 35 路字面量比较（`stringCompareWithSmolCheck` × 39）**

每路形态完全一致（小串内联比较 + 失败落 `stringCompareWithSmolCheck` 兜底）：

```
10019b95c  mov  w8,#0x687a            ; "zh"（2 字节 ASCII 小串 lo）
10019b960  cmp  x23,x8 ; 10019b964 b.ne 0x10019b984
10019b968  mov  x8,#-0x1e00000000000000 ; 0xE2_0000_0000_0000 → 计数 2、ASCII
10019b96c  cmp  x20,x8 ; 10019b970 b.ne 0x10019b984
…
10019b984..998  mov w0,#0x687a ; mov x1,#0xE2… ; bl 0x100975ea8  ; stringCompareWithSmolCheck(code,"zh")
10019b9a0  tbz  w0,#0x0, <下一路>                    ; 不等 → 下一路
10019b9a4  bl   swift_bridgeObjectRelease
10019b9ac  …                                          ; 命中 → 释放临时 → mov w0,#<索引> → b 0x10019bcf4
```

**`zh` 的二级细分（唯一带二级判定的语种）**：
- `script.identifier == "Hans"`（`10019ba78 mov w26,#0x6148 ; movk w26,#0x736e,lsl#16` → `0x736e6148` = "Hans"，高字 `-0x1c00000000000000` = `0xE4…` 计数 4）→ **返回 1**（`10019baf0 mov w0,#0x1`）；
- `script.identifier == "Hant"`（`10019bc34 mov w8,#0x6148 ; movk w8,#0x746e,lsl#16` = "Hant"）→ **返回 3**（`10019bcf0 mov w0,#0x3`）；
- 两者都不是 / `script` 为 nil（`10019b9f8 cmp w0,#0x1` / `10019ba4c cmp w0,#0x1` 判 `.none`）→ 走 **地区静态表**：

```
10019bb44  adrp x0,0x100b70000 ; add x0,x0,#0x8d0          ; 0x100b708d0 元数据
10019bb4c  adrp x1,0x10097b000 ; add x1,x1,#0x660          ; 0x10097b660 一致性
10019bb54  bl 0x1000260c8                                   ; 数组类型元数据
10019bb58  adrp x1,0x100b6a000 ; add x1,x1,#0xed0          ; ★ 静态数组对象 0x100b6aed0
10019bb60  bl 0x100976fac                                    ; swift_initStaticObject → x23
10019bb68..8c 在栈上空出 0x20 字节闭包上下文，把 (x21,x20)=region 字面量塞进去
10019bb94  adrp x0,0x100029000 ; add x0,x0,#0xc08          ; 闭包体 0x100029c08
10019bb9c  mov x2,x23 ; 10019bba4 bl 0x100189590           ; ★ Array.contains(where:)（流式遍历）
10019bba8  mov x21,x0
10019bbb4  mov w24,#0x3                                    ; 默认值 3
10019bbc0  bl 0x100976cc4                                   ; _swift_arrayDestroy（销毁 0x18 字节数组闭包）
10019bbe4  tst w21,#0x1
10019bbe8  csinc w0,w24,wzr,ne                             ; ★ 命中 → 3（zh-Hant）；未命中 → 1（zh-Hans）
10019bbec  b 0x10019bcf4
```

静态数组对象 `0x100b6aed0` 实测（直接读镜像）：
```
0x100b6aed0  0x0            ; metadata 占位
0x100b6aed8  0x0            ; refcount 占位
0x100b6aee0  0x3            ; ★ count = 3
0x100b6aef0  0x5754 / hi 0xE2…   → "TW"
0x100b6af00  0x4b48 / hi 0xE2…   → "HK"
0x100b6af10  0x4f4d / hi 0xE2…   → "MO"
```
⇒ **地区表 = `["TW","HK","MO"]`**：**无 script 的 `zh` 若地区命中台/港/澳 → zh-Hant(3)，否则 zh-Hans(1)。**

**旧代码兼容（两处）**：
- `id` 路：`id`（`10019bdd4 mov w0,#0x6469`）**或** `in`（`10019bdf0 mov w8,#0x6e69`）→ 都返回 **7**（`10019be20 mov w0,#0x7`）；
- `he` 路尾部：`iw`（`10019c7bc mov w8,#0x7769`，旧希伯来语码）命中 → 跳 `0x10019c378`（= 返回 **23** = `he`）。

**兜底**：全部 35 路不中 → `10019c808 tbz w21,#0x0, 0x10019b92c` → `mov w0,#0x24`。

#### (c) 返回表（逐项落地，闭合）

| 返回(w0) | 比较字面量（小串 lo / 高字） | 语义（槽码） |
|---|---|---|
| `0x1` | `zh` + script `Hans`（`0x736e6148`） | zh-Hans |
| `0x2` | `0x6e65` → "en" | en |
| `0x3` | `zh` + script `Hant`（`0x746e6148`）或 region ∈ {TW,HK,MO} | zh-Hant |
| `0x4` | `0x7365` → "es" | es |
| `0x5` | `0x7470` → "pt" | pt（→ pt-BR 槽，见下） |
| `0x6` | `0x6968` → "hi" | hi |
| `0x7` | `0x6469` → "id" 或 `0x6e69` → "in" | id |
| `0x8` | `0x616a` → "ja" | ja |
| `0x9` | `0x6f6b` → "ko" | ko |
| `0xa` | `0x7266` → "fr" | fr |
| `0xb` | `0x6564` → "de" | de |
| `0xc` | `0x7572` → "ru" | ru |
| `0xd` | `0x6976` → "vi" | vi |
| `0xe` | `0x6874` → "th" | th |
| `0xf` | `0x7469` → "it" | it |
| `0x10` | `0x6c6e` → "nl" | nl |
| `0x11` | `0x7673` → "sv" | sv |
| `0x12` | `0x6164` → "da" | da |
| `0x13` | `0x626e` → "nb" | nb |
| `0x14` | `0x6966` → "fi" | fi |
| `0x15` | `0x6c70` → "pl" | pl |
| `0x16` | `0x7261` → "ar" | ar |
| `0x17` | `0x6568` → "he"（或 legacy `iw`） | he |
| `0x18` | `0x7363` → "cs" | cs |
| `0x19` | `0x6c65` → "el" | el |
| `0x1a` | `0x7568` → "hu" | hu |
| `0x1b` | `0x6f72` → "ro" | ro |
| `0x1c` | `0x6b73` → "sk" | sk |
| `0x1d` | `0x7268` → "hr" | hr |
| `0x1e` | `0x6c73` → "sl" | sl |
| `0x1f` | `0x7274` → "tr" | tr |
| `0x20` | `0x736d` → "ms" | ms |
| `0x21` | `0x6b75` → "uk" | uk |
| `0x22` | `0x7465` → "et" | et |
| `0x23` | `0x766c` → "lv" | lv |
| **`0x24`** | （无字面量）`languageCode == nil` 或 35 路全不中 | **无效 / 不认（=36）** |

（35 个有效索引 + 1 个无效码 = 36 个取值，与 36 槽表 `0x10018a4b0` 的「36 项、含一个 `system` 槽」口径吻合：**返回的 w0 就是槽号**，`0x10018a4b0(rawByte)` 再把槽号翻成语言码串。补证35/36 记的 36 槽里槽 0 为 `system`，而本函数**永远不返回 0**（35 路有效值 1..35 + 无效 36）⇒ **槽 0（system）无法由语言标识符命中，只能来自 `AppLanguageStore.selection` 的存储值**，这与 `0x10018aafc` 的「`selection` 映射成 `system` 时走 languages 兜底」逻辑自洽。）

#### (d) 角色判定（闭合）

`0x10019b728` 的语义 = **「平台语言标识（`Locale.preferredLanguages` 那类，含 `zh-Hans-CN`/`pt-BR`/`in`/`iw` 等变体）→ App 内部 36 槽里的某一个槽号」的归一化函数**，是 `0x10018a4b0`（槽号 → 语言码）的**逆映射**。`0x10018aafc` 用它做「**过滤无效语种**」：

```
10018abcc  bl 0x10019b728                   ; 唯一站点（补证36 记的「从 0x10019b728 取 1 字节 raw」正确）
…
10018abe8  cmp w21,#0x24 ; b.eq <跳过>       ; 0x24 = 不认 ⇒ 丢弃该候选
```
⇒ 这就是「跟随系统」时 `languages` 列表里被丢弃项的判据：**只有能被 `0x10019b728` 认出的语种才参与「首个有效语言」的选举**；不认 → `0x10019b728` 返回 `0x24` → 跳过。**不是字典初始化器的一部分**（`0x10018bd98` 只造 `.lproj` → `NSBundle` 表，不涉及本函数）。

---

### 2.3（点名 3）7 个「`x4` 来自 `ldur/ldp`」站点的第三参真值（闭合）

命令：`full.asm` 抽 7 个站点前 `0x140` 字节上下文 + 反向查「谁跳到该尾块」（`rg` 全镜像引用计数）。**7 个站点 `x5` 全部是显式 `mov x5,#0`**，`x4` 的来源与「进块条件」如下（`x4` 的真值由进块条件反证）：

| # | 站点 | 宿主 fstart | `x5` | `x4` 的真实来源（指令原文） | 该尾块**唯一入边** | 第三参判定 |
|---|---|---|---|---|---|---|
| 1 | `0x100212d50` | `0x100212a50` | `100212d4c mov x5,#0` | 块内无写；上游 `100212cb0 ldp x4,x1,[x8]`（String 对 lo=x4 / hi=x1；`x8` 由 `100212ca8 ldrsw x8,[x27,#0x60]` 的字段偏移算出） | `100212cb4 cbz x1, 0x100212d1c` —— **hi==0 才进块** | **空串**：String 不变量（hi=0 ⇒ lo=0）⇒ x4=0 |
| 2 | `0x10021b978` | `0x10021b5dc` | `10021b974 mov x5,#0` | `10021b970 mov x4,x27` | `10021b7f8 cbz x26, 0x10021b940`，而 `10021b7f4 ldp x27,x26,[x8]`（lo=x27 / hi=x26） | **空串**：进块即 x26(hi)==0 ⇒ x27(x4)==0 |
| 3 | `0x1002d5df8` | `0x1002d5934` | `1002d5df4 mov x5,#0` | `1002d5df0 ldur x4,[x29,#-0xa8]`（与 `-0xa0` 成对：hi 在 `-0xa0`、lo 在 `-0xa8`） | `1002d5cf4 ldur x20,[x29,#-0xa0]` → `1002d5cf8 cbz x20, 0x1002d5dc4` —— **hi==0 才进块** | **空串** |
| 4 | `0x1002d828c` | `0x1002d73b8` | `1002d8288 mov x5,#0` | `1002d8254 ldr x4,[x19,#0x130]`（String 字段 lo 字，字段对 = `0x130/0x138`） | `1002d7b00 ldr x0,[x19,#0x138]` → `1002d7b04 cbz x0, 0x1002d8254` —— **hi(0x138)==0 才进块** | **空串** |
| 5 | `0x10030b748` | `0x10030b48c` | `10030b744 mov x5,#0` | `10030b718 ldr x4,[x9]`（`x9 = 基址 + fieldOffset`，`10030b6d4 ldrsw x9,[x9,#0x60]`） | `10030b6dc ldr x10,[x9,#0x8]` → `10030b6e0 cbz x10, 0x10030b718` —— **hi(字段+8)==0 才进块**；另一路 `10030b710 mov x4,#0` 也显式 0 | **空串** |
| 6 | `0x100317454` | `0x1003170f8` | `100317450 mov x5,#0` | `100317418 ldp x4,x1,[x29,#-0xe0]`（**String 对 lo=x4 / hi=x1**，值由上一条 `100317400 bl 0x100317760` 返回） | `1003173c8 b 0x100317420` 无条件进，但块内 `10031741c cbnz x1, 0x10031745c` —— **hi(x1)!=0 就跳走，落下即 hi==0** | **空串**（判据最硬：hi 字就是 x1 本身） |
| 7 | `0x10036feec` | `0x10036f8dc` | `10036fee8 mov x5,#0` | `10036feb8 ldr x4,[x19,#0x2a0]`（String 字段 lo 字，字段对 = `0x2a0/0x2a8`） | `10036fd50 ldr x24,[x19,#0x2a8]` → `10036fd54 cbz x24, 0x10036feb0` —— **hi(0x2a8)==0 才进块** | **空串** |

**统一规律（闭合）**：这 7 个站点都不是「真的从内存里读了个未知值当第三参」，而是 Swift 编译器把**两条都产出 `""` 的分支**归并成同一个 `bl`：

- 路径 A（非空分支）：`mov x4,#0` + `mov x5,#0`（显式空串，见站点 5 的 `10030b710`、站点 6 的 `1003173c4`）；
- 路径 B（空分支）：`hi == 0` 的 `cbz/cbnz` 才落到该块，块内**只装 lo 字**（由 String 不变量「hi=0 ⇒ 整串为空 ⇒ lo=0」保证为 0），`x5` 直接 `mov x5,#0`。

⇒ **7/7 第三参 = 空串（= 查表键退化为第二参 `b`）**，与补证36「判定为空串」一致，本轮把「判定」升级为**逐站点闭合**（判据从「抽检 2 处 `mov x5,#0`」升为「7 站点入边 + hi/lo 成对加载全落地」）。**没有任何一个站点给出非空第三参**（全 App 第三参非空仍只有补证36 的 4 站：`tab.Library` / `tab.Records` / `tab.Settings` / `privacy.localData`）。

---

### 2.4（点名 4）`0x100b72a78`：why 经全局读取（事实层闭合）

#### (a) 槽的身份：`__DATA,__data`，raw=0，**不在链上**，**无写点**

| 检查 | 工具/命令 | 结果 |
|---|---|---|
| 段/原值 | `python3 r402b_meta.py 0x100b72a78` + 直读镜像 | **`__DATA,__data`，u64 = 0x0**（同一 8 字节组 `0x100b72a70` 也是 0，它就是补证36 解出的 `[String:NSBundle]` 字典槽） |
| 是否在 chained-fixup 链上 | **`python3 r411a_chain.py 0x100b72a78 0x100b72a70 0x100b72a80`** | `0x100b72a78` / `0x100b72a70` **NOT in any chain**；**同页 `0x100b72a80` = fmt=6 page=9 BIND ordinal=2987 addend=0 → `_OBJC_METACLASS_$__TtCs12_SwiftObject`（lib_ord=33）** ⇒ **该页确实有链**（新遍历器有效），而 `0x100b72a78` 恰好不在链上 |
| 全镜像读点 | `rg '#0xa78\]' full.asm` → 59 条，再按「前一条是 `adrp …,0x100b72000`」筛 | **26 个全局槽读点**（见 (b)）；其余 33 条是 `[xN,#0xa78]` 的**结构体字段**访问（基址是寄存器，非全局），**不涉及本槽** |
| 全镜像写点 | 同上（5 条 `str/strb …#0xa78]`） | **0 个写本槽**：`10005f2f8 str x20,[x22,#0xa78]`、`1000e4e84 str x9,[x8,#0xa78]`、`1001054e0 str d8,[x22,#0xa78]`、`100264dfc strb w23,[x19,#0xa78]`、`1003840a0 str d14,[x19,#0xa78]` —— 基址全是**对象寄存器**（x22/x8/x19），不是 `0x100b72000` 页；附近的真实写点是 `10018c220 str x8,[x9,#0xa70]`（写的是**邻居** `0x100b72a70` 字典槽） |
| 是否有 lazy 初始化器 / `swift_once` 谓词 | 全镜像无对 `0x100b72a78` 的写，也无以它为谓词的 `swift_once` | **无** |

⇒ **判定**：该槽**不是** dyld 延迟绑定（无 bind/rebase、无 fixup 链）、**不是**跨 TU 可写常量（无写点、无初始化器）——**它是纯静态的零值常量槽，运行期恒为 0**。

#### (b) 读点普查：26 站点 / 25 宿主函数，**全部属 `AppLanguageStore` 的 `@Observable` 家族**

| 序号 | 站点 | 宿主 fstart | 序号 | 站点 | 宿主 fstart |
|---|---|---|---|---|---|
| 1 | `0x100118750` | `0x100118428` | 14 | `0x10019cd30` | **`0x10019cc70`** |
| 2 | `0x10018b15c` | `0x10018b130` | 15 | `0x1002552a0` | `0x100255194` |
| 3 | `0x10018b1e4` | `0x10018b1b4` | 16 | `0x1003042a0` | `0x100303fc0` |
| 4 | `0x10018b318` | `0x10018b264` | 17 | `0x100306a54` | `0x1003067bc` |
| 5 | `0x10018b3c8` | `0x10018b264` | 18 | `0x10031392c` | `0x100312e2c` |
| 6 | `0x10018b4d8` | `0x10018b480` | 19 | `0x100317968` | `0x100317760` |
| 7 | `0x10018b5bc` | `0x10018b590` | 20 | `0x100321804` | `0x100321760` |
| 8 | `0x10018b648` | `0x10018b618` | 21 | `0x10032250c` | `0x1003223d4` |
| 9 | `0x10018b758` | `0x10018b6d0` | 22 | `0x10032e000` | `0x10032dfa0` |
| 10 | `0x10018b7ec` | `0x10018b7d8`（`AppLanguageStore.init`） | 23 | `0x1003378a0` | `0x100337548` |
| 11 | `0x10018b8f8` | `0x10018b8c0` | 24 | `0x100337d98` | `0x100337c74` |
| 12 | `0x10018bab0` | `0x10018ba98` | 25 | `0x1003c7ff8` | `0x1003c7f70` |
| 13 | `0x10019c880` | **`0x10019c810`**（三参本地化助手 `L`） | 26 | `0x100439a50` | `0x100439710` |

**25 个宿主函数的 `bl` 目标统计**（`full.asm` 流式）：**25/25 都调用 `AppLanguageStore` 家族成员**（`0x10018aafc` 语言码解析 / `0x10018a4b0` 槽→码 / `0x10018a6a4` 36 槽语言表 / `0x10018a044`）：
- `0x10018aafc` 命中 **16** 个宿主（`0x100118428`、`0x10018b590`、`0x10018b618`、`0x10018b6d0`、`0x10018b7d8`、`0x10018b8c0`、`0x10019c810`、`0x10019cc70`、`0x100255194`、`0x100303fc0`、`0x1003067bc`、`0x100317760`、`0x100321760`、`0x1003223d4`、`0x1003c7f70`、`0x100439710`）；
- `0x10018a4b0` 命中 **8** 个宿主（`0x10018b130`、`0x10018b1b4`、`0x10018b264`、`0x10018b480`、`0x10018b618`、`0x10018b6d0`、`0x100337548`、`0x100337c74`）；
- `0x10018a6a4` 命中 **3** 个宿主（`0x10032dfa0`、`0x100337548`、`0x100337c74`）。

⇒ **该槽是「一个类的私有偏移」，不是「多个类共享的通用常量」**（这条把 `AppLanguageStore` 的 `@Observable` 访问器家族一句话锁死）。

#### (c) 使用形态（站点上下文，闭合）

以补证36 未读过的最短一处 getter 为例（`0x10018b130..0x10018b1b4`，`r326_dump` 直出）：

```
10018b130  sub  sp,sp,#0x40 ; … ; 10018b144 mov x19,x20        ; ★ x20 = swiftself = AppLanguageStore 实例
10018b148  adrp x0,0x10097f000 ; add x0,x0,#0xda8 ; 10018b150 bl 0x100976e98   ; keyPath(\.selection)
10018b154  mov  x21,x0
10018b158  adrp x8,0x100b72000                                  ; 页基址
10018b15c  ldr  x20,[x8,#0xa78]                                 ; ★ x20 = *(0x100b72a78) = 0
10018b160  str  x19,[sp,#0x8]                                   ; 栈上放 subject（间接传参）
10018b164  adrp x0,0x100b7f000 ; add x0,x0,#0x1a0              ; 一致性备忘槽
10018b16c  adrp x1,0x10018b000 ; add x1,x1,#0xaf4              ; AppLanguageStore 元数据访问器
10018b174  adrp x2,0x10097f000 ; add x2,x2,#0xd88              ; Observable 一致性描述符
10018b17c  bl   0x100026200                                     ; 缓存版 swift_getWitnessTable
10018b180  mov  x2,x0
10018b184  add  x0,sp,#0x8                                      ; x0 = &subject（泛型 Subject 走间接）
10018b188  add  x20,x19,x20                                     ; ★ x20 = self + 0 = self（ObservationRegistrar 的 swiftself）
10018b18c  mov  x1,x21 ; 10018b190 bl 0x100972b48               ; ObservationRegistrar.access(_:keyPath:)
10018b194  mov  x0,x21 ; 10018b198 bl 0x100977030               ; swift_release(keyPath)
10018b19c  ldrb w0,[x19,#0x10]                                  ; ★ 返回 self.selection（1 字节枚举 raw）
10018b1a0..1ac  ldp… / add sp,sp,#0x40 ; ret
```
`0x10019c810` 里同一形态：`10019c880 ldr x22,[x8,#0xa78]` → `10019c8ac add x20,x23,x22` → `10019c8b8 bl 0x100972b48`。
`0x10019cc70` 里：`10019cd30 ldr x28,[x8,#0xa78]` → `10019cd5c add x20,x27,x28` → `10019cd68 bl 0x100972b48`。

**语义（结论）**：这 26 处形态完全一致——
`adrp x8,0x100b72000 ; ldr xN,[x8,#0xa78] ; … ; add x20, self, xN ; bl ObservationRegistrar.access/withMutation`
⇒ 该槽是 **`@Observable` 宏为 `AppLanguageStore` 合成的 `_$observationRegistrar` 存储属性的「字段偏移全局量（field-offset global）」**，编译器没有把它内联成立即数而发了一次 `ldr`；**镜像值 = 0 ⇒ `x20 = self`**。

#### (d) 与「为何是 0」的冲突（明确标 未证实）

同一类内其它字段是**立即数绝对偏移**：`10018b19c ldrb w0,[x19,#0x10]`（`selection` @ 0x10）、`10019c8f8 ldr x21,[x23,#0x18]`（`languages` @ 0x18）⇒ 若 `_$observationRegistrar` 是对象里的第 3 个存储属性，其绝对偏移应 ≥ `0x20`，而该槽静态值却是 **0**。二者不能同时为真，除非（下列二选一，均**未证实**）：
- **(H1)** 该槽不是「绝对字节偏移」而是「**字段偏移向量索引/相对量**」或编译器用的另一种约定（此时 0 合法，`x20 = self` 亦合法，即 registrar 被当作「对象自身」访问）；
- **(H2)** 运行期该槽被写到 0x20 之类的值 —— 但静态侧**没有任何写点**（26 读 / 0 写 / 0 fixup），要成立只能靠我们看不到的机制（例如其它 dylib 的静态初始化按址写），**证据不支持**。
**判据（下一步）**：lldb 在 `0x10018b188` 打印 `x20`/`*(uint64_t*)0x100b72a78` 即可一锤定音。**不影响本轮任何语义结论**：`0x10019c810` / `0x10019cc70` 的语义只依赖 `AppLanguageStore.shared` 的字段读取（`#0x10`、`#0x18`），与 registrar 偏移无关。

---

### 2.5（点名 5）`.lproj` / `.strings` 资源：**在包内，可解**（一行判定 + 明细）

```
Payload/txt-reader.app/  ——  35 个 .lproj（顶层）
ar cs da de el en es et fi fr he hi hr hu id it ja ko lv ms nb nl pl pt-BR ro ru sk sl sv th tr uk vi zh-Hans zh-Hant
```
| 项 | 数量 | 备注 |
|---|---|---|
| `.lproj` 目录 | **35** | 与 `0x10018bd98` 构造的 `[String:NSBundle]` 的 **35** 个键**一一对应**（36 槽剔 `system`） |
| `Localizable.strings` | **34** | **唯一缺者 = `zh-Hans.lproj`**（它只有 `Localizable.stringsdict`）—— 与代码侧「`zh-Hans` 直接返回第 1 参、从不查 `.lproj`」（`0x10019c810` 的 `cmp "zh-Hans"` 短路）**完全自洽** |
| `Localizable.stringsdict` | **34** | 复数/变量表 |
| `InfoPlist.strings` | **35** | 应用名等 |
| 格式 | Apple **binary plist**（`file` 判定） | 用 `plistlib` 可直接解 |
| `en.lproj/Localizable.strings` 键数 | **458** | 代码侧反推的 4 个键全部命中：`tab.Library`→`"Library"`、`tab.Records`→`"Records"`、`tab.Settings`→`"Settings"`、`privacy.localData`→`"Imported TXT, EPUB, PDF, and Markdown files and reading data are processed and stored on your device, without automatic…"`、另有 `System Default`→`"System Default"` |
| 其它包内 `.strings` | `Readium_ReadiumShared.bundle/{en,it,fr}.lproj/W3CAccessibilityMetadataDisplayGuide.strings`（第三方，与本地化助手无关） |

⇒ **补证36 §四-5「Localizable.strings 键集合未列」本轮闭合**：资源在二进制外但在 App 包内，`zh-Hans` 无 `.strings` 是设计（源串即中文）。

---

## 三、更正

1. **更正补证36 §六-1 的猜测（`0x10019cc70` 语义）** —— 原文：「猜测是『四参：含 bundle/table 覆盖』或『带 `%@` 替换』——本轮未验证，勿引用」。
   **实测**：`0x10019cc70` 是 **3 个参数占 5 个寄存器**（`x0/x1`=a、`x2/x3`=b、**`x4`=`[CVarArg]`**），另有 2 个栈上临时槽由 `___chkstk_darwin` 分配；它**没有** bundle/table 参数（`table` 仍固定 `"Localizable"`，在 `0x10019c810` 里常量拼出），**不查第二张表**；`%@`/`%d` 的替换不是自己实现，而是转交 Foundation `String(format:locale:arguments:)`（`0x100974990`）。locale 不是覆盖参数，而是**由当前生效语言码现算的 `Locale(identifier:)`**（恒 `.some`）。
2. **更正方法（`r402b_chain.py` 的 bug，影响补证36 §2.1(d) 与 §四-1 的措辞）** —— 旧脚本 `if start == 0: continue` 把「`page_start == 0`（链从页内偏移 0 起）」当无效页跳过（合法 NONE 是 `0xFFFF`；`0x8000` 是 multi-start 溢出表）；它也不处理 multi-start。本轮 `r411a_chain.py` 修正后重跑：
   - 结论**不变**：`0x100b72a78`、`0x100b72a70`、`0x100b6a930/938`、`0x100bd8c48` 均**不在**任何 chained-fixup 链上（`0x100bd8c48` 文件原值 `0x55a8b005a4674` 是 `__common`/已带值，另议）；
   - 但**「页 9 无 page_start」这句是错的**：页 9（`0x100b72000` 起）**有链**，链上条目包含 `0x100b72a80`（`fmt=6 BIND ordinal=2987 → _OBJC_METACLASS_$__TtCs12_SwiftObject`）。所以「不在链上」是**逐槽判定**的结果，不是整页无链。
   - 同时本轮用修正后的遍历器解出 `0x100b19f28 → ___chkstk_darwin`（`cc70` / `b728` 里的 `blr x16`）与 `0x100b65f88 → _OBJC_CLASS_$_NSBundle`、`0x100b64618/0x100b64ee8` 两条 rebase（`mainBundle` / `localizedStringForKey:value:table:`），与补证36 的结论互证。
3. **更正/补全补证36 §四-3（`0x10019b728` 未读）** —— 原文：「未读它 `0x10e8` B 的函数体」。**实测**：它是一个**完整的 35 路语言标识符归一化函数**（Foundation `Locale` 解析 + 35 个字面量 + `["TW","HK","MO"]` 地区表 + `in`/`iw` 兼容 + 兜底 `0x24`），返回的就是 **36 槽表的槽号**；全镜像**只有 1 个站点**（`0x10018abcc` ⊆ `0x10018aafc`），**不在 `0x10018bd98` 字典初始化器里**。
4. **补充（不是推翻）补证36 §四-2（7 个 `x4` 站点）** —— 原判定「空串」维持，但**判据升级**：不再是「`x5=0` ⇒ 必为空」，而是逐站点查到 **`hi` 字为零的 `cbz/cbnz` 入边** 与 **`ldp x4,x1` 的成对加载**（见 §2.3 表）。7/7 闭合，无反例。
5. **更正措辞（补证36 §四-4「`0x100b72a78` 为何要走全局」）** —— 原文「可能与该类/该模块的 resilient 元数据布局或编译器的 field-offset 共享变量有关」。本轮把**事实**坐实（`__DATA,__data`、raw 0、不在链、0 写点、26 站点全属同一 `@Observable` 类），并把「为什么值 0」明确留作未证实（见 §2.4(d) 的 H1/H2）。
6. **补全（补证36 §四-5 / §2.1(d) 涉及的资源问题）** —— 资源在包内：35 `.lproj`、34 `Localizable.strings`（缺 `zh-Hans`）、`en` 458 键，代码侧 4 个反推键全在。
7. **口径核对**：任务书/补证36「`0x10019cc70` 45 处调用」= 本轮 45 站点，**全为 `bl`、无尾调**（与 `0x10019c810` 有 14 条尾调不同）；45 站点分布在 **38 个互不相同的宿主函数**（6 个宿主 2–3 站）。

---

## 四、未证实

1. **`0x100b72a78` 静态值为 0 与「`_$observationRegistrar` 应 ≥0x20」的口径冲突**（§2.4(d) H1/H2）。静态侧已穷尽（读/写/fixup/初始化器），**必须 lldb**（在 `0x10018b188` 或 `0x10019c8ac` 看 `x20` 与 `*(u64*)0x100b72a78`）。**不影响任何语义结论**。
2. **`0x1000260c8` 几个缓存槽对应的精确类型名**（`0x100b6d430/0x1009795f0`、`0x100b72b78/0x10097fe20` 等 typeref 的 mangled 名解码未精修）：本轮只按用途判定为 `Locale` / `Locale?` / `Language` / `Script` / `Region` / `LanguageCode`（依据是后续调用的符号名，属**强推断**）。
3. **`0x100189590` 的身份**：`b728` 里对 `["TW","HK","MO"]` 的遍历调它（传闭包上下文 + 数组，返回 `w0` 供 `tst w21,#1`）。形态强烈指向 `Array.contains(where:)`（或 `Sequence.contains(where:)`）特化（**强推断**，依据：`ldr x8,[x2,#0x10]` 取 count、循环 `blr x19` 调闭包、返回布尔）。闭包体 `0x100029c08` 未逐行读。
4. **`0x10019cc70` 45 站点里 `x4` 阵列的元素构成**（每个 `%d` 对应哪个 `Int`/`Double`/`String`）未逐站点解；本轮只证「`a`/`b` 是带占位符模板、`x4` 是 `[CVarArg]` 阵列」。
5. **`0x10018a044`**：本轮在 25 个宿主里见到 `bl 0x10018a044`（`0x10018b480/0x10018b590/0x10018b618/0x10018b6d0` 等），未读其体（它紧邻 36 槽表 `0x10018a4b0` 之前，推测与该表/`AppLanguage` 初始化相关，**未验证**）。
6. **`.lproj` 内键与 465 个 `L()` 站点文案的 1:1 对照**（本轮只核了 5 个键；要做「1:1 复刻」可写脚本把 `en.lproj` 458 键与代码侧 465 站点的 `b` 串比对，属下一轮可选工作）。

---

## 五、本轮新脚本清单（前缀 `r411a_`，均 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| **`r411a_chain.py`** | ★ **修正版 `LC_DYLD_CHAINED_FIXUPS` 链遍历器**：`python3 r411a_chain.py <hexaddr…>`。修 `r402b_chain.py` 两处 bug（`page_start==0` 当无效、未处理 `0x8000` multi-start）；支持 `fmt=6/2`（`DYLD_CHAINED_PTR_64_OFFSET` / `_64`）与 arm64e 族；输出 `BIND ordinal → import 名（lib_ord）` / `REBASE target`。本轮解出 `0x100b19f28 → ___chkstk_darwin`、`0x100b72a80 → _OBJC_METACLASS_$__TtCs12_SwiftObject`、`0x100b65f88 → _OBJC_CLASS_$_NSBundle`、`0x100b64618/0x100b64ee8 → mainBundle / localizedStringForKey:value:table:` |
| `r411a_cc70.txt` | `0x10019cc70..0x10019ce7c` 原始 dump（130 条） |
| `r411a_cc70.ann.txt` | 同上注解版（`bl` 打 `r368_stubmap.json` 符号名） |
| `r411a_b728.txt` / `_a.txt` / `_b.txt` | `0x10019b728..0x10019c810` 原始 dump（分段 `0x1000` + `0xe8`，合并 1081 条） |
| `r411a_b728.ann.txt` | 同上注解版（`Locale` 家族 + `stringCompareWithSmolCheck` × 39 可读） |
| `r411a_sites_cc70.out` | `0x10019cc70` 全 App 调用点普查（**45 站点** TSV，末行 `# sites=45`） |
| `r411a_sites_b728.out` | `0x10019b728` 调用点普查（**1 站点** `0x10018abcc`，`# sites=1`） |

复算命令（关键 7 条）：
```
cd /tmp/txtr
python3 r326_dump.py 0x10019cc70 0x10019ce7c | sed -n 30,40p        # x4=第三参（[CVarArg]）
python3 r402b_ann.py 0x10019cc70 0x10019ce7c --pick 'bl '            # Locale(identifier:) + String(format:locale:arguments:)
python3 r402b_sites.py 0x10019cc70 | tail -1                         # # sites=45
python3 r402b_ann.py 0x10019b728 0x10019c810 | rg 'mov w0, #0x'     # 35 路返回码
python3 r402b_sites.py 0x10019b728 | tail -1                         # # sites=1（0x10018abcc）
python3 r411a_chain.py 0x100b72a78 0x100b72a70 0x100b72a80           # 0x…a78/a70 不在链；0x…a80 是 BIND
python3 -c "import plistlib;d=plistlib.load(open('Payload/txt-reader.app/en.lproj/Localizable.strings','rb'));print(len(d))"  # 458
```

---

## 六、下轮可接残线（按价值排序）

1. **`0x10018b7d8`（`AppLanguageStore.init`，`0xe8` B）**：`languages` 初值来源（`Locale.preferredLanguages` 还是 UserDefaults）——决定「跟随系统」时 `0x10018aafc` 的兜底顺序；本轮只在站点表里见到它也是 `0x100b72a78` 的读者之一。
2. **ldb 一发定 `0x100b72a78` 真值**（§四-1）：只需断 `0x10018b188`。
3. **`0x10018a044`** 与 `0x10018a4b0`（36 槽 ↔ 槽号）的正向表：把 `0x10019b728` 的 35 个返回码与 `0x10018a4b0` 的 36 个语言码串做交叉核对（本轮靠补证35 的口径推断「返回码 = 槽号」，属强推断，未逐槽对齐）。
4. **资源 1:1 核对**：用 `en.lproj/Localizable.strings`（458 键）对着 465 个 `L()` 站点与 45 个 `LF()` 站点的 `b` 串，产出「有键/无键」清单。
5. **`0x100189590` / `0x100029c08`**：`Array.contains(where:)` 特化与 `["TW","HK","MO"]` 比较闭包逐行读（低优先，语义已定）。

---

*本轮成稿：开工 8 分钟落草稿，此后逐节追加。5 条点名：**闭合 4/5（① ② ③ ⑤）+ 事实层闭合 1/5（④，语义副作用为 0）**；更正 7 条（含 1 个旧脚本 bug 的更正与重跑）；未证实 6 条（全部低优先、均不影响实现）。*
