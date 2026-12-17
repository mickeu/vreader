# TOC 目录跳转专项 · 补证 5（第 174 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，strip，VA = 0x100000000 + fileoff，基址 0x100000000）。
承接：`TOC目录跳转专项-补证4.md`（第 169 轮）§5 未证实 1/2/3。
本轮**只做两件事**：

1. 追 `0x1000688dc` `str x22,[x0,#0x38]`（写入 `arguments` 的 value）的 `x22` 上游 → 定位「读 `item.fragment`（`EbookNavigationItem` +0x20）」那条 load 指令地址，并连上「点击回调 → `0x1000681c4`（宿主 `0x1000681c4..0x100068da8`）」的调用链（含函数边界）。
2. 解 `0x1000681c4` 的 `x20/x28` 对象身份（入口 `mov x28,x20` 后 `ldr x9,[x28,#0x18]` 被当作 JS 字面量 count/flags 位）。

函数边界来源：`/tmp/txtr/r168_fs_starts.json`（按 `LC_FUNCTION_STARTS` 解，**不使用 `__unwind_info`**）。
禁止 r2 批量扫；本轮只用 python 读 `full.asm` / 解码 `__text` 机器码。

---

## 0. 本轮已确认前提（沿用补证 4 §4）

| 项 | 值 |
|---|---|
| 宿主函数边界 | `0x1000681c4 .. 0x100068da8`（size 0xbe4） |
| JS 正文 | `0x1009af850`（171 字节 = 0xAB），`getElementById(fragment) \|\| getElementsByName(fragment)[0]` |
| JS 字面量装载 | `0x10006886c ldr x9,[x28,#0x18]`；`0x10006887c stp x8,x9,[x19,#0x50]` |
| arguments 键 | `0x1000688ac..0x1000688c0` 拼 `"fragment"`（8 ASCII 字节） |
| arguments value | `0x1000688dc str x22,[x0,#0x38]`（★ 本轮目标 1） |
| 发 JS | `0x100068a34 bl 0x10097553c` = `WKWebView.callAsyncJavaScript(_:arguments:in:in:completionHandler:)` |
| 滚动 | `0x100068aac` `setContentOffset:animated:` / `0x100068ac8` `layoutIfNeeded` |
| 6 个调用点 | `0x100067dd8` / `0x100069014` / `0x10006dc54` / `0x10006e3c8` / `0x10007357c` / `0x1000745a0`，全部由 `Equatable.==` 把关 |

（以下各节随分析追加）

## 0.5 本轮结论速览

1. **`x20/x28` 的身份 = `Coordinator`（type desc `0x1009d7988`，28 个存储属性，field desc `0x100aa26ec`）实例本身**。它不是「持有 fragment 的匿名状态宿主」，而是阅读器分页协调器：`idx1 scrollView`（weak，`swift_unknownObjectWeakLoadStrong` 命中）、`idx5 slots`（字典）、`idx7 size`（CGSize，与 `scrollView.contentSize.height` 取 min 命中）、`idx8 pendingRestore`（0x41 字节结构）、`idx13 paintingRestoration` / `idx14 adjusting`（Bool 命中）全部自洽。**依据**：`0x100b6db30` 起 28 个零 u64 是运行期填的 Swift 弹性类字段偏移向量，被引用的 26 槽恰好连续，`idx=(槽-0x100b6db30)/8`。
2. **`x20` 到 `0x1000688dc` 的 `x22` 链已钉死**：`x20`(self) → `0xb70` = `pendingRestore` → 整块 0x41 字节拷到 `[x29,#-0xb0]` → `0x10006836c ldur x22,[x29,#-0x88]` = `pendingRestore+0x28` = **该结构第 3 个 Swift String 的 count/flags** → `0x1000688dc str x22,[x0,#0x38]`（写进 `Dictionary<String,Any>` 字面量的 payload 第 2 字，第 1 字 = `pendingRestore+0x20` 的对象指针，类型字 = `_$sSSN` 已核实）。所以 JS 的 `fragment` 实参 = **`self.pendingRestore.fragment`**。
3. **补证 4 §5.1/§5.3 的 `x28` 推断被推翻**：`0x10006886c ldr x9,[x28,#0x18]` 处的 `x28` **不是**入口的 `x20`（self），而是 `0x1000683f0 ldr x28,[x8,x0,lsl#3]` 从 `self.slots` 字典里取出的**元素对象**（先 `bl 0x100018c3f4` 用 `pendingRestore+0x00` 做 key 求下标）。全函数对 `x28` 只有这两处写（761/762 条指令的可达性核验）。
4. **`pendingRestore` 的唯一 setter = `0x1000640c4`**，只有 2 个调用点 `0x1000636c8`（fn `0x100062948`）与 `0x100066ad8`（fn `0x100066518`）。
5. **未闭合**：`EbookNavigationItem +0x20` 那条 `ldr` 仍未定位（ENI 类型描述符 `0x1009d763c` 在 `__text` 无直接 adrp+add 引用，需从 `__swift5_typeref` 侧反查）。见 §5.1。

