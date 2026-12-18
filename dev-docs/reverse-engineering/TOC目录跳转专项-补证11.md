# TOC 目录跳转专项 · 补证 11（第 254 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证10.md`（第 244 轮）§7「未证实」清单 **U1 / U3 / U4（V3b）/ U5（V3c）**。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）。反汇编：`/tmp/txtr/full.asm`（漏所有 ret 行）。本轮脚本前缀 `r254_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 254 轮（TOC 目录跳转专项 补证 11）。
- 取证时间：2026-12-18 19:57 ~ 21:05（本地；中途 App 重启一次，已恢复）。
- 主攻：补证 10 §7 未证实清单 **U1**（`heights` 的真实测量写点）、**U3**（第二门 `0x100082384` 的 `+0x28` 定性）、**U4/V3b**（`Any` 存在容器里那个 Double 的名字）。

## 素材与方法

| 素材 | 用法 |
|---|---|
| `/tmp/txtr/Payload/txt-reader.app/txt-reader` | 原始二进制（fileoff = vaddr − 0x100000000） |
| `/tmp/txtr/full.asm` | 全量反汇编（漏 ret）；单趟 `rg` / Python 扫描找「Double 写入数组元素」模式 |
| `/tmp/txtr/r176_fstarts.json` | 函数边界（唯一可信） |
| `r244_dump.py` / `r244_ctx.py` / `r244_cstr.py` | 区间/上下文 dump（含 adrp+add 折叠与 GOT→bind 名注解）、C 字符串（解 ObjC selector） |
| `r213_idx.pkl`（`r213_idx.py` 产物） | adrp+ldr 折叠索引：给定「字段偏移槽」地址列出全部访问点 |
| **`r254_fixups.py`（本轮新写）** | 解析 `LC_DYLD_CHAINED_FIXUPS`（imports / starts / 链走），用于核对 `__DATA` 槽的原始字节与 base 属性 |
| **`r254_fovmap.py`（本轮新写）** | classlist → Swift class metadata 字段偏移向量 → 地址→(类名,字段号) 映射（结果为「文件内全 0」，见 §更正 C5） |

方法要点（本轮增量）：
1. **「写入者全枚举」不靠读点反推，而是全量扫「元素写入模式」**：对 `[CGFloat]` 的 Swift 数组，元素写入一定是 `str dN,[xM,#0x20]` 且前 1~4 条必有 `add xM, base, idxDec, lsl #3`。全量扫得 11 处，再与「`heights` 字段偏移槽 `0x100b6db60` 的 11 个访问点」求交 ⇒ 唯一真正的**测量值写点**浮出（§1）。
2. **分支内常量传播**：`mov w21,#0x1` 到 `stp xzr,x21,[x20,#0x20]` 之间跨了 ~50 条指令、且中间有一次 `swift_beginAccess` 调用，必须逐条确认 `x21` 未被改写（§2）。

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **U1（闭合）** | `heights[i]` 的**真实测量值**写点 = **`0x100068118 str d10, [x8, #0x20]`**（函数 `0x100067dfc`）。值 `d10 = max(slot.webView.scrollView.contentSize.height, Coordinator.size.height)`，即「WKWebView 文档内容高」与「视口高」取大者，带 `有限数 + ≤ 2 000 000.0` 双守卫、`|新值−旧值| ≤ 1.0` 去抖。写完立刻 `bl 0x100067150` 重建 geometry（与 `0x100061cb0` 的 W2 同一条下游链）。 | §1 |
| 2 | **U3（闭合，且更正补证 10）** | 第二门 `0x100082384 stp xzr, x21, [x20, #0x20]` 里的 `x21` **不是对象指针，是常量 `1`**：来自 **`0x1000822b0 mov w21, #0x1`**（同一基本块上游 ~50 条），中间无改写。补证 10 §3.5/U3 引用的 `0x100082240 ldp x23,x21,[x8]` 在**错误分支**里，该分支 `0x10008228c b 0x100082624` 直接跳走，**到不了** `0x100082384`。⇒ 第二个门与第一个门同形：`+0x28 = 1` 仍是 `fragment == nil` 哨兵。 | §2 |
| 3 | **U4（V3b，闭合）** | 那个 Double **不是** `fraction`/`chapterFraction` 字段，而是 **JavaScript 返回值**：`0x10008191c bl WKWebView.callAsyncJavaScript(_:arguments:in:contentWorld:completionHandler:)`（`WKContentWorld.pageWorld`，闭包 fn = `0x10009cad4` → `b 0x100081ebc`）的 `Result<Any,Error>.success` 负载 → `0x1000824a0 swift_dynamicCast(Any→Double)` → `0x1000824c0 stur d8,[x29,#-0xb0]` 写进**新建 `EbookLocation.fraction`**（section=0，其余全 nil）→ `0x100082530 bl 0x100060838` 提交 → `0x100082554 blr x21` 以 `(Double) -> Void` 上抛。 | §3 |
| 4 | **U3b（闭合）** | 第二门槽 `0x100b6df08` = **`LocalPublicationView.Coordinator.scrollUpdates`**（该 class 16 字段的第 13 个；class_t `0x100b669e8` / desc `0x1009d7ac4`）。判定方法：`EbookScrollUpdateGate` 类型全 binary 只在 2 个类各出现 1 次。⇒ 与第一门同型同义。 | §2.5 |
| 5 | **U4b（闭合）** | Coordinator 字段偏移槽块基址 = `0x100b6db30`、步长 8、28 项，**index0 = `parent`**；28 个槽全部有访问点，与 28 个字段名一一对应（补证 10 §1.2 表缺首项）。 | §6.1 |
| 6 | **U5（V3c）** | 只增量闭合调用点 B（witness `[+0x4c]` 的 `(Double) -> Void`，实参 = JS 返回的 Double）；A/C/D 未做，仍列未证实。 | §5 |

---

## 1. U1 —— `heights[i]` 的真实测量写点（闭合）

### 1.1 结论

```
写入点：  0x100068118   str  d10, [x8, #0x20]        ; heights[index] = d10
所在函数：0x100067dfc  (size 0x3c8，签名形如 Coordinator.applyMeasuredHeight(_ slot: Slot))
d10 的来源： slot.webView  --"scrollView"--> UIScrollView --"contentSize"--> (d0=w, d1=h)
             d8 = d1 = contentSize.height
             d0 = Coordinator.size.height（视口高，槽 0x100b6db68 +0x8）
             d10 = fcmp d8,d0 ; fcsel d10, d0, d8, ls   ⇒ d10 = max(contentSize.height, 视口高)
写入后的下游： bl 0x100067150（重建 geometry）→ 必要时 setContentOffset:animated: 修正滚动位置 → bl 0x100069328（重排）
```

⇒ 补证 10 U1 的悬案（「三个写点都只写兜底值，真正的测量值没找到」）闭合：**第 4 个写点**就是这个 `0x100068118`，它是唯一一处把「WKWebView 实渲染高度」写进 `heights` 的指令。

### 1.2 证据 A：全量扫「Double 写数组元素」= 11 处，与 `heights` 求交 = 1 处

扫描模式（`r254_elemstr.txt`）：mnemonic ∈ {str, stp, stur}，目的寄存器 `d*`，操作数含 `#0x20]`（Swift 数组元素区首元素偏移），且前 4 条内有 `lsl #3`（下标×8 寻址）。全 binary 命中 11 处：

| 地址 | 所在函数 | 是否 `heights`（槽 `0x100b6db60` 的 11 个访问点之一） |
|---|---|---|
| `0x10006204c` | `0x100061cb0` | 是（补证 10 W2「宽未变」分支：`max(旧,视口高)`） |
| `0x100062100` | `0x100061cb0` | 是（补证 10 W2「宽变化」分支：整表 = 视口高） |
| `0x1000669f8` | `0x100066518` | 是（补证 9 W3：整表 = `max(1.0, 视口高)`） |
| **`0x100068118`** | **`0x100067dfc`** | **是（本轮新发现 = 真实测量写点）** |
| `0x100099384` / `0x100099410` | `0x1000992f4` | 否（该函数不含槽 `0x100b6db60`） |
| `0x1001cc6c0` / `0x1001cc728` / `0x1001cc794` / `0x1001cc874` | `0x1001cc600` | 否 |
| `0x1008ca654` | `0x1008ca5a8` | 否 |

