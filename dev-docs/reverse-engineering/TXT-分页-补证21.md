# TXT 分页 补证 21：`0x100987c28` 的使用者链闭合 + arg3 载体链闭合 + `0x10019c810` 定名（`localizedStringForKey:value:table:` 本地化查找）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次/时间**：第 256 轮，2025-12-18 20:35–21:35 LCL（中途被 App 重启打断一次，已落盘续跑）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）+ `bisect`（本轮新增 `r256_fn.py`）。
**本轮主攻**（补证 20 §五「未证实」取项 + 补证 19 §四 未证实 5/6/7）：
- **A.** `0x100987c28`（AsyncFunctionPointer 记录）的调用者 —— **闭合**（§一）。
- **B.** `0x100223398` 的 arg3 类型 / 载体链 —— **闭合到「打包上下文第 5 槽 + 在 `0x1002230b8` 里的用法」**（§二）；「它对应的源码类型名」**未证实**（§八-1）。
- **C.** `0x10019c810` 语义 —— **闭合**（`localizedStringForKey:value:table:` + `zh-Hans` 短路，§三）。
- **D.** 两处 `lazyGetMeta` 目标类型（补证 20 §五-7）—— **已解出 mangled 名**（§四）：`Book?` 与 `SwiftUI.State<Book?>`。
- **E.** 补证 19 未证实 6/7 —— **闭合**（§五 E-1 四捕获、E-2 sret）；**5 部分闭合**（调用形状闭合，协议身份见 §八-2）。

**方法**（本轮新增工具）：
- `r256_adrpadd.py <target>`：扫 `adrp xN, page` + `add xD, xN, #off` 的**同寄存器配对**，判定某个绝对地址是否被物化（`0x100987c28` = 0 命中）。
- `r256b_offuse.py <target>`：扫「adrp 设页基址 → 后续用 `[xN, #off]` 或 `, xN,` 引用同页同偏移」（`0x100987c28` = 0 命中；改成 `0x100987c2c` 的 aux 字段才命中）。
- `r256_rel32.py <target>...`：全文件 numpy 扫 `{int32 rel; uint32 aux}` 记录（判据 `recva + s32(recva) == target`），找 AsyncFunctionPointer 记录归属。
- `r256_fn.py <addr>`：r176 区间查询。

---

## 一、A 线：`0x100987c28` 的使用者 = 函数 `0x1002c2e38`（读它的 aux 字段 + 尾跳它的 entry）（闭合）

### A-1 结论一句话

`0x100987c28` 这条 AsyncFunctionPointer 记录的**唯一使用者**是 `0x1002c2e38..0x1002c2ee8`（size 0xb0）这个 async 函数：它
1. `0x1002c2e94 ldr w0, [x8, #0xc2c]` —— 读记录的 **aux 字段（0x110）**，喂 `swift_task_alloc`；
2. `0x1002c2ee4 b 0x1002b8738` —— 直接尾跳到记录的 **rel 目标（async 入口）**。
记录的 **rel 字段（0xc28 处 4 字节）在全镜像里没有任何指令读**（`adrp+add` 物化 0 命中，见 A-4），因为入口是硬编码在 `b` 上的。

### A-2 决定性 dump（`0x1002c2e38`，全部原文）

```asm
1002c2e38  orr  x29, x29, #0x1000000000000000     ; ★ Swift async 函数标志（swiftasync）
1002c2e58  mov  x19, x0                            ; 入参 x0 原样保留，最后回写给被调者 x0
1002c2e5c  mov  x0, #0x0
1002c2e60  bl   0x1002acb1c                        ; BookTextSearchView 元数据访问器
1002c2e64  ldur x8, [x0, #-0x8]                    ; VWT
1002c2e68  ldrb w9, [x8, #0x50]                    ; VWT.flags
1002c2e6c  add  x10, x9, #0x20
1002c2e70  bic  x26, x10, x9                       ; x26 = (flags+0x20) & ~flags  (= 0x20，对齐后首参数偏移)
1002c2e74  ldr  x8, [x8, #0x40]                    ; VWT.size
1002c2e78  add  x8, x8, x26
1002c2e7c  add  x8, x8, #0x7
1002c2e80  and  x8, x8, #0xfffffffffffffff8        ; x8 = (size + 0x20 + 7) & ~7
1002c2e84  ldp  x21, x23, [x20, #0x10]             ; 打包槽 #1（16 B）
1002c2e88  add  x8, x20, x8
1002c2e8c  ldp  x24, x25, [x8]                     ; 打包槽 #2（BookTextSearchView 值之后 16 B）
1002c2e90  adrp x8, 0x100987000
1002c2e94  ldr  w0, [x8, #0xc2c]                   ; ★★ = *(u32*)0x100987c2c = 记录 0x100987c28 的 aux = 0x110
1002c2e98  bl   0x1009770c0                        ; swift_task_alloc(0x110)
1002c2e9c  mov  x8, x0
1002c2ea0  str  x0, [x22, #0x10]                   ; 子上下文指针存进父上下文 +0x10
1002c2ea4  adrp x9, 0x1000c6000
1002c2ea8  add  x9, x9, #0x3ac                     ; x9 = 0x1000c63ac（父续体，见 A-3）
1002c2eac  stp  x22, x9, [x0]                      ; 子上下文[0]=父上下文,[8]=续体
1002c2eb0  add  x3, x20, x26                       ; ★ x3 = self（BookTextSearchView 值，context+0x20）
1002c2eb4  mov  x0, x19                            ; 原样透传
1002c2eb8  mov  x22, x8                            ; ★ x22（swiftasync）= 新分配的子上下文
1002c2ebc  mov  x1, x21
1002c2ec0  mov  x2, x23
1002c2ec4  mov  x4, x24
1002c2ec8  mov  x5, x25
1002c2edc  and  x29, x29, #0xefffffffffffffff
1002c2ee4  b    0x1002b8738                        ; ★★ 唯一直接跳向 0x1002b8738 的指令（r176 命中见 A-4）
```

**中文解释**：这就是 Swift 编译器为「`await 某个 async 函数(...)`」生成的**挂起-调用序列**：先用被调者记录里的 `aux`（期望上下文大小）`swift_task_alloc` 出子上下文，把「父上下文 + 父续体地址」写在子上下文头两字，再把 `swiftasync`（x22）指向子上下文，然后尾跳被调者的 async 入口。⇒ `0x1002b8738` 的 `aux=0x110`（272 B）就是它的异步上下文大小，而**这条记录是本镜像里唯一记住这个 0x110 的地方**。