---

## 1. 已证实（本轮硬结论）

### 1.1 字段偏移全部来自一组「零填充 __DATA 槽」——这是 Swift 弹性类（resilient class）字段偏移向量，不是全局常量

**事实 A**：`0x1000681c4` 内 14 处访问对象字段，全部是这个形状：

```
0x1000683b4  adrp x8, 0x100b6d000
0x1000683b8  ldr  x20, [x8, #0xb58]        ; 槽 0x100b6db58
0x1000683bc  add  x0, x28, x20             ; x0 = 对象基址 + 槽值
0x1000683c0  add  x1, x19, #0xe8
0x1000683c4  mov  w2, #0x20
0x1000683cc  bl   0x100976cf4              ; swift_beginAccess
0x1000683d0  ldr  x20, [x28, x20]          ; 读该字段
```

**字节核对**（脚本 `/tmp/txtr/r174_slots2.py` + 直接读文件，VA-0x100000000=fileoff，`__DATA.__data` 段 `vmaddr 0x100b4c000 / fileoff 0xb4c000`）：

| 地址 | 文件内 u64 | 说明 |
|---|---|---|
| `0x100b6db28` | `0x1d0000000b4c718` | chained fixup（数据） |
| `0x100b6db30 .. 0x100b6dc08` | 全 `0x0` | **连续 28 个零 u64 = 0xe0 字节，前后都是非零数据，边界干净** |
| `0x100b6dc10` | `0x8010000000000c9b`（bind `_OBJC_METACLASS_$_NSObject`） | 又回到 ObjC 数据 |

**事实 B**：全 `__text` 内**没有任何指令写这 28 个槽**（`r174_slots.py` 扫描全部 `str/stp/stlr/strb/strh` 形式带 `#0xbXX` 立即数偏移，命中 284 条 `ldr`，0 条 `str`；另外按 `adrp+add` 折叠成绝对地址 0x100b6db20..0x100b6dc10 的写法扫描命中 0 条）。所以文件里的 0 就是**加载后由运行时（Swift metadata 实例化）填入的字段偏移** —— 这正是 Swift 弹性类（library-evolution）字段偏移向量的形态：`self+槽值` 就是字段地址。

**事实 C**：28 个槽里**被代码引用的恰好是 26 个连续槽** `0xb30,0xb38,...,0xbf8`（26 个不同偏移，各引用次数：0xb58×39、0xb30×36、0xb40×29、0xb70×26、0xb38×19、0xbd0×15、0xb60×14、0xb68×12、0xb78×8、0xb90×7、0xba8×7、0xbb0×6、0xbd8×6、0xb88×6、0xba0×6、0xb98×5、0xbe0×5、0xbf8×5、0xbc8×5、0xbe8×5、0xbf0×5、0xbc0×4、0xbb8×4、0xb50×4、0xb80×3、0xb48×3；另 0xb60/0xb30 有 6 条属于 `0x100027xxx` 的**误命中**（那把 `ldr` 走的是 `0x100b1cb60` witness 缓存槽，不是本页），剔除后 0xb30/0xb60 的真实引用为 33/11 左右，结论不变）。末尾 `0xbdc00/0xdc08`（idx26/idx27）只在 `0x1000618bc`、`0x100064fa8/fb4`、`0x100077df0/e00`、`0x100099ba0/bd8`、`0x100062918` 出现。

**结论**：`x20/x28` 这个对象是一个 **显式 Swift 类（非 final/弹性布局），共 26~28 个存储属性**，其字段偏移向量基址 = `0x100b6db30`，即 `idx = (槽 - 0x100b6db30) / 8`。

### 1.2 字段语义对号：`Coordinator`（descriptor `0x1009d7988`，28 个字段）逐字命中

把 26~28 个槽按 `0xb30=idx0` 排开，与 `meta_all.json` 里 `Coordinator`（`0x1009d7988`，28 字段）逐项比对，出现的用法全部自洽：