`heights` 字段偏移槽 `0x100b6db60` 的全部 11 个访问点（`r213_idx`）：

| 地址 | 所在函数 | 性质 |
|---|---|---|
| `0x100061fb8` | `0x100061cb0` | 写（W2 整表重建，补证 10） |
| `0x100062598` | `0x100062540` | 只读 `.count`（取 `slots[count-1]` 的 `ready`，见 §1.5） |
| `0x1000642d0` | `0x1000640c4` | 只读 `.count` 做越界检查（补证 10） |
| `0x100065014` | `0x100064d0c` | 写（W1 init 全 1.0） |
| `0x100066980` | `0x100066518` | 写（W3 重置） |
| `0x1000671a8` | `0x100067150` | 只读（geometry 重建） |
| `0x100067340` | `0x10006724c` | 只读 |
| **`0x100067fc4`** | **`0x100067dfc`** | **读旧元素 + 写新元素（§1.3）** |
| `0x1000693c0` | `0x100069328` | 只读 |
| `0x10006f4d4` | `0x10006f38c` | 只读（越界用 `__swiftEmptyArrayStorage` 兜底） |
| `0x100077c94` | `0x100077bf0` | 释放（`swift_bridgeObjectRelease`，销毁路径） |

### 1.3 证据 B：`0x100067dfc` 逐段（指令原文 + 解释）