### A-3 谁启动 `0x1002c2e38`（自己也是一条 async 记录 `0x100987c30`）

| 事实 | 证据 |
|---|---|
| 记录 `0x100987c30`：`rel=-7097848 → 0x1002c2e38`，`aux=0x20` | 字节 `100b93ff10010000`（0x987c28）/ `18 b3 93 ff 20 00 00 00`（0x987c30），`r256_rel32.py` 复核 |
| 唯一物化点 | `1002b5f78 adrp x3, 0x100987000` / `1002b5f7c add x3, x3, #0xc30` / `1002b5f80 mov x0,#0` / `1002b5f84 mov x1,#0` / `1002b5f88 mov x2,x23` / `1002b5f8c mov x4,x24` / `1002b5f90 bl 0x1000c8334` |
| `0x1000c8334` 是内联的 `swift_task_create_commonImpl` | 体内 `1000c8418 bl $sScP8rawValues5UInt8Vvg`（`TaskPriority.rawValues`）、`1000c849c / 1000c84fc bl swift_allocObject`（0x20 字节、align 7 的盒，`stp x23,x19,[x0,#0x10]`）、`1000c8550 bl 0x1009770cc`＝**`swift_task_create`**、`1000c85ac` 第二条 `swift_task_create` 分支（0x10097d370/0x10097d378 两个 thunk 记录） |
| 发起方函数 | `0x1002b5c40..0x1002b60bc`（size 0x47c）：`1002b5c74 bl 0x1002acb1c`（BookTextSearchView 元数据）、`1002b5d24 ldrsw x8,[x21,#0x54]; add x8,x20,x8; ldp x9,x8,[x8]`（读该视图的 `@State` 字段，字段偏移 `+0x54`）、`1002b5d48 lazyGetMeta(cache 0x100b6ec50, typeref 0x10097b0e80)` → `1002b5d58 bl 0x1009740e4`（`State.wrappedValue`） |
| 父续体 | `0x1000c63ac`（r176 size 0x4，单条 `1000c63ac b 0x1000ad294`＝跳板） |

**中文解释**：`0x1002c2e38` 自己也是 async 函数（记录 `0x100987c30`，aux 0x20），它由 `0x1002b5c40` 用 `swift_task_create` 起成**非结构化 Task**。于是「`0x1002b8738`（`0x1002b87d4` 的前半段）」的完整启动链是：

```text
0x1002b5c40（async 函数，读 BookTextSearchView.@State）
   └─ 1002b5f90 bl 0x1000c8334(≈swift_task_create_commonImpl, x3 = 记录 0x100987c30, x2 = [BookTextSearchResult] 元数据)
        └─ 1000c8550 bl swift_task_create(flags, options, futureType, thunk 0x10097d378, box)
             └─ 起 Task → 进入 0x1002c2e38（async 入口，记录 0x100987c30, aux 0x20）
                  ├─ 1002c2e94 ldr w0,[x8,#0xc2c]  ← 读 0x100987c28 的 aux = 0x110
                  ├─ 1002c2e98 bl swift_task_alloc(0x110)
                  ├─ 1002c2ea8 x9 = 0x1000c63ac（挂起后回 0x1000ad294 的续体）
                  └─ 1002c2ee4 b 0x1002b8738（记录 0x100987c28 的 rel 目标）→ 1002b87d0 b swift_task_switch(0x1002b87d4)
```

### A-4 「0 命中」类证据（必看，带校准）

```text
r256_adrpadd.py 0x100987c28   → total 0      （adrp+add 同寄存器配对物化，全 101 MB full.asm）
r256b_offuse.py 0x100987c28   → total 0      （adrp 页基址 + 同页 #0xc28 的任意 ldr/str/add 使用）
rg '0x1002b8738' full.asm     → 1 行：1002c2ee4  b 0x1002b8738   （唯一直接跳）
rg '#0xc2c\b'    full.asm     → 10 行，其中唯一 ldr w 形式 = 1002c2e94 ldr w0,[x8,#0xc2c]
r256_rel32.py 0x1002b87d4     → 仅 1 条伪命中 0x100aef2c4（aux=0xffffffff，非记录；同补证 20 结论）
校准：r256_rel32.py 0x1002b8ff4 → 真记录 0x100987c48（aux 0x40）+ 1 条伪命中 0x100ac7cbc
      r256_rel32.py 0x1002b87d4 → 0 真记录（该地址不是 async 入口，是续体）
```

**⇒ 补证 20 §五-2「`0x100987c28` 的调用者未定」闭合。**
**⇒ 附带更正**：补证 20 §五-2 建议「用 `adrp_index.txt` 反查 `100987000 + c28` 的成对 `ldp w?, w?` 模式」——实测**不存在**这种成对读；Swift 编译器只读 `+4`（aux），layout 字段不读。

---

## 二、B 线：`0x100223398` 的 arg3 = async 打包上下文的第 5 槽（`x26`），在 `0x1002230b8` 里当作「元素容器指针」用（闭合到载体层）

### B-1 参数从哪来（三步硬链）

**第 1 步：`0x100223398` 唯一的调用者 = async 续体 `0x1002b9014..0x1002b9054`（size 0x40）**

```asm
1002b9014  orr  x29, x29, #0x1000000000000000
1002b9028  ldp  x2, x3, [x22, #0x28]      ; x2 = ctx+0x28, x3 = ★arg3 = ctx+0x30
1002b902c  ldp  x0, x1, [x22, #0x18]      ; x0 = ctx+0x18, x1 = ctx+0x20
1002b9030  ldr  x20, [x22, #0x10]         ; 返回槽指针
1002b9034  mov  w4, #0xc8                 ; 限额 200
1002b9038  bl   0x100223398
1002b903c  str  x0, [x20]                 ; 结果数组写回调用方给的槽
1002b9040  ldr  x0, [x22, #0x8]           ; 返回地址
1002b9050  br   x0
```

**第 2 步：这些 ctx 槽由 async 入口 `0x1002b8ff4..0x1002b9014`（size 0x20）写入**