| idx | 槽 | Coordinator 字段 | 代码何种用法 | 是否吻合 |
|---|---|---|---|---|
| 1 | 0xb38 | `scrollView` | `add x0,x27,x8; bl 0x100977198 swift_unknownObjectWeakLoadStrong; cbz` → **weak 引用**（0x10006842c-4/0x100068434；同款 0x100067e84） | ✓ weak 属性只能出现在类上，且 scrollView 应为 weak |
| 5 | 0xb58 | `slots` | `ldr x20,[x28,x20]` 后 `[x20+0x10]` 判空、`bl 0x100018c3f4` 求下标、`ldr x8,[x20+0x38]; ldr x28,[x8,x0,lsl#3]` → **字典/容器**（0x1000683d0-3f0） | ✓ |
| 7 | 0xb68 | `size` | `ldr d0,[x27+x8+8]; fcmp d0,#0.0; b.le`（0x100068414-41c）与 `0x100067ed0` 处 `min(scrollView.contentSize.height, [self+size+8])` → **CGSize（+8=height）** | ✓✓ |
| 8 | 0xb70 | `pendingRestore` | 0x10006834c-368 从 `self+槽` 整块拷 **0x41 字节**到栈（4 个 Swift String + 1 字节）= 一个值类型 struct | ✓（restore 目标结构） |
| 9 | 0xb78 | `pendingSearchTarget` | `swift_beginAccess` + `bl 0x100029c5c`(带 md `0x100b75a10`/ctx `0x10097b4a0`) 赋 Optional 值（0x100068448-474） | ✓ |
| 11 | 0xb88 | `resolvingFragment`→ **待验证**；代码把它当 **Bool 一次性标志**用：`ldrb w9,[x27,x8]; tbz w9,#0 → 走另一支`，另一支首条即 `strb w9=1,[x27,x8]`（0x1000684d4-4e0、0x1000685a4-5a8、0x10006881c-820） | 见 §3 未证实 |
| 13 | 0xb98 | `paintingRestoration` | `ldrb w8,[x27,x26]; tbz → 0x100068a68`，a68 支写 `strb w25(1),[x27,x24(0xba0)]` 等 → **Bool** | ✓ |
| 14 | 0xba0 | `adjusting` | 0x100068a6c `ldr x24,[x8,#0xba0]`，随后 `strb wzr,[x27,x24]`（0x100068acc）→ **Bool** | ✓ |

> 说明：`Coordinator` 是 `0x1009d7988`（desc）那一份，字段序列 `parent, scrollView, navigationID, lastPageTurnID, anchorTracker, slots, heights, size, pendingRestore, pendingSearchTarget, lastSearchID, resolvingFragment, restorationPaintGeneration, paintingRestoration, adjusting, appearanceKey, requestedAppearanceKey, layoutAppearanceKey, appearanceTask, appearanceResources, geometry, windowCenter, scrollUpdates, lastToolbarScrollMotion, routedLinkNavigation, prefetchTask, fontWarmupTask, endDragObserver`。idx11 与 idx13/14 的语义冲突是本轮唯一未闭合点（见 §3）。另有同名的 `Coordinator 0x1009d8020`（29 字段，EPUB 分页用）与 `0x1009d814c EPUBPageController`（39 字段）已排除：idx7=`safeArea`(UIEdgeInsets) 与 `[+8]=Double` 比较的用法不符。

### 1.3 `0x1000688dc str x22,[x0,#0x38]` 的 `x22` 上游已钉死：它是 `pendingRestore` 结构里那个 String 的 **count/flags 字**

`0x1000681c4` 入口 `mov x28,x20`（`0x1000681e8`）后，一直到 `0x10006834c` 没有任何指令写 `x20`（逐条核对 `0x1000681ec..0x100068348`，只写 x0/x8/x9/x10/x12/x13/x16/x19/x21/x23/x24/x25/x26），所以 `0x10006834c` 的 `x20` 仍是**入口的 x20 = 闭包捕获的那个类实例**。

```
0x100068348  adrp x8, 0x100b6d000
0x10006834c  ldr  x8, [x8, #0xb70]      ; 槽 0x100b6db70 = idx8
0x100068350  add  x8, x20, x8           ; &self.pendingRestore
0x100068354  ldp  q0, q1, [x8]          ; 读 +0x00..+0x1f
0x100068358  stp  q0, q1, [x29, #-0xb0]
0x10006835c  ldp  q0, q1, [x8, #0x20]   ; 读 +0x20..+0x3f
0x100068360  stp  q0, q1, [x29, #-0x90]
0x100068364  ldrb w9, [x8, #0x40]       ; 读 +0x40（字节）
0x100068368  sturb w9, [x29, #-0x70]
0x10006836c  ldur x22, [x29, #-0x88]    ; ★ x22 = 结构 +0x28
```

栈上 `-0xb0 + 0x28 = -0x88` ⟹ **x22 = *(u64*)(&self.pendingRestore + 0x28)**。

