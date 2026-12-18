# PDF 与 Markdown 补证 27（第 277 轮）

> 轮次：277。承接 `PDF与Markdown-补证26.md`（第 266 轮）§3「未证实 / 待验证」。
> 本轮主攻两件（26 轮 §3 里最关键的两条）：
> - **A**：26 轮 §3.3 —— `0x1000c8334` 起的子任务体：闭包描述符 `0x10097d370` / `0x10097d378` 指向谁、真正落盘的那一层在哪。
> - **B**：26 轮 §3.4 —— `0x10002fe8c` 非 PDF 分支的表达式（`0x10003013c ldr x20,[x19,#0x10]` 取的是什么）。
> 附带闭合：26 轮 §3.1（`0x100026200` 语义，本轮在 A 的主链上再次遇到，顺手读掉）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`（`addr<TAB>mnemonic<TAB>operands`，**漏所有 `ret`**）、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信，30460 条）、`/tmp/txtr/stubmap.json`。
> 本轮脚本/落盘：`/tmp/txtr/r277_*`（清单见 §4.1）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；推断标注；矛盾写进 §2；未证实单列 §3。

## 0. 结论速览

1. **`0x10097d370` / `0x10097d378` 是两条 AsyncFunctionPointer 记录，都解析到 `0x1000f6018`**（§1.1）。记录布局 = 8 字节：`int32 rel32`（相对记录自身地址）+ `uint32 ExpectedContextSize`。字节原文：
   - `0x10097d370: a8 8c 77 ff 20 00 00 00` → `0x10097d370 + (-8942424) = 0x1000f6018`，ctx = 0x20；
   - `0x10097d378: a0 8c 77 ff 20 00 00 00` → 同上（同一入口），ctx = 0x20。
   两条记录之所以是两条，是因为 `0x1000c8334` 里有**两个 `swift_task_create` 调用点**（0x1000c8550 用 `0x10097d378`，0x1000c85ac 用 `0x10097d370`），区别只在传进去的**闭包上下文 box 的元数据不同**（`0x100b220798` vs `0x100b220770`），函数入口是同一个（§1.2）。
2. **子任务体是一条 3 级「异步闭包转发梯」+ 1 个真身**（§1.3）：`swift_task_create` → **`0x1000f6018`** → **`0x1000ed128`** → **`0x1000b67ec`** → **`0x10005b664`**（真身，async 函数，先在 `swift_task_switch` 里**跳 MainActor**）→ 恢复点 **`0x10005b71c`**（**`Clock.sleep(for: .5s, tolerance: nil)`**）→ **`0x10005b83c`**（`Task.isCancelled` 判定）→ **`0x100049a6c`**（真正干活的同步函数）。
   ⇒ **`apply_location`（0x100035ed4）末尾那个 `Task` 是「0.5 秒防抖 + 取消即丢弃」的落盘任务**。26 轮 §3.3「真正落盘的那一层未读」由此闭合到「调 `0x100049a6c`」这一层（`0x100049a6c` 本体内还有一层未展开，见 §3）。
3. **`0x100049a6c`（9 个调用点的公共函数）= 读书的「收尾/完成」处理器**（§1.5）：先读 `_source`(槽 0x48，含 `Foundation.URL`) 与 `_publication`(槽 0x3c)，任一为 nil 直接返回；非 nil 时用 `_state` + URL 调 `0x100017b38`；失败写 `_errorMessage`(槽 0x58)，成功则读 `onProgressChange` 闭包(槽 0x18) 并在 `State<Bool>`(槽 0x9c) 为 false 时先调 `0x100030164(self, 1.0)` 再把闭包以 `(0, true)` 调出去。
4. **`0x10002fe8c` 非 PDF 分支闭合 = `self._publication.wrappedValue?.sections.count ?? 0`**（§1.4）。证据链完整：`0x10002ffb8` 取 FieldOffsets[11] = `_publication` → `State.wrappedValue` getter → `0x100030064 ldr x19,[sp,#0x20]`（EbookPublication 的偏移 0x20 = 字段 #2 `sections`，Array）→ `0x10003013c ldr x20,[x19,#0x10]`（Swift 原生数组缓冲的 **count** 槽）→ 返回。⇒ 非 PDF 的「总页数」其实是**章节数**，与 `EbookLocation.section` 是「章节下标」自洽。
5. **`0x100026200` 定名**（§1.6，闭合 26 §3.1）：`swift_getWitnessTable` 的**懒加载缓存 wrapper**（`x0` = 静态缓存槽地址，`x1` = 元数据访问函数，`x2` = conformance 描述符；命中缓存直接返回，否则 `accessor(0xff)` + `swift_getWitnessTable` + `stlr` 写回）。
6. 更正 2 条（§2）：（a）26 轮 §1.1.7 把「`0x10097d370`/`0x10097d378`」描述成「闭包描述符」——它们其实是 **AsyncFunctionPointer 记录**，且不是「另一条路径」而是**同一个入口的两个不同上下文 box 变体**；（b）26 轮 §1.3 把 `0x10002fe8c` 的非 PDF 分支说成「由 `_publication` 推出的 Int」——现在可以定死是 `sections.count`，且 nil 时返回 0。
7. 未证实 5 条（§3），26 轮 §3 剩余项对账表见 §3 末。

---

## 1. 闭合项

### 1.1 AsyncFunctionPointer 记录（本轮用到的 6 条）

记录格式（8 B，`r268_afp.py` 口径，本轮 6 条记录全部自洽）：

```
+0x00  int32   rel32   ; 目标 = 记录自身地址 + rel32
+0x04  uint32  ctxSize ; 该异步函数期望的 async context 大小（本文件里的用法见下）
```

| 记录地址 | 字节原文 | rel32 | 目标 | ctxSize | 目标函数（`r176_fstarts.json` 边界） |
|---|---|---|---|---|---|
| `0x10097d370` | `a8 8c 77 ff 20 00 00 00` | -8942424 | `0x1000f6018` | 0x20 | `0x1000f6018..0x1000f6088`（0x70） |
| `0x10097d378` | `a0 8c 77 ff 20 00 00 00` | -8942432 | `0x1000f6018` | 0x20 | 同上 |
| `0x10097d350` | `c8 8c 77 ff 20 00 00 00` | -8942392 | `0x1000f6018` | 0x20 | 同上（第三条指向同一入口的记录） |
| `0x10097d348` | `e0 fd 76 ff 20 00 00 00` | -8978976 | `0x1000ed128` | 0x20 | `0x1000ed128..0x1000ed18c`（0x64） |
| `0x10097c810` | `dc 9f 73 ff 20 00 00 00` | -9199652 | `0x1000b67ec` | 0x20 | `0x1000b67ec..0x1000b6874`（0x88） |
| `0x10097c808` | `5c ee 6d ff 50 00 00 00` | -9572772 | `0x10005b664` | 0x50 | `0x10005b664..0x10005b71c`（0xb8） |
| `0x10097d418` | `1c fe 76 ff 80 00 00 00` | -8978916 | `0x1000ed234` | 0x80 | `0x1000ed234..0x1000ed2d4`（0xa0） |

复算：`python3 r268_afp.py 0x10097d348 0x10097d350 0x10097d370 0x10097d378 0x10097c808 0x10097c810 0x10097d418`。
（`0x10097d358` = 全 0，是记录表里的空槽；`0x10097d340 → 0x1000f5f44`、`0x10097d360 → 0x1000e1014`(ctx 0x230)、`0x10097c818 → 0x100056b0c`(ctx 0x240) 属于同一张记录表但不在本链上。）

**中文解释**：`swift_task_create`（stub `0x1009770cc`）拿到的第 4 个实参就是这个 8 字节记录的地址；运行时按 `记录 + rel32` 取出真正的 async 入口。这也是 26 轮 §1.1.7 里那句「闭包/函数描述符 `0x10097c810`」「`x3=0x10097d378`」的正解释。

---

### 1.2 `0x1000c8334` 的两个 `swift_task_create` 调用点（闭包上下文 box 的两种形态）

`0x1000c8334`（0x29c B，166 条；全量 dump `/tmp/txtr/r277_c8334.txt`）**本身是 `Task { }` 的机制层**（26 轮 §1.1.7 已定性），本轮把它最后 40 条读透：

```
1000c8474  cbz   x21, 0x1000c84d4        ; x21 = 入参 x1（String；本站点传 0 → 跳走）
1000c8478  mov   x0, x25                 ; x25 = 入参 x0（同一 String）
1000c847c  mov   x1, x21
1000c8480  bl    0x100974b34             ; $sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg
                                         ;   = String.utf8CString（把任务名转 C 串；本站点 x1==0 → 不执行）
1000c8484  mov   x25, x0
1000c8488  add   x28, x0, #0x20          ; x28 = utf8CString 的元素首地址
1000c848c  adrp  x0, 0x100b22000 ; add x0,x0,#0x798    ; box 元数据 0x100b220798
1000c8494  mov   w1, #0x20               ; payload 0x20
1000c8498  mov   w2, #0x7                ; align mask 7
1000c849c  bl    0x100976ca0             ; swift_allocObject → x27 = box#1
1000c84a4  stp   x23, x19, [x0, #0x10]   ; ★ box#1 = { 0x10097c810 /*x23*/, 外层ctx /*x19*/ }
1000c84a8  orr   x23, x26, x20           ; x20/x26 = unownedExecutor 的 (对象, 见证表)
1000c84ac  mov   x0, x19 ; bl 0x100977048 ; swift_retain(ctx)
1000c84b4  cbz   x23, 0x1000c8520
…
1000c84ec  adrp  x0, 0x100b22000 ; add x0,x0,#0x770    ; box 元数据 0x100b220770（变体 B）
1000c84f4  mov   w1, #0x20 ; mov w2, #0x7
1000c84fc  bl    0x100976ca0              ; swift_allocObject → x4 = box#2
1000c8504  stp   x23, x19, [x0, #0x10]    ; ★ box#2 = { x23, x19 }；本站点走 cbz x21 跳过 0x1000c84a8，
                                          ;   故 x23 仍是 0x10097c810（见下「实际走 call #2」）
1000c8508  orr   x8, x26, x20
1000c850c  cbz   x8, 0x1000c8590          ; executor 为空 → 走 B 路
…
1000c8538  adrp  x3, 0x10097d000 ; add x3,x3,#0x378   ; ★ x3 = 0x10097d378
1000c8540  sub   x1, x29, #0xa8          ; x1 = &(栈上的小结构 {7, x28})
1000c8544  add   x2, x8, #0x8            ; x2 = _$sytN + 8
1000c8548  mov   x0, x24                 ; x0 = flags = 0x1c00 | TaskPriority.rawValue
1000c854c  mov   x4, x27                 ; x4 = box#1
1000c8550  bl    0x1009770cc             ; ★ swift_task_create #1（x3 = 0x10097d378）
…
1000c8590  mov   x1, #0x0
1000c8594  adrp  x8, 0x100b1d000 ; ldr x8,[x8,#0x958]   ; _$sytN（Void 元数据）
1000c859c  adrp  x3, 0x10097d000 ; add x3,x3,#0x370     ; ★ x3 = 0x10097d370
1000c85a4  add   x2, x8, #0x8
1000c85a8  mov   x0, x24
1000c85ac  bl    0x1009770cc             ; ★ swift_task_create #2（x3 = 0x10097d370，x1 = 0，x4 = 0）
```

**中文解释**：
- 两条路 = 「闭包带 isolated-any 的 actor/executor 上下文」与「不带」两种 box 形态（box 元数据 `0x100b220798` / `0x100b220770`，payload 都是 0x20，对齐掩码 7）。
- **两条路的 `x3`（AFP 记录）不同，但两条记录指向同一个入口 `0x1000f6018`**；⇒ 26 轮说的「另一条路径」只是同一闭包体的两个上下文变体，不是两份代码。
- 我们关心的调用点（`0x100036560` 起的那个）传 `x0 = 0, x1 = 0`（无任务名），所以 `String.utf8CString` 那段（0x1000c8478…0x1000c8488）在 `apply_location` 这条链上是**死路**：`cbz x21 → 0x1000c84d4`。⇒ **26 轮 §3.3 里「`String.utf8CString` 说明它在转一个 String（疑似文件路径），但哪个 String 未追」→ 更正：那个 String 是 `Task.init(name:)` 的任务名，本站点为空，与文件路径无关**（见 §2 更正 a）。
- 本站点**实际走到的是 call #2（`0x1000c85ac`，`x3 = 0x10097d370`）**：`0x1000c8474 cbz x21 → 0x1000c84d4` 跳过 call #1 的箱体；`0x1000c845c..0x1000c8470` 已算出 MainActor 的 `(executor, 见证)`（→ x20/x26），所以 `0x1000c8508 orr x8, x26, x20` 非 0、**不**走 `0x1000c8590` 的 `x1 = 0` 分支，而是 `0x1000c8510` 在栈上摆好 `(executor, 见证)` 后落到 `0x1000c8594` 起。该路径上 `x23` 未被 `0x1000c84a8` 覆盖，所以 box#2 的 payload 仍是 `{0x10097c810, 外层ctx}`（`0x1000c8504 stp x23, x19, [x0, #0x10]`），与 §1.3 的 `ldp x21, x20, [x20, #0x10]` 完全吻合。

---

### 1.3 子任务体链：3 级异步闭包转发 + 真身（`0x10005b664`）

#### 1.3.1 第 1 级 `0x1000f6018`（0x70 B，28 条；`/tmp/txtr/r277_f6018.txt`）

```
1000f6018  orr   x29, x29, #0x1000000000000000
1000f601c  str   x23, [sp, #-0x30]!
1000f6020  stp   x21, x19, [sp, #0x8]
1000f6024  stp   x29, x30, [sp, #0x20]
1000f6028  str   x22, [sp, #0x18]
1000f602c  add   x29, sp, #0x20
1000f6030  mov   x19, x0                  ; x19 = 任务实参（Task<(), Never> 的 ()）
1000f6034  ldp   x21, x20, [x20, #0x10]   ; ★ x20 = swiftself = 闭包上下文 box
                                          ;   x21 = [box+0x10] = 0x10097c810
                                          ;   x20 = [box+0x18] = 外层上下文（= 0x100035ed4 造的 self 盒）
1000f6038  adrp  x23, 0x10097d000
1000f603c  add   x23, x23, #0x348         ; ★ x23 = 0x10097d348
1000f6040  ldr   w0, [x23, #0x4]          ; w0 = [0x10097d34c] = 0x20（记录 +4）
1000f6044  bl    0x1009770c0              ; swift_task_alloc(0x20)
1000f6048  mov   x8, x0
1000f604c  str   x0, [x22, #0x10]         ; 新帧挂在旧帧 +0x10（父）
1000f6050  adrp  x9, 0x1000c6000
1000f6054  add   x9, x9, #0x3ac           ; x9 = 0x1000c63ac
1000f6058  stp   x22, x9, [x0]            ; ★ 新帧 = { parent = x22, resume = 0x1000c63ac }
1000f605c  ldrsw x9, [x23]                ; x9 = [0x10097d348] 的 rel32 = -8978976
1000f6060  add   x3, x9, x23              ; ★ x3 = 0x1000ed128
1000f6064  mov   x0, x19                  ; 实参 = 任务实参
1000f6068  mov   x22, x8                  ; x22 = 新帧（swiftasync）
1000f606c  mov   x1, x21                  ; x1 = 0x10097c810（下级记录）
1000f6070  mov   x2, x20                  ; x2 = 外层上下文（self 盒）
1000f6074  ldp   x29, x30, [sp, #0x20]
1000f6078  ldp   x21, x19, [sp, #0x8]
1000f607c  ldr   x23, [sp], #0x30
1000f6080  and   x29, x29, #0xefffffffffffffff
1000f6084  br    x3                       ; ★ 尾跳到 0x1000ed128
```
（`0x1000c63ac` 的 4 字节原文 = `ba 9b ff 17` = `b 0x1000c63ac+? `，`r176_fstarts.json` 给的边界是 `0x1000c63ac..0x1000c63b0`，即一条 `b`；它只是 resume 占位——本链从不 suspend 回这里。）

**中文解释**：`x20` 在 Swift arm64 约定里是 **swiftself**，异步闭包把闭包上下文放在它里面。`0x1000f6018` 拆开 `{记录指针, 外层上下文}`，分配一个新 async 帧（大小取自记录 `0x10097d348` 的 +4 = 0x20），然后 `br` 到该记录的目标 `0x1000ed128`。

#### 1.3.2 第 2 级 `0x1000ed128`（0x64 B，25 条；`/tmp/txtr/r277_ed128.txt`）

```
1000ed128  orr   x29, x29, #0x1000000000000000
1000ed12c  sub   sp, sp, #0x30
1000ed130  str   x19, [sp, #0x10]
1000ed134  stp   x29, x30, [sp, #0x20]
1000ed138  str   x22, [sp, #0x18]
1000ed13c  add   x29, sp, #0x20
1000ed140  mov   x20, x2                  ; ★ swiftself ← x2 = 外层上下文（self 盒）
1000ed144  mov   x19, x0                  ; x19 = 任务实参
1000ed148  ldp   w8, w0, [x1]             ; w8 = [x1]（rel32）, w0 = [x1+4]（ctxSize）
1000ed14c  sxtw  x8, w8
1000ed150  add   x1, x8, x1               ; x1 = 0x10097c810 + (-9199652) = 0x1000b67ec
1000ed154  str   x1, [sp, #0x8]
1000ed158  bl    0x1009770c0              ; swift_task_alloc(0x20)
1000ed15c  mov   x8, x0
1000ed160  str   x0, [x22, #0x10]
1000ed164  adrp  x9, 0x1000f6000
1000ed168  add   x9, x9, #0xe8c           ; x9 = 0x1000f0e8c（resume）
1000ed16c  stp   x22, x9, [x0]
1000ed170  mov   x0, x19
1000ed174  mov   x22, x8
1000ed178  ldp   x1, x19, [sp, #0x8]      ; x1 = 0x1000b67ec，x19 复原
1000ed17c  ldp   x29, x30, [sp, #0x20]
1000ed180  and   x29, x29, #0xefffffffffffffff
1000ed184  add   sp, sp, #0x30
1000ed188  br    x1                        ; ★ 尾跳到 0x1000b67ec
```

**中文解释**：这一级是「把上/下级记录解引用」的通用跳板：`x1` 进来时是记录地址，`ldp w8,w0,[x1]` 同时取出 rel32 与 ctxSize，分配帧后跳过去。`x20`（swiftself）继续被传递。

#### 1.3.3 第 3 级 `0x1000b67ec`（0x88 B，34 条；`/tmp/txtr/r277_b67ec.txt`）

```
1000b67ec  orr   x29, x29, #0x1000000000000000
1000b67f0  sub   sp, sp, #0x40
1000b67f4  stp   x24, x23, [sp, #0x8]
1000b67f8  stp   x21, x19, [sp, #0x18]
1000b67fc  stp   x29, x30, [sp, #0x30]
1000b6800  str   x22, [sp, #0x28]
1000b6804  add   x29, sp, #0x30
1000b6808  mov   x19, x0
1000b680c  mov   x0, #0x0
1000b6810  bl    0x1000a1a40              ; EbookReaderView 元数据访问器
1000b6814  ldur  x8, [x0, #-0x8]          ; VWT
1000b6818  ldrb  w8, [x8, #0x50]          ; VWT+0x50 的低字节（对齐掩码）
1000b681c  add   x9, x8, #0x20
1000b6820  bic   x24, x9, x8              ; x24 = (mask + 0x20) & ~mask  → 0x20（= 捕获区偏移）
1000b6824  ldp   x21, x23, [x20, #0x10]   ; ★ x21 = ctx+0x10（MainActor.shared 对象）
                                          ;   x23 = ctx+0x18（unownedExecutor 见证）
1000b6828  adrp  x8, 0x10097c000
1000b682c  ldr   w0, [x8, #0x80c]         ; w0 = [0x10097c80c] = 0x50（记录 0x10097c808 的 +4）
1000b6830  bl    0x1009770c0              ; swift_task_alloc(0x50)
1000b6834  mov   x8, x0
1000b6838  str   x0, [x22, #0x10]
1000b683c  adrp  x9, 0x1000c6000
1000b6840  add   x9, x9, #0x3ac           ; resume = 0x1000c63ac
1000b6844  stp   x22, x9, [x0]
1000b6848  add   x3, x20, x24             ; ★ x3 = 上下文 + 0x20 = &(捕获的 EbookReaderView 副本)
1000b684c  mov   x0, x19
1000b6850  mov   x22, x8
1000b6854  mov   x1, x21
1000b6858  mov   x2, x23
1000b685c  ldp   x29, x30, [sp, #0x30]
1000b6860  ldp   x21, x19, [sp, #0x18]
1000b6864  ldp   x24, x23, [sp, #0x8]
1000b6868  and   x29, x29, #0xefffffffffffffff
1000b686c  add   sp, sp, #0x40
1000b6870  b     0x10005b664              ; ★ 尾调到真身（非 bl）
```

**中文解释**：
- `0x1000b67ec` 这里的 `x20` 就是 `0x100035ed4` 造的那个闭包上下文 box（26 轮 §1.1.7：`stp x20,x24,[x0,#0x10]` 存 MainActor 一对，`0x10002962c(src=动态栈#1, dst=box+0x20)` 把 `EbookReaderView` 拷到 **box+0x20**）。
- `ldp x21,x23,[x20,#0x10]` 取得的就是 **MainActor.shared + 它的 unownedExecutor 见证**。
- `add x3, x20, x24`（x24 由 VWT flags 算出 0x20）得到 **`&box.self`**，作为第 3 个实参交给真身 —— 这一步把「捕获的视图副本地址」正式传给子任务体。
- `swift_task_alloc([0x10097c80c]) = 0x50` 用的正是**真身自己那条 AFP 记录 `0x10097c808` 的 ctxSize**（表 §1.1）。

#### 1.3.4 真身 `0x10005b664`（0xb8 B，46 条；`/tmp/txtr/r277_5b664.txt`）= 「跳 MainActor」

```
10005b664  orr   x29, x29, #0x1000000000000000
10005b668  sub   sp, sp, #0x30
10005b66c  stp   x21, x19, [sp, #0x8]
10005b670  stp   x29, x30, [sp, #0x20]
10005b674  str   x22, [sp, #0x18]
10005b678  add   x29, sp, #0x20
10005b67c  str   x3, [x22, #0x10]         ; ★ 帧+0x10 = &(捕获的 EbookReaderView 副本)
10005b680  mov   x0, #0x0
10005b684  bl    0x100975a7c             ; $ss15ContinuousClockVMa（ContinuousClock 元数据）
10005b688  str   x0, [x22, #0x18]
10005b68c  ldur  x8, [x0, #-0x8]
10005b690  str   x8, [x22, #0x20]
10005b694  ldr   x8, [x8, #0x40]          ; stride
10005b698  add   x8, x8, #0xf
10005b69c  and   x0, x8, #0xfffffffffffffff0
10005b6a0  bl    0x1009770c0             ; swift_task_alloc(sizeof ContinuousClock)
10005b6a4  str   x0, [x22, #0x28]         ; 时钟实例缓冲
10005b6a8  mov   x0, #0x0
10005b6ac  bl    0x10097505c             ; $sScMMa（MainActor 元数据访问器）
10005b6b0  mov   x19, x0
10005b6b4  adrp  x21, 0x100b1d000
10005b6b8  ldr   x21, [x21, #0xfd8]       ; x21 = _$sScMMa 函数指针
10005b6c0  bl    0x100975050             ; $sScM6sharedScMvgZ = MainActor.shared
10005b6c8  str   x0, [x22, #0x30]         ; 存 MainActor.shared（后面 release 用）
10005b6cc  adrp  x0, 0x100b70000 ; add x0,x0,#0xe00   ; 静态缓存槽 0x100b70e00
10005b6d4  adrp  x2, 0x100b1d000 ; ldr x2,[x2,#0xfe0]  ; x2 = _$sScMScAsMc（MainActor:Actor）
10005b6dc  mov   x1, x21
10005b6e0  bl    0x100026200             ; ★ 懒加载 witness table（§1.6）
10005b6e4  mov   x1, x0                  ; x1 = Actor 见证表
10005b6e8  mov   x0, x19                  ; x0 = MainActor 元数据
10005b6ec  bl    0x100975008             ; $sScA15unownedExecutorScevgTj
10005b6f0  mov   x8, x0
10005b6f4  mov   x2, x1
10005b6f8  stp   x0, x1, [x22, #0x38]     ; 存 (executor, 见证)
10005b6fc  adrp  x0, 0x10005b000 ; add x0,x0,#0x71c      ; ★ 恢复点 0x10005b71c
10005b704  mov   x1, x8
10005b708  ldp   x29, x30, [sp, #0x20]
10005b70c  ldp   x21, x19, [sp, #0x8]
10005b710  and   x29, x29, #0xefffffffffffffff
10005b714  add   sp, sp, #0x30
10005b718  b     0x100977114             ; swift_task_switch(0x10005b71c, executor, …)
```

**中文解释**：标准的「actor-isolated 异步体开场」——取 `MainActor.shared` + 它的 `unownedExecutor`，然后 `swift_task_switch` 把执行权交给 MainActor，恢复点是 `0x10005b71c`。⇒ **`Task { }` 的闭包体是 MainActor 隔离的**（与 `EbookReaderView` 是 SwiftUI View / `apply_location` 里 `SwiftSelf` 语义一致）。

#### 1.3.5 恢复点 `0x10005b71c`（0x84 B）= `Clock.sleep(for: 0.5 秒, tolerance: nil)` 的内联形态

```
10005b71c  orr   x29, x29, #0x1000000000000000
10005b720  sub   sp, sp, #0x20
10005b724  stp   x29, x30, [sp, #0x10]
10005b728  str   x22, [sp, #0x8]
10005b72c  add   x29, sp, #0x10
10005b730  ldr   x8, [x22, #0x28]          ; 时钟缓冲
10005b734  bl    0x100975fa4              ; $ss5ClockPss010ContinuousA0VRszrlE10continuousADvgZ
                                          ;   = ContinuousClock.continuous
10005b738  adrp  x8, 0x10097d000
10005b73c  add   x8, x8, #0x418            ; 记录 0x10097d418
10005b740  ldp   w9, w0, [x8]              ; w9 = rel32, w0 = ctxSize = 0x80
10005b744  sxtw  x9, w9
10005b748  add   x1, x9, x8                ; x1 = 0x1000ed234
10005b74c  str   x1, [sp]
10005b750  bl    0x1009770c0              ; swift_task_alloc(0x80)
10005b754  str   x0, [x22, #0x48]
10005b758  adrp  x8, 0x10005b000
10005b75c  add   x8, x8, #0x7a0            ; resume = 0x10005b7a0
10005b760  stp   x22, x8, [x0]
10005b764  ldr   x20, [x22, #0x28]
10005b768  mov   x8, #0xd3b20000           ; ┐
10005b76c  movk  x8, #0x5b59, lsl #32      ; │ x8 = 0x06f05b59d3b20000
10005b770  movk  x8, #0x6f0, lsl #48       ; ┘ = 500000000000000000
10005b774  mov   x22, x0
10005b778  mov   x0, x8                   ; ★ 实参 1 = 5e17（Duration 的 _low = attoseconds）
10005b77c  mov   x1, #0x0                 ; ★ 实参 2 = 0（Duration 的 _high = seconds）
10005b780  mov   x2, #0x0                 ; tolerance._low
10005b784  mov   x3, #0x0                 ; tolerance._high
10005b788  mov   w4, #0x1                 ; tolerance 的 Optional tag = 1（nil）
10005b78c  ldr   x5, [sp]                 ; x5 = 0x1000ed234
10005b790  ldp   x29, x30, [sp, #0x10]
10005b794  and   x29, x29, #0xefffffffffffffff
10005b798  add   sp, sp, #0x20
10005b79c  br    x5                        ; ★ 跳到 Clock.sleep(for:tolerance:) 的 async 入口
```

被调方 `0x1000ed234`（0xa0 B，`/tmp/txtr/r277_ed234.txt`）的开场**逐条印证了参数表**：

```
1000ed250  mov   x19, x4              ; (x0..w4) 收下
1000ed254  mov   x21, x3
1000ed258  mov   x23, x2
1000ed25c  mov   x24, x1
1000ed260  mov   x25, x0
1000ed29c  stp   x25, x24, [x22, #0x28]   ; ★ 一对（Duration）= (x0, x1)
1000ed2a0  stp   x23, x21, [x22, #0x10]   ; ★ 一对（tolerance payload）= (x2, x3)
1000ed2a4  and   w8, w19, #0x1
1000ed2a8  strb  w8, [x22, #0x20]         ; ★ tolerance 的 tag 单存一字节 ← w4
1000ed26c  bl    0x100975a70              ; $ss15ContinuousClockV7InstantVMa（Instant）
1000ed2d0  b     0x100977114              ; swift_task_switch → 挂起等待时钟
```

**中文解释（+ 与 26 轮同形的第二个样本）**：`0x10005b940` 那一支（`0x10005b884` 的 async 体，另一条链）用**完全相同的 5 实参形状**调用同一条记录 `0x10097d418`：

```
10005b958  mov   x8, #0x6666666666666666
10005b95c  movk  x8, #0x3ff2, lsl #48     ; x8 = 0x3ff2666666666666 = Double 1.15
10005b964  bl    0x100976130              ; $ss8DurationV7secondsyABSdFZ = Duration.seconds(Double)
10005b968  mov   x19, x0 ; mov x21, x1    ; 返回的一对 = Duration
10005b9ac  mov   x0, x19 ; mov x1, x21    ; → 实参 1、2
10005b9b4  mov   x2, #0x0 ; mov x3, #0x0 ; mov w4, #0x1   ; tolerance = nil
```
⇒ 两处都是 `clock.sleep(for: <Duration>, tolerance: nil)`；一处是 **1.15 秒**，一处是 **5e17 = 0.5 秒（attoseconds）**。

**推断（未动态验证）**：`Duration` 在 ABI 上按 (x0, x1) 两个寄存器返回/传递；本镜像里 `Duration.seconds(_:)` 是 libswiftCore 导入（GOT 里是 chained-fixup bind，无本地实现可读），所以「x0 是 attoseconds 还是 seconds」在静态上不能直读。判定依据：`5e17 < 1e18`（attoseconds 上限）+ 0.5 秒的去抖长度合理 + 1.15 秒那个位点同形 ⇒ 取 **x0 = _low = attoseconds**，即 **0.5 秒**。（若字序相反，则是 5e17 秒 —— 15.8 亿年，语义上不成立。）列入 §3。

#### 1.3.6 睡眠回来 `0x10005b7a0`（0x9c B）与取消判定 `0x10005b83c`

```
10005b7a0  orr   x29, x29, #0x1000000000000000
10005b7a4  sub   sp, sp, #0x40
10005b7a8  stp   x24, x23, [sp, #0x8]
10005b7ac  stp   x21, x19, [sp, #0x18]
10005b7b0  stp   x29, x30, [sp, #0x30]
10005b7b4  str   x22, [sp, #0x28]
10005b7b8  add   x29, sp, #0x30
10005b7bc  ldr   x23, [x22]                ; 父帧
10005b7c0  stur  x23, [x29, #-0x8]
10005b7c4  ldr   x0, [x23, #0x48]          ; 该帧的 sleep 子帧
10005b7c8  ldr   x22, [x22]
10005b7cc  stur  x22, [x29, #-0x8]
10005b7d0  bl    0x1009770d8             ; swift_task_dealloc
10005b7d4  ldp   x24, x19, [x23, #0x20]    ; sleep 的状态元数据对
10005b7d8  ldr   x21, [x23, #0x18]
10005b7dc  cbz   x20, 0x10005b808          ; ★ x20 = 异步可抛错误的返回值；为 0 ⇒ 无错、落到 0x10005b808
10005b7e0  mov   x0, x20
10005b7e4  bl    0x100976e14             ; swift_errorRelease
10005b7e8  ldr   x8, [x24, #0x8]           ; 错误盒的析构见证（x24 = [帧+0x20]，x19/x21 = [帧+0x20/+0x18]）
10005b7ec  mov   x0, x19
10005b7f0  mov   x1, x21
10005b7f4  blr   x8
10005b7f8  ldp   x1, x2, [x23, #0x38]      ; (executor, 见证)
10005b7fc  adrp  x0, 0x1000c6000
10005b800  add   x0, x0, #0x7e8            ; 下一恢复点 0x1000c67e8（不在本链）
10005b804  b     0x10005b824              ; → swift_task_switch
10005b808  …（无错分支）同上，只是不 release error
10005b818  ldp   x1, x2, [x23, #0x38]
10005b81c  adrp  x0, 0x10005b000
10005b820  add   x0, x0, #0x83c            ; ★ 恢复点 0x10005b83c
10005b838  b     0x100977114              ; swift_task_switch
```

```
10005b83c  orr   x29, x29, #0x1000000000000000
10005b840  sub   sp, sp, #0x20
10005b844  stp   x29, x30, [sp, #0x10]
10005b848  str   x22, [sp, #0x8]
10005b84c  add   x29, sp, #0x10
10005b850  ldr   x0, [x22, #0x30]
10005b854  bl    0x100977030             ; swift_release(MainActor.shared)
10005b858  bl    0x1009750d4             ; ★ $sScTss5NeverORszABRs_rlE11isCancelledSbvgZ
                                          ;   = Task<Never, Never>.isCancelled
10005b85c  tbnz  w0, #0x0, 0x10005b868     ; ★ 已取消 → 跳过保存
10005b860  ldr   x20, [x22, #0x10]         ; ★ x20 = &(捕获的 EbookReaderView 副本)
10005b864  bl    0x100049a6c               ; ★★ 真正干活的同步函数（§1.5）
10005b868  ldr   x0, [x22, #0x28]
10005b86c  bl    0x1009770d8             ; swift_task_dealloc(时钟缓冲)
10005b870  ldr   x0, [x22, #0x8]           ; 父帧的 resume
10005b874  ldp   x29, x30, [sp, #0x10]
10005b878  and   x29, x29, #0xefffffffffffffff
10005b87c  add   sp, sp, #0x20
10005b880  br    x0                         ; 回父帧
```

**中文解释（本轮的语义结论）**：
```swift
// 0x100035ed4 末尾的 Task { } 展开后（伪代码）
let task = Task { @MainActor in          // 0x1000c8334 建 box + swift_task_create(0x10097d378)
    defer { /* release MainActor.shared / dealloc 时钟缓冲 */ }
    try? await Task.sleep(for: .milliseconds(500))    // 0x10005b71c → 0x1000ed234
    guard !Task.isCancelled else { return }           // 0x10005b858 / 0x10005b85c
    finishOrPersist(&self)                            // 0x100049a6c（x20 = 捕获副本地址）
}
// 而 apply_location 每次都先 _saveTask.cancel() 再建新 Task（26 轮 §1.1.7）
```
⇒ **「取消上一个 + 起新的 0.5 秒后执行」= 去抖（debounce）落盘**。这也解释了为什么 `apply_location` 每写一次 `_state` 就重排任务：拖动/翻页时高频触发，只在停手 0.5 秒后做一次真正的收尾工作；中途被打断（新 Task 取消旧 Task）则 `Task.isCancelled == true` 直接丢弃。

---

### 1.4 `0x10002fe8c` 非 PDF 分支 = `_publication?.sections.count ?? 0`（闭合 26 §3.4）

**分支起点**（`/tmp/txtr/r277_2fe8c.txt` + `r277_2fe8c_b.txt`，共 181 条；注意 `r260_dump.py` 的前缀截断：`0x10002fe8c..0x100030164` 必须分两段 dump，否则 `0x1000300xx` 全丢）：

```
10002ffa8  sub   x22, x29, #0xc0
10002ffac  add   x21, sp, #0x90
10002ffb0  mov   x0, #0x0
10002ffb4  bl    0x1000a1a40              ; EbookReaderView 元数据访问器
10002ffb8  ldrsw x8, [x0, #0x3c]          ; ★ FieldOffsets[11] = _publication
10002ffbc  add   x8, x20, x8              ; x20 = self（EbookReaderView*）
10002ffc0  ldp   q0, q1, [x8, #0x60]      ; ┐
10002ffc4  stp   q0, q1, [sp, #0xf0]      ; │
10002ffc8  ldr   q0, [x8, #0x80]          ; │ 拷 0x98 字节
10002ffcc  str   q0, [sp, #0x110]         ; │ State<EbookPublication?> 包装
10002ffd0  ldr   x9, [x8, #0x90]          ; │
10002ffd4  str   x9, [sp, #0x120]         ; │
10002ffd8  ldp   q0, q1, [x8, #0x20]      ; │
10002ffdc  stp   q0, q1, [sp, #0xb0]      ; │
10002ffe0  ldp   q0, q1, [x8, #0x40]      ; │
10002ffe4  stp   q0, q1, [sp, #0xd0]      ; │
10002ffe8  ldp   q0, q1, [x8]             ; │
10002ffec  stp   q0, q1, [sp, #0x90]      ; ┘
10002fff0  adrp  x0, 0x100b6e000 ; add x0,x0,#0xc98     ; 缓存
10002fff8  adrp  x1, 0x10097b000 ; add x1,x1,#0xec8     ; 描述符 0x10097bec8（State<EbookPublication?>）
100030000  bl    0x1000260c8              ; 元数据
100030004  mov   x8, sp                    ; ★ 间接结果寄存器 x8 = sp
100030008  add   x20, sp, #0x90            ; self = 包装副本
10003000c  bl    0x1009740e4              ; ★ State.wrappedValue.getter → [sp] = EbookPublication?（0x90 B）
100030010  ldp   q0, q1, [sp]             ; ┐以下只是把结果切成若干块搬来搬去
100030014  stp   q0, q1, [x29, #-0xe0]    ; │
100030018  ldur  q0, [sp, #0x58]          ; │
10003001c  ldur  q1, [sp, #0x68]          ; │
100030020  ldur  q2, [sp, #0x78]          ; │
100030024  stp   q1, q2, [sp, #0x170]     ; │
100030028  ldur  q1, [sp, #0x28]          ; │
10003002c  ldur  q2, [sp, #0x38]          ; │
100030030  stp   q1, q2, [sp, #0x130]     ; │
100030034  ldur  q1, [sp, #0x48]          ; │
100030038  stp   q1, q0, [sp, #0x150]     ; ┘
100030064  ldr   x19, [sp, #0x20]          ; ★★ x19 = 值偏移 0x20 处的机器字 = publication.sections
100030068  ldr   x8, [sp, #0x88]           ; （Optional 尾部字，后面只是搬运）
10003007c  sub   x0, x29, #0xc0
100030080  bl    0x100029538              ; Optional 判空辅助（§1.4.1）
100030084  cmp   w0, #0x1
100030088  b.ne  0x1000300e4               ; 非 nil → 0x1000300e4
10003008c  …（nil 分支：把副本 destroy 掉）
1000300dc  mov   x0, #0x0                  ; ★ nil → 返回 0
1000300e0  b     0x10003014c
1000300e4  …（非 nil 分支：同样的搬运）
10003011c  mov   x0, x19
100030120  bl    0x100976d18               ; ★ swift_bridgeObjectRetain(x19)（保住数组缓冲）
100030124  …
100030138  bl    0x100029a38               ; destroy(EbookPublication 副本)（会 release 各字段）
10003013c  ldr   x20, [x19, #0x10]          ; ★★ Swift 原生数组缓冲的 count 槽
100030140  mov   x0, x19
100030144  bl    0x100976d00               ; swift_bridgeObjectRelease(x19)
100030148  mov   x0, x20                    ; ★ 返回 count
10003014c  add   sp, sp, #0x250             ; 统一出口
```

**为什么 `[sp,#0x20]` 是 `sections`**：`EbookPublication` 的字段表（`python3 r264_fields.py 0x1009d7320`，12 字段）：

```
[ 0] title                  typeptr 0x1009ea5de  raw 53 53 00 00 …  = "SS" → String      → 偏移 0x00（16 B）
[ 1] author                 typeptr 0x1009ea5de                      = String            → 偏移 0x10（16 B）
[ 2] sections               typeptr 0x1009ea604  raw 53 61 79 01 … = "Say…G" → Array   → ★ 偏移 0x20
[ 3] fixedLayout / [4] rightToLeft（"Sb" = Bool）
[ 5] readerStyleVersion / [6] navigationVersion（"Si" = Int）
[ 7] navigation             typeptr 0x1009ea60e  raw 53 61 79 01 …  = Array
[ 8] coverPath（"SS" String）… [11] printSources（Array）
```
（字段表里没有运行期偏移向量——和 25/26 轮一样，偏移由「声明序 + 已知宽度」推；本轮由 `0x100030064` 直接读 `+0x20` 反证了 title(0x00,16) + author(0x10,16) 之后正好是 `sections`。）

**为什么 `[x19,#0x10]` 是 count**：`x19` 是 Swift 原生数组缓冲对象（`_ContiguousArrayStorage`），布局 = `{metadata +0x00, refcount +0x08, count +0x10, capacity|flags +0x18, elements +0x20}`；配合 `swift_bridgeObjectRetain/Release(x19)` 与「先 retain、再 destroy 源结构体、再读 count、再 release」的标准序列，只能读作 `publication.sections.count`。

#### 1.4.1 `0x100029538`（0x18 B）= Optional 判空辅助

```
100029538  ldr   x8, [x0, #0x8]
10002953c  mov   w9, #-0x1
100029540  cmp   x8, x9
100029544  csel  x8, x8, x9, lo
100029548  add   w0, w8, #0x1
```
**中文解释**：`tag = (x0[+8] + 1)`（32 位）；`csel` 对 `x8 == -1` 是恒等操作。调用方 `cmp w0,#1 / b.ne` ⇒ **返回 1 视为 nil**（即 `x0[+8] == 0`）。这是一段内联的 `getEnumTagSinglePayload`（`Optional<EbookPublication>` 的 spare bits 判据走 +0x08 这个机器字）。⚠ 注意 `x0` 指向的是被重排过的本地副本（`0x100030070 stur x19,[x29,#-0xa0]` 等），`+0x08` 对应值里 `title` 的第二个字；具体是哪个字段的 spare bits，静态上不再追（§3）。

#### 1.4.2 `0x10002fe8c` 的最终伪代码（可直接实现）

```swift
// 0x10002fe8c(self: EbookReaderView*) -> Int      （0x2d8 B）
func totalPageOrSectionCount(_ self: EbookReaderView) -> Int {
    // 0x10002feb0: 用 Book 字段偏移索引 self（→ book 在视图偏移 0，26 轮 §1.1.2 结论）
    if self.book.format == .pdf {                       // 0x10002fee4 起：case 1 折叠成直接进
        return self._pageCount.wrappedValue             // 0x10002ff6c..0x10002ffa4（State<Int> getter）
    }
    // 非 PDF：0x10002ffa8 起
    guard let pub = self._publication.wrappedValue else { return 0 }   // 0x100030080 → 0x1000300dc
    return pub.sections.count                           // 0x100030064 → 0x10003013c
}
```

**与 `apply_location` 的关系**：`0x100035f84 bl 0x10002fe8c` 是守卫上界。⇒ PDF：`location.section < _pageCount`（页号）；EPUB/Markdown/TXT：`location.section < publication.sections.count`（章节号）。这与 `EbookLocation.section` 的双重语义完全自洽，也解释了为什么 `apply_location` 的守卫能同时服务两种格式。

---

### 1.5 `0x100049a6c`（0x36c B，9 个调用点）= 读书「收尾/完成」处理器

`rg -n 'bl\s+0x100049a6c' /tmp/txtr/full.asm` → 9 处：`0x100035cac`、`0x100037208`、`0x1000440c4`、`0x10004c478`、`0x10004cf10`、`0x10004f4fc`、`0x100050ffc`、`0x100054958`、`0x10005b864`（本链）。
`r176_fstarts.json` 里它是函数起点 `0x100049a6c..0x100049dd8`，size 0x36c（218 条，dump `/tmp/txtr/r277_49a6c.txt`）；`x20` 进来是 swiftself（`0x100049a90 mov x24, x20` 即为 `&EbookReaderView 副本`，与 `0x10005b860 ldr x20,[x22,#0x10]` 对得上）。

摘要（按槽位读，槽名用 `r264_fields.py 0x1009d7d74` 的序号表回读：槽位 = 0x10 + 4×index）：

| 槽 | index | 字段名 | 读法 | 证据地址 |
|---|---|---|---|---|
| `0x48` | 14 | `_source` | `State.wrappedValue` + `Foundation.URL` 元数据（`$s10Foundation3URLVMa` 0x1009724e8）+ `getEnumTagSinglePayload(…, w1=1)` 判 nil | `0x100049b14`、`0x100049ad4/0x100049b38/0x100049b44` |
| `0x3c` | 11 | `_publication` | 拷 0x98 B 包装 → getter → `0x100029538` 判 nil | `0x100049b88`、`0x100049c08` |
| `0x4c` | 15 | `_state` | 拷 0x68 B 包装 → getter → 交给 `0x100017b38` | `0x100049c30`…`0x100049c84` |
| `0x58` | 18 | `_errorMessage` | 读旧值（3 字/0x18 B 的 `State<String?>`）→ setter 写入 `0x10019c810` 的返回值 | `0x100049cd0`…`0x100049d1c` |
| `0x18` | 2 | `onProgressChange` | 2 字（fn + ctx）→ `blr` 调用 | `0x100049d40`、`0x100049da4` |
| `0x9c` | 35 | （`State<Bool>`，未定名） | getter → 为假时先调 `0x100030164(self, 1.0)` | `0x100049d4c`、`0x100049d94` |

骨架：

```swift
// 0x100049a6c(self: EbookReaderView*  /*swiftself = x20*/)
guard let src = self._source.wrappedValue else { return }      // 0x100049b4c→0x100049b6c（branch 到尾部）
guard let pub = self._publication.wrappedValue else { return } // 0x100049c10→0x100049da8
let st = self._state.wrappedValue                              // 0x100049c74
var err: Error? = try? doSomething(url: src, with: st)          // 0x100049c84 bl 0x100017b38
if let err {                                                   // 0x100049c8c cbz x21 → 成功路径
    self._errorMessage.wrappedValue = makeMessage(...)          // 0x100049c94..0x100049d1c（bl 0x10019c810）
} else {                                                       // 0x100049d3c
    let cb = self.onProgressChange                             // 槽 0x18
    if self.<State<Bool>@0x9c>.wrappedValue == false {          // 0x100049d80..0x100049d8c
        setProgress(self, 1.0)                                 // 0x100049d94 bl 0x100030164(d0 = 1.0, x20 = self)
    }
    cb(0, true)                                                // 0x100049d98..0x100049da4（x0=0, w1=1, x20=ctx）
}
// 0x100049da8: 对 Foundation.URL 副本做 destroy（swift_bridgeObjectRelease / 0x100029a38）
```

**中文解释**：失败 → 写 `_errorMessage`；成功 → 调 `onProgressChange` 回调并且先把进度推到 1.0（`0x100030164` 是紧跟 `0x10002fe8c` 的下一个函数，签名吃 `d0 = 1.0` 与 `x20 = self`）。⇒ 这条 0.5 秒去抖任务在**打开/切换完成后**触发的是「**读取收尾 + 进度置满 + 通知**」，而不是单纯的读写 JSON。（`0x100017b38`（0x184 B）、`0x10019c810`（0x2f8 B）、`0x100030164`（0x430 B）三个函数体本轮未读，列入 §3。）

---

### 1.6 `0x100026200`（0x40 B）= `swift_getWitnessTable` 懒加载缓存（闭合 26 §3.1）

```
100026200  stp   x20, x19, [sp, #-0x20]!
100026204  stp   x29, x30, [sp, #0x10]
100026208  add   x29, sp, #0x10
10002620c  mov   x19, x0                  ; ★ x0 = 静态缓存槽地址（本站点 0x100b70e00）
100026210  ldr   x0, [x0]                 ; 取缓存
100026214  cbnz  x0, 0x100026234          ; 命中 → 直接返回
100026218  mov   x20, x2                  ; x2 = conformance 描述符（_$sScMScAsMc）
10002621c  mov   w0, #0xff
100026220  blr   x1                       ; ★ 元数据访问器（w0 = 0xff = 请求完整元数据）
100026224  mov   x1, x0                   ; x1 = 元数据
100026228  mov   x0, x20
10002622c  bl    0x100976f64             ; swift_getWitnessTable(conformance, type)
100026230  stlr  x0, [x19]                ; 写回缓存（release store）
100026234  ldp   x29, x30, [sp, #0x10]
100026238  ldp   x20, x19, [sp], #0x20
（ret 在 0x10002623c，full.asm 漏 ret）
```
**中文解释**：`getWitnessTableCached(&cache, metadataAccessor, conformance)`。26 轮 §3.1 的「按符号推断」得到硬证；同一段代码在 `0x100036514`（`apply_location` 造闭包 box 时）、`0x10005b6e0`、`0x10005b900` 三处出现（都是取 MainActor:Actor 的见证表）。

---

## 2. 更正

1. **更正 26 轮 §1.1.7 关于 `0x10097d370` / `0x10097d378` 的描述**：26 轮写作「闭包描述符 `0x10097c810`」「`swift_task_create(…, x3=0x10097d378)`，另一条路径 x3=0x10097d370」。实测（§1.1）它们都是 **8 字节的 AsyncFunctionPointer 记录**（rel32 + ctxSize），且**两条都指向同一个入口 `0x1000f6018`**；差异只来自 `0x1000c8334` 内两个 `swift_task_create` 调用点传的**上下文 box 元数据不同**（`0x100220798` / `0x100b220770`），不是「两份代码」。
2. **更正 26 轮 §1.3 对 `0x10002fe8c` 非 PDF 分支的定性**：26 轮写「由 `_publication` 推出的 Int……是 `publication.sections.count` 还是 `sections` 里某个 `pageCount` 之和，未证实」。本轮定死：**`_publication.wrappedValue?.sections.count ?? 0`**（§1.4），即**章节数**、不是页数之和；`0x10003013c` 读的 `[x19+0x10]` 是 Swift 原生数组缓冲的 count 槽。
3. **更正 26 轮 §3.3 里「`String.utf8CString` 说明把某个 String 转 C 字符串（疑似文件路径）」**：该分支在 `0x1000c8474 cbz x21` 就被跳过（本站点 `x1 = 0`）；能走到 `0x1000c8480` 的只有「带任务名的 `Task(name:priority:operation:)`」。与本项目 `apply_location` 的 `Task { }` 无关（§1.2）。**与文件路径无关。**
4. **补充 26 轮 §1.1.7「`0x1000c8334` 只是机制层」**：成立，但机制层后面还有 3 级转发（§1.3），26 轮只写到 `swift_task_create` 为止；本轮补齐到真身 `0x10005b664` 与 `0x100049a6c`。

---

## 3. 未证实 / 待验证

**本轮新增（5 条）**

1. **`Duration` 的寄存器字序**：`0x10005b778` 传 `x0 = 0x06f05b59d3b20000（5e17）`、`x1 = 0`。判为 `(attoseconds=5e17, seconds=0) = 0.5 秒`，依据只有「值域合理性 + 同形位点 `0x10005b958` 用 `Duration.seconds(1.15)`」。`Duration.seconds(_:)` 是 libswiftCore 导入（GOT 0x100b1d900 位为 chained-fixup bind，`0x80100000000009a4`，镜像内无实现），**静态不可直证**。⇒ 若要定，需动态或换台机器读 libswiftCore。
2. **`0x1000f6018` 为什么被 3 条记录指向（0x10097d350 / 0x10097d370 / 0x10097d378），以及它为何用 `0x10097d348`（指向 `0x1000ed128`）当自己的取尺寸来源**：数据流已实测（§1.1/§1.3.1），但「这符合哪条 Swift ABI 规则」未证。**未证实**（不影响语义结论）。
3. **`0x100049a6c` 内部三层未读**：`0x100017b38`（0x184 B，吃 URL + `_state`）、`0x10019c810`（0x2f8 B，产出写入 `_errorMessage` 的字符串；实参形如 `x0 = 0x1000000000000039`、`x2 = 0xD000000000000040`、`x1/x3 = 静态指针 | 0x8000000000000000`，疑为本地化/插值字符串构造）、`0x100030164`（0x430 B，吃 `d0 = 1.0` + `x20 = self`，疑为进度置满）。三者都**未读体**。
4. **槽 `0x9c`（index 35）的字段名**：本函数里当 `State<Bool>` 读（`0x100049d4c ldrsw x8,[x25,#0x9c]` → `ldrb/ldr` 两字 → `State<Bool>` getter），名字未取（`r264_fields.py 0x1009d7d74` 输出本轮只截到 index 22）。**未证实**。
5. **`0x100029538` 判空所依赖的 spare-bits 机器字**（`[x0+8]`）对应 `Optional<EbookPublication>` 的哪个字段：本轮只确证「返回 1 ⇒ nil ⇒ 函数返回 0」，没证 spare bits 的来源字段。

**26 轮 §3 剩余项对账**

| 26 轮 §3 编号 | 事项 | 本轮状态 |
|---|---|---|
| §3.1 | `0x100026200` 语义 | **本轮闭合**（§1.6） |
| §3.2 | `EbookReaderView.book` 偏移 = 0 直证 | **未动**（仍为强推断） |
| §3.3 | `0x1000c8334` 子任务体 / 真落盘 | **部分闭合**：链与真身定位到 `0x100049a6c`（§1.3），`0x100049a6c` 内部 3 个被调未读（§3.3 新条） |
| §3.4 | `0x10002fe8c` 非 PDF 分支 | **本轮闭合**（§1.4） |
| §3.5 | `0x1001a50d0` / `0x100038c00` 那个函数 | **未动**（注：`0x100038c00` 不是函数起点，真起点是 `0x100038be0`，size 0x90，本轮对边界做了核对） |
| §3.6 | 编译器级微观测（`0x1000361c0`/`0x1000361d8` 双 release 同槽） | **未动** |
| §3.7 | `Book` 27 字段运行期偏移 / `deletedAt` flags / `0x10002f860` / `0x10097fe00…` | **未动** |
| 24b §5.x 各项 | — | **未动** |

---

## 4. 附：脚本与复算清单

### 4.1 本轮落盘（`/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r277_f6018.txt` | `0x1000f6018..0x1000f6088`（28 条）第 1 级转发 |
| `r277_ed128.txt` | `0x1000ed128..0x1000ed18c`（25 条）第 2 级转发 |
| `r277_b67ec.txt` | `0x1000b67ec..0x1000b6874`（34 条）第 3 级转发 |
| `r277_5b664.txt` | `0x10005b664..0x10005b71c`（46 条）真身开头（MainActor hop） |
| `r277_5b71c.txt` | `0x10005b71c..0x10005bc00`（312 条，含 `0x10005b7a0` / `0x10005b83c` 两段恢复体与同族另一 async 体） ★主证据 |
| `r277_ed234.txt` | `0x1000ed234..0x1000ed420`（123 条）`Clock.sleep(for:tolerance:)` 形参落栈 |
| `r277_c8334.txt` | `0x1000c8334..0x1000c85d0`（166 条）`Task { }` 机制层全量 ★ |
| `r277_49a6c.txt` | `0x100049a6c..0x100049dd8`（218 条）收尾/完成处理器 ★ |
| `r277_2fe8c.txt` | `0x10002fe8c..0x100030000`（93 条，PDF 分支 + 非 PDF 前段） |
| `r277_2fe8c_b.txt` | `0x100030000..0x100030164`（88 条，非 PDF 后段）★（**必须分段**，否则被 `r260_dump.py` 的前缀截断吃掉） |
| `r277_29538.txt` | `0x100029538..0x100029550`（5 条）Optional 判空辅助 |
| `r277_26200.txt` | `0x100026200..0x100026240`（15 条）witness table 懒缓存 |

（本轮无自定义 python 脚本；用 `r268_afp.py` + `r260_dump.py` + `r264_fields.py` + 内联 python 读原始字节 / `r176_fstarts.json` 边界。）

### 4.2 复算命令

```
cd /tmp/txtr
python3 r268_afp.py 0x10097d348 0x10097d350 0x10097d370 0x10097d378 0x10097c808 0x10097c810 0x10097d418
python3 r260_dump.py 0x1000f6018 0x1000f6088
python3 r260_dump.py 0x1000ed128 0x1000ed18c
python3 r260_dump.py 0x1000b67ec 0x1000b6874
python3 r260_dump.py 0x10005b664 0x10005b71c
python3 r260_dump.py 0x10005b71c 0x10005bc00
python3 r260_dump.py 0x1000ed234 0x1000ed420
python3 r260_dump.py 0x1000c8334 0x1000c85d0
python3 r260_dump.py 0x100049a6c 0x100049dd8
python3 r260_dump.py 0x10002fe8c 0x100030000     # 注意前缀截断
python3 r260_dump.py 0x100030000 0x100030164     # 必须单独 dump
python3 r264_fields.py 0x1009d7320                # EbookPublication 12 字段（sections = #2）
python3 r264_fields.py 0x1009d7d74                # EbookReaderView 70 字段（槽→名）
rg -n 'bl\s+0x100049a6c' /tmp/txtr/full.asm       # 9 处
rg -n '(bl|b)\s+0x10005b664' /tmp/txtr/full.asm   # 1 处（0x1000b6870 b）
python3 - <<'EOF'   # 函数边界核对（唯一可信 = r176_fstarts.json）
import json,bisect
fs=json.load(open('/tmp/txtr/r176_fstarts.json'))
for a in (0x1000f6018,0x1000ed128,0x1000b67ec,0x10005b664,0x100049a6c,0x10002fe8c,0x100026200,0x100038c00):
    i=bisect.bisect_right(fs,a)-1
    print(hex(a),hex(fs[i]),hex(fs[i+1]),hex(fs[i+1]-fs[i]),fs[i]==a)
EOF
```

### 4.3 关键字节证据（可复现）

```
0x10097d370: a8 8c 77 ff 20 00 00 00   -> 0x1000f6018  ctx 0x20
0x10097d378: a0 8c 77 ff 20 00 00 00   -> 0x1000f6018  ctx 0x20
0x10097d350: c8 8c 77 ff 20 00 00 00   -> 0x1000f6018  ctx 0x20
0x10097d348: e0 fd 76 ff 20 00 00 00   -> 0x1000ed128  ctx 0x20
0x10097c810: dc 9f 73 ff 20 00 00 00   -> 0x1000b67ec  ctx 0x20
0x10097c808: 5c ee 6d ff 50 00 00 00   -> 0x10005b664  ctx 0x50
0x10097d418: 1c fe 76 ff 80 00 00 00   -> 0x1000ed234  ctx 0x80
0x1000c63ac: ba 9b ff 17               （4 字节，一条 b；resume 占位）
0x1009d7320 EbookPublication: 12 字段，[0]title [1]author [2]sections(Array,"Say…G") … [7]navigation(Array) [11]printSources
```

### 4.4 收尾

- 成稿字节数：**48072 字节**（`wc -c /var/minis/shared/vreader-re/PDF与Markdown-补证27.md`，收尾时实测，含本行）。
- 本轮闭合：**2 条主项**（26 §3.3 子任务体链 → 真身 `0x10005b664` + 干活函数 `0x100049a6c`；26 §3.4 `0x10002fe8c` 非 PDF = `_publication?.sections.count ?? 0`）+ **1 条附带**（26 §3.1 `0x100026200` = witness table 懒缓存）；**更正 4 条；未证实 5 条**（本轮新增）+ 26 轮遗留未动项见 §3 对账表。
- 对下一轮的建议（按性价比）：① `0x100049a6c` 里被调的三层 `0x100017b38` / `0x10019c810` / `0x100030164`（`0x100030164` 最像「进度写入 + 置满」，与进度写入系列直接相关）；② `0x1000ed234` 的恢复体（`Clock.sleep` 挂起/取消的收尾，能确认「0.5 秒未到被取消」时是否抛 `CancellationError`）；③ 26 §3.2 `EbookReaderView.book` 偏移 0 的运行期直证需要设备侧；④ 26 §3.5 的 `0x1001a50d0`（`accumulateDistance` 的兄弟）与 `0x100038be0`（真起点，0x90 B）仍未读。

（全文完。所有结论均可由 §4.2 的命令在 `/tmp/txtr` 复算。）