```asm
1002b8ff4  stp  x5, x6, [x22, #0x28]      ; ctx+0x28 = x5, ctx+0x30 = ★x6
1002b8ff8  stp  x3, x4, [x22, #0x18]      ; ctx+0x18 = x3, ctx+0x20 = x4
1002b8ffc  str  x0, [x22, #0x10]          ; ctx+0x10 = x0（返回槽）
1002b9000  adrp x0, 0x1002b9000
1002b9004  add  x0, x0, #0x14             ; resumeFn = 0x1002b9014
1002b9008  mov  x1, #0x0
1002b900c  mov  x2, #0x0
1002b9010  b    0x100977114               ; swift_task_switch(0x1002b9014, 0)
```
⇒ **`0x100223398` 的 arg0..arg3 = 函数 `0x1002b8ff4` 的 (x3, x4, x5, x6)**；`x1,x2` 被丢弃不用。函数 `0x1002b8ff4` 自己的 AF 记录 = **`0x100987c48`**（`rel=-7138388 → 0x1002b8ff4`, `aux=0x40`；`r256_rel32.py` 真命中）。

**第 3 步：`0x1002b8ff4` 的唯一调用点 = `0x1002c3164 b 0x1002b8ff4`（函数 `0x1002c30a8..0x1002c3168`, size 0xc0）**

```asm
1002c30d0  bl   0x1001bf3b0                        ; Book 元数据访问器
1002c30d8  ldrb w9, [x8, #0x50]                    ; VWT.flags
1002c30dc  add  x10, x9, #0x20
1002c30e0  bic  x27, x10, x9                       ; x27 = 0x20（对齐偏移）
1002c30e4  ldr  x8, [x8, #0x40]                    ; VWT.size（Book 的大小）
1002c30e8  add  x8, x8, x27
1002c30ec  add  x8, x8, #0x7
1002c30f0  and  x8, x8, #0xfffffffffffffff8        ; x8 = (Book.size + 0x27) & ~7 = Book 值结束处
1002c30f4  add  x9, x8, #0x17
1002c30f8  and  x9, x9, #0xfffffffffffffff8        ; x9 = (x8 + 0x17) & ~7  → +0x18/+0x20 槽
1002c30fc  ldp  x21, x23, [x20, #0x10]             ; 槽 A：16 B（x21,x23）
1002c3100  add  x8, x20, x8
1002c3104  ldp  x24, x25, [x8]                     ; 槽 B：Book 值之后 16 B（x24,x25）
1002c3108  ldr  x26, [x20, x9]                     ; 槽 C：8 B（★ x26 = arg3）
1002c310c  adrp x8, 0x100987000
1002c3110  ldr  w0, [x8, #0xc4c]                   ; = 记录 0x100987c48 的 aux = 0x40（校准：与 A-2 同法）
1002c3114  bl   0x1009770c0                        ; swift_task_alloc(0x40)
1002c311c  str  x0, [x22, #0x10]
1002c3120  adrp x9, 0x1000c6000
1002c3124  add  x9, x9, #0x3ac                     ; 父续体 0x1000c63ac
1002c3128  stp  x22, x9, [x0]
1002c312c  add  x3, x20, x27                       ; ★ x3 = self = Book 值（context+0x20）
1002c3130  mov  x0, x19
1002c3134  mov  x22, x8
1002c3138  mov  x1, x21
1002c313c  mov  x2, x23
1002c3140  mov  x4, x24
1002c3144  mov  x5, x25
1002c3148  mov  x6, x26                            ; ★★ arg3 就是这 8 字节
1002c3164  b    0x1002b8ff4
```

**因此 `0x100223398` 的 4 个参数在源级是**：
`0x100223398(Book, <16 字节值 (x24,x25)>, <8 字节值 x26>, limit: Int)`；
`x1:x2 = (x24,x25)` 就是补证 20 A-2 认定的 **needle String**（2 字 = Swift 小串/桥接串），而 **arg3 = x26 = 打包上下文里「Book 值之后第 16 B 之后」那一枚 8 字节槽**。

### B-2 arg3 在 `0x1002230b8` 里怎么用（决定性的字段证据）

`0x100223398` 内：`1002233bc stur x3,[x29,#-0xc0]` 存 arg3；命中后
```asm
100223678  ldur x20, [x29, #-0x88]        ; 输出缓冲（alloca）
100223680  mov  x0, x22                   ; = 命中 location
100223684  ldur x1, [x29, #-0xc0]         ; = ★arg3
100223688  bl   0x1002230b8               ; f(location, arg3, out)
```
`0x1002230b8`（size 0x2e0）正文（`r236_annot`，仅取关键行）：
```asm
1002230d8  mov  x27, x1                   ; ★ x27 = arg3
1002230e8  bl   0x1001bdce0               ; 元素类型元数据访问器
1002230f0  ldur x26, [x0, #-0x8]          ; x26 = 元素类型 VWT
100223174  ldr  x21, [x27, #0x10]         ; ★ arg3->+0x10 = 元素个数
100223178  cbz  x21, 0x1002232dc          ; 0 个 → 走空分支
100223180  ldrb w8, [x26, #0x50]          ; VWT.flags
100223184  add  x9, x8, #0x20
100223188  bic  x24, x9, x8               ; x24 = 0x20
100223190  add  x27, x27, x24             ; ★ arg3->+0x20 = 元素数组首址
100223198  ldr  x28, [x26, #0x48]         ; 元素 stride
1002231a8  mov  x20, x21                  ; 循环计数 = 元素个数
1002231c8  mov  x0, x27                   ; src = 数组元素
1002231cc  mov  x1, x25                   ; dst = 栈上元素临时
1002231d0  mov  x2, x26
1002231d4  bl   0x100029670               ; VWT[0x10] copy（按元数据拷贝一个元素）
1002231d8  ldrsw x8, [x19, #0x1c]         ; 元素类型 字段3 的偏移
1002231dc  ldr  x8, [x25, x8]             ; 元素的 field@0x1c
1002231e0  cmp  x8, x22                   ; 与 location 比
1002231e4  b.gt 0x1002231b0               ; field > location → 下一个元素
1002231e8  ldrsw x8, [x19, #0x20]         ; 元素类型 字段4 的偏移
1002231ec  ldr  x8, [x25, x8]
1002231f0  cmp  x8, x22
1002231f4  b.le 0x1002231b0               ; field <= location → 下一个元素
1002231bc  add  x27, x27, x28             ; 步进 = stride
1002231c0  subs x20, x20, #0x1
1002231c4  b.eq 0x10022325c               ; 全不匹配 → 尾分支
...
100223214  ldur x8, [x29, #-0x58]         ; = 元素类型 VWT
100223218  ldr  x20, [x8, #0x38]          ; VWT[0x38] = storeEnumTagSinglePayload（VWT 槽位）
100223228  mov  x3, x19                   ; x3 = 元素类型元数据
10022322c  blr  x20
```