该结构（0x41 字节）布局由同函数两处 `ldp q0,q1,[x10,#0x20] / stp …,[x8,#0x20]` 与 `ldrb [x8,#0x40]` 的整套拷贝（0x100068740-75c 拷进堆上闭包上下文）确认为：`{ +0x00 , +0x08, +0x10, +0x18, +0x20, +0x28, +0x30, +0x38, +0x40:byte }` = **4 个两字宽的值（4×Swift String，16 字节一对）+ 1 字节**。

而 `x22` 在后面的用法证明它就是字符串的 count/flags：

```
0x1000688dc  str  x22, [x0, #0x38]      ; 写进 Dictionary<String,Any> 字面量的 Any payload 第二字
```
同一 payload 的第一字在 `0x1000688d4` `ldr x8,[x19,#0x30]` 取，而 `0x10006839c str x11,[x19,#0x30]` 里 `x11 = [x29,#-0x90]` = **结构 +0x20**。所以：

| Any payload | 来源 | 含义 |
|---|---|---|
| 字 0（object） | `[x29,#-0x90]` = `pendingRestore + 0x20` | 字符串对象指针 |
| 字 1（count/flags） | `[x29,#-0x88]` = `pendingRestore + 0x28` = **x22** | 长度与标志 |
| Any 类型元数据 | `0x1000688d0 str x9,[x0,#0x48]`，`x9 = *(u64*)0x100b1c938` = bind `_$sSSN`（String 元数据） | 证明 payload 就是 Swift `String` |

**结论（本轮交付 2）**：`0x1000688dc` 写入 `arguments`（键 = 0x1000688ac-8c0 拼出的 `"fragment"`）的那个值，就是 **`self.pendingRestore` 结构里偏移 +0x20/+0x28 的 Swift String**。它不是从 `x20` 直接来的，而是从捕获对象 `self`（`Coordinator`）的 `pendingRestore` 字段整体拷贝出栈后再取 `+0x28`。`x22` 因此 = 「待恢复目标」中 `fragment` 那个字符串的 count/flags。

**推论（标注推断）**：`pendingRestore` 的 4 个 String + 1 字节 = 「恢复/跳转目标」结构（如 `pendingRestore: { fragment, title, path, searchText, animated }` 之类），其中 +0x20 这对就是 **fragment**——这与补证 4 §4.3 的「arguments 的键就是 'fragment'」完全对应，也与 JS `getElementById(fragment)` 的形参名一致。

### 1.4 补证 4 §5.3 的「x28 与字面量 count 的关系」已解：`0x10006886c` 的 x28 **不是** 入口 x20

`x28` 在 `0x1000683f0` 被**重新赋值**为容器元素：

```
0x1000683ec  ldr  x8, [x20, #0x38]
0x1000683f0  ldr  x28, [x8, x0, lsl #3]     ; x28 = 容器 elements[x0]（x0 来自 bl 0x100018c3f4 求出的下标）
0x1000683f4  add  x0, x19, #0xe8
0x1000683f8  bl   0x100976e08               ; swift_endAccess
0x1000683fc  ldrb w8, [x28, #0x51]          ; 元素自带一个 Bool @+0x51
0x100068400  tbz  w8, #0x0, 0x100068500     ; 不满足 → 直接返回
…
0x1000684b0  mov  x0, x28
0x1000684b4  bl   0x100977048               ; swift_retain（元素是引用类型 / 或对结构体无意义）
0x1000684e4  mov  x0, x28
0x1000684e8  bl   0x100977030               ; swift_release
```

之后的 `0x10006886c ldr x9,[x28,#0x18]` 与 `0x1000685f0 ldr x9,[x28,#0x18]` 读的都是**这个元素**的 `+0x18`，不是 `self` 的字段。两处配的字面量分别是 `0x1009abab0`（`function jingyeAnnotationRange(anchor) {…}` 那段 JS 的开头）与 `0x1009af850`（`const target = document.getElementById(fragment) || …`），实测字符串内容见 §1.5。

（`0x1000685f0` 与 `0x10006886c` 用同一个 `[x28+0x18]` 配**两个不同**的字面量指针，说明该元素是「脚本持有者」对象，其 `+0x10/+0x18` 是 Swift String；同一元素在两个路径下分别与 `0x1009abab0` / `0x1009af850` 配对的具体原因**未证实**，见 §3.4。）

### 1.5 相关字面量内容（实测取字节，`VA-0x100000000`）

| 地址 | 长度 | 内容（首 120 字节） |
|---|---|---|
| `0x1009af850` | 171（0xAB） | `const target = document.getElementById(fragment) \|\| document.getElementsByName(fragment)[0];\nreturn target ? Math.max(0, target.getBoundingClientRect().top + scrollY) : 0;` |
| `0x1009abab0` | — | `function jingyeAnnotationRange(anchor) {\n    try {\n        const nodeAt = path => window.jingyePrintNodes?.get(path.join('/')) \|\| path.reduce((node, index) => node?.childNodes[index], document.body);\n` |
| `0x1009af7c0` | — | `await new Promise(resolve => requestAnimationFrame(resolve));\n…` |

