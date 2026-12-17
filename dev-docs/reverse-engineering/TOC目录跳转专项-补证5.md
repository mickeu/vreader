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