**中文解释（事实层）**：`0x1002230b8` 把 arg3 当成一个**「内联元素容器」指针**：
- `[arg3+0x10]` = 元素个数；
- `arg3+0x20` 起是元素数组（首址偏移 = `(VWT.flags+0x20)&~flags` = 0x20）；
- 元素 stride 取元素类型 VWT 的 `+0x48`（stride）；
- 元素类型元数据访问器 = `0x1001bdce0`（补证 20 §A-3 已记录为 **`TextBlock`** 的访问器 → 描述符 `0x1009d8ecc`，本节 §四 复核）；
- 匹配判据 = `元素.field@meta+0x1c <= location < 元素.field@meta+0x20`（即「元素覆盖该 location 的区间」）；
- 找到后把元素 take 出来并调 VWT 槽位的函数（`VWT[0x38]`，参数 `w1=0,w2=1,x3=metadata`）。

⇒ **arg3 是「一串按位置排序的区间元素（元素类型 = `TextBlock` 系）」的持有者指针**；调用点 `0x100223398(location)` 的语义与它配套：**「给定全书字符偏移，找到覆盖它的那个 TextBlock」**。
⇒ 与补证 20 A-1「`0x100223398` = 全书子串检索」的关系：它用 arg3 来**给每个命中算 chapterTitle**（命中位置 → TextBlock → 章节标题），这正是补证 20 里 `0x100223774..0x1002237cc` 构造 `BookTextSearchResult.chapterTitle` 之前的那一段（`xh=0x1002236ac stur x2,[x29,#-0x98]` 存 highlightLocation）。

---

## 三、C 线：`0x10019c810` 语义闭合 —— `localizedStringForKey:value:table:` 包装（含 `zh-Hans` 短路）

### C-1 三段原文

**(1) 语言判别：与 `"zh-Hans"` 比较**
```asm
10019c854  mov  x27, #0x687a                     ; 小端字节 'z','h'
10019c858  movk x27, #0x482d, lsl #16            ; '-','H'
10019c85c  movk x27, #0x6e61, lsl #32            ; 'a','n'
10019c860  movk x27, #0x73,   lsl #48            ; 's'
        → x27 = 0x0073_6e61_482d_687a, 内存字节 = 7a 68 2d 48 61 6e 73 = "zh-Hans"
10019c864  adrp x8, 0x100bd8000
10019c868  ldr  x23, [x8, #0xc48]                ; 全局语言/本地化对象
10019c8c4  ldrb w26, [x23, #0x10]                ; 该对象的一个 UInt8 字段
10019c8f8  ldr  x21, [x23, #0x18]                ; 该对象的一个 String 字段
10019c904  mov  x1, x26
10019c908  bl   0x10018aafc                      ; f(String, UInt8) -> String（语言标识规范化）
10019c91c  cmp  x20, x27
10019c924  ccmp x26, x8, #0x0, eq                ; 与 "zh-Hans" 逐字比（小串快比较）
10019c928  b.eq 0x10019c948                      ; ★ 相等 → 短路：直接返回入参 A
10019c940  bl   0x100975ea8                      ; $ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF
10019c944  tbz  w0, #0x0, 0x10019c980            ; ★ 不等 → 走 Bundle 查找
```

**(2) 短路返回入参 A**
```asm
10019c948  mov  x0, x25                          ; x25 = 入参 x1（String A 的第 2 字）
10019c94c  bl   0x100976d18                      ; swift_bridgeObjectRetain
10019c958  mov  x0, x24                          ; ★ 返回 (x24, x25) = 入参 (x0, x1) 原值
10019c95c  mov  x1, x25
```

**(3) 否则问 `Bundle` 要本地化串**
```asm
10019c990  adrp x8, 0x100b72000
10019c994  ldr  x24, [x8, #0xa70]                ; 全局「本地化上下文」对象
10019c998  ldr  x8, [x24, #0x10]
10019c9a0  cbz  x8, 0x10019cab0
10019c9c8  bl   0x10018c6c0                      ; 该对象上的查表 -> (index, found)
10019c9d0  ldr  x8, [x24, #0x38]
10019c9d4  ldr  x8, [x8, x0, lsl #3]             ; 从 bundle 数组取 Bundle
10019c9dc  mov  x20, x0                          ; x20 = Bundle（retained）
...
10019ca14  mov  x0, x22 ; mov x1, x24 ; bl 0x100974948   ; String → NSString（参数 = key）
10019ca2c  mov  x0, x19 ; mov x1, x25 ; bl 0x100974948   ; String → NSString（参数 = value）
10019ca3c  mov  x0, #0x6f4c ; movk #0x6163,lsl16 ; movk #0x696c,lsl32 ; movk #0x617a,lsl48
10019ca4c  mov  x1, #0x6c62 ; movk #0x65,lsl16 ; movk #0xeb00,lsl48
        → 小串 = 字节 4c 6f 63 61 6c 69 7a 62 6c 65（count=0x0b=11）= "Localizable"
10019ca58  bl   0x100974948                      ; → NSString "Localizable"
10019ca60  adrp x8, 0x100b64000
10019ca64  ldr  x1, [x8, #0xee8]                 ; ★ SEL
10019ca68  mov  x0, x20                          ; self = Bundle
10019ca6c  mov  x2, x21                          ; key NSString
10019ca70  mov  x3, x19                          ; value NSString
10019ca74  mov  x4, x22                          ; table = "Localizable"
10019ca78  bl   0x100976964                      ; objc_msgSend
10019ca9c  bl   0x10097496c                      ; NSString → String
```
**SEL 解名**（`slot_decode` + 直读 ASCII）：
```text
0x100b64ee8  rebase 0x100ab73fd   →  ASCII "localizedStringForKey:value:table:"
```

**中文解释**：`0x10019c810` = **「本地化取串」包装**：
- 若当前本地化对象（全局 `0x100bd8c48`）的语言标识 == **`zh-Hans`** → **直接返回第 1 个入参串（x0:x1）**；
- 否则 → 从全局 bundle 数组取 Bundle，调 `-[NSBundle localizedStringForKey:value:table:]`，`table="Localizable"`，返回结果（桥回 Swift String）。
- 与补证 17 的定性（本地化助手）一致，本轮把它**升级到逐指令证据**：selector 原文、table 常量原文、比较常量原文三条都在上面。