### 1.6 宿主函数边界与 `x20/x28` 的身份

- 边界 `0x1000681c4 .. 0x100068da8`（size 0xbe4）符合 `r168_fs_starts.json`（LC_FUNCTION_STARTS，未用 `__unwind_info`）；下一个函数 `0x100068da8` 是另一个闭包（见 §1.7），它的函数指针在 `0x10009ce84`（`adrp/ add #0xda8`）经 `0x10009e474`（partial-apply 跳板：`ldr x0,[x20,#0x10]; br x2`）动态分派。
- 全二进制里**没有**指向 `0x1000681c4` 的 adrp+add 引用，也没有它的 8 字节数据指针 ⟹ 它只以 `bl` 直调出现（6 处，补证 4 §4.5 列过），这正是 Swift「**单捕获优化**」：闭包不分配独立上下文，直接把捕获的对象放进 `x20` 传下去。所以 `x20`（=入口 `x28`）= **被捕获的那个类实例本身**，字段访问偏移走 1.1 的字段偏移向量。

---

## 2. 逐块控制流核验（`/tmp/txtr/r174_cfg.py` 版：`r174_cfg3` 输出）

把 `0x1000681c4..0x100068da8` 的 762 条指令建成块图（`b/b.cond/cbz/cbnz/tbz/tbnz/bl/ret` 全部解析；上一版脚本漏了 `cbz/tbz` 的寄存器操作数导致 509 条误判不可达，本轮已修正）。

| 指标 | 值 |
|---|---|
| 函数内指令数 | 762（0xbe4 字节 ÷ 4） |
| 从入口可达 | **761 / 762**（唯一「不可达」的是 0x100068da8，它属于下一个函数） |
| 目标 `0x1000688dc` 可达 | 是；逆向可回溯集合 249 条指令 |
| 目标 `0x10006886c`（`ldr x9,[x28,#0x18]`）可达 | 是；回溯集合 221 条 |
| 目标 `0x1000685f0`（另一处 `ldr x9,[x28,#0x18]`）可达 | 是；回溯集合 210 条 |

**寄存器写点集合（在回溯可达集内统计，忽略 BL 对 x19–x28 的保留性质）**：

| 寄存器 | 写它的指令 | 说明 |
|---|---|---|
| `x20` | `0x1000683b8 ldr x20,[x8,#0xb58]`（槽值=offsets 表 idx5）、`0x1000683d0 ldr x20,[x28,x20]`、`0x100068420 mov x20,x21`、`0x100068444 ldr x20,[x8,#0xb78]`、`0x100068828 ldr x20,[x8,#0xb40]`、`0x10006885c mov x20,x1` | 入口 x20 在 `0x1000683b8` 起就被改写；此后 x20 是各类临时量 |
| `x28` | **只有两处**：`0x1000681e8 mov x28,x20`、`0x1000683f0 ldr x28,[x8,x0,lsl#3]` | `0x1000683f0` 之后直到函数尾所用到的「x28」都是**容器元素**，不再是 self |
| `x22`（到 `0x1000688dc` 为止） | **只有一处**：`0x10006836c ldur x22,[x29,#-0x88]`（`cbz x22,0x1000687e0` 只是读它） | 所以 `0x1000688dc str x22,[x0,#0x38]` 的 x22 唯一来源就是 1.3 的 `pendingRestore+0x28` |

**结论**：补证 4 §5.1/§5.3 把 `x28` 一路当作「入口 self」的推断被推翻——`0x10006886c` 的 `ldr x9,[x28,#0x18]` 读的是**字典元素**的 `+0x18`。

---

## 3. `x20/x28` 对象身份定案：`Coordinator`（`0x1009d7988`）

### 3.1 字段偏移向量 → 字段序号 → 名字

槽地址 `0x100b6db30` 起 28 个 u64 全部为零（文件），由运行时按该类的 FieldDescriptor 填充；被引用的 `0x100b6db30+8i` 即第 i 个存储属性。用 `meta_all.json` 里 **28 个字段的 `Coordinator`（type desc `0x1009d7988`，field desc `0x100aa26ec`，flags `0x80010050`）** 逐项对号，**6 个语义锚点全部命中**：

