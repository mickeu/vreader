# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证12

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（覆盖上界 `0x100977344`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`（30460 条）。
承接：`TXT-阅读宿主结构-补证11.md` §三「未证实」4 条（下称「11-未证实 N」）。本轮脚本前缀 `r368_` / `r369_`，全部放 `/tmp/txtr/`。

> 状态：**第 368 轮 · 完稿**
> 时间：2026-12-20 00:36 → 01:15（本地，约 39 min）；落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证12.md`
> 范围：4 条点名条目（条目 1 `0x1002b8ff4` 真分页 / 条目 2 View 见证消费者 / 条目 3 `0x10039fc98` 切页绘制 / 条目 4 `{rel32,u32 len}` 串记录）

## 一、结论汇总

1. **（条目 1，11-未证实 1）`0x1002b8ff4` 不是「真分页」函数 —— 已否证**。它是一枚 **async ramp**（`stp…; b _swift_task_switch`），续体 `0x1002b9014` 体内**只有一次 `bl 0x100223398`**（`w4=0xc8`=200），结果 `str x0,[x20]` 间接返回；`0x100223398` 的调用图 BFS 深 6 层（155 节点）**零 CoreText**，它做的是 Foundation 字符串/集合活（`trimmingCharacters(in:)`、`rangeOfString:options:range:locale:`、`Locale.current`、`Task.isCancelled`、`UUID()`）。**本镜像真正带 CoreText 的分页函数是 `0x1002449c8`（+`0x100220090` 同步宽高入口）**，绘制是 `0x1003d5bb8`（`CTFrameDraw`）。
2. **（条目 3，11-未证实 4）`0x10039fc98` 的绘制路径闭链完成**：`updateUIView`（`0x1003a1778`，唯一调用点 `0x1003a17b0`）→ `0x10039fc98`：用 `pageTextRange(0xf0)` + `String.utf16.count` **夹紧算出本页可见区间**、`max(layoutWidth(0xe8),1)` 取宽、`CGRectGetHeight(bounds)` 取高、按 `ReaderSettings` 排版 → `0x1003a08dc` 装配 `NSMutableAttributedString` → 写 `Coordinator+0xb0` → **`0x1003a1308`**（`CTFramesetterCreateWithAttributedString`，存视图 `+0x20`，`setNeedsDisplay`）→ **`CoreTextPageUIView.drawRect:`（`0x1003a1be0`）**→ **`0x1003d5bb8`**（`CTFramesetterCreateFrame`/`CTFrameGetVisibleStringRange`/`CTFrameDraw`）。38 个 `bl` 目标全部命名（18 stub + 20 本地 fstart）。
3. **（条目 2，11-未证实 3）`View` 一致性 `0x10098c2b8` 静态无消费者，判据加固**：全局仅 1 条引用（访问器 `0x1003b3e6c` 内 `0x1003b3e84`），而该访问器 `bl` 0 条、数据入边 0 ⇒ 消费者在 SwiftUI/dyld cache 侧。对照：`UIViewRepresentable` 一致性 `0x10098c308` 的访问器 `0x1003d6ec4` 有 **3 个 `bl` 调用点**（`makeView` `0x1003a18a0`、`makeViewList` `0x1003a18f0`、`body` `0x1003a192c`）。VWT `0x100b2dd90` 只被数据槽 `0x100b2ddf0` 指向，无代码引用；元数据 `0x100b2ddf8` = `{Kind=0x200(Struct), Description=0x1009db754}`。
4. **（条目 4，11-未证实 6）`{rel32,u32 len}` 不是「串记录」，是 Swift 6 的类型引用记录（MangledName/typeref record）—— 已闭合**：消费 thunk `0x1000260c8` 读 `word0` 得 `(ptr = 记录+rel32, len = 高32)` 后 `bl _swift_getTypeByMangledNameInContext2` 并缓存。`0x100987c38 → 0x100a298d0, len 0x10`、`0x100987c40 → 0x100a298e2, len 0x12`，目标都在 `__TEXT.__swift5_typeref`（`0x1009ea3e0 + 0xa8450`），**全镜像同形态 4046 条**；两个记录各有 7 / 3 条 `adrp+add` 折引用点。
5. 未闭合的只剩各条的**命名级**残项（§四），已全部给出判据。

## 二、逐条证据

### 2.1 条目 1：`0x1002b8ff4` 的调用链与内部（11-未证实 1：是否「真分页」）