**因此补证 20 §A-4 里 0x100223724..0x100223748 那段「无 TextBlock 时」的调用应读作**：
```asm
100223724  mov  x0, #0xade6 ; movk #0xe6a3,lsl16 ; movk #0x8796,lsl32   ; A = "正文"（6 B）
100223730  mov  x1, #-0x5a00000000000000                                 ; count 标志 0xA6 = 0xE0|6
100223734  mov  w2, #0x6554 ; movk w2, #0x7478, lsl #16                  ; B = "Text"（4 B）
10022373c  mov  x3, #-0x1c00000000000000                                 ; count 标志 0xE4 = 0xE0|4
100223740  mov  x4, #0x0 ; mov  x5, #0x0                                 ; 第 3 个串 = 空
100223748  bl   0x10019c810
```
⇒ **「系统语言是 zh-Hans 就显示 `正文`，否则显示 `Text`（走 Localizable.strings 的 value 查找）」**，即源码形态 `String(localized: "Text", defaultValue: "正文")` 一类；**这就闭合了补证 20 §五-5**（不再是「拼接/取属性/日志前缀」三选一）。

---

## 四、D 线：`0x1002b87d4` 两处 `lazyGetMeta` 目标类型（补证 20 §五-7）—— 已解出

| 现场 | cache / typeref | typeref 记录原文（hex） | 解出 |
|---|---|---|---|
| `1002b885c`（紧跟 `bl 0x1001bf3b0` = Book 访问器之后） | cache `0x100b6e650` + typeref `0x10097e4f0` | `02 bf d2 12 00 53 67` | 符号引用（kind 2 / Direct）→ GOT → 上下文描述符 **`Book`**，后缀 `53 67` = **`Sg`** = `Optional` ⇒ **`Book?`** |
| `1002b889c`（`BookTextSearchView` 字段偏移之后、`State.wrappedValue` 之前） | cache `0x100b7cac0` + typeref `0x10097ed10` | `02 1f ed 0b 00 79 02 59 b0 0b 00 53 67 47` | 符号引用 → **`_$s7SwiftUI5StateVMn`**（`SwiftUI.State` 名义类型），`79`('y') 起是泛型实参、第二个符号引用见下、`53 67` = `Sg`、`47`('G') 闭括号 ⇒ **`SwiftUI.State<…?>`** |

（`r172_symref.rec()` 原文：`0x10097e4f0 … symref (2,'0x12d2bf',(…('rebase',…,'Book')),'53 67')`；`0x10097ed10 … symref (2,'0xbed1f',(…('bind','_$s7SwiftUI5StateVMn')),'79 02 59 b0 0b 00 53 67 47')`。）
第二处泛型实参（`79` 之后的 `02 59 b0 0b 00`）见 §五-1 未证实项，但**主体类型已定为 `SwiftUI.State<T?>`**，与 `0x1002b77c4` 里的 `lazyGetMeta(cache 0x100b787d0, typeref 0x100987c38)`（= `State<[BookTextSearchResult]>`，补证 19/20）是**同一个 `@State` 家族**。

---

## 五、E 线：补证 19 §四 未证实 5/6/7 与补证 20 §五 的收口

### E-1 补证 19 §四-7「`0x1002c30a8` 读 5 个字 vs 捕获描述符 4 个捕获类型」—— **闭合：确实是 4 个捕获，5 只是字的个数**

`0x1002c30a8..0x1002c3168`（size 0xc0）的上下文布局（由 §二 B-1 第 3 步原文逐个算出）：

| 上下文偏移 | 内容 | 读法（原文） | 占字 |
|---|---|---|---|
| `+0x00` | 父上下文 | `1002c3128 stp x22, x9, [x0]` 写入 | 1 |
| `+0x08` | 父续体 `0x1000c63ac` | 同上 | 1 |
| `+0x10` | **捕获 #1**（16 B） | `1002c30fc ldp x21, x23, [x20, #0x10]` | 2 |
| `+0x20` | **捕获 #2 = `Book` 值**（按值内联，大小 = `Book` VWT.size） | 不算进寄存器：`1002c312c add x3, x20, x27`（x27 = `(flags+0x20)&~flags` = 0x20）当 **self 指针**传 | — |
| `+ ((S+0x27)&~7)` | **捕获 #3**（16 B） | `1002c30f0 and x8,x8,#~7` + `1002c3100 add x8,x20,x8` + `1002c3104 ldp x24, x25, [x8]` | 2 |
| `+ 上述 + 0x10` | **捕获 #4**（8 B） | `1002c30f4 add x9,x8,#0x17` / `1002c30f8 and x9,x9,#~7` / `1002c3108 ldr x26, [x20, x9]` | 1 |

**中文解释**：`2 + 2 + 1 = 5` 只是「进寄存器的**字**数」；按**值**数是 4 个：`(16 B)`、`Book`、`(16 B)`、`(8 B)`。其中 `Book` 因为是「按值内联的大结构体」，直接把 `context+0x20` 的地址当 self（`x3`）传下去，**不占通用寄存器**。⇒ 与捕获描述符 `0x100ac01f0` 的 `NumCaptureTypes = 4` **完全一致**，不存在「变长尾」或长度不匹配；补证 19 §四-7 结案（这种「一个捕获 16 B 占 2 字」的解释正是当时列出的两种可能之一）。

### E-2 补证 19 §四-6「`x0 = x22+0x10` 的用途」—— **闭合：是间接返回（sret）指针，经上下文槽透传**

事实链（全部原文）：
```asm
; 0x1002c30a8 入口
1002c30c8  mov  x19, x0                 ; 入参 x0 只做保存
1002c3130  mov  x0, x19                 ; 原样喂给 0x1002b8ff4 的 x0
; 0x1002b8ff4（async 入口）
1002b8ffc  str  x0, [x22, #0x10]        ; 存进上下文 +0x10
; 0x1002b9014（续体）
1002b9030  ldr  x20, [x22, #0x10]       ; 取回
1002b9038  bl   0x100223398             ; 调用（返回数组在 x0）
1002b903c  str  x0, [x20]               ; ★ 把返回值写到 *(上下文+0x10 里的指针)
```
**中文解释**：`x0` 从头到尾**只被存储与回传**，最后落在 `str x0,[x20]`（把 `0x100223398` 返回的数组写进那个地址）——这是 Swift `swiftcc` 的**间接返回（sret）**约定：返回值太大时由调用方给一块缓冲，指针放 `x0`。⇒ 补证 19 §四-6 的「并非盒而是 ctx+0x10」应读作「**调用方的 ctx+0x10 就是它给这一层调用准备的返回值缓冲**」（`0x100168cc4` 那一层的 `x0 = x22+0x10` 即此）。