**(1) 形参与防陈旧**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100067e24` | `mov x21, x20` | `x20` = Swift 方法的 self = **Coordinator**（Swift 把 self 放在 x20），转存 `x21` |
| `0x100067e28` | `mov x23, x0` | `x0` = 第 1 个实参 = **一个 `Slot` 对象**，存入 `x23` |
| `0x100067e2c` | `ldr x22, [x0, #0x10]` | `x22 = [Slot+0x10]` = `Slot.index: Int`（Slot 字段偏移向量首项 0x10，补证 10 §1.2） |
| `0x100067e30..0x100067e48` | `ldr x19,[0x100b6db58]`（`slots` 槽）/ `add x0,x20,x19` / `bl swift_beginAccess` | 独占访问 `Coordinator.slots` |
| `0x100067e4c..0x100067e68` | `ldr x20,[x20,x19]`（`slots` 数组）/ `[x20,#0x10]`=count / `bl 0x10018c3f4`（= `Array._checkSubscript`）/ `ldr x8,[x20,#0x38]` / `ldr x19,[x8,x0,lsl #3]` | 取 `slots[Slot.index]` |
| `0x100067e74..0x100067e78` | `cmp x19, x23` / `b.ne 0x100067f94` | **身份校验**：`slots[index] === slot` 才继续（防陈旧/复用槽），否则直接返回 |

**(2) 取 WKWebView 的真实内容高**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100067e80..0x100067e88` | `ldr x8,[0x100b6db38]`（`scrollView` 槽）/ `add x0,x21,x8` / `bl swift_unknownObjectWeakLoadStrong` / `cbz x0,0x100067f94` | 取 `Coordinator.scrollView`（weak），无则返回 |
| `0x100067e94` | `ldr x0, [x23, #0x18]` | `x23+0x18` = **`Slot.webView: WKWebView`**（Slot 偏移向量第 2 项 0x18） |
| `0x100067e9c..0x100067ea8` | `ldr x1,[0x100b646c8]` = **`"scrollView"`** / `bl objc_msgSend` / `bl objc_retainAutoreleasedReturnValue` | `x20 = [webView scrollView]` = WKWebView 内部的 `UIScrollView` |
| `0x100067eb4..0x100067ebc` | `ldr x1,[0x100b64730]` = **`"contentSize"`** / `bl objc_msgSend` / **`fmov d8, d1`** | `-contentSize` 返回 `CGSize{d0=w, d1=h}` ⇒ **`d8 = 文档内容高`** |
| `0x100067ec4..0x100067ed0` | `ldr x8,[0x100b6db68]`（`size` 槽）/ `add x8,x21,x8` / `ldr d0,[x8,#0x8]` | `d0 = Coordinator.size.height` = **视口高**（补证 10 §1.3 已证） |
| `0x100067ed4..0x100067ed8` | `fcmp d8, d0` / **`fcsel d10, d0, d8, ls`** | `d8 ≤ d0`（内容比视口矮）→ `d10 = d0`；否则 `d10 = d8` ⇒ **`d10 = max(contentSize.height, 视口高)`** |

**(3) 双守卫（有限数 + 2 000 000 上限）**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100067edc..0x100067ee8` | `fmov x8,d10` / `and x8,x8,#0x7fffffffffffffff` / `mov x9,#0x7ff0000000000000` / `cmp x8,x9` | 取绝对值与 `+Inf` 比（去掉 NaN/Inf 与符号位） |
| `0x100067eec` | `cset w8, lt` | `w8 = 1` 当且仅当 `|d10| < Inf`（有限） |
| `0x100067ef0..0x100067ef8` | `mov x9,#0x848000000000` / `movk x9,#0x413e,lsl #48` / `fmov d0,x9` | `d0 = 0x413e848000000000 = 2 000 000.0` |
| `0x100067efc..0x100067f04` | `fcmp d10,d0` / `ccmp w8,#0x0,#0x4,ls` / `b.ne 0x100067fbc` | 若 `d10 ≤ 2e6`（ls）则改用 `cmp w8,#0` 的结论；`w8==1`（有限）→ **`b.ne` 跳 0x100067fbc = 正常路径**；否则落下去走 `0x100067f08..` 的**报错路径** |
| `0x100067f08..0x100067f88` | `0x100077fd0` 取 witness `[+0x48]` 的闭包 `(x23,x21)` → `swift_retain(x21)` → `$ss5ErrorP10FoundationE20localizedDescriptionSSvg` → **`blr x23`** → `swift_release` → `b 0x100067f94`（返回） | 报错路径：构造「错误+描述」调外部错误回调后**直接返回，不写 `heights`** |

**(4) `|新−旧| ≤ 1.0` 去抖 + 数据流回填**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100067fbc..0x100067fd4` | `tbnz x22,#0x3f,brk #0x1` / `ldr x24,[0x100b6db60]`（`heights` 槽）/ `ldr x20,[x21,x24]` / `ldr x8,[x20,#0x10]`(count) / `cmp x22,x8` / `b.hs brk` | 下标非负 + 越界检查（Swift trap） |
| `0x100067fd8..0x100067fec` | `add x8,x20,x22,lsl #3` / **`ldr d0,[x8,#0x20]`** / `fabd d0,d10,d0` / `fmov d1,#1.0` / `fcmp d0,d1` / **`b.le 0x1000680a4`** | 读**旧值** `heights[i]`；`|新−旧| ≤ 1.0` ⇒ 认为没变，跳到 `0x1000680a4`（仅 `objc_release` 后返回）**不写表** |
| `0x100067ff0..0x10006809c` | `0x100029c5c`（EbookLocation/可选值拷贝）、`0x100060ca4`（EbookLocation 构造，`d0`=`contentOffset.y` 来自 `0x100068054 objc_msgSend(scrollView,"contentOffset")`）、`ldp q0,q1,[x27,#0x70]`... | 写 `heights` 之前先算好并写一份 `EbookLocation`（供后续滚动位置修正用），此段与 `heights` 无关 |
| `0x10006809c` | `ldr x20, [x21, x24]` | 重新取 `heights` 数组缓冲（上面可能已变） |
| `0x1000680f8..0x100068104` | `bl swift_isUniquelyReferenced_nonNull_native` / `str x20,[x21,x24]` / `tbz w0,#0x0,0x1000681b0` | 非唯一引用 ⇒ 跳 `0x1000681b0 bl 0x1000ed7cc`（数组拷贝）后回到 `0x100068108` 重试 |
| `0x100068108..0x100068114` | `ldr x8,[x20,#0x10]` / `cmp x22,x8` / `b.hs brk` / `add x8,x20,x22,lsl #3` | 越界检查 + 元素地址 |
| **`0x100068118`** | **`str d10, [x8, #0x20]`** | **`heights[Slot.index] = max(contentSize.height, 视口高)` —— U1 的答案** |
| `0x10006811c` | `str x20, [x21, x24]` | 回写 `Coordinator.heights`（数组结构体） |
| `0x100068124` | `bl 0x100067150` | **立刻重建 geometry**（与补证 10 §2.3 的 W2 后续一致） |
| `0x100068128..0x100068134` | `ldr x22,[0x10008…0xba0]` / `mov w8,#0x1` / `strb w8,[x21,x22]` | 把槽 `0x100b6dba0` 的 Bool 置 1（= Coordinator 第 13 个字段 `adjusting`） |
| `0x100068138..0x100068150` | `ldr x8,[0x100b6dbd0]`（`geometry` 槽）/ `ldp x1,x2,[x8]` / `ldp d0,d1,[x8,#0x10]` / `bl 0x100060b80` / `fmov d8,d0` | 用新 geometry 换算「当前应处的滚动偏移」 |
| `0x10006815c..0x100068174` | `objc_msgSend(scrollView,"contentOffset")` / `fabd d0,d8,d1` / `fcmp d0,#0.5` / `b.le 0x100068194` | 若「目标偏移」与「现实偏移」相差 > 0.5 pt |
| `0x100068178..0x100068190` | `ldr x1,[0x100b64740]` = **`"setContentOffset:animated:"`** / `fmov d0,xzr` / `fmov d1,d8` / `mov w2,#0x0` / `bl objc_msgSend` | 直接 `setContentOffset:(0, d8) animated:NO` 把视口钉回去 |
| `0x100068194..0x1000681a0` | `bl 0x100069328` / `objc_release` / `strb wzr,[x21,x22]` | 重排；`adjusting = false` |

### 1.4 证据 C：谁触发这个测量（4 个调用点）

| 调用点 | 所在函数 | 触发条件（指令原文） |
|---|---|---|
| `0x100073554` | `0x100073054` | `0x100073540 bl 0x10009c7b8` → `mov w8,#0x1` → **`strb w8,[x21,#0x51]`（`Slot.ready = true`）** → `mov x0,x21` → `bl 0x100067dfc`；紧接着 `ldr x0,[x21,#0x18]`（`Slot.webView`）+ sel `0x100ab86f2`=`setAlpha:` `fmov d0,#1.0`（**把隐藏的 webView 显示出来**） |
| `0x100074578` | `0x100074194` | 与上一行**逐条同形**（`strb w8,[x21,#0x51]` → `bl 0x100067dfc` → `setAlpha:1.0`）。两个函数各对应一条装载/完成路径（一个含 `loadFileURL:` 的 URL 拼装，见 `0x1000730b0..0x100073130` 里 `$s10Foundation3URLV15fileURLWithPathACSSh_tcfC` 与 `ldr x8,[x21,#0x38]; str x8,[x22,#0x580]; blr x8`） |
| `0x10006c038` | `0x10006bf70` | `0x10006c01c cmp x20,x21`（身份）+ `0x10006c024 ldrb w8,[x21,#0x51]; cmp w8,#0x1; b.ne`（**要求 `Slot.ready == true`**）→ `mov x0,x21` → `bl 0x100067dfc` |
| `0x100067dd4` | `0x100067b64` | `0x100067dcc tbz w25,#0x0,0x100067ddc` 成立才调 `0x100067dfc`，紧跟 `bl 0x1000681c4`（另一个读 `size` 的重排函数） |

⇒ 测量时机的语义：**槽装载完成（`Slot.ready` 置 1）后量一次**，另外在「要求已 ready」的重排路径上复量。写入值是 `UIScrollView.contentSize.height`（WKWebView 文档实际渲染高度），不是估算。

### 1.5 附带：`0x100062540` 的身份（顺带闭合补证 10 U2 的一半）

`0x100062540` 只读 `heights.count`（`0x100062598`），随后 `ldr x21,[x8,#0x10]`（count）、`sub x0,x21,#0x1` → `bl 0x10018c3f4`（下标检查）→ `ldr x8,[x20,#0x38]` → `ldr x20,[x8,x0,lsl #3]`（`slots[count-1]`）→ **`ldrb w19,[x20,#0x51]`（`Slot.ready`）** → 返回该 Bool。
即：**「最后一个 Slot 是否 ready」** 的查询函数（入口还查了 `pendingRestore` 的 `fragment == nil`，`0x100062588..0x100062590`）。这解释了 `heights.count` 在此处的用途：**高度表与 slots 表同长**的又一处旁证。

---

## 2. U3 —— 第二门 `0x100082384` 的 `+0x28` 定性（闭合，并更正补证 10）

### 2.1 结论

**`x21` 不是对象指针，是常量 `1`。**

```
0x1000822b0  mov   w21, #0x1                  ; x21 = 1（w 写零扩展到 64 位）
0x1000822b4  strb  w21, [x25, x8]             ; 顺手写一个 Bool 字段（槽 0x100b6deb8）= true
...（约 50 条指令，含 2 次 swift_beginAccess、1 次 blr x22 调闭包、3 次 objc_msgSend、1 次 blr 闭包）...
0x100082384  stp   xzr, x21, [x20, #0x20]     ; gate2.state[+0x20]=0, state[+0x28]=1  ⇒ fragment = nil
```

⇒ 第二个门与第一个门（`0x10006438c stp xzr, x28, [x21, #0x20]`，补证 10 §3.4）**完全同形**：`+0x28 == 1` 仍是 Swift `Optional<String>.none` 哨兵，语义 = 「把门里那条位置记录的 `fragment` 复位成 nil」。补证 10 的 U3 前提（「x21 来自 `0x100082240 ldp x23,x21,[x8]`，是被 retain 的对象指针」）**不成立**——那条 `ldp` 在**报错分支**里（详见 §2.3）。

### 2.2 证据 A：`x21` 的定义-使用链（机器核对）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x1000821f4` | `tbz w8, #0x0, 0x100082290` | `[x19+0x150]` 的 Bool == 0 → 跳 **`0x100082290`**（正常分支） |
| `0x100082290..0x1000822a4` | `bl 0x100029a38`（可选值析构/清零，`x0=x19+0x130`） | 清掉一处可选值 |
| **`0x1000822b0`** | **`mov w21, #0x1`** | **`x21 = 1`，本基本块内 `x21` 的唯一一次写** |
| `0x1000822b4` | `strb w21, [x25, x8]`（`x8 = [0x100b6deb8]` 字段槽） | 同一常量又被当 Bool 1 写入某字段（`x25` = self） |
| `0x1000822b8..0x1000822f4` | `objc_msgSend(x28,"…",0)` / `objc_msgSend(x28,"setUserInteractionEnabled:",1)`（sel `0x100ab8fcd`）/ `objc_msgSend(x28,"setAlpha:",1.0)`（sel `0x100ab86f2`，`fmov d0,#1.0`） | `x28 = [x19+0x18]` 是个视图：解除交互禁用 + `alpha = 1`（**把槽显示出来**） |
| `0x1000822f8..0x100082314` | `ldr x8,[0x100b6dea0]`（= `LocalPublicationView.Coordinator.parent`，§2.5）/ `add x26,x25,x8` / `swift_beginAccess(x26, x19+0xc8, 0, 0)` | `x26 = &self.parent`（不是门；是 SwiftUI 父视图值，里面挂闭包） |
| `0x100082318..0x100082340` | `bl 0x100082fe4` → `ldrsw x8,[x0,#0x40]` → `add x8,x26,x8` → `ldp x22,x20,[x8]` → `swift_retain(x20)` → **`blr x22`** → `swift_release` | 从 witness/元数据取 `[+0x40]` 抽头：`(函数, 上下文)` 闭包，`x20` 作闭包上下文传参调用（**不碰 x21**） |
| `0x100082344..0x100082360` | `ldr x8,[0x100b6df08]`（**gate2 槽**）/ `add x20,x25,x8` / `swift_beginAccess(x20, x19+0xb0, 1, 0)` | 本节的第二门 |
| `0x100082364..0x100082378` | `ldp q0,q1,[x20,#0x20]` / `stp q0,q1,[x19,#0x100]` / `ldr q0,[x20,#0x40]` / `str q0,[x19,#0x120]` / `ldp q1,q0,[x20]` / `stp q1,q0,[x19,#0xe0]` | **先把旧 state（0x50 字节）整块搬到 `x19+0xe0..0x130`**（与补证 10 §3.4 的 `ldp q0,q1,[x21,#0x20] / stp …[x29,#-0xe0]` 同形） |
| `0x10008237c` | `movi.16b v0, #0x0` | 常数 0（16 字节） |
| `0x100082380` | `stp q0, q0, [x20]` | `state[0x00..0x1f] = 0` ⇒ `section=0, fraction=0, chapterFraction?=nil` |
| **`0x100082384`** | **`stp xzr, x21, [x20, #0x20]`** | **`state[+0x20]=0, state[+0x28]=1` ⇒ `fragment = nil`（哨兵），与 `0x10006438c` 同款** |
| `0x100082388..0x10008238c` | `stp xzr,xzr,[x20,#0x30]` / `strb wzr,[x20,#0x40]` | `pdfPoint = (0,0)`，tag = 0 |
| `0x100082390..0x100082394` | `mov x8,#-0x10000000000000`（= `0xFF00000000000000`）/ `str x8,[x20,#0x48]` | `lastTime = 极端负值` ⇒ 复位后首次 `0.1 s` 判定必然通过（同 `0x1000643ac`） |
| `0x100082398..0x10008239c` | `add x0,x19,#0xe0` / `bl 0x10009cb74` | 把刚搬出来的旧 state 交给一个 `0x34` 字节的小函数（=旧值清理/回调，`0x1000643b8` 处是同款） |

机器核对（`full.asm` 区间扫）：
- 区间 `0x100082290..0x100082390` 内**没有任何分支指令跳入**（扫描所有 `b*` 目标，命中为空）⇒ 到达 `0x100082384` 的路径**只有顺序落入**，必然经过 `0x1000822b0`。
- 区间 `0x100082290..0x1000823a0` 内对 `x21/w21` 的写**只有一处**：`0x1000822b0 mov w21, #0x1`（`0x1000822b4 strb w21,[x25,x8]` 是读）。

### 2.3 更正 C1（补证 10 §3.5 与 §7 U3）

补证 10 §3.5 写：

> 但 `x21` 在此处不是常量 1：`0x100082240 ldp x23,x21,[x8]`（`x8 = x20 + [0x100082fe4()+0x54]`）→ `0x100082254 swift_retain(x21)`，是一个被 retain 的对象指针。

**更正**：`0x100082240` 属于**报错分支**。证据（指令原文）：

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100082230..0x100082240` | `mov x0,#0x0` / `bl 0x100082fe4` / `ldrsw x8,[x0,#0x54]` / `add x8,x20,x8` / `ldp x23,x21,[x8]` | 取 witness `[+0x54]` 槽的闭包对 `(x23, x21)` |
| `0x100082244..0x100082258` | `mov w8,#0x9` / `sturb w8,[x29,#-0xb8]` / `bl 0x100027d8c` / `swift_retain(x21)` | 造错误码 9 + retain 上下文 |
| `0x10008225c..0x100082288` | `localizedDescription` / `mov x20,x21` / **`blr x23`** / `swift_bridgeObjectRelease` / `swift_release` | 调错误回调 |
| **`0x10008228c`** | **`b 0x100082624`** | **直接跳走（函数尾部清理），到不了 `0x100082384`** |
| `0x100082290` | （另一分支落到此处，是 `0x1000821f4 tbz w8,#0x0` 的目标） | 正常分支，其后 `0x1000822b0 mov w21,#0x1` |

⇒ `x21` 在报错分支里确实是对象指针（闭包上下文），但**该分支不会执行到 `0x100082384`**；执行 `0x100082384` 的唯一路径上 `x21 == 1`。

### 2.4 第二个门是什么（U3b —— 已由 §2.5 闭合）

已证实：`0x100082344 ldr x8,[0x100b6df08]; add x20,x25,x8` 得到的地址上，代码按 `EbookScrollUpdateGate` 的**同一布局**操作（`0x50` 字节 state：`+0x00..0x1f` / `+0x20..0x28` / `+0x30..+0x40` / `+0x48 lastTime`），且复位序列与 Coordinator 的 `0x100064388..0x1000643b0` 逐条同形 ⇒ **同一个 `EbookScrollUpdateGate` 结构体**（`+0x28` 就是 `EbookLocation.fragment._object`）。

未证实 → **已于 §2.5 闭合**。

### 2.5 U3b 闭合：第二门 = `LocalPublicationView.Coordinator.scrollUpdates`

**方法**：① 用 `r228_typeref.decode` 解 `ContinuousEPUBView.Coordinator.scrollUpdates` 的类型（`0x100aa26ec` 第 22 条记录的 type rel）得 **`«txt_reader.EbookScrollUpdateGate»`**；② 遍历 `__objc_classlist` 的**全部** Swift 类，解每个 FieldDescriptor 的字段类型，筛「类型含 `ScrollUpdateGate`」——全 binary **只有 2 个类、各 1 个字段**；③ 另一个就是第二门的宿主：

| 项 | 值 |
|---|---|
| ObjC classlist 槽 | `0x100b4a3c8` |
| class_t（Swift 类元数据） | `0x100b669e8` |
| Swift 类名 | `Coordinator`（getTypeContextDescriptor 名），宿主上下文 = **`LocalPublicationView.Coordinator`**（`parent` 字段类型 `«?@0x1009d7be8.LocalPublicationView»`） |
| class descriptor | `0x1009d7ac4`，`NumFields = 16` |
| FieldDescriptor | `0x100aa29a0`（`FieldRecordSize = 12`，记录自 `fd+16` 起） |
| **`scrollUpdates`** | **第 13 个字段 → 槽 `0x100b6dea0 + 13*8 = 0x100b6df08`** ✓（块基址 = `0x100b6dea0`，与 §2.1 的 `0x100082348 ldr x8,[0x100b6df08]` 完全对上） |

`LocalPublicationView.Coordinator` 全部 16 个字段（`r228_typeref.decode` 解类型）与 8 字节步进的槽位：

| # | 字段名 | 类型 | 槽地址（= `0x100b6dea0 + 8i`） | 访问点计数 |
|---|---|---|---|---|
| 0 | `parent` | `«?@0x1009d7be8.LocalPublicationView»` | `0x100b6dea0` | 16 |
| 1 | `navigationID` | `«RAW0x100b19738»Sg` | `0x100b6dea8` | 13 |
| 2 | `requestedFraction` | `Sd`（Double） | `0x100b6deb0` | 3 |
| 3 | **`ready`** | **`Sb`（Bool）** | **`0x100b6deb8`** | 12 |
| 4 | `loadTask` | `ScTyyt…GSg`（Task?） | `0x100b6dec0` | 4 |
| 5 | `activeNavigation` | `So12WKNavigationCSg` | `0x100b6dec8` | 7 |
| 6 | `lastPageTurnID` | `«RAW0x100b19738»Sg` | `0x100b6ded0` | 3 |
| 7 | `anchorTracker` | `EbookCatalogAnchorTracker` | `0x100b6ded8` | 6 |
| 8 | `nativeBackground` | `So7UIColorCSg` | `0x100b6dee0` | 3 |
| 9 | `nativeStyle` | `«__C.UIUserInterfaceStyle»Sg` | `0x100b6dee8` | 3 |
| 10 | `appearanceKey` | `SS`（String） | `0x100b6def0` | 5 |
| 11 | `appearanceRevision` | `«RAW0x100b19738»` | `0x100b6def8` | 6 |
| 12 | `appearanceTask` | `Task?` | `0x100b6df00` | 4 |
| **13** | **`scrollUpdates`** | **`EbookScrollUpdateGate`** | **`0x100b6df08`** | **5** |
| 14 | `endDragObserver` | `EbookEndDragObserver?` | `0x100b6df10` | 4 |
| 15 | `appearanceResources` | `EbookAppearanceResources` | `0x100b6df18` | 3 |

**旁证（对上 §2.2 的 `strb w21,[x25,x8]`）**：`0x1000822b0 mov w21,#0x1` + `0x1000822b4 strb w21,[x25,x8]`（`x8 = [0x100b6deb8]`）⇒ 那就是 **`self.ready = true`**（第 3 字段）。这一行把 `LocalPublicationView.Coordinator` 的「槽装载完成」与「门复位」串在同一条路径上：`ready = true` → 显示子视图（`setAccessibilityElementsHidden:NO` / `setUserInteractionEnabled:YES` / `setAlpha:1.0`）→ 复位 `scrollUpdates` 门 → 提交。

⇒ **U3 完整闭合**：第二门 = `LocalPublicationView.Coordinator.scrollUpdates`（类型 `EbookScrollUpdateGate`，与 `ContinuousEPUBView.Coordinator.scrollUpdates` 同型），`+0x28 == 1` 是同一个 `fragment == nil` 哨兵。

**附：`0x10009cb74`  corroboration（门状态的析构器，证实 `+0x28` 是 fragment）**

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100082398..0x10008239c` | `add x0,x19,#0xe0` / `bl 0x10009cb74` | 把从 gate2 搬出的旧 state（x19+0xe0）交给 `0x10009cb74` |
| `0x10009cb74..0x10009cb7c` | `ldr x8,[x0,#0x28]` / `cmp x8,#0x1` / `b.eq 0x10009cba4` | **同一个 `+0x28 == 1` 判空**（`fragment == nil`）⇒ gate2 的 state 与 `0x1000640c4` 搬出的 state **布局完全相同**（都是 `EbookLocation`） |

---

## 3. U4（V3b）—— 那个 Double 的真正来源（闭合，且推翻补证 10 的候选假设）

### 3.1 结论

**那个 Double 不是 `EbookLocation.fraction` / `chapterFraction` 字段，而是一个 `Result<Any, Error>` 里从 JavaScript 返回的 `Any`，经 `swift_dynamicCast(Any → Double)` 投影出来的数值。**

调用链（全部有指令原文）：

```
0x100081060 … 0x10008191c   bl  WKWebView.callAsyncJavaScript(_:arguments:in:contentWorld:completionHandler:)
                              闭包函数指针 = 0x10009cad4（thunk），上下文 x6 = x27
0x10009cad4 … 0x10009cb70   b   0x100081ebc        ; 尾部跳转（reabstraction thunk），把参数打包后进入闭包体
0x100081ebc   （闭包体）    x0 = &Result<Any,Error>（间接传入），x4 = WKWebView，x1 = 元数据/见证表
0x100082440   ldurb w8,[x29,#-0x98] ; cmp w8,#0x1 ; b.ne 0x100082468   ; tag==1（.failure）就丢弃；否则 .success
0x100082468..0x100082470            把 Result 的 32 字节负载（= Any）拷到 x19+0x90
0x10008247c   bl 0x100029598        ; Any 存在容器复制（dst = x19+0x70）
0x1000824a0   bl swift_dynamicCast  ; Any（x2 = _$sypN+8）→ Double（x3 = _$sSdN），w4 = 6 (DynamicCastUnknown)
0x1000824ac   ldr d8,[x19,#0x68]    ; d8 = JS 返回数值（转成 Double）
0x1000824c0   stur d8,[x29,#-0xb0]  ; 写进新建 EbookLocation 的 +0x08 = fraction（section=0，其余字段全 nil）
0x100082530   bl 0x100060838        ; 提交进第二个门（x1 = w1 = 1，d0 = systemUptime）
0x100082554   blr x21               ; 再用 (Double) -> Void 回调把同一个 d8 抛给上层
```

⇒ 业务语义：**JS 侧算出来的一个数值（写进 `EbookLocation.fraction` 当全书小数进度）**。补证 10 §4 的最后一句「要定名还需把 `[x19+0x20]` 那个 `Any` 的写入点找出来」——**该 `Any` 不是一个存储属性，是函数的第一实参（栈上溢出槽）**，所以「找写入点」这条路本身不成立（见 §3.3 更正 C3）。

### 3.2 证据 A：`Result<Any,Error>` 的判据（三条）

| # | 证据 | 指令原文 / 事实 |
|---|---|---|
| 1 | **类型布局**：`Result<Any, Error>` = 32 字节负载（`Any` 的存在容器 24B 缓冲 + 8B 元数据）+ `+0x20` 处 1 字节 tag（0 = `.success`，1 = `.failure`）。代码正好在 `+0x20` 读 tag | `0x100082434 sub x1,x29,#0xb8`（dst = x29−0xb8）→ `0x100082440 ldurb w8,[x29,#-0x98]`（= dst+0x20）→ `0x100082444 cmp w8,#0x1` → `0x100082448 b.ne 0x100082468`（**tag≠1 才走「成功」路**） |
| 2 | **成功路只搬 32 字节**（把 tag 丢掉、只取负载） | `0x100082468..0x100082470`：`sub x0,x29,#0xb8` / `add x1,x19,#0x90` / `bl 0x100029b14`，而 `0x100029b14` 全文 = `ldp q0,q1,[x0]` / `stp q0,q1,[x1]`（**正好 32 字节**） |
| 3 | **负载是一个 `Any`**：用「存在容器复制」序列处理它 | `0x100029598`：`ldr x2,[x0,#0x18]`（取 Any 的元数据字）→ `str x2,[x19,#0x18]` → `ldur x8,[x2,#-0x8]`（元数据−8 = 值见证表 VWT）→ `ldr x8,[x8]`（VWT[0] = `initializeWithCopy`）→ `blr x8` ⇒ 这就是 `Any` 的复制 |
| 4 | **闭包类型就是 `(Result<Any, Error>) -> Void`** | `0x10008191c bl $sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlerySS_SDySSypGSo11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF` 的 mangled 尾段 `s6ResultOyyps5Error_pGcSg` = `((Result<Any, Error>) -> ())?` |

补充：`0x1000824b0..0x1000824d4` 构造 `EbookLocation` 的逐字证据（与补证 10 §3.2 的字段表一一对上）：

| 地址 | 指令原文 | 对应字段 |
|---|---|---|
| `0x1000824bc` | `stur xzr, [x29, #-0xb8]` | `section = 0`（+0x00） |
| **`0x1000824c0`** | **`stur d8, [x29, #-0xb0]`** | **`fraction = d8`（+0x08）—— JS 数值落点** |
| `0x1000824c4` | `stur xzr, [x29, #-0xa8]` | `chapterFraction` 负载 = 0（+0x10） |
| `0x1000824c8` | `sturb w9, [x29, #-0xa0]`（`w9=1`） | `chapterFraction` tag = 1 ⇒ **nil**（+0x18） |
| `0x1000824d0` | `stp q0, q0, [x8, #0x20]`（`v0=0`，`x8=x29-0xb8`） | `fragment`（+0x20/+0x28）与 `pdfPoint` 负载（+0x30/+0x38）全 0 |
| `0x1000824d4` | `sturb w9, [x29, #-0x78]`（`w9=1`） | `pdfPoint` tag = 1 ⇒ **nil**（+0x40） |

⇒ 新位置 = **「section 0、fraction = JS 值、无章内分数、无 fragment、无 pdfPoint」**，即典型的「**全书滚动比例**」型位置。

### 3.3 证据 B：`Any` 来自 JavaScript（不是任何 Swift 字段）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x1000818f8..0x1000818fc` | `adrp x5, 0x10009c000` / **`add x5, x5, #0xad4`** | 闭包函数指针 = **`0x10009cad4`**（thunk） |
| `0x100081900..0x100081918` | `ldp x0,x21,[sp,#0x48]` / `mov x1,x21`（JS 源串）/ `mov x2,x28`（`arguments` 字典）/ `mov x3,#0x0`（in: nil）/ `mov x4,x23`（`contentWorld`）/ **`mov x6,x27`（闭包上下文）** | 按 `callAsyncJavaScript(_:arguments:in:contentWorld:completionHandler:)` 的 ABI 摆好 6 个寄存器 |
| `0x10008191c` | `bl $sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlerySS_SDySSypGSo11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF` | **调 `WKWebView.callAsyncJavaScript`**（WebKit 的 `@objc` 扩展，完成回调形状 `((Result<Any, Error>) -> ())?`） |
| `0x1000817ec..0x100081800` | `objc_opt_self(WKContentWorld)` / sel `0x100ab7829` = **`"pageWorld"`** / `objc_retainAutoreleasedReturnValue` / `str x0,[sp,#0x28]` | `contentWorld = WKContentWorld.pageWorld`（与页面共享 JS 世界，说明注入的脚本要读页面 DOM 状态） |
| `0x100081740..0x100081768` | `bl 0x100029a38`（销毁临时）/ `swift_isUniquelyReferenced_nonNull_native` / `bl 0x10009b75c` | 组装 `arguments` 字典等（与 `Any` 无关） |
| **`0x10009cad4..0x10009cb70`** | 动态栈分配（`___chkstk_darwin`）+ `Foundation.UUID` 元数据 → `ldr x1,[x20,#0x10]` / `ldr x4,[x20,x8]` / `ldr x5,[x8]` / `ldrb w6,[x8,#8]` / `mov x0,x19` / **`b 0x100081ebc`** | **thunk**：从闭包上下文 `x20` 里取出捕获值，按被调方（0x100081ebc）的 ABI 重新摆好 x0..x6 后**尾跳**。`x0 = x19` = 原样透传的第 1 实参 = `&Result<Any,Error>` |
| `0x100081ee0..0x100081eec` | `mov x19, sp` / `str w6,[x19,#0x14]` / **`stp x4, x0, [x19, #0x18]`** / `str x3,[x19,#0x28]` / `str x2,[x19,#0x38]` | 闭包体入口把**入参溢写到自己的栈帧**（`x19 := sp`）：`x4 → sp+0x18`（WKWebView）、**`x0 → sp+0x20`（`&Result<Any,Error>`）** |
| `0x100082414` | `ldr x23, [x19, #0x20]` | 取回那个 `&Result<Any,Error>`（= 补证 10 说的「`[x19+0x20]`」） |

### 3.4 证据 C：`swift_dynamicCast` 与后续

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100082424..0x10008243c` | `x2 = 0x100b6e360`（`Result<Any,Error>` 的元数据引用槽）/ `x3 = 0x10097b4e0`（上下文）/ `x1 = x29-0xb8` / `x0 = x23` / `bl 0x100029c5c` | `0x100029c5c` = `swift_getTypeByMangledNameInContext` 拿元数据 + VWT[0x10] `initializeWithCopy` 拷贝 ⇒ 把 `Result` 拷到栈上（**注意：补证 10 把这组 (0x100b6e360, 0x10097b4e0) 判成 `EbookLocation?` 元数据是错的**，见更正 C4） |
| `0x100082468..0x100082480` | 32B 拷贝 + `0x100029598` Any 复制 + `ldr x8,[0x100b1d950]` = **`_$sypN`** / `ldr x3,[0x100b1cbd0]` = **`_$sSdN`** | `Any`（`y`）与 `Double`（`Sd`）的元数据符号，直接把「放什么、转成什么」写死在码里 |
| `0x1000824a0..0x1000824ac` | `mov w4,#0x6` / `bl swift_dynamicCast` / `tbz w0,#0x0,0x10008256c` / **`ldr d8,[x19,#0x68]`** | 投影失败（JS 返回的不是数值）→ 跳 `0x10008256c` 只销毁临时、**不提交**；成功 → `d8` |
| `0x1000824d8..0x100082508` | `objc_opt_self(NSProcessInfo)` / sel `0x100ab7fc9`=`processInfo` / sel `0x100ab92d1`=`systemUptime` / `fmov d9,d0` | 取**单调时钟** `d9 = NSProcessInfo.systemUptime`（门的 `lastTime` 时间戳，与补证 10 §3.4 的 `0x1000…0x48` 一致） |
| `0x100082510..0x100082530` | `swift_beginAccess(gate2, …)` → `x0 = &新 EbookLocation` / **`mov w1, #0x1`** / `fmov d0, d9` / **`bl 0x100060838`** | **提交进第二门**（`0x100060838` = 补证 10 §3.3 的「提交门」，`+0x28 == 1` 的捷径判定就在它里面） |
| `0x10008253c..0x100082554` | `ldrsw x8,[x27,#0x4c]` / `add x8,x26,x8` / `ldp x21,x20,[x8]` / `swift_retain(x20)` / `fmov d0,d8` / **`blr x21`** | 提交成功后，用 witness `[+0x4c]` 槽的闭包 `(Double) -> Void` **把同一个 `d8` 抛给上层**（= 补证 10 §5 的「调用点 B」闭包） |

### 3.5 更正 C3（补证 10 §4 / §7 U4）

补证 10 写道「⇒ `x19+0x90` 是一个 32 字节存在容器…不是 `EbookLocation` 本体」——**正确**；但接着的判断「该 Double 来自一个 `Any` 类型的**存储属性**（在 `[x19+0x20]`）」**不成立**。`x19` 在 `0x100081ee0 mov x19, sp` 处被赋成**本函数的栈帧基址**，`[x19+0x20]` 是入参 `x0` 的溢出槽（`0x100081ee8 stp x4, x0, [x19, #0x18]`）。
另外补证 10 把 `(0x100b6e360, 0x10097b4e0)` 这对元数据判为「`EbookLocation?` 元数据」也不对：它们对应的是 **`Result<Any, Error>`**（判据见 §3.2 的 tag@+0x20 + 32 字节负载 + `callAsyncJavaScript` 的回调类型），而真正的 `EbookLocation` 是 0x1000824bc 起**现场构造**的（其 tag 在 +0x40）。

### 3.6 由此定名（V3b 答案）

| 项 | 值 |
|---|---|
| Double 的来源 | **JavaScript 返回值**（`WKWebView.callAsyncJavaScript` 的 `Result.success(Any)`），`swift_dynamicCast(Any → Double)` |
| 业务名（写入侧） | 新建 `EbookLocation` 的 **`fraction: Double`**（`section = 0`、`chapterFraction = nil`、`fragment = nil`、`pdfPoint = nil`）⇒ **「全书小数进度」** |
| 业务名（消费侧） | 经 witness `[+0x4c]` 的 `(Double) -> Void` 回调向上抛（补证 10 §5 调用点 B 的闭包） |
| 不是 | `EbookLocation.chapterFraction`（该字段在本次构造里被显式置 nil，`0x1000824c8 sturb w9,[x29,#-0xa0]`）；也不是从任何旧 `EbookLocation.fraction` 读出来的（没有 `ldr d,[x?, #8]` 参与） |
---

## 4. 更正（含前轮 + 本轮自查）

| # | 位置 | 更正内容 | 证据 |
|---|---|---|---|
| **C1** | 补证 10 §3.5 末段 / §7 **U3** | 「`x21` 不是常量 1，是 `0x100082240 ldp x23,x21,[x8]` 取出的、被 retain 的对象指针」——**不成立**。`x21` 在到 `0x100082384` 的唯一路径上是常量 `1`（`0x1000822b0 mov w21, #0x1`）；`0x100082240` 属于**报错分支**，该分支 `0x10008228c b 0x100082624` 直接跳走。⇒ 第二门的 `+0x28 = 1` 与第一门同义：`fragment = nil` 哨兵。 | §2.2 / §2.3（区间内无跳入分支、`x21` 唯一写点） |
| **C2** | 补证 10 §4 末段 / §7 **U4** | 「该 Double 来自一个 `Any` 类型的**存储属性**（在 `[x19+0x20]`）」——**不成立**。`x19` 是**本函数栈帧**（`0x100081ee0 mov x19, sp`），`[x19+0x20]` 是入参 `x0` 的溢出槽（`0x100081ee8 stp x4, x0, [x19, #0x18]`）；该值不是属性。 | §3.3 |
| **C3** | 补证 10 §0 表第 5 行 / §4 | 业务名候选 `fraction` / `chapterFraction` **不用猜**：`Any` 来自 **`WKWebView.callAsyncJavaScript`** 的 `Result<Any,Error>` 成功负载（`0x10008191c bl …callAsyncJavaScript…` → thunk `0x10009cad4 b 0x100081ebc`），`swift_dynamicCast(Any→Double)` 后**写入新建 `EbookLocation.fraction`**（`0x1000824c0 stur d8,[x29,#-0xb0]`），`chapterFraction` 本次被显式置 nil。 | §3 |
| **C4** | 补证 10 §4 「x2 = 0x100b6e360（`EbookLocation?` 元数据）」 | 这对 (0x100b6e360, 0x10097b4e0) 引用的类型是 **`Result<Any, Error>`**（tag 在 +0x20、负载 32 字节；调用方是 `callAsyncJavaScript` 的完成回调），**不是** `EbookLocation?`（后者的 tag 在 +0x40，见 `0x1000824d4 sturb w9,[x29,#-0x78]`）。 | §3.2 / §3.5 |
| **C5（数据层）** | 补证 10 坑 ④ 的补充 | 「字段偏移槽」（如 `0x100b6db60`）在**文件里全是 0**：`0x100b6db30..0x100b6dc10` 整段 `00`；`r254_fixups.py` 按 `LC_DYLD_CHAINED_FIXUPS`（__DATA `pointer_format=6`）走链，这些地址 **不在链上**（raw = 0）。⇒ 它们是运行时才被填的偏移量，**不能从文件字节读出**；`r197_dump2` 的 `rebase->0x100000000` 标注只是「raw 0」的固定显示。同理 `r244_foff`（`vec = class_t + 8*fovoff`，全 binary 1407 项里 509 项非 0）也无法把 `0x100b6dbxx` 映射到字段。 | `r254_fixups.py`、`r254_fovmap.py` 输出；§6 |
| **C6（推断 → 已证实）** | — | 若取 Coordinator 字段偏移槽块基址 = `0x100b6db30`、步长 8、共 28 项（块尾 `0x100b6dc10`），则与补证 10 §1.2 的字段表**逐项对齐**：index1 `scrollView`(0x100b6db38)、index5 `slots`(0x100b6db58)、index6 `heights`(0x100b6db60)、index7 `size`(0x100b6db68)、index8 `pendingRestore`(0x100b6db70)、index19 `geometry`(0x100b6dbd0)、index21 `scrollUpdates`(0x100b6dbe0)。**推断依据**：这 7 个已独立定名的槽位差值全是 8 的整数倍且序号连续。⇒ index0 = `0x100b6db30`（33 处访问）应是 Coordinator 的第 0 个字段，补证 10 §1.2 表把它漏列（或表首项错位一项）。**已验证：index0 = `parent`（U4b 闭合，§6 全表）**。 | §6 的 dump |

---

## 5. 未证实 / 下一步

| # | 项 | 现状（已做到哪） | 下一步建议 |
|---|---|---|---|
| ~~**U3b**~~ **闭合** | 槽 `0x100b6df08` 的**宿主类名与字段名**（第二门属于哪个类型） | 已定名：**`LocalPublicationView.Coordinator.scrollUpdates`**（class_t `0x100b669e8`、desc `0x1009d7ac4`、16 字段，`scrollUpdates` 是第 13 个 ⇒ 槽 = `0x100b6dea0 + 13*8 = 0x100b6df08`）。方法：用 `r228_typeref.decode` 解 `ContinuousEPUBView.Coordinator.scrollUpdates` 的类型 = `«txt_reader.EbookScrollUpdateGate»`，再遍历全部 Swift 类的 FieldDescriptor 筛「字段类型含 `ScrollUpdateGate`」，全 binary 只有 2 个类各 1 字段（`ContinuousEPUBView.Coordinator` #22、`LocalPublicationView.Coordinator` #13）。详见 §2.5。 | 已闭合，无需下一步 |
| ~~**U4b**~~ **闭合** | Coordinator 字段偏移槽 index0 = `0x100b6db30`（33 处访问）对应哪个字段 | 已定名：**`parent`**（类型 `«?@0x1009d7be8…LocalPublicationView»`）。块基址 `0x100b6db30`、步长 8、28 项、块尾 `0x100b6dc10`；`0x100b6db30..0x100b6dc08` 这 28 个槽**全部**有访问点，且与 28 个字段名一一对应（§6 全表）⇒ 更正 C6 的推断成立，补证 10 §1.2 表缺的首项就是 `parent`。 | 已闭合，见 §6 表 |
| **U5（V3c）** | 4 处回调闭包体地址（补证 10 §5 的 A/B/C/D） | **本轮只增量闭合了 B**：调用点 B 的闭包来自 witness `[+0x4c]`（`0x10008253c ldrsw x8,[x27,#0x4c]; add x8,x26,x8; ldp x21,x20,[x8]`），调用 `0x100082550 fmov d0,d8; 0x100082554 blr x21`，实参 = JS 返回的 Double（§3.4）。A / C / D 三处**未动**。 | 同 U3b 的路线：`0x100082fe4` 的 witness table（`swift_getWitnessTable(0x1009d7bf0, 0x100b6e158)`）里 `+0x40/+0x48/+0x4c/+0x54` 是同一协议的 4 个要求，解出协议名后这 4 处闭包的业务名可一并定名；A 处走 `0x100077fd0` 取 `+0x48` 槽（同类路线）。 |
| **JS 源串** | `callAsyncJavaScript` 的第一个参数（JS 源码）文本 | 在 `0x100081060..0x100081960` 内扫 `adrp+add` 指向 `__cstring` 的字面量**无命中** ⇒ 该字符串不是内联字面量（来自 `[sp+0x48]` 的上游拼接/资源）。未解。 | 从 `0x100081060` 入口往上追 `[sp+0x48]` 的赋值来源（`ldr x21,[x22,#0x370]` 一带的 context 字段）。 |

---

## 6. 附：脚本与关键 dump

| 文件 | 作用 |
|---|---|
| **`/tmp/txtr/r254_fixups.py`**（新） | 解析 `LC_DYLD_CHAINED_FIXUPS`：段表（__DATA_CONST / __DATA，`page_size=0x4000`, `pointer_format=6`）、3239 条 imports、逐页链走；`resolve(va)` 给出 bind/rebase 或 `NOT-IN-CHAIN`。本轮用它确认 `0x100b6db30..0x100b6dc10` 槽全 0 且不在链上 |
| **`/tmp/txtr/r254_fovmap.py`**（新） | classlist → class_t → descriptor → `FieldOffsetVectorOffset` → 建「字段偏移向量项地址 → (类名, 字段号, 值)」表（1407 项，509 项非 0），落 `r254_fovmap.pkl`；证实这些向量与 `0x100b6dbxx` 槽**不是同一区域** |
| **`/tmp/txtr/r254_fields.py`**（新） | FieldDescriptor 解码（`fd+16`，含相对指针解析）；**注意**：其中「低位置 1 = 间接」的自写启发式是错的，字段类型一律改用 `r228_typeref.decode`（见 §6.2） |
| `r254_elemstr.txt` | 全量扫「Double 写数组元素」结果（11 条，见 §1.2 表） |
| `r254_62540.txt` | `0x100062540` 全 58 条（「最后一个 Slot 是否 ready」查询，§1.5） |
| `r254_67dfc.txt` | `0x100067dfc` 全 241 条（**U1 答案所在函数**：测量 → 比较 → 写 `heights[i]` → 重建 geometry → 修 scroll offset） |

关键 dump 复核（原始十六进制，`0x100b6db00..0x100b6dc10`）：

```
0x100b6db00: 18 00 00 00 00 00 00 00   9b 0c 00 00 00 00 10 80   <- 0x100b6db08 起是 chained fixup（bind）
0x100b6db10: 9d 0c 00 00 00 00 10 80   aa 0b 00 00 00 00 20 80
0x100b6db20: 00 00 00 00 00 00 00 00   18 c7 b4 00 00 00 d0 01
0x100b6db30: 00 00 00 00 00 00 00 00   ……（到 0x100b6dc10 全 0 = Coordinator 的 28 个字段偏移槽）
```

复算命令：

```
python3 /tmp/txtr/r213_idx.py 0x100b6db60          # heights 槽的 11 个访问点（§1.2）
python3 /tmp/txtr/r244_dump.py 0x100067dfc fn      # U1：测量+写 heights（241 条）
python3 /tmp/txtr/r244_ctx.py 10 6 0x100067dd4 0x10006c038 0x100073554 0x100074578   # 4 个触发点
python3 /tmp/txtr/r244_cstr.py 0x100ab836b 0x100ab608f 0x100ab6081 0x100ab88cf       # scrollView / contentSize / contentOffset / setContentOffset:animated:
python3 /tmp/txtr/r244_dump.py 0x100082180 0x1000823c0   # U3：gate2 复位序列（x21 常量 1）
python3 /tmp/txtr/r244_dump.py 0x1000823a0 0x1000825a0   # U4：Result 解包 → dynamicCast → 新 EbookLocation → 提交
python3 /tmp/txtr/r244_dump.py 0x100081840 0x100081930   # callAsyncJavaScript 调用点（x5 = 0x10009cad4）
python3 /tmp/txtr/r244_dump.py 0x10009cae0 0x10009cb74   # thunk：b 0x100081ebc
python3 /tmp/txtr/r244_cstr.py 0x100ab7829 0x100ab7fc9 0x100ab92d1                  # pageWorld / processInfo / systemUptime
python3 /tmp/txtr/r254_fixups.py 0x100b6db30 0x100b6db60 0x100b6df08                 # 槽不在 chained fixup 链上
python3 /tmp/txtr/r254_fovmap.py 0x100b6df08 0x100b6db60                             # 槽不是 class metadata 字段偏移向量项
```

### 本轮新增「一句话可执行结论」（给实现方）

1. **`heights[i]` 的真实值 = `max(webView.scrollView.contentSize.height, 视口高)`，去抖阈值 1.0 pt，上限 2 000 000.0，写完立刻重建 geometry 并把 scroll offset 拉回目标值（差 > 0.5 pt 才动）。**（`0x100068118`）
2. **两个「滚动更新门」的复位都会把 `state.fragment` 写成 nil 哨兵 `(0,1)`，同时把 `lastTime` 写成 `0xFF00000000000000` 让首次 `0.1 s` 判定必过。**（`0x10006438c` / `0x100082384`）
3. **滚动进度 `fraction` 由 JS 算出（`callAsyncJavaScript` 于 `WKContentWorld.pageWorld`），`Result<Any,Error>.success` 后 `dynamicCast(Any→Double)`，构造 `EbookLocation(section: 0, fraction: 该值, 其余 nil)` 提交，再以 `(Double) -> Void` 回调上抛。**（`0x10008191c` → `0x100081ebc` → `0x1000824a0` → `0x100082530` → `0x100082554`）

---

### 6.1 附：`ContinuousEPUBView.Coordinator` 全 28 字段 ↔ 字段偏移槽（U4b 闭合依据）

解码方式：class descriptor `0x1009d7988` → FieldDescriptor `0x100aa26ec`（`FieldRecordSize=12`，**记录自 `fd+16` 起**），名字 = 相对直接指针（`rec+8 + s32(rec+8)`），类型 = `r228_typeref.decode(rec+4 + s32(rec+4))`。槽地址 = `0x100b6db30 + 8*i`（基址取自 §更正 C6，28 项全部有访问点，算术闭合到 `0x100b6dc10`）。

| i | 字段名 | 类型（解码） | 槽地址 | 访问点数（`r213_idx.pkl`） |
|---|---|---|---|---|
| 0 | **`parent`** | `«…LocalPublicationView»`（结构体/父视图） | `0x100b6db30` | 33 |
| 1 | `scrollView` | `«…EPUBContinuousScrollView»?`（weak） | `0x100b6db38` | 18 |
| 2 | `navigationID` | `«RAW0x100b19738»`（UUID） | `0x100b6db40` | 29 |
| 3 | `lastPageTurnID` | 同族 UUID | `0x100b6db48` | 3 |
| 4 | `anchorTracker` | `EbookCatalogAnchorTracker` | `0x100b6db50` | 4 |
| 5 | `slots` | `Array<Slot>` | `0x100b6db58` | 39 |
| 6 | **`heights`** | `Array<CGFloat>` | **`0x100b6db60`** | 11 |
| 7 | `size` | `CGSize` | `0x100b6db68` | 12 |
| 8 | `pendingRestore` | `EbookLocation?` | `0x100b6db70` | 26 |
| 9 | `pendingSearchTarget` | `EbookSearchTarget?` | `0x100b6db78` | 7 |
| 10 | `lastSearchID` | `UUID` 族 | `0x100b6db80` | 3 |
| 11 | `resolvingFragment` | `String` | `0x100b6db88` | 6 |
| 12 | `restorationPaintGeneration` | `Int` / `UUID` 族 | `0x100b6db90` | 6 |
| 13 | `paintingRestoration` | `Bool` | `0x100b6db98` | 5 |
| 14 | **`adjusting`** | `Bool` | **`0x100b6dba0`** | 6 |
| 15 | `appearanceKey` | `String` | `0x100b6dba8` | 7 |
| 16 | `requestedAppearanceKey` | `String` | `0x100b6dbb0` | 6 |
| 17 | `layoutAppearanceKey` | `String` | `0x100b6dbb8` | 4 |
| 18 | `appearanceTask` | `Task<Void,Never>?` | `0x100b6dbc0` | 4 |
| 19 | `appearanceResources` | `EbookAppearanceResources` | `0x100b6dbc8` | 5 |
| 20 | `geometry` | `EPUBScrollGeometry` | `0x100b6dbd0` | 15 |
| 21 | `windowCenter` | `Int?` | `0x100b6dbd8` | 6 |
| 22 | **`scrollUpdates`** | **`EbookScrollUpdateGate`** | **`0x100b6dbe0`** | 5 |
| 23 | `lastToolbarScrollMotion` | `Double` | `0x100b6dbe8` | 5 |
| 24 | `routedLinkNavigation` | `Int?` | `0x100b6dbf0` | 5 |
| 25 | `prefetchTask` | `Task?` | `0x100b6dbf8` | 5 |
| 26 | `fontWarmupTask` | `Task?` | `0x100b6dc00` | 4 |
| 27 | `endDragObserver` | `EbookEndDragObserver?` | `0x100b6dc08` | 4 |

**对 §1 的追加确认**：`adjusting` 就是 `0x10006812c` / `0x1000681a0` 置 1 / 清 0 的那个 Bool（i=14，槽 `0x100b6dba0`）——即「正在修正滚动位置」的标志位。

### 6.2 附：工具备注（更正 C7）

`/tmp/txtr/r244_fmd.py` 磁盘上的实现仍是 `r = fd + 24 + i * rs`（即补证 10 更正 C1 说的 **错** 版本）；本轮我用 `fd + 16` 自写解码（`r254_fields.py` / 内联脚本）复解，得到的字段顺序与补证 10 §1.2 的表**完全一致**（`scrollView / slots / heights / size / pendingRestore / … / geometry / windowCenter / scrollUpdates / … / endDragObserver`）⇒ **补证 10 的字段表结论正确**，但请勿再直接跑 `r244_fmd.py`（会整体错位 2 条记录）。本轮新增的 28 个真实字段名见 §6.1。

`/tmp/txtr/r228_typeref.py` 的 `decode(va)` 能正确解出「相对间接指针 + 上下文」形式（例如 `0x1009eac02 → «txt_reader.EbookScrollUpdateGate»`），**字段类型解码一律走它**；`r254_fields.py` 里我自写的「低位置 1 即间接」启发式是错的（Swift 的相对偏移可为奇数，因字符串字面量可任意对齐），已在本文中废弃不用。