**A. 本体三段（fstart 唯一来源 `r176_fstarts.json`：`0x1002b8ff4` size `0x20`；续体 `0x1002b9014` size `0x40`）**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x1002b8ff4` | `stp x5, x6, [x22, #0x28]` | 保存第 6/7 实参到 async 上下文（x22） |
| `0x1002b8ff8` | `stp x3, x4, [x22, #0x18]` | 保存第 4/5 实参 |
| `0x1002b8ffc` | `str x0, [x22, #0x10]` | 保存实参 0（**x1/x2 未保存** ⇒ 形参只用 x0,x3,x4,x5,x6） |
| `0x1002b9000..0x1002b9004` | `adrp x0, 0x1002b9000` + `add x0, x0, #0x14` | 折叠得 `0x1002b9014` = **续体（真正函数体）** |
| `0x1002b9008/0c` | `mov x1, #0` / `mov x2, #0` | executor/上下文实参 0 |
| `0x1002b9010` | `b 0x100977114` | **`r368_stubmap.json`：`0x100977114 → _swift_task_switch`（GOT `0x100b1e1d0`，`r358_binds.json` 直证）** ⇒ 这是一枚 **async ramp** |

**B. 续体 `0x1002b9014` 全函数（`r368_prof.py` 注解）**

```
1002b9014  orr x29, x29, #0x1000000000000000        ; async prologue 标记
1002b9018  sub sp, sp, #0x20
1002b9028  ldp x2, x3, [x22, #0x28]                 ; 取回 实参5,6 -> x2,x3
1002b902c  ldp x0, x1, [x22, #0x18]                 ; 取回 实参3,4 -> x0,x1
1002b9030  ldr x20, [x22, #0x10]                    ; x20 = 实参0（原 x0）
1002b9034  mov w4, #0xc8                            ; 第 5 实参 = 200
1002b9038  bl  0x100223398                          ; 唯一一次调用
1002b903c  str x0, [x20]                            ; 结果写入 [原 x0] 所指槽（间接返回）
1002b9040  ldr x0, [x22, #0x8] ; ... ; br x0        ; 从上下文取返回地址返回
```

- **证据**：`r369_callgraph.py callers 0x100223398` → 全镜像 **唯一调用点 `0x1002b9038`**（在 `0x1002b9014` 内）；`callers 0x1002b9014` → **0 条**（续体只被 ramp 的 `swift_task_switch` 换入，不是 `bl` 可达）。⇒ 整条链是「`AFP → ramp → 一次同步调用 → 间接返回`」，**自身不含任何分页/排版循环**。

**C. 唯一被调 `0x100223398`（fstart，size `0x568`）是什么**

`r368_prof.py` + `r365_fnprof.py` 注解出的导入名（均为 stub 名直证）：

| 地址 | 调用原文 | 符号（stub 表） |
|---|---|---|
| `0x1002233d0` | `bl` | `Foundation.UUID` 元数据访问器（`_$s10Foundation4UUIDVMa`） |
| `0x1002234ac` | `bl` | `_$s10Foundation6LocaleVMa` |
| `0x1002234e8` | `bl` | `_$s10Foundation12CharacterSetVMa` |
| `0x100223524` | `bl` | `_$s10Foundation12CharacterSetV22whitespacesAndNewlinesACvgZ`（`.whitespacesAndNewlines`） |
| `0x100223540` | `bl` | `_$sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF`（`String.trimmingCharacters(in:)`） |
| `0x100223594` | `bl` | `_$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF`（String→NSString） |
| `0x1002235a8` | `ldr x1, [x8,#0x5c0]` → rebase→str `0x100ab7381 "length"` | `objc_msgSend` 的 selector |
| `0x1002235f0` | `bl` | `_$sScTss5NeverORszABRs_rlE11isCancelledSbvgZ`（`Task.isCancelled`）；`0x1002235f4 tbnz w0,#0` → 循环内取消检查 |
| `0x100223610` | `bl` | `_$s10Foundation6LocaleV7currentACvgZ`（`Locale.current`） |
| `0x100223634` | `ldr x1,[x8,#0xe88]` → rebase→str `0x100ab80f7 "rangeOfString:options:range:locale:"` | NSString 查找 |
| `0x100223640` | `mov w3, #0x101` | options = `NSCaseInsensitiveSearch(1)｜NSWidthInsensitiveSearch(0x100)` |
| `0x100223664` | `bl` | `_$s10Foundation10NSNotFoundSivg` |
| `0x100223688 / 0x1002236a0` | `bl 0x1002230b8` / `bl 0x100245ddc`（`w4=0x40`） | 两个本地子函数 |
| `0x1002235bc..0x1002235c8` | `cmp x22,#1`；`csinc x8, x22, xzr, gt` | 第 5 实参（=200）被当作**数组容量**（`max(1,200)`） |
| `0x100223778` | `bl` | `_$s10Foundation4UUIDVACycfC`（`UUID.init()`） |

**D. CoreText 可达性（否证「真分页」）**

- 本轮 `r369_callgraph.py`（向量化 BL 边表，287,322 条）从 `0x100223398` **BFS 深 6 层共 155 个节点**，其中**零** `CTFramesetter*/CTFrame*/CTLine*` 导入、零 CoreText 调用函数。
- 全镜像 CoreText 调用函数只有 4 个（`r369_calls.py CTFramesetter`）：

| 函数 | 调用点 | 被谁调 |
|---|---|---|
| `0x1002449c8`（size `0x1414`，CTFramesetterCreateWithAttributedString ×2 @`0x100245608/0x100245704`、CTFramesetterCreateFrame ×2 @`0x100245624/0x10024573c`） | 唯一 `0x1002202b0` | fn `0x100220090`（入参 `d0/d1` = 宽/高 CGFloat，**同步**）← `0x1003e8be8`（fn `0x1003e8b30`） |
| `0x10039da34`（size `0x6dc`，同两个 CTFramesetter ×1 各） | `0x10039db74/0x10039dbac` | `0x10039ca94`、`0x1004179c8`、`0x10042a59c` |
| `0x1003a1308`（size `0x90`，仅 CTFramesetterCreateWithAttributedString） | `0x1003a1340` | `0x10039fc98`（条目 3）、`0x1004179c8`、`0x10042a59c` |
| `0x1003d5bb8`（size `0x238`，CTFramesetterCreateFrame + CTFrameDraw） | `0x1003d5d0c`、`0x1003d5da8` | 唯一 `0x1003a1be0` = **`CoreTextPageUIView.drawRect:`** |

⇒ **结论（强推断→已证伪）**：`0x1002b8ff4` 不是 CoreText 分页函数；它是**一枚「包一次同步调用」的 async 包装器**，其唯一被调 `0x100223398` 是 Foundation 字符串/集合处理（trim + `rangeOfString:options:range:locale:` + `Task.isCancelled` 循环 + `UUID` + 容量 200 的数组）。带 CoreText 的「真分页」在本镜像里是 `0x1002449c8`（主，宽高入参）、`0x10039da34`、`0x1003d5bb8`（绘制）三枚。
**未证实部分**：`0x100223398` 的 Swift 符号名/业务语义（如「章节识别」「关键词定位」）静态不可钉死（无字符串名、无 meta 反查）；`0x1002b8ff4` 由哪个运行期值传入（AFP 记录 `0x100987c48` 静态 0 引用，11 §三-1 结论不变）。

### 2.2 条目 3：`0x10039fc98`（`updateUIView` 的被调）内部 bl 目标全命名与绘制路径

**A. 事实基础**：`0x10039fc98` fstart，size `0xa40`（`r176_fstarts.json`）；唯一调用点 `0x1003a17b0`，在 fn `0x1003a1778` = `TextReaderPageView.updateUIView(_:context:)`（`r369_callgraph.py callers`）。`r369_blprof.py` 给它 38 个 distinct `bl/b` 目标全部命名（18 个 stub 直证 + 20 个本地 fstart）。

**B. 数据流（逐指令直证）**

| 地址 | 原文 | 解释 |
|---|---|---|
| `0x10039fccc` | `ldr x19, [x20, #0x110]` | `TextReaderPageView.backgroundColor`（补证10 字段） |
| `0x10039fcd4` | `ldr x1,[x8,#0x6d8]` → str `"setBackgroundColor:"` | `objc_msgSend(view, setBackgroundColor:, bg)` |
| `0x10039fce4` | str `"CGColor"` → `_CGColorGetAlpha` (`0x100976208`) | 取 alpha → `d8` |
| `0x10039fd08..0x10039fd20` | `fcmp d8, #1.0`；`cset w2, ge`；str `"setOpaque:"` | `setOpaque(alpha >= 1.0)` |
| `0x10039fd24..0x10039fd2c` | `ldr d0, [x20, #0xe8]`；`fcsel d8, d9(=1.0), d0, ls` | **`layoutWidth`（补证11 已证 `CGFloat`）→ `width = max(layoutWidth, 1.0)`** |
| `0x10039fd30` | `ldrb w8, [x20, #0x100]` | 一个新 Bool 字段（+0x100）分支 |
| `0x10039fd54` | `ldp x8, x19, [x27, #0xf0]` | **`pageTextRange`（`+0xf0`）= NSRange(location, length)** |
| `0x10039fd44/68/80` | `bl 0x100974d44` = `_$sSS9UTF16ViewV5countSivg` | `String.utf16.count` |
| `0x10039fd5c..0x10039fd9c` | `bic`/`cmp`/`csel`（min/max） | **夹紧算出本页 UTF-16 区间**：`start = min(max(loc,0), total)`，`len = min(max(length,0), total-start)`（值落 `[sp,#0x50]`） |
| `0x10039fda0..0x10039fe30` | `frinta` + `fcvtzs` + double→Int 范围检查 | 宽（`[sp,#0x48]`）转 `Int` |
| `0x10039fde0` | str `"bounds"` → `_CGRectGetHeight` (`0x100976454`) | 高 = `CGRectGetHeight(view.bounds)` → `Int`（后 `0x1003a0564 fcvtzs x22, d8`） |
| `0x10039fe34..0x10039fe4c` | `ldp x8,x28,[x27,#0xd8]`；`ldr d10,[x27,#0x10]`；`ldp x19,x20,[x27,#0x18]`；`ldr d11,[x27,#0x28]`；`ldrb w22,[x27,#0x38]`；`ldr d9,[x27,#0x40]` | **`ReaderSettings`（`+0xd8` 起）字段：字号/行距/对齐/边距等** |
| `0x10039fe60` | `bl 0x1000260c8`（本地 thunk → `_swift_getTypeByMangledNameInContext2`） | 取泛型类型元数据 |
| `0x10039fe6c` | `_swift_initStaticObject`；`0x10039fe98` `_$ss21_findStringSwitchCase5cases6stringSiSays06StaticB0VG_SStF` | 对 settings 里某枚举/字符串做**静态 switch**（如字体名/对齐枚举） |
| `0x10039ff60..0x10039ffe0` | `bl 0x100197e80`、`0x1001bca64`、`0x1003a06d8`（`UUID.description` + `String.append`） | 拼一个 key 字符串 |
| `0x1003a0038` | `bl 0x100029b60`（本地包装 → `_swift_getWitnessTable`） | 取协议见证表（Collection 拼接） |
| `0x1003a0050` | `_$sSKsSS7ElementRtzrlE6joined9separatorS2S_tF` | `joined(separator:)` |
| `0x1003a00d8..0x1003a0520` | `bl 0x100973868` ×10 = `_$s7SwiftUI26UIViewRepresentableContextV11coordinator11CoordinatorQzvg` | 从 SwiftUI Context 反复取 `coordinator`（`TextReaderPageView.Coordinator`） |
| `0x1003a00e4` | `bl 0x1003d54f4`（内部 str `"getRed:green:blue:alpha:"` / `"description"`） | 颜色对象 → 描述串（做缓存键比较） |
| `0x1003a029c` | `bl 0x1003d226c`（内部 `_$ss27_stringCompareWithSmolCheck__9expecting...`） | 字符串相等判断（命中缓存则跳过重排） |
| `0x1003a02a8/0x1003a0470` | `bl 0x1003d6e98` | 本地小函数（0x2c） |
| **`0x1003a054c`** | **`bl 0x1003a08dc`** | **装配 `NSMutableAttributedString`**：其内部 str `"initWithString:"`、`"addAttributes:range:"`、`"mutableCopy"`、`"init"`、`"length"`（`r369_blprof` 注解） |
| `0x1003a0550..0x1003a0554` | `ldr x20,[x19,#0xb0]`；`str x0,[x19,#0xb0]` | **写回 `Coordinator + 0xb0`（补证10 已记该槽为 NSAttributedString 槽）** |
| **`0x1003a05f4`** | **`bl 0x1003a1308`** | **把结果交给视图**（见 C） |

**C. 关键下游 `0x1003a1308`（size `0x90`）= `CoreTextPageUIView` 的内容/帧设置器**

```
1003a1328  adrp x8,0x100b7c000 ; 1003a132c ldr x23,[x8,#0x5f8]   ; 0x100b7c5f8 = 0x8   (字段偏移常量)
1003a1334  cmp x24, x0 ; b.eq 0x1003a135c                          ; 新串 == 旧串 → 跳建 framesetter
1003a1340  bl 0x100976508  ; _CTFramesetterCreateWithAttributedString (GOT 0x100b1a568)
1003a1348  ldr x8,[x8,#0x608] ; ldr x9,[x20,x8] ; str x0,[x20,x8] ; objc_release_x9   ; [+0x20] = framesetter
1003a135c  str x22,[x20,x23] ; objc_retain                        ; [+0x08] = NSAttributedString
1003a136c  ldr x8,[x8,#0x600] ; add x8,x20,x8 ; stp x21,x19,[x8]  ; [+0x10] = (arg1,arg2) 16 B
1003a137c  str "setNeedsDisplay" → b 0x100976964 (objc_msgSend)   ; x0 = x20
```

- 偏移常量取证：`0x100b7c5f8 = 0x8`、`0x100b7c600 = 0x10`、`0x100b7c608 = 0x20`（`r156_chain.json` 无 fixup，纯数据）。
- 旁证：`0x1003a1c14`（`CoreTextPageUIView .cxx_destruct`）正是 `ldr x8,[x8,#0x5f8]` 释放 `+0x08`，再 `ldr x8,[x8,#0x608]` 释放 `+0x10` ⇒ 与上面的字段分工吻合。

**D. 绘制闭链（把「切页绘制」钉死）**

- **`CoreTextPageUIView` 的 ObjC 方法表**（相对方法表：`ro = 0x100b68b70`，`baseMethods = 0x100977370`，`entsize=12`，`count=6`，flag `0x80000000`「相对」；name 字段指向 `__objc_selrefs` 槽，再 rebase 到串）：

| # | selector | types | imp |
|---|---|---|---|
| 0 | `initWithFrame:` | `@48@0:8{CGRect=…}16` | `0x1003a1940` |
| 1 | `initWithCoder:` | `@24@0:8@16` | `0x1003a1b24` |
| 2 | `didMoveToWindow` | `v16@0:8` | `0x1003a1b48` |
| 3 | `layoutSubviews` | `v16@0:8` | `0x1003a1b84` |
| 4 | **`drawRect:`** | `v48@0:8{CGRect=…}16` | **`0x1003a1be0`** |
| 5 | `.cxx_destruct` | `v16@0:8` | `0x1003a1c14` |

- `0x1003a1be0`（`drawRect:`）本体只有 13 条指令：`objc_retain` → **`bl 0x1003d5bb8`** → `objc_release` 尾调用。
- `0x1003d5bb8`（size `0x238`）的 bl 清单（`r369_blprof`）就是 CoreText 绘制全套：

```
_UIGraphicsGetCurrentContext  _CGContextSetTextMatrix  _CGContextTranslateCTM  _CGContextScaleCTM
_CGPathCreateWithRect  _CGRectGetWidth  _CGRectGetHeight
_CTFramesetterCreateFrame  _CTFrameGetVisibleStringRange  _CTFrameGetLines  _CTFrameDraw
_CGContextSetFillColorWithColor  _CGContextFillRect
本地 0x1003d5640 (size 0x578: CTFrameGetLines + Array 桥接 + bzero)
```

⇒ **绘制路径（全静态可证）**：
`SwiftUI.updateUIView` → `0x10039fc98`（夹紧 `pageTextRange`、`max(layoutWidth,1)`、`CGRectGetHeight(bounds)`、按 `ReaderSettings` 排版）→ `0x1003a08dc` 装配 `NSMutableAttributedString` → 写 `Coordinator+0xb0` → `0x1003a1308` 建 `CTFramesetter` 并存进视图 `+0x10`（串 `+0x08`、16 B 对 `+0x10`… 见上）→ `setNeedsDisplay` → `CoreTextPageUIView.drawRect:`（`0x1003a1be0`）→ `0x1003d5bb8` → `CTFramesetterCreateFrame → CTFrameGetVisibleStringRange → CTFrameDraw`。

- **未证实**：`0x1003a1308` 里 `(x1,x2)` 这对 16 B 的语义（推断为 `CGRect` 或 `NSRange`）。字段分工已按指令定死：`+0x08 = NSAttributedString`（`0x1003a135c str x22,[x20,x23]`，`x23 = [0x100b7c5f8] = 0x8`）、`+0x20 = CTFramesetterRef`（`0x1003a1348 ldr x8,[x8,#0x608] = 0x20`；`str x0,[x20,x8]`）、`+0x10/+0x18 = (x21,x19)` 两个相邻 8 B 槽（`0x1003a136c ldr x8,[x8,#0x600] = 0x10; add x8,x20,x8; stp x21,x19,[x8]`）；`+0x18 .cxx_destruct` 的释放点（`[x8,#0x5f8]=+0x08`、`[x8,#0x608]=+0x20`）旁证前两项。

### 2.3 条目 2：`View` 见证表 / VWT 的消费者（11-未证实 3 复核 + 反查）

**A. 三个关键数据址（`r156_chain.json` + `r358_binds.json` 直读）**

| 地址 | 原始字 | 解释 |
|---|---|---|
| `0x100b2dd90` | VWT 本体：`+0x00..+0x38` 8 条 witness（`0x10002b868`/`0x1003b35bc`/`0x1003b361c`/`0x1003b3760`/`0x1003b396c`/`0x1003b3974`/`0x1003b3ae0`/`0x1003b3b28`）、`+0x40 = 0x128`（size）、`+0x48 = 0x128`（stride）、`+0x50 = 0x7fffffff02030007`（VWT flags） | 补证11 的 VWT 口径复核一致（`0x128 = 296 B`） |
| `0x100b2ddf0` | `rebase → 0x100b2dd90` | **全镜像唯一**指向 VWT 的数据槽（`r371_who.py`：`0x100b2dd90` 的 rebase 入边 = 1 条 = 本槽） |
| `0x100b2ddf8` | `0x200`（= `MetadataKind::Struct`） | **`TextReaderPageView` 的 struct 类型元数据记录起点**；`+0x08 (0x100b2de00) rebase → 0x1009db754` = 其 `StructDescriptor`（落在 `__TEXT.__constg_swiftt` `0x1009d70d4..0x1009ea3e0` 内） |
| `0x10098c2b8` | `View` 一致性描述符（补证11 §3.1） | 全镜像**只有 1 条代码引用**：`0x1003b3e84`（fn `0x1003b3e6c`，`adrp+add`，`r370_adrpx.json`） |

> 注：`0x100b2ddf8` 起是 `{Kind, Description}` 两字段（Swift 6 ABI：`TargetValueMetadata` 不再内嵌 VWT；见 `/tmp/txtr/r228_Metadata.h:1355-1379`），这解释了为何 VWT 是独立对象、元数据里不出现对它的指针。
> 旁证 `0x200 = Struct`：在 `__DATA_CONST.__const`（`0x100b1e460..0x100b49d68`）里 8 B 对齐扫到 **346 个「字面 0x200」**，其中 **343 个**其后 8 B 是「rebase → `__TEXT.__constg_swiftt`（`0x1009d70d4..0x1009ea3e0`）的 struct 描述符」（例：`0x100b1e5a8 → 0x1009d72e0`、`0x100b1e628 → 0x1009d7300`）⇒ 「`{0x200, →structDescriptor}` = 值类型元数据记录」在本镜像里是系统性形态（≈100%），与 `0x100b2ddf8` 完全同形。**强度：强推断（ABI 常量 0x200 的语义来自 Swift 标准 `MetadataKind`，本地 `swift_MetadataKind.h` 为 0 字节空文件，无源码直证）**。

**B. 两个 `swift_getWitnessTable` 缓存访问器（`stub 0x100976f64 = _swift_getWitnessTable`，GOT `0x100b1db50`）**

| 访问器 fn | 原文要点 | 结论 |
|---|---|---|
| `0x1003b3e6c`（size `0x40`） | `ldr x0,[0x100b7c918]`；`cbz` → 命中即返回；否则 `adrp x0 0x10098c000 + add #0x2b8`（= **`0x10098c2b8` View 一致性**）、`adrp x1 0x100b2d000 + add #0xdf8`（= **元数据 `0x100b2ddf8`**）、`bl _swift_getWitnessTable`、`stlr x0, [0x100b7c918]` | View 见证表缓存（缓存槽 `0x100b7c918`） |
| `0x1003d6ec4`（size `0x40`） | 同形：`adrp x0,#0x308`（= **`0x10098c308` UIViewRepresentable 一致性**）、`x1 = 0x100b2ddf8`、`bl _swift_getWitnessTable`、`stlr x0, [0x100b7c990]` | UIViewRepresentable 见证表缓存（缓存槽 `0x100b7c990`） |

**C. 消费者反查（`r369_callgraph.py callers` + `r371_who.py`）**

| 查谁 | `bl` 调用点 | 数据指针（rebase）引用 | 折叠 `adrp+add/ldr` 引用（除自身） |
|---|---|---|---|
| `0x1003d6ec4`（UIViewRepresentable 访问器） | **3 条**：`0x1003a18a0`（fn `0x1003a187c` = `makeView` 见证实现）、`0x1003a18f0`（fn `0x1003a18cc` = `makeViewList` 见证实现）、`0x1003a192c`（fn `0x1003a191c` = `body` getter 见证实现） | 0 | 0 |
| `0x1003b3e6c`（**View** 访问器） | **0 条** | 0 | 0 |
| `0x1003b3bb4`（size `0x10`：`adrp x0 0x100b2d000; add x0,x0,#0xdf8; mov x1,#0` = 元数据 `0x100b2ddf8` 的引用点，在其中被 `adrp+add` 折叠命中） | **0 条** | 0 | 0 |
| 缓存槽 `0x100b7c918` / `0x100b7c990` | — | 0 | 仅各自访问器内 1 处（`add`） |

**D. 结论（强，静态定论）**
- **View 一致性 `0x10098c2b8` 在本镜像内没有静态消费者**：唯一引用者是访问器 `0x1003b3e6c`，而该访问器 `bl` 收 0 条、无数据指针入边 ⇒ 它只能被 **SwiftUI（dyld shared cache 侧）的泛型 `View` 代码**在运行期调到，或根本是「为协议一致性登记而保留、未被本镜像调用」。**维持「不可静态证」**，并把判据从「bl 计数 0」升级为「一致性描述符全局仅 1 条引用且其宿主访问器 0 入边」。
- **本镜像内「View 协议见证」的唯一实际使用者是 `UIViewRepresentable` 那条**：`makeView`/`makeViewList`/`body` 三个见证实现各 `bl 0x1003d6ec4` 取 `UIViewRepresentable` 见证表（与补证10 §4 的结论互证，本轮给出反查数值）。
- **VWT `0x100b2dd90` 无代码引用**（折叠索引 0 条），只被数据槽 `0x100b2ddf0`（紧贴元数据 `0x100b2ddf8` 之前 8 B）指向 ⇒ VWT 由运行时通过元数据/描述符链取得，静态不存在「显式消费者」。
- **未证实**：`0x1003b3bb4`（0x10 B thunk）的用途（前三/四条指令只做了 `x0=元数据`、`x1=0`，未见 `bl`/尾跳目标；可能被 `br` 或数据表引用，但数据入边为 0 ⇒ 静态无入口）。

### 2.4 条目 4：`{rel32, u32 len}` 记录 —— 是 Swift 6 的「MangledName / typeref 记录」，全镜像 4046 条

**A. 本镜像实例（字节原文）**

| 记录地址（`__TEXT.__const`） | word0 低 32 = rel32 | word0 高 32 = len | 目标 | 目标所在节 |
|---|---|---|---|---|
| `0x100987c38` | `0x000a1c98`（+662,680） | `0x10` | `0x100a298d0` | **`__TEXT.__swift5_typeref`**（`0x1009ea3e0`，size `0xa8450`） |
| `0x100987c40` | `0x000a1ca2`（+662,690） | `0x12` | `0x100a298e2` | 同上（`= 0x100a298d0 + 0x12`，与上一条 len 首尾相接） |

- 目标字节原文（`0x100a298d0`，18 B）：`02 97 27 0f 00 79 53 61 79 02 36 e9 0e 00 47 47`
- 下一条（`0x100a298e2`，18 B）：`02 85 27 0f 00 79 53 61 79 02 f4 ea 0e 00 47 53 67 47`
- **不是可打印串**：内容是 typeref 字节流（含 `ySay`/`GSgG` 这类 mangling 片段 + 4 B 相对量），与 11 §四-4 的「不可打印」观察一致；长度即该段 typeref 的字节数（前一条 `0x12` 恰好等于后一条起址差）。

**B. 语义直证：消费它的 thunk `0x1000260c8`（size `0x44`）**

```
1000260d4  mov x19, x0            ; x0 = 缓存槽（如 0x100b787d0 / 0x100b72f40）
1000260d8  ldr x0, [x0] ; cbnz → 100026100   ; 已缓存直接返回
1000260e0  ldr x9, [x1]           ; x1 = 记录地址（本例 0x100987c38）
1000260e4  asr x8, x9, #32        ; x8 = 记录高 32 = len
1000260e8  add x0, x1, w9, sxtw   ; x0 = 记录 + rel32 = typeref 段起址
1000260ec  mov x1, x8             ; x1 = len
1000260f0  mov x2, #0 ; mov x3, #0
1000260f8  bl 0x100976f40         ; stub = _swift_getTypeByMangledNameInContext2 (GOT 0x100b1db38)
1000260fc  str x0, [x19]          ; 写回缓存槽
```

⇒ **记录 = `{ 相对直指针(指向 __swift5_typeref 里的类型引用字节流), 长度 }`**，专供 `swift_getTypeByMangledNameInContext2(ptr, len, context, …)` 惰性解析类型；调用点总是「`x0` = 缓存槽地址、`x1` = 本记录地址」成对出现。

**C. 实例规模与引用点（`r370_adrpx.json` 折叠索引 + `r369_callgraph`）**

- 同一形态在 `__TEXT.__const` 内**共 4046 条**（判据：word0 低 32 为 rel32，`addr+rel32` 落在 `__swift5_typeref` 且 `0 < len < 0x400`）。
- `0x100987c38` 的代码引用 **7 处**（全为 `adrp+add` 折叠，`r371_who.py`）：`0x1002afccc`（fn `0x1002af310`）、`0x1002b38e0`、`0x1002b3e5c`、`0x1002b5b10`、`0x1002b5fdc`、`0x1002b783c`、`0x1002b8f20`。
- `0x100987c40` 的代码引用 **3 处**：`0x1002b7b38`、`0x1002b8958`、`0x1002ba25c`（同区 fn `0x1002b7980` / `0x1002b87d4` / `0x1002ba140`）。
- 典型现场（`0x1002afcc4..0x1002afcd4`）：`adrp x0 0x100b78000 + add #0x7d0`（缓存槽 `0x100b787d0`）；`x1 = 0x100987c38`；`bl 0x1000260c8`；随后 `_$s7SwiftUI5StateV12wrappedValuexvg`（`State.wrappedValue`）⇒ 该类型引用用于**某个泛型 `State<T>` 的类型元数据解析**。
- 同一 thunk 也在条目 3 的 `0x10039fc98` 内出现一次：`0x10039fe60 bl 0x1000260c8`（`x0 = 0x100b72f40`、`x1 = 0x10097b460`）⇒ 那是**另一条同类记录**（`0x10097b460`）+ 另一缓存槽，说明本轮把 `{rel32,u32}` 的语义从「串记录」**更正为「类型引用记录（MangledName/typeref record）」**。



## 三、更正前轮

| 编号 | 旧口径（出处） | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1** | 补证10 §5.5 / 补证11 §三-1：`0x1002b8ff4` 是「被当一等值传的 async 函数」，是否真分页「静态不可证」 | 静态已可否证：它是 **async ramp → 续体 `0x1002b9014` → 唯一一次 `bl 0x100223398`** 的薄包装；`0x100223398` 子图零 CoreText ⇒ **不是分页函数** | §2.1 A–D |
| **更正 2** | 补证10 §5.4「`swift_task_create` 的第 4 实参决定被调 async 函数 ⇒ 真分页函数静态不可钉死」 | 该结论对「`0x1002b8ff4` 是否分页」已无意义（它不是）；真分页在本镜像是 `0x1002449c8`（唯一调用点 `0x1002202b0`，fn `0x100220090`，宽高入参 `d0/d1`），其调用者 fn `0x1003e8b30` | §2.1 D 表 |
| **更正 3** | 补证10 §六-更正 4 / 补证11 §四-4：`{rel32, u32 len}` 是「串记录 / 类型名长度前缀记录（未深挖）」 | 是 **Swift 6 `MangledName`/typeref 记录**：`{rel32 → __swift5_typeref 字节流, u32 长度}`，由 `0x1000260c8` thunk 解成 `swift_getTypeByMangledNameInContext2(ptr,len,0,0)` 的入参；全镜像 4046 条 | §2.4 + `0x1000260e0..0x1000260f8` 逐指令 |
| **更正 4** | 补证11 §1.2 表：`0x100b7c610` 元类 + 类 `0x100b68bd0` 的 `data` | 沿用无误；本轮补：`CoreTextPageUIView` 的 `baseMethods`（**相对方法表**）在 `__objc_methlist` `0x100977370`（entsize 12、count 6、flag `0x80000000`），**name 字段是相对指针 → `__objc_selrefs` 槽 → 再 rebase 到串**（非直指串） | §2.2 D |
| **更正 5** | 补证10 §2.2「`TextReaderPageView` 10 字段/0x128」 | 无冲突；本轮新增：`+0x100` 还有 **Bool 字段**（`0x10039fd30 ldrb w8,[x20,#0x100]`），控制走「全量 `utf16.count`」还是「直接用 `pageTextRange`」分支，供下轮补进字段表 | §2.2 B |
| **更正 6** | 补证11 §1.2「`0x100b2dd90` = VWT」 | 维持；本轮补：VWT 与元数据的连接方式是 **Swift 6 ABI**（`TargetValueMetadata = {Kind, Description}`，VWT 不入元数据）；VWT 的唯一数据入边 = 紧贴元数据前的槽 `0x100b2ddf0` | §2.3 A + `r228_Metadata.h:1355` |

## 四、未证实（逐条，均给判据）

1. **（条目 1 残项）`0x100223398` 的业务名**：已证它是 Foundation 字符串/集合处理（trim + `rangeOfString:options:range:locale:` + `Task.isCancelled` 循环 + `UUID()` + 容量 200 的数组）。**未证实**其 Swift 符号名/业务语义。判据：从 `__swift5_reflstr`（`0x100a92830`）找回引名，或在 `0x1002b9038` 下断看返回值类型。
2. **（条目 1 残项）`0x1002b8ff4` 的 AFP 记录 `0x100987c48` 由谁传入**：11 §三-1 结论（0 静态引用、运行期一等值）不变。判据：断 `0x100168ce0` 打印 `x1`。
3. **（条目 1 残项）真分页 `0x1002449c8` ↔ `TextPaginator`（类 `0x100b75678`，ro `0x100b50318`）的绑定**：本轮只证到 `0x1003e8b30 → 0x100220090 → 0x1002449c8`。判据：读 `0x100b50318 + 0x20` 的 `baseMethods` 看 `0x1003e8b30` 是否为它的方法。
4. **（条目 2 残项）`0x1003b3bb4`（`0x10 B` thunk：`adrp x0,0x100b2d000; add #0xdf8; mov x1,#0`）**：引用元数据 `0x100b2ddf8`，但 `bl` 入边 0、数据入边 0、折叠引用 0 ⇒ 静态无入口。判据：扫 `adr`/`br` 间接取址（本轮索引只含 `b/bl` 与 `adrp` 对）。
5. **（条目 3 残项）`CoreTextPageUIView` 的字段语义**：`+0x08` = `NSAttributedString`（`0x1003a135c str x22,[x20,x23]`，`+0x18 .cxx_destruct` 释放 `[x8,#0x5f8]=+0x08`）；`+0x20` = **`CTFramesetterRef`**（`0x1003a1348 ldr x8,[x8,#0x608]=0x20`；`+0x18 .cxx_destruct` 释放 `[x8,#0x608]`）；`+0x10/+0x18` = `(arg1,arg2)` 16 B 对，**待确认是 `CGRect` 还是 `NSRange`**。判据：读 `0x1003d5640`（CTFrameGetLines 那段）对 `+0x10/+0x18` 的使用形态。
6. **（条目 4 残项）4046 条记录各自的类型名**：本轮只证「记录 → typeref 字节流 → `swift_getTypeByMangledNameInContext2`」。判据：对每条 `addr+rel32` 的 typeref 做 tag 解析或调 demangler。
7. **（条目 4 残项）`0x100987c48` 等 AFP 与 MangledName 记录**同处一段 `__TEXT.__const`**（紧邻交替）** 的原因：暂判「`__TEXT.__const` 里混装各类 8 B 相对记录」，未证实节级归属规则（该节无 Swift 专名）。判据：读 `LC_SEGMENT_64` 的 section flags（`S_MOD_INIT_FUNC_POINTERS` 等）与 `__TEXT.__const` 的 `reserved1`。

## 五、本轮新脚本清单（均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `r368_stubmap.py` | 向量化扫 `adrp x16 / ldr x16,[x16,#imm] / br x16` 三连 → stub 入口 → GOT 槽 → 导入名 | `r368_stubmap.json`（**1863 条，命名率 1863/1863**） |
| `r368_prof.py <lo> [hi]` | 函数级注解 dump：`adrp` 寄存器跟踪 → `add` 折叠（可读串附原文）/ `ldr` 折叠成 GOT 槽 → `bind`/`rebase` 名 / `bl`,`b` 解 stub 名 + `[fstart]` 标记 | — |
| `r369_calls.py <name子串>` | 按导入名找 stub → 向量化全文件 `bl` 扫 → 归到 `r176` 函数 | 例：`CTFramesetter` → 4 个 CT 函数 + 8 个调用点 |
| `r369_blprof.py <lo> [hi]` | 函数内 distinct `bl/b` 目标全命名 + 每个本地目标的「导入名摘要 + selector 串摘要」 | — |
| `r369_callgraph.py callers\|reach\|path <hex>` | 向量化 BL 边表（287,322 条边）→ 反向调用者 / 逐层可达 | — |
| `r370_adrpx.py [tgt…]` | 向量化 `adrp+add` / `adrp+ldr` 折叠索引（26,496 目标 / 82,340 站点） | `r370_adrpx.json` |
| `r371_who.py <addr…>` | 「谁引用这个地址」：数据 rebase 槽 + 折叠代码点 + 归到函数 | — |
| 转储 | `r368_p223398.txt`（0x100223398 注解）、`r369_bl_39fc98.txt`（0x10039fc98 的 38 个 bl 目标全命名）、`r369_reach_223398_d6.txt`（深 6 BFS 155 节点） | — |

```bash
cd /tmp/txtr
python3 r368_stubmap.py                                   # 1863 stubs
python3 r369_calls.py CTFramesetter                       # 4 个 CoreText 函数 + 调用点
python3 r369_blprof.py 0x10039fc98                        # 38 bl 目标全命名
python3 r369_blprof.py 0x1003d5bb8 0x1003d5df0             # 绘制函数全部 CoreText 调用
python3 r369_callgraph.py callers 0x100223398              # 唯一 0x1002b9038
python3 r369_callgraph.py callers 0x1003d6ec4              # 3 个 View 见证实现
python3 r370_adrpx.py 0x10098c2b8 0x10098c308              # View/UIViewRepresentable 一致性各 1 引用
python3 r371_who.py 0x100b2dd90 0x100987c38 0x100987c40    # VWT 槽 / 两条 MangledName 记录的引用
python3 r368_prof.py 0x1003a1308 0x1003a1398               # framesetter setter 全函数
python3 r326_dump.py 100977370 1009773d0                   # CoreTextPageUIView 相对方法表原始字节
```

## 六、下轮可接残线

1. **`TextPaginator`（`0x100b75678` / ro `0x100b50318`）方法表 ↔ 真分页入口 `0x1003e8b30`**：本轮已把 CoreText 真分页钉到 `0x1002449c8`（经 `0x100220090`），下轮读 `0x100b50318+0x20` 的相对方法表即可挂上类名。
2. **`0x10039fc98` 的缓存键构成**：`0x1003a06d8`（`UUID.description` + `String.append`）、`0x1003d54f4`（颜色 `getRed:green:blue:alpha:` 的 `description`）、`0x1003d226c`（`_stringCompareWithSmolCheck`）三件套看着像「排版缓存键」；下轮读这三枚（size 0x204 / 0x14c / 0x1cc）即可把 key 结构写死。
3. **`r369_blprof.py` 输出里的 `[?? 0x…]` 行**（如 `0x1003a0478`/`0x1003a0468`/`0x1003a0564`）：是函数内 `b` 的局部跳转而非新函数；下轮把 `b`（非尾调用）过滤即可消除噪声。
4. **`CoreTextPageUIView` 的 `+0x10/+0x18`（16 B）语义**（`CGRect` 还是 `NSRange`）：读 `0x1003d5640` 可得。
5. **`r370_adrpx.json` 已建好**（26,496 目标 / 82,340 站点），可直接当「任意地址 → `adrp+add/ldr` 引用点」索引复用，省掉逐轮扫全量汇编。