### E-3 补证 19 §四-5「`0x1002b78b0` 之后的 `lazyWitnessTable`」—— **调用形状闭合，协议身份未证实**

```asm
1002b7898  adrp x21, 0x100b76000
1002b789c  add  x21, x21, #0x60        ; x21 = 0x100b76060（[BookTextSearchResult] 的 lazyGetMeta cache）
1002b78a0  adrp x22, 0x100984000
1002b78a4  add  x22, x22, #0xf20       ; x22 = 0x100984f20（typeref = [BookTextSearchResult]）
1002b78a8  mov  x0, x21
1002b78ac  mov  x1, x22
1002b78b0  bl   0x1000260c8            ; lazyGetMeta(cache, typeref) → x23 = Array<BookTextSearchResult> 元数据
1002b78d8  adrp x0, 0x100b78000
1002b78dc  add  x0, x0, #0x9a8         ; cache 0x100b789a8
1002b78e0  adrp x3, 0x100b1c000
1002b78e4  ldr  x3, [x3, #0xb68]       ; ★ x3 = GOT 0x100b1cb68 → bind _$sSayxGSksMc
1002b78e8  mov  x1, x21
1002b78ec  mov  x2, x22
1002b78f0  bl   0x100029b60            ; lazyWitnessTable(cache, metaCache, typeref, 一致性描述符) → x21
1002b78f8  adrp x0, 0x100b78000
1002b78fc  add  x0, x0, #0x9a0         ; cache 0x100b789a0
1002b7900  adrp x2, 0x100987000
1002b7904  add  x2, x2, #0xf48         ; typeref 0x100987f48
1002b7908  mov  x1, x26                ; x26 = 0x1002c5a64（BookTextSearchResultRow 访问器，见 1002b78cc/1002b78d4）
1002b790c  bl   0x100026200            ; lazyConformance(...) → x22
1002b7954  mov  x6, x21                ; ★ 见证表 → ForEach.init 的 x6
1002b7958  mov  x7, x22                ; 一致性 → x7
1002b795c  bl   0x100974264            ; $s7SwiftUI7ForEachVAA7Element_2IDQZRs_AA4ViewR0_s12IdentifiableADRpzrlE_7contentACyxq_q0_Gx_q0_AIctcfC
```
**中文解释**：`lazyWitnessTable` 的 4 个实参本轮全部落定：cache `0x100b789a8`、`metaCache/typeref` = `[BookTextSearchResult]` 那一对、第 4 个 = GOT `0x100b1cb68` 的 bind 串 **`_$sSayxGSksMc`**（stdlib 的「`Array<T>` 对 k 码协议」一致性描述符）；结果作为 `ForEach.init` 的 x6（见证表）传入。
**协议身份仍未证实**（本机无 swift-demangle，`_$sSayxGSksMc` 的 k 码无法在本镜像内解成文字）。可查的同族 bind 串（`IMPORTS` 过滤 `SayxG`，18 条）里与「集合/序列」沾边的有 `_$sSayxGSTsMc`、`_$sSayxGSksMc`、`_$sSayxGSKsMc`、`_$sSayxGSmsMc`、`_$sSayxGSMsMc`、`_$sSayxGSlsMc`，**光看字母无法区分**，所以不改「是 Sequence 还是 RandomAccessCollection」的定性（见 §八-2）。

---

## 六、更正

1. **更正补证 20 §B-4 及 B 线结论中的「读 `self.@State (State<[BookTextSearchResult]>)` 的 wrappedValue」**。
   实测 `0x1002b889c` 那处 `lazyGetMeta` 的类型是 **`SwiftUI.State<Book?>`**，不是 `State<[BookTextSearchResult]>`。证据：
   ```asm
   1002b8834  bl   0x1001bf3b0                     ; Book 元数据访问器
   1002b883c  ldur x26, [x0, #-0x8]                ; x26 = Book 的 VWT
   1002b8850  bl   swift_task_alloc                ; 给 Book 值开缓冲（存 ctx+0xa0）
   1002b885c  adrp x0, 0x100b6e000 / 1002b8860 add x0,x0,#0x650   ; cache 0x100b6e650
   1002b8864  adrp x1, 0x10097e000 / 1002b8868 add x1,x1,#0x4f0   ; typeref 0x10097e4f0 = Book?
   1002b886c  bl   0x1000260c8                     ; lazyGetMeta → Optional<Book> 元数据
   1002b8880  bl   swift_task_alloc                ; 给 Optional<Book> 开缓冲（x23）
   1002b888c  bl   0x1002acb1c                     ; BookTextSearchView 元数据
   1002b8898  ldrsw x25, [x0, #0x44]               ; 字段偏移（向量项 +0x44）
   1002b889c  adrp x0,0x100b7c000 / 1002b88a0 add x0,x0,#0xac0    ; cache 0x100b7cac0
   1002b88a4  adrp x1,0x10097e000 / 1002b88a8 add x1,x1,#0xd10    ; typeref 0x10097ed10 = State<Book?>
   1002b88ac  bl   0x1000260c8                     ; lazyGetMeta → State<Book?> 元数据
   1002b88b0  add  x20, x20, x25                   ; self + 字段偏移 = @State 字段地址
   1002b88b4  mov  x8, x23                         ; 间接返回槽 = Optional<Book> 缓冲
   1002b88b8  bl   0x1009740e4                     ; SwiftUI.State.wrappedValue.getter
   1002b88c0  ldr  x20, [x26, #0x30]               ; Book.VWT[0x30] = getEnumTagSinglePayload
   1002b88c4  mov  x0, x23 / w1=#1 / x2=x24 / blr x20
   1002b88d4  cmp  w0, #0x1                        ; ★ 判 Optional 是否为 nil
   ```
   ⇒ 这一段是 **`self.book`（`@State var book: Book?`）的取值 + nil 判定**；而 `State<[BookTextSearchResult]>` 是 `0x1002b77c4` 读的**另一个字段**（`typeref 0x100987c38`，`ldrsw x8,[x0,#0x40]`）。两个字段偏移向量项相邻（0x40 / 0x44）。