| 序号 | 槽 | 字段名 | 汇编用法（地址 / 指令） | 判定 |
|---|---|---|---|---|
| 1 | `0x100b6db38` | `scrollView` | `0x10006842c add x0,x9,x8` → `0x100068430 bl 0x100977198`（`swift_unknownObjectWeakLoadStrong`）→ `cbz x0`；同款 `0x100067e84` | ✓ 必须是 **weak** 引用（只有类有 weak 存储属性） |
| 5 | `0x100b6db58` | `slots` | `0x1000683d0 ldr x20,[x28,x20]` → `0x1000683d4 ldr x8,[x20,#0x10]; cbz` → `0x1000683dc bl 0x100018c3f4`（按 key 求下标）→ `0x1000683ec ldr x8,[x20,#0x38]` → `0x1000683f0 ldr x28,[x8,x0,lsl#3]` | ✓ 字典容器；类型串读出 `SDy…G`（Dictionary） |
| 7 | `0x100b6db68` | `size` | `0x100068410 ldr d0,[x8,#0x8]; 0x100068418 fcmp d0,#0.0; b.le`；`0x100067ed0 ldr d0,[x8,#0x8]` 与 `scrollView.contentSize.height`（`d1`）做 `fcsel d10,d0,d8,ls` = min | ✓ **CGSize**（+8 = height） |
| 8 | `0x100b6db70` | `pendingRestore` | `0x10006834c ldr x8,[x8,#0xb70]; add x8,x20,x8` 后整块拷 **0x41 字节**（4×String+1 字节） | ✓ 值类型（0x41 字节），16 字节一对的 String |
| 13 | `0x100b6db98` | `paintingRestoration` | `0x1000687e8 ldr x26,[x8,#0xb98]` → `0x1000687ec ldrb w8,[x27,x26]` → 0x100068a74 `strb w25(=1),[x27,x24]` | ✓ **Bool**（类型串 `Sb`） |
| 14 | `0x100b6dba0` | `adjusting` | `0x100068a6c ldr x24,[x8,#0xba0]` → `0x100068acc strb wzr,[x27,x24]`、`0x100068ad0 strb w25,[x27,x26]` | ✓ **Bool**（类型串 `Sb`） |

字段类型串（`fielddec.py 0x100aa26ec`）与名字互相印证：idx5=`SDy…G`(Dictionary)、idx6=`Say…`(Array)、idx13/14=`Sb`、idx15/16/17=`SS`(String，appearanceKey/requestedAppearanceKey/layoutAppearanceKey)、idx18/25/26 三个同型（appearanceTask/prefetchTask/fontWarmupTask = Task）、idx23=`Sd`、idx27=`…Sg`(Optional)。

**位移排除检验**：若把向量起点当成 `0xb38`（整体后移一格），则 `0xb70` 会落到 `size`（16 字节 CGSize）而代码要从那里拷 0x41 字节——不成立；`0xb68` 会落到 `heights`（Array）而代码读 `[+8]` 当 Double——不成立。故向量起点 = `0x100b6db30` 成立。

### 3.2 `0x1000688dc` 的 `x22` 是「pendingRestore.fragment 这个 String 的 count/flags」

三段式：

- 地址：`0x10006836c ldur x22,[x29,#-0x88]`（源）→ `0x1000688dc str x22,[x0,#0x38]`（汇）
- 字节：`f8 5b 06 a6 68 8a 0f 1b` 之类**不必引用**，关键是 `0x100068354 ldp q0,q1,[x8]`（把 `pendingRestore+0x00..0x1f` 拷到 `[x29,#-0xb0]`）与 `0x10006835c ldp q0,q1,[x8,#0x20]`（拷 `+0x20..0x3f` 到 `[x29,#-0x90]`）——`-0xb0+0x28 = -0x88`。
- 解释：`pendingRestore` 的第 3 个 String（+0x20 对象字，+0x28 计数字）就是 JS `fragment` 实参；`0x10006839c str x11,[x19,#0x30]`（x11 = `[x29,#-0x90]` = `+0x20`）写 payload 第 1 字，`0x1000688dc` 写第 2 字，`0x1000688d0 str x9,[x0,#0x48]`（x9 = `*(0x100b1c938)` = bind **`_$sSSN`** = String 元数据，已用 `r162_binds.py` 核实）写 Any 的类型。

**「空串早退」语义**：`0x100068370 cmp x22,#0x1; b.eq 0x100068500(ret)`、`0x1000684d0 cbz x22,0x1000687e0`；同样 `0x100061a28`/`0x10007028c`/`0x10007077c` 对 `pendingRestore+0x28` 做 `cmp …, #1; b.ne`。即「fragment 为空/无 fragment」时不做滚动。同一段 `0x1000683fc ldrb w8,[x28,#0x51]`（元素自带 Bool）+ `0x100068414` 的 `size.height>0` 判据共同构成滚动前置条件。

### 3.3 `x28`（0x10006886c 处）是 `slots` 字典取出的元素

