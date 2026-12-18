# TOC 目录跳转专项 · 补证 11（第 254 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证10.md`（第 244 轮）§7「未证实」清单 **U1 / U3 / U4（V3b）/ U5（V3c）**。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）。反汇编：`/tmp/txtr/full.asm`（漏所有 ret 行）。本轮脚本前缀 `r254_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 254 轮（TOC 目录跳转专项 补证 11）。
- 取证时间：2026-12-18 19:57 ~ 20:45（本地）。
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
| **`r254_fovmap.py`（本轮新写）** | classlist → Swift class metadata 字段偏移向量 → 地址→(类名,字段号) 映射（结果为「文件内全 0」，见 §更正 C2） |

方法要点（本轮增量）：
1. **「写入者全枚举」不靠读点反推，而是全量扫「元素写入模式」**：对 `[CGFloat]` 的 Swift 数组，元素写入一定是 `str dN,[xM,#0x20]` 且前 1~4 条必有 `add xM, base, idxDec, lsl #3`。全量扫得 11 处，再与「`heights` 字段偏移槽 `0x100b6db60` 的 11 个访问点」求交 ⇒ 唯一真正的**测量值写点**浮出（§1）。
2. **分支内常量传播**：`mov w21,#0x1` 到 `stp xzr,x21,[x20,#0x20]` 之间跨了 ~50 条指令、且中间有一次 `swift_beginAccess` 调用，必须逐条确认 `x21` 未被改写（§2）。

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **U1（闭合）** | `heights[i]` 的**真实测量值**写点 = **`0x100068118 str d10, [x8, #0x20]`**（函数 `0x100067dfc`）。值 `d10 = max(slot.webView.scrollView.contentSize.height, Coordinator.size.height)`，即「WKWebView 文档内容高」与「视口高」取大者，带 `有限数 + ≤ 2 000 000.0` 双守卫、`|新值−旧值| ≤ 1.0` 去抖。写完立刻 `bl 0x100067150` 重建 geometry（与 `0x100061cb0` 的 W2 同一条下游链）。 | §1 |
| 2 | **U3（闭合，且更正补证 10）** | 第二门 `0x100082384 stp xzr, x21, [x20, #0x20]` 里的 `x21` **不是对象指针，是常量 `1`**：来自 **`0x1000822b0 mov w21, #0x1`**（同一基本块上游 ~50 条），中间无改写。补证 10 §3.5/U3 引用的 `0x100082240 ldp x23,x21,[x8]` 在**错误分支**里，该分支 `0x10008228c b 0x100082624` 直接跳走，**到不了** `0x100082384`。⇒ 第二个门与第一个门同形：`+0x28 = 1` 仍是 `fragment == nil` 哨兵。 | §2 |
| 3 | **U4（V3b）** | 见 §3。 | §3 |
| 4 | **U5（V3c）** | 本轮未做（时间用尽），仍列未证实。 | §5 |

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
| `0x10008ca654`→`0x1008ca654` | `0x1008ca5a8` | 否 |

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
| `0x1000822f8..0x100082314` | `ldr x8,[0x100b6dea0]`（gate1 槽）/ `add x26,x25,x8` / `swift_beginAccess(x26, x19+0xc8, 0, 0)` | 副门 1（`EbookScrollUpdateGate` 之一） |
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

### 2.4 第二个门是什么（部分证实 + 未证实 U3b）

已证实：`0x100082344 ldr x8,[0x100b6df08]; add x20,x25,x8` 得到的地址上，代码按 `EbookScrollUpdateGate` 的**同一布局**操作（`0x50` 字节 state：`+0x00..0x1f` / `+0x20..0x28` / `+0x30..+0x40` / `+0x48 lastTime`），且复位序列与 Coordinator 的 `0x100064388..0x1000643b0` 逐条同形 ⇒ **同一个 `EbookScrollUpdateGate` 结构体**（`+0x28` 就是 `EbookLocation.fragment._object`）。

未证实：**槽 `0x100b6df08` 属于哪个类的哪个字段名**（该门的宿主类型名）。原因与已排查的路线见 §5「未证实 · U3b」。