2. **更正补证 20 §五-2 给的方法建议**（「用 `adrp_index.txt` 反查 `100987000 + c28` 的成对 `ldp w?, w?`」）：实测**不存在**成对读。本镜像里对记录 `0x100987c28` 的访问只有 `0x1002c2e94 ldr w0,[x8,#0xc2c]`（只读 `aux`，见 §一 A-4）；`rel` 字段无人读。
3. **补证 20 §五-7 闭合**（两处 `lazyGetMeta` 目标类型已解出，见 §四）。
4. **补证 20 §五-5 闭合**（`0x10019c810` 语义已定名，见 §三）。
5. **补证 19 §四-7 闭合**（4 捕获，见 §E-1）；**§四-6 闭合**（sret，见 §E-2）。
6. **补强（非更正）补证 20 §A-1 的「`x3` 未定」**：`0x100223398` 的 `x3` = async 打包上下文第 5 槽 `x26`（§二）；它在 `0x1002230b8` 里被当作「区间元素容器指针」，容器元素类型访问器 = `0x1001bdce0`（补证 20 已定名 `TextBlock`）。

---

## 七、本轮新确定的常量表（可直接引用）

| 项 | 值 / 地址 | 原文或语义 |
|---|---|---|
| AF 记录 `0x100987c28` | `rel=-7140592 → 0x1002b8738`, `aux=0x110` | 字节 `10 0b 93 ff 10 01 00 00`；aux 由 `1002c2e94` 读 |
| AF 记录 `0x100987c30` | `rel=-7097848 → 0x1002c2e38`, `aux=0x20` | 字节 `18 b3 93 ff 20 00 00 00`；由 `1002b5f7c` 物化 |
| AF 记录 `0x100987c48` | `rel=-7138388 → 0x1002b8ff4`, `aux=0x40` | 字节 `ac 13 93 ff 40 00 00 00`；aux 由 `1002c3110` 读 |
| AF 记录 `0x100987c50` | `rel=-7097256 → 0x1002c30a8`, `aux=0x20` | 字节 `58 b4 93 ff 20 00 00 00` |
| AF 记录 `0x100987c58` | `rel=-7138308 → 0x1002b9054`, `aux=0x30` | 字节 `fc 13 93 ff 30 00 00 00`（`0x1002b9054` 是继 `0x1002b9014` 之后的下一个函数） |
| typeref `0x10097e4f0` | mangled `02 bf d2 12 00 53 67` | 符号引用(→`Book`) + `Sg` ⇒ **`Book?`** |
| typeref `0x10097ed10` | mangled `02 1f ed 0b 00 79 02 59 b0 0b 00 53 67 47` | 符号引用(→`_$s7SwiftUI5StateVMn`) + `y` + 符号引用(→`Book`) + `Sg` + `G` ⇒ **`SwiftUI.State<Book?>`** |
| `0x1000c8334` | 内联的 `swift_task_create_commonImpl` | 见 §A-3 表 |
| SEL `0x100b64ee8` | rebase `0x100ab73fd` | `localizedStringForKey:value:table:` |
| table 常量（`10019ca3c..10019ca58`） | `0x617a_696c_6163_6f4c` / `0x00eb_0000_0000_656c62` | `Localizable`（11 B） |
| 语言常量（`10019c854..10019c860`） | `0x0073_6e61_482d_687a` | `zh-Hans`（7 B） |
| 父续体 | `0x1000c63ac` = `b 0x1000ad294`（size 0x4 跳板） | 被 `1002c2ea8`/`1002c3124` 两个 await 点共用 |
| stub 名（`stubmap.json`） | `0x1009770c0` `swift_task_alloc`、`0x1009770cc` `swift_task_create`、`0x100977114` `swift_task_switch`、`0x100976ca0` `swift_allocObject`、`0x100976d84` `swift_deallocObject`、`0x100977030` `swift_release`、`0x100977048` `swift_retain`、`0x1009750d4` `Task.isCancelled`、`0x1009740e4` `SwiftUI.State.wrappedValue.getter` | 本轮全部逐一核对 |

---

## 八、未证实 / 待验证

1. **arg3 的「源码类型名」**：载体链已闭合到「打包上下文第 5 槽 → `0x1002230b8` 里当容器指针（`+0x10` 计数 / `+0x20` 元素区 / stride 取元素 VWT[0x48] / 元素类型访问器 `0x1001bdce0`）」，但**这个容器在源码里叫什么**（是 `Book.pages`/`Book.textBlocks` 这类数组，还是某个分页结果结构）**未证实**：镜像无 mangled 名可读，且该 8 字节值是「捕获」而不是有符号名的类型。
2. **`_$sSayxGSksMc` 的协议身份**（§E-3）：无 swift-demangle；同族 6 个候选串无法靠字母区分。可用的间接推断只有「它是 `ForEach.init` 唯一的 Data 见证表，而该 init 的泛型签名要求 `Data : RandomAccessCollection`」——**标为推断，不写成结论**。
3. **`0x1002b5c40`（`swift_task_create` 发起者）的上游**：`r256_rel32.py 0x1002b5c40` = 0 命中（它不是某个 AF 记录的目标），本轮未追它由谁调用。
4. **`0x1002b8ff4` 的 `x1/x2` 语义**：该 async 入口只存 `x3..x6`（`stp` 两对）+ `x0`，`x1/x2` 被丢弃（`0x1002c3138 mov x1,x21` / `0x1002c313c mov x2,x23` 传了但没被存），说明它们在该函数里未使用（很可能是被 `0x100223398(x0,x1,x2,x3)` 里 `x1:x2` 覆盖前的旧值）；本轮未逐条核对这 2 个寄存器的死值来源。
5. **`0x10019c810` 第 3 个串 `(x4,x5) = (0,0)` 时的那条分支**（`10019c9f8 cbnz x21` 不跳 → `mov x22,x19; mov x24,x25`，把 `(x2, x1)` 当一个 String 用）：本轮未逐指令核完它到底是「空 table 的降级路径」还是别的（该分支在本镜像的 2 个调用点都取这个方向，`100223740 mov x4,#0; mov x5,#0`）。**待验证**。
6. **补证 19 §四-1（`TargetCaptureDescriptor` 是否就是槽的运行时类型）与 §四-4（`0x1002b77c4` 是否 `View.body` 见证）** 本轮未涉及，不改。