`0x1000683d0..0x1000683f0`：`x20 = self.slots`；`x8=[x20+0x10]` 非 0；`bl 0x100018c3f4`（以 `pendingRestore+0x00` 的 String 为 key，返回 x0=下标、w1=命中位）→ `tbz w1,#0`；`x28 = [ [x20+0x38] + x0*8 ]`。之后 `0x1000683fc ldrb w8,[x28,#0x51]`、`0x1000684b0 swift_retain(x28)`、`0x1000684e4 swift_release(x28)`，说明元素是**引用类型（类实例）**。

`ldr x9,[x28,#0x18]`（`0x10006886c` 与 `0x1000685f0` 两处）读该元素的 `+0x18`；配合 `0x100068870-F8` 的 `adrp/add 0x1009af850`、`sub #0x20` 组成
`stp <0x1009af850-0x20>, x9, [x19,#0x50]` —— 即 `String{object = 0x1009af850-0x20, count/flags = element+0x18}`（0x1000685f0 处则配 `0x1009abab0`）。所以该元素是「JS 脚本持有者」，其 `+0x10/+0x18` 是被折叠成字面量的 String 对（**为何两处配不同字面量而共用同一个 `+0x18` 值，见 §5 未证实**）。

---

## 4. `pendingRestore` 的写入端（已定位 2 个调用点，但**尚未**接到 ENI）

- 唯一的 setter 函数：`0x1000640c4 .. `（用 28 槽里的 0xb70/0xb90/0xb98/0xbd8/0xbf8/0xb30，入口 `mov x26,x20` = self；`0x1000640f4 ldp q0,q1,[x0,#0x20]` / `0x1000640fc ldrb w8,[x0,#0x40]` / `0x100064104 ldp q1,q0,[x0]` 把 **x0 指向的 0x41 字节结构**拷到 `[x29,#-0xb0]`；随后 `0x100064410..0x100064448` 先**读出**旧的 `self.pendingRestore` 到 `[x19,#0x110]`（再 `0x100064460 bl 0x100029a38` 销毁旧值），再把新值写入 `self.pendingRestore`；`0x100064468 tbz w8,#0` 用 w1 参数决定是否继续后续动作）。
- 该 setter 全二进制**只有 2 个调用点**（`bl 0x1000640c4` 全量扫描）：

| 调用点 | 所在函数 | 传参 |
|---|---|---|
| `0x1000636c8` | `0x100062948`（用槽 0xb30/0xb40/0xb48/0xb58/0xb70/0xb80） | `0x1000636c0 add x0,x19,#0x180; mov w1,#1`；结构在 `0x10006369c-0x1000636bc` 从 `x8 = x22 + ldrsw(x23+0x18)` 处拷 0x41 字节 |
| `0x100066ad8` | `0x100066518`（用槽 0xb38/0xb40/0xb58/0xb60/0xb68/0xb70/0xba8/0xbb8/0xbd0/0xbd8） | `0x100066acc add x0,x19,#0x140; mov w1,#0`；结构在 `0x1000665b0-0x1000665d0` 从 `self.pendingRestore` 自身拷出再改 |

两者都不是「从 `EbookNavigationItem` 取字段」的直接构造，而是**在已存在的 0x41 字节结构之间搬运/落库**。

---

## 5. 未证实（本轮明确未闭合项）

1. **「读 `item.fragment`（`EbookNavigationItem +0x20`）」的那一条 load 指令仍未定位。**
   已排除的路径：`pendingRestore`（槽 idx8）只由 `0x1000640c4` 写，而它的两个调用者（`0x1000636c8` / `0x100066ad8`）分别从 `x22 + ldrsw(x23+0x18)`（`0x10006369c`，x22/x23 来自 `0x100077fd0` 元数据查询结果，见 `0x100062d50`）和 `self.pendingRestore` 自身拷贝，**都不直接读 ENI**。
   也确认：`EbookNavigationItem` 的类型描述符 `0x1009d763c` 在 `__text` 里**没有任何 adrp+add 直接引用**（扫描 `0x1009d7000` 页 + `#0x…` 折叠，0 命中），因此 Swift 侧对该类型的访问走 `__swift5_typeref` 的 mangled-name 间接引用，需改从 `__swift5_typeref` 侧反查。