---

## 九、附：脚本与关键 dump

**本轮新增脚本（`/tmp/txtr/`）**
- `r256_adrpadd.py <target>`：扫 `adrp xN,page` + `add xD,xN,#off` 同寄存器配对；用于「某绝对地址是否被物化」。
- `r256b_offuse.py <target>`：扫「adrp 设页基址 → 后续 `[xN,#off]` / `,xN,` 使用」；用于「记录的 +4（aux）有没有被读」。
- `r256_rel32.py <target>...`：numpy 全文件扫 `{int32 rel; uint32 aux}`，判据 `recva + s32(recva) == target`。
- `r256_fn.py <addr>`：r176 区间查询（`bisect`，注意 json 里条目可能是 int 也可能是 str）。
- 原始字节核对：`dd if=… skip=$((0x2c2e38)) count=0xb0` + `objdump -D -b binary -m aarch64 --adjust-vma=0x1002c2e38`（`/tmp/txtr/r256_c2e38.bin`，110 行，与 `r236_annot` 输出逐条一致）。

**关键 dump 落盘（可用 `r236_annot` 原址复算）**
```text
r236_annot 1002c2e38  → 0x1002c2e38..0x1002c2ee8 size 0xb0  （§一 A-2 全部原文）
r236_annot 1002c2e38 的 objdump 原始对照 → /tmp/txtr/r256_c2e38.bin
r236_annot 1002b8738  → 0x1002b8738..0x1002b87d4 size 0x9c  （async 入口：x3→ctx+0x60, x4/x5→ctx+0x68, MainActor 切换, task_switch 0x1002b87d4）
r236_annot 1002b9014  → 0x1002b9014..0x1002b9054 size 0x40  （0x100223398 的唯一调用者）
r236_annot 1002b8ff4  → 0x1002b8ff4..0x1002b9014 size 0x20  （arg 打包 + task_switch 0x1002b9014）
r236_annot 1002c30a8  → 0x1002c30a8..0x1002c3168 size 0xc0  （捕获 4 值的拆包 + b 0x1002b8ff4）
r236_annot 1002230b8  → 0x1002230b8..0x100223398 size 0x2e0 （arg3 的字段用法）
r236_annot 10019c810  → 0x10019c810..0x10019cb08 size 0x2f8 （本地化取串，247 条指令）
r236_annot 1000c8334  → 0x1000c8334..0x1000c85d0 size 0x29c （swift_task_create_commonImpl 内联体）
r236_annot 1002b8840:1002b88d8                        （两处 lazyGetMeta 现场）
r236_annot 1002b7894:1002b7960                        （lazyWitnessTable → ForEach.init）
```

**扫描输出原文**
```text
r256_adrpadd.py 0x100987c28  → total 0
r256b_offuse.py 0x100987c28  → total 0
r256_rel32.py 0x1002b8ff4 0x1002b8ecc 0x1002b5c40 0x1002b87d4 0x1002b9014 →
  target 0x1002b8ff4 : 2 hits
     rec 0x100987c48  rel=-7138388  aux=0x40   bytes=ac1393ff40000000   ← 真记录
     rec 0x100ac7cbc  rel=-8449224  aux=0xff7f1394 bytes=38137fff94137fff  ← 噪声
  target 0x1002b8ecc : 1 hits  rec 0x100aef39c  aux=0xffffffff （伪）
  target 0x1002b5c40 : 0 hits
  target 0x1002b87d4 : 1 hits  rec 0x100aef2c4  aux=0xffffffff （伪，同补证 20）
  target 0x1002b9014 : 0 hits
记录字节核对（fileoff = vaddr-0x100000000）：
  0x100987c28 10 0b 93 ff 10 01 00 00  → rel -7140592 → 0x1002b8738, aux 0x110
  0x100987c30 18 b3 93 ff 20 00 00 00  → rel -7097848 → 0x1002c2e38, aux 0x20
  0x100987c48 ac 13 93 ff 40 00 00 00  → rel -7138388 → 0x1002b8ff4, aux 0x40
  0x100987c50 58 b4 93 ff 20 00 00 00  → rel -7097256 → 0x1002c30a8, aux 0x20
  0x100987c58 fc 13 93 ff 30 00 00 00  → rel -7138308 → 0x1002b9054, aux 0x30
typeref 解名（r172_symref）：
  0x10097e4f0 namePtr 0x1009eb0e8 raw 02 bf d2 12 00 53 67
     symref@+0 kind=2 val=0x12d2bf → (rebase 上下文描述符 'Book') ; +5 = 'S' 'g'
  0x10097ed10 namePtr 0x100a5d348 raw 02 1f ed 0b 00 79 02 59 b0 0b 00 53 67 47
     symref@+0 kind=2 val=0xbed1f → (bind '_$s7SwiftUI5StateVMn')
     +5 = 'y' ; symref@+6 kind=2 val=0xbb059 → (rebase 描述符 'Book')
     +11 = 'S' 'g' ; +13 = 'G'
GOT 槽：
  0x100b64ee8 rebase 0x100ab73fd → ASCII "localizedStringForKey:value:table:"
  0x100b1cb68 bind  '_$sSayxGSksMc'
IMPORTS 里 'SayxG' 同族 18 条，集合/序列相关者：
  _$sSayxGSTsMc / _$sSayxGSksMc / _$sSayxGSKsMc / _$sSayxGSmsMc / _$sSayxGSMsMc / _$sSayxGSlsMc
```

**r176 区间（本轮用到的函数边界，全部来自 `/tmp/txtr/r176_fstarts.json`）**
```text
0x1002b8738 size 0x9c    0x1002b87d4 size 0x404
0x1002b8ecc size 0xd0    0x1002b8f9c size 0x58    0x1002b8ff4 size 0x20
0x1002b9014 size 0x40    0x1002b9054 size 0x94
0x1002c2e38 size 0xb0    0x1002c30a8 size 0xc0
0x1002b5c40 size 0x47c
0x1002230b8 size 0x2e0   0x100223398 size 0x568
0x10019c810 size 0x2f8   0x1000c8334 size 0x29c   0x1000c63ac size 0x4
```