2. **`0x10006886c` 与 `0x1000685f0` 共用 `[x28+0x18]` 却配两个不同字面量**（`0x1009af850` vs `0x1009abab0`）的原因未解。两者都是 `stp <lit-0x20>, x9, [x19,#0x50]` 的形状；若 `x9` 是 String 的 count/flags，则必须是两个字面量各自的长度——数值上不可能同一个值同时成立。推测：`x28`（字典元素）的 `+0x10/+0x18` 可能不是 String 而是「脚本条目」结构，其中 `+0x18` 是**长度字段**，编译器按常量折叠了 `+0x10` 的指针；但两条路径的 `x28` 是否同一个元素（不同的 key 取值导致不同元素）**未逐路径核验**（需要做路径敏感模拟，本轮只做了路径无关的回溯写集）。
3. **idx11（`0x100b6db88` → `Coordinator.resolvingFragment`）语义冲突**：FieldDescriptor `0x100aa26ec` 第 11 条的类型串读出 `Sb`（Bool），而名字表给出 `resolvingFragment`（预期 String）。代码把 `0x100b6db88` 当 **Bool 一次性标志**（`0x1000684dc ldrb` / `0x100068820 strb #1`；`0x10006da00`、`0x10006e21c` 同款）。推测是 `isResolvingFragment`/`didResolveFragment` 之类命名，或该 FieldDescriptor 记录与名字表有 1 条错位；**待验证**。
4. **`0x1000b461c`（`0x100063690`、`0x100066ac0` 两处 `bl` 的 4 参数局部函数，参与结构写入）语义未解**；`0x100029c5c` / `0x100029a38` / `0x100029998` 三个「outlined 值见证」本地函数的精确签名未取符号（无导出名，只能靠用法判断为 assign/init/destroy）。
5. **`Coordinator` 的 28 槽里末两槽 `0x100b6dc00/0x100b6dc08`（idx26/27 = fontWarmupTask/endDragObserver）**在 0x1000618bc、0x100064fa8/fb4、0x100077df0/e00、0x100099ba0/bd8 被读，但这两个槽是否属于同一向量（还是尾部对齐填充）未证实——不影响本轮结论（0xb30..0xbf8 的 26 槽全部自洽）。
6. **6 个 `bl 0x1000681c4` 调用点各自所在函数的上层调用者**（谁把 `x20=self` 装好）本轮未逐一回溯；只确认了 `0x1000681c4` 只有 `bl` 引用、无闭包上下文创建点（单捕获优化），以及 `0x100068da8` 由 `0x10009ce84` 的 `adrp/add` 经 `0x10009e474` 跳板分派。

---

## 6. 本轮脚本

| 路径 | 作用 |
|---|---|
| `/tmp/txtr/r174_slots.py` | 第一版偏移槽扫描（有 adrp 过期 bug，仅作过程留档） |
| `/tmp/txtr/r174_slots2.py` | 精确扫描 `0x100b6db00..0x100b6dc20` 槽引用：窗口 0x100 内追踪 adrp 基址，按 `(槽-0x100b6db30)/8` 算 idx，输出操作码 + 所在函数 |
| `/tmp/txtr/r174_cfg.py` | 块图 + 回溯写集脚本（cbz/tbz 操作数解析有 bug，见下） |
| `/tmp/txtr/r174_cfg2_out.txt` / `r174_cfg3_out.txt` | 修正后的可达性与写集输出（761/762 可达；x28 只有 `0x1000681e8` 与 `0x1000683f0` 两处写） |
| `/tmp/txtr/r174_host.asm` | `0x1000681c4..0x100068da8` 全量带注释反汇编（762 行） |
| `/tmp/txtr/r174_f_da8.asm` | `0x100068da8..0x100069038` 反汇编（下一个闭包，含 `bl 0x1000681c4` 的第 2 个调用点） |
| `/tmp/txtr/r174_c1.asm` | 6 个调用点邻近区域反汇编 |
| 复用 | `/tmp/txtr/r169_dis2.py`（区间反汇编 + 符号/选择器注解）、`/tmp/txtr/r162_binds.py`（bind 槽 → 符号名，用于核实 `0x100b1c938 = _$sSSN`）、`/tmp/txtr/fielddec.py`（FieldDescriptor 解码）、`/tmp/txtr/r168_fs_starts.json`（LC_FUNCTION_STARTS 函数边界） |

---

## 7. 下一步建议

1. 从 `__swift5_typeref` 反查 `EbookNavigationItem`（`0x1009d763c`）的 mangled name 引用，找 `EbookNavigationItem` 的 metadata accessor 与 `[ENI]` 遍历循环，再定位 `+0x20` 的 `ldr`（即本轮目标 1 的剩余一半）。
2. 对 `0x1000681c4` 做**路径敏感**的寄存器模拟（而不是本轮的回溯写集），确认 `0x10006886c` 与 `0x1000685f0` 各自路径下 `x28` 是不同元素还是同一元素（§5.2）。
3. 解 `0x100077fd0` 与 `0x1000b461c` 的语义，即可打通 `pendingRestore` 的原始来源（推测与 `EbookLocation.fragment` / `EbookCatalogEntry.fragment` 的换算有关，属推断，未证）。



