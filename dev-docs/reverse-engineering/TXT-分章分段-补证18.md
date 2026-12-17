# TXT 分章分段 补证 18 —— `0x100243054` 四个调用点的返回值数据流

> 目标（窄范围）：`0x10021ebac` 的 4 个调用点，逐个追 `[TextBlock]` 返回值：接到哪个寄存器、写进哪个对象的哪个槽（或进入哪个函数的第几个入参）、后续被谁消费；每个 call site 给出前后 ≤20 条指令 + 归因。
> 证据基线：`/tmp/txtr/full.asm`（2,477,266 条指令，pc=vaddr）、`/tmp/txtr/Payload/txt-reader.app/txt-reader`、`stubmap.json`（1,860 个 stub 名）。
> 本轮新建的辅助索引：`/tmp/txtr/idx.bin`（每 200 条指令一个 (vaddr, fileoff) 锚点）、`/tmp/txtr/win.py`（窗口反汇编）、`/tmp/txtr/rng.py`（区间反汇编 + bl 目标符号注释）、`/tmp/txtr/rb.py`（按 vaddr 读原始字节 / 解 Swift relative-pointer 记录）、`/tmp/txtr/xref.py`（adrp+add/ldr 交叉引用扫描）。
> 未使用 r2 批量命令，全部为 Python 流式读取 `full.asm`。

---

## 0. 结论先行（四条，全部有指令证据）

|#|调用点|返回值去向（寄存器级）|最终归宿|证据强度|
|---|---|---|---|---|
|1|`0x10021eb5c`（函数 `0x10021e9a0`）|`x0 → x19`，随后 `mov x0,x19; bl swift_bridgeObjectRelease`|**直接释放丢弃**；函数随即 `ret`（`x0` 未再被赋值）|已闭合|
|2|`0x1002bb430`（函数 `0x1002bacbc`，async）|`x0 → x25`，随后 `str x25,[x23,x20]`，`x20 = ldrsw [metadata_T+0x30]`，`x23 = [x22+0x88]`（async 上下文槽），且 `x23` 在同段被 `initializeWithCopy(dest=x23, src=x21)` 当作值存储基址|写入 **async 上下文槽 `+0x88` 所指对象/缓冲**、偏移 `[metadata_T+0x30]`（T 名字未还原，见「未证实」）|写入指令已闭合；槽语义未证实|
|3|`0x1002d53ec`（函数 `0x1002d5398`，resume 函数）|`x0 → x20`，随后 `str x20,[x21]`；`x21 = [x22+0x48]`|写入 **async 上下文槽 `+0x48` 指向的结果槽**（该指针由挂起点 `0x1002d5380 stp x0,x3,[x22,#0x48]` 保存），然后 `ldr x0,[x22,#8]; br x0` 尾跳恢复|已闭合到「await 结果槽」层|
|4|`0x10035df40`（函数 `0x10035db80`，async）|`x0 → x24`；`x24` 被 ①错误路径释放 ②条件传入 `0x10021a898` ③无条件传入 `0x1001b8af4(x24, 0x8000)`；`x24` 本身最终写入 `PreparedTXTReader.blocks`（字段 idx4），`0x1001b8af4` 的返回值写入 `PreparedTXTReader.paginationBlocks`（字段 idx5）|**`PreparedTXTReader` 结构体两个字段**（经 sret `x8` 返回给调用者）|已闭合|

配套新事实：`TextBlock` 9 字段名本轮完整还原（见 §6.1）；`PreparedTXTReader` 10 字段表本轮完整还原（见 §6.2），`blocks`/`paginationBlocks` 两个字段类型都是 `[TextBlock]`。

---

## 1. 基线与共用事实

### 1.1 `0x10021ebac` 的形参（四个调用点共用）

`0x10021ebac` prologue（`0x10021ebac`–`0x10021ebe0`）：

```asm
0x10021ebac  stp x28,x27,[sp,#-0x60]!
...
0x10021ebcc  mov x20, x5
0x10021ebd0  mov x25, x4
0x10021ebd4  mov x22, x3          ; x3 = 指向 0x38 字节结构体的指针，随即被复制到被调帧
0x10021ebd8  mov x23, x2
0x10021ebdc  mov x19, x1
0x10021ebe0  mov x28, x0
0x10021ebf4  ldp x10,x8,[x3]      ; 复制 [x3+0x00..0x37] 到本地帧
```

即 6 个入参：`x0,x1,x2` 三个可直接观测的字（x2 被 `swift_bridgeObjectRelease` 释放 → 是拥有型 Swift 引用/字符串）、`x3` = 0x38 字节结构体入参、`x4`、`w5`。

**四个调用点对 `x3`/`x4`/`w5` 的取值差异（本轮新证）：**

|调用点|`x3`（0x38 字节结构体）|`x4`|`w5`|
|---|---|---|---|
|`0x10021eb5c`|`x29-0x80`，调用前被 `stp q0,q0 / stur q0 / stur xzr` 清零 56 字节|`x19`（函数第二形参）|**0**|
|`0x1002bb430`|`x22+0x10`，调用前清零 56 字节|0|**1**|
|`0x1002d53ec`|`x22+0x10`，调用前清零 56 字节|0|**1**|
|`0x10035df40`|`x29-0x90`，由 `0x10035def4..0x10035df10` 填入 0x38 字节（非全零，见 §5）|0|**1**|

（事实：四个点都向 `0x10021ebac` 传了一个 0x38 字节结构体；前三个是全零，第四个是实参 `x2` 解构后的字段集合。）

### 1.2 `[TextBlock]` 的构造链（承 16/17 轮）

`0x100243054 → 0x10021ebac`（写 `Documents/UserData/textBlocks/<UUID>-v12.json` 并原样返回）、`0x100242d58` 用 `0x1001bdce0`（TextBlock metadata accessor）构造数组。本轮不重复。

---

## 2. 调用点 1：`0x10021eb5c`（函数 `0x10021e9a0`，524 字节，非 async）

函数起点 `0x10021e9a0`，终点 `0x10021eba8`（`0x10021ebac` 之前）。**全函数只有 1 处对 `0x10021ebac` 的调用**。

### 2.1 指令序列（call site 前 24 条 / 后 13 条，含符号注释）

```asm
0x10021eafc  bl   0x1009769dc          ; objc_release_x23
0x10021eb00  b    0x10021eb78
0x10021eb04  adrp x1, 0x100b6d000      ; ┐ x1/x2 = 泛型/类型化辅助实参
0x10021eb08  add  x1, x1, #0x5e0       ; │
0x10021eb0c  adrp x2, 0x10097a000      ; │
0x10021eb10  add  x2, x2, #0x300       ; ┘
0x10021eb14  mov  x0, x22
0x10021eb18  bl   0x100029a38          ; destroy：`0x100029a38(x0=值, x1/x2=类型记录)` 内 `bl 0x1000260c8` 取元数据后走 VWT[+0x08]
0x10021eb1c  adrp x8, 0x100b75000
0x10021eb20  ldr  x8, [x8, #0x468]     ; 字段偏移（全局相对偏移槽）
0x10021eb24  add  x8, x23, x8          ; x23 = 0x10021b3ac(x21) 返回的对象
0x10021eb28  ldp  x20, x22, [x8]       ; 从该对象取出两个字 → x20, x22
0x10021eb2c  movi.16b v0, #0x0         ; ┐
0x10021eb30  stp  q0, q0, [x29, #-0x80]; │ 清零 56 = 0x38 字节
0x10021eb34  stur q0, [x29, #-0x60]    ; │ （x3 实参结构体）
0x10021eb38  stur xzr, [x29, #-0x50]   ; ┘
0x10021eb3c  mov  x0, x22
0x10021eb40  bl   0x100976d18          ; swift_bridgeObjectRetain(x22)
0x10021eb44  sub  x3, x29, #0x80       ; ┐
0x10021eb48  mov  x0, x21              ; │ x0 = x21
0x10021eb4c  mov  x1, x20              ; │ x1 = x20
0x10021eb50  mov  x2, x22              ; │ x2 = x22
0x10021eb54  mov  x4, x19              ; │ x4 = x19（本函数第二形参）
0x10021eb58  mov  w5, #0x0             ; │ w5 = 0
0x10021eb5c  bl   0x10021ebac          ; ★ call site 1
0x10021eb60  mov  x19, x0              ; ★ 返回值 → x19
0x10021eb64  bl   0x1009769dc          ; objc_release_x23
0x10021eb68  mov  x0, x19
0x10021eb6c  bl   0x100976d00          ; ★ swift_bridgeObjectRelease(x19)  ← 返回值在此被释放
0x10021eb70  mov  x0, x22
0x10021eb74  bl   0x100976d00          ; swift_bridgeObjectRelease(x22)
0x10021eb78  sub  sp, x29, #0x40       ; ┐ 尾声（唯一出口）
0x10021eb7c  ldp  x29, x30, [sp, #0x40]
0x10021eb80  ldp  x20, x19, [sp, #0x30]
0x10021eb84  ldp  x22, x21, [sp, #0x20]
0x10021eb88  ldp  x24, x23, [sp, #0x10]
0x10021eb8c  ldp  x26, x25, [sp], #0x50
0x10021eb90  ret
```

### 2.2 归因

- 返回值路径：`x0` → `0x10021eb60 mov x19,x0` → `0x10021eb68 mov x0,x19` → `0x10021eb6c bl swift_bridgeObjectRelease`。
- `0x10021eb90 ret` 之前**没有任何指令给 `x0` 赋值**（`0x10021eb70` 之后只碰 `x0` 去做 release）。→ **该返回值被丢弃**（典型“刷新缓存/写盘后即弃”的副作用调用）。
- 函数内其它出口（`0x10021eaf8`、`0x10021eb00`、`0x10021eab4` 等）都 `b 0x10021eb78`，即共用同一尾声；`0x10021eb5c` 是唯一到达 `0x10021eb94..0x10021eba8` 慢路径（`swift_once` 单例初始化）之外的主调用。

### 2.3 该函数的上游（谁在什么条件下触发这次“写盘+丢弃”）

- 全量搜索 `bl/b 0x10021e9a0`：**只有 1 条** —— `0x1002499d0: b 0x10021e9a0`（尾跳）。
- `0x100249994` 是一个小 thunk（`0x100249994..0x1002499d0`，14 条指令）：先 `mov x0,#0; bl 0x1001bf3b0`（= **Book** 的 metadata accessor，见 §6.3），按 VWT 的 `flags@+0x50`、`size@+0x40` 计算字段束布局，再取 `x1 = [x20,x8]`、`x0 = x20+x9` 后尾跳进 `0x10021e9a0`。即该调用点由“以 Book 元数据算槽位”的通用 thunk 进入。
- 再上游：`0x10020f2e8: adrp x8,0x100249000; 0x10020f2ec: add x8,x8,#0x994` → 函数指针 `0x100249994` 与上下文 `x24` 被组成一对 `stp x8,x24,[x29,#-0x60]`（`0x10020f2f0`），随后 `0x10020f324 bl 0x100976604`。→ 该“写 textBlocks-v12.json 后丢弃”的动作是被当作回调/闭包装配后交给别处触发的（装配点 `0x10020f2e8`）。

---

## 3. 调用点 2：`0x1002bb430`（函数 `0x1002bacbc`，2116 字节，async）

函数起点 `0x1002bacbc`（`orr x29,x29,#0x1000000000000000` → swifterror 函数），终点 `0x1002bb4c8`（后面是 `brk #1` 填充）。
**调用者入口 thunk**：`0x1002baca0: add x0,x0,#0xcbc; mov x1,#0; mov x2,#0; b 0x100977114`（= `swift_task_switch`/task 创建路径，stub 名 `swift_task_switch`），即本函数是 async 任务体，由 `0x1002bac9c..0x1002bacb8` 的 thunk 以 `x0=0x1002bacbc` 启动。

### 3.1 指令序列（call site 前后）

```asm
0x1002bb34c  add  x27, x22, #0x130     ; x22 = async 上下文
0x1002bb350  ldr  x0, [x27]
0x1002bb354  ldp  x19, x21, [x22,#0x130]
0x1002bb358  ldp  x28, x9,  [x22,#0x120]
...
0x1002bb384  ldr  x23, [x22, #0x88]    ; ★ x23 = async 上下文槽 +0x88
0x1002bb388  adrp x24, 0x1001d9000
0x1002bb38c  add  x24, x24, #0xefc     ; x24 = 0x1001d9efc = TextEditResult 元数据访问器
0x1002bb390  mov  x1, x21
0x1002bb394  mov  x2, x24
0x1002bb398  bl   0x10002962c          ; initializeWithTake(dest=x21, src=x0)
0x1002bb39c  mov  x0, x21
0x1002bb3a0  mov  x1, x28
0x1002bb3a4  mov  x2, x24
0x1002bb3a8  bl   0x100029670          ; initializeWithCopy(dest=x28, src=x21)
0x1002bb3ac  mov  x0, x28
0x1002bb3b0  bl   0x10021b5dc          ; → (x0,x1) = (x25,x26)
0x1002bb3b4  mov  x25, x0
0x1002bb3b8  mov  x26, x1
0x1002bb3bc  adrp x27, 0x1001bf000
0x1002bb3c0  add  x27, x27, #0x3b0     ; x27 = 0x1001bf3b0 = Book 元数据访问器
0x1002bb3c4  mov  x0, x28
0x1002bb3c8  mov  x1, x27
0x1002bb3cc  bl   0x1000295f0          ; destroy(x28, Book 访问器)
0x1002bb3d0  adrp x0, 0x100b6f000
0x1002bb3d4  add  x0, x0, #0xd40       ; 类型元数据缓存槽 0x100b6f0d40
0x1002bb3d8  adrp x1, 0x100987000
0x1002bb3dc  add  x1, x1, #0xcb0       ; mangled-name 记录 0x100987cb0
0x1002bb3e0  bl   0x1000260c8          ; → x0 = 类型 T 的 metadata
0x1002bb3e4  ldrsw x20, [x0, #0x30]    ; ★ x20 = [metadata_T + 0x30]
0x1002bb3e8  mov  x0, x21
0x1002bb3ec  mov  x1, x23
0x1002bb3f0  mov  x2, x24
0x1002bb3f4  bl   0x100029670          ; initializeWithCopy(dest=x23, src=x21)
0x1002bb3f8  mov  x0, x21
0x1002bb3fc  mov  x1, x28
0x1002bb400  mov  x2, x24
0x1002bb404  bl   0x100029670          ; initializeWithCopy(dest=x28, src=x21)
0x1002bb408  movi.16b v0, #0x0
0x1002bb40c  stp  q0, q0, [x22, #0x10]
0x1002bb410  stur q0, [x22, #0x30]
0x1002bb414  stur xzr, [x22, #0x40]    ; 清零 async 上下文 +0x10..+0x47（0x38 字节）
0x1002bb418  add  x3, x22, #0x10       ; x3 = 清零后的 0x38 字节结构体
0x1002bb41c  mov  x0, x28
0x1002bb420  mov  x1, x25
0x1002bb424  mov  x2, x26
0x1002bb428  mov  x4, #0x0
0x1002bb42c  mov  w5, #0x1
0x1002bb430  bl   0x10021ebac          ; ★ call site 2
0x1002bb434  mov  x25, x0              ; ★ 返回值 → x25
0x1002bb438  mov  x0, x26
0x1002bb43c  bl   0x100976d00          ; swift_bridgeObjectRelease(x26 = 入参 x2)
0x1002bb440  mov  x0, x21
0x1002bb444  mov  x1, x24
0x1002bb448  bl   0x1000295f0          ; destroy(x21, TextEditResult 访问器)
0x1002bb44c  mov  x0, x28
0x1002bb450  mov  x1, x27
0x1002bb454  bl   0x1000295f0          ; destroy(x28, Book 访问器)
0x1002bb458  str  x25, [x23, x20]      ; ★★ 返回值写入 [x23 + x20]
0x1002bb45c  mov  x0, x21
0x1002bb460  bl   0x1009770d8          ; swift_task_dealloc ×11（收尾）
...
0x1002bb4bc  ldr  x0, [x22, #0x8]
0x1002bb4c0  mov  x20, #0x0
0x1002bb4c4  b    0x1002bb068
```

支撑事实（辅助函数的语义由指令证明，不是命名猜测）：

- `0x100029670(a=x0, b=x1, acc=x2)` = **ValueWitnessTable.initializeWithCopy(dest=b, src=a)**：`0x100029670` 内 `blr x2`（元数据）→ `ldur x8,[x0,#-8]`（VWT）→ `ldr x8,[x8,#0x10]`（`initializeWithCopy` 槽）→ `x0=x19(=x1) x1=x20(=x0)` → `blr x8`。反向验证：`0x1001b8af4` 在 `0x1001b8c2c` 用它把数组元素拷进栈缓冲 `x20`，随后 `0x1001b8c34 ldr x25,[x20,x8]` 从该缓冲读字段（§5.4）。
- `0x1000295f0(a=x0, acc=x1)` = **destroy**：`[VWT+0x08]`。
- `0x10002962c(a=x0, b=x1, acc=x2)` = **initializeWithTake(dest=b, src=a)**：`[VWT+0x20]`。
- `0x1000260c8(x0=缓存槽指针, x1=记录)` = 泛型类型元数据缓存访问器：`ldr x0,[x1]; cbnz`，未命中时 `ldr x9,[x1]; asr x8,x9,#32`（长度）、`add x0,x1,w9,sxtw`（名字指针）→ `bl 0x100976f40`（stub 名 **swift_getTypeByMangledNameInContext2**）→ 回写缓存槽。

### 3.2 归因

1. 返回值 `x0` → `0x1002bb434 mov x25,x0`。
2. `0x1002bb458 str x25,[x23,x20]`：**基址 `x23` = `0x1002bb384 ldr x23,[x22,#0x88]`（async 上下文 `+0x88` 槽取出的对象/缓冲指针）；偏移 `x20` = `0x1002bb3e4 ldrsw x20,[metadata_T+0x30]`**（T = 缓存槽 `0x100b6f0d40` / mangled-name 记录 `0x100987cb0` 所指类型）。
3. 关键旁证：同一个 `x23` 在 `0x1002bb3e8..0x1002bb3f4` 被用作 `initializeWithCopy(dest=x23, src=x21, acc=0x1001d9efc)` 的**目标**。`0x1001d9efc` 指向类型上下文描述符 `0x1009d91ec`，名字解出为 **`TextEditResult`**（3 字段，fieldmd 在 `0x100aa5d38`）。即：`x23` 是同一次“构造”中的值存储基址（先拷 `TextEditResult`，再把 `[TextBlock]` 写进 `x23+[metadata_T+0x30]`）。
4. 返回值不再被第二次使用：`0x1002bb458` 之后 `x25` 只被 `swift_task_dealloc` 收尾块覆写，未再出现读 `x25` 的指令。
5. `0x1002bb4bc ldr x0,[x22,#8]` + `b 0x1002bb068` 是本 async 函数恢复链的固定尾声（不是返回值传递）。

**边界**：`[metadata_T+0x30]` 的确切字段编号取决于该类型字段偏移向量起点——本轮只能给出「T 的元数据偏移 0x30 处的 32 位字段偏移」（按本项目既有公式 `metadata+0x10+4*index` 反推 index=8，但 T 的字段表编号尚未还原，见「未证实」§1）。

---

## 4. 调用点 3：`0x1002d53ec`（函数 `0x1002d5398`，128 字节，async resume 函数）

`0x1002d5398` 是编译器生成的**分段恢复函数**：它整段只有一条 `bl`，端点 `0x1002d5414 br x0`。

### 4.1 挂起侧（谁把参数放进 async 上下文 `+0x48`/`+0x50`）

`0x1002f315c: b 0x1002d5380`（全量搜索该跳转只有这 1 条），`0x1002d5380` 起：

```asm
0x1002d5380  stp  x0, x3, [x22, #0x48]   ; ★ 保存 x0→[ctx+0x48]，x3→[ctx+0x50]
0x1002d5384  adrp x0, 0x1002d5000
0x1002d5388  add  x0, x0, #0x398         ; x0 = 0x1002d5398（恢复函数地址）
0x1002d538c  mov  x1, #0x0
0x1002d5390  mov  x2, #0x0
0x1002d5394  b    0x100977114            ; swift_task_switch(恢复函数, 0, 0)
```

上游 thunk `0x1002f30d8`（`0x1002f30d8..0x1002f315c`）在尾跳进来前的最后赋值：

```asm
0x1002f30f4  mov  x19, x0                ; x0 = 本 thunk 第一形参
0x1002f30f8  mov  x0, #0x0
0x1002f30fc  bl   0x1001bf3b0            ; Book 元数据访问器（0x1009d8f2c = "Book"）
0x1002f3100  ldur x8, [x0, #-0x8]
0x1002f3104  ldrb w8, [x8, #0x50]
0x1002f3108  add  x9, x8, #0x20
0x1002f310c  bic  x24, x9, x8            ; x24 = 元数据相关槽位偏移
0x1002f3110  ldp  x21, x23, [x20,#0x10]
0x1002f3114  adrp x8, 0x100988000
0x1002f3118  ldr  w0, [x8, #0xd84]
0x1002f311c  bl   0x1009770c0            ; swift_task_alloc
0x1002f3120  mov  x8, x0
0x1002f3124  str  x0, [x22, #0x10]
0x1002f3128  adrp x9, 0x1000c6000
0x1002f312c  add  x9, x9, #0x3ac         ; x9 = 0x1000c63ac（continuation 恢复入口）
0x1002f3130  stp  x22, x9, [x0]          ; 把 (ctx, 恢复入口) 写进新分配对象
0x1002f3134  add  x3, x20, x24           ; ★ x3 = x20 + x24
0x1002f3138  mov  x0, x19                ; ★ x0 = x19
0x1002f313c  mov  x22, x8
0x1002f3140  mov  x1, x21
0x1002f3144  mov  x2, x23
0x1002f3148..0x1002f3158  恢复寄存器/弹栈
0x1002f315c  b    0x1002d5380
```

→ 结论：`[ctx+0x48] = x0 = x19`（thunk 第一形参原值），`[ctx+0x50] = x3 = x20+x24`。

### 4.2 恢复侧（call site 3 本体，整函数 26 条）

```asm
0x1002d5398  orr  x29, x29, #0x1000000000000000
0x1002d539c  sub  sp, sp, #0x30
0x1002d53a0  stp  x21, x19, [sp, #0x8]
0x1002d53a4  stp  x29, x30, [sp, #0x20]
0x1002d53a8  str  x22, [sp, #0x18]
0x1002d53ac  add  x29, sp, #0x20
0x1002d53b0  ldp  x21, x20, [x22, #0x48] ; ★ x21=[ctx+0x48]，x20=[ctx+0x50]
0x1002d53b4  mov  x0, x20
0x1002d53b8  bl   0x10021b5dc            ; → (x0,x1) = (x2,x19)
0x1002d53bc  mov  x2, x0
0x1002d53c0  mov  x19, x1
0x1002d53c4  movi.16b v0, #0x0
0x1002d53c8  stp  q0, q0, [x22, #0x20]   ; ┐
0x1002d53cc  str  xzr, [x22, #0x40]      ; │ 清零 ctx+0x10..+0x47（0x38 字节）
0x1002d53d0  mov  x3, x22                ; │
0x1002d53d4  str  q0, [x3, #0x10]!       ; ┘
0x1002d53d8  mov  x0, x20                ; ┐ x0 = ctx+0x50 的值
0x1002d53dc  mov  x1, x2                 ; │ x1 = 0x10021b5dc 第 1 返回值
0x1002d53e0  mov  x2, x19                ; │ x2 = 0x10021b5dc 第 2 返回值
0x1002d53e4  mov  x4, #0x0               ; │ x4 = 0
0x1002d53e8  mov  w5, #0x1               ; │ w5 = 1
0x1002d53ec  bl   0x10021ebac            ; ★ call site 3
0x1002d53f0  mov  x20, x0                ; ★ 返回值 → x20
0x1002d53f4  mov  x0, x19
0x1002d53f8  bl   0x100976d00            ; swift_bridgeObjectRelease(x19)
0x1002d53fc  str  x20, [x21]             ; ★★ 返回值写入 [x21]
0x1002d5400  ldr  x0, [x22, #0x8]        ; 取下一条恢复入口
0x1002d5404  ldp  x29, x30, [sp, #0x20]
0x1002d5408  ldp  x21, x19, [sp, #0x8]
0x1002d540c  and  x29, x29, #0xefffffffffffffff
0x1002d5410  add  sp, sp, #0x30
0x1002d5414  br   x0
```

### 4.3 归因

- 返回值 `x0` → `0x1002d53f0 mov x20,x0` → `0x1002d53fc str x20,[x21]`。
- `x21 = [x22+0x48]`，而 `[ctx+0x48]` 正是挂起侧 `0x1002d5380: stp x0,x3,[x22,#0x48]` 存的 `x0`，其值 = thunk `0x1002f30d8` 的入口 `x0`（`0x1002f30f4 mov x19,x0` → `0x1002f3138 mov x0,x19`）。
- **所以 `[x21]` 是一个“别人的结果槽指针”，由 await 的调用方传入**；本恢复函数把 `[TextBlock]` 写进该槽，随后 `ldr x0,[x22,#8]; br x0` 尾跳到上下文里登记的下一条恢复入口（继续外层 async 函数）。
- 另一路输入 `x20 = [ctx+0x50] = x3 = x20_thunk + x24`（`0x1002f3134 add x3,x20,x24`）：它被当作 `0x10021b5dc` 与 `0x10021ebac` 的 `x0`。**该指针是 Book 元数据 `flags@+0x50` 计算出的槽位偏移叠加在某个对象上**（`0x1002f3104..0x1002f310c`）——即 `0x10021ebac` 的 `x0` 在这里由“Book 元数据槽位偏移”推出，与调用点 1（`x0=x21`）、调用点 2（`x0=x28`）不同源。

---

## 5. 调用点 4：`0x10035df40`（函数 `0x10035db80`，3952 字节，async，返回 `PreparedTXTReader`）

函数 `0x10035db80..0x10035eaf0`（988 条指令）。入口形参（由 prologue `0x10035dba0..0x10035dbec` 直接可读）：

|形参|落栈槽|备注|
|---|---|---|
|`x0`|`x29-0x118`|见 `0x10035e05c` 用于与 `[x2+0x20]` 比较身份|
|`w1`|`x29-0x130`（`0x10035dba4`）|**位 0 作为开关**，见 §5.3|
|`x2`|解构 5 个字到 `x29-0x168/-0x138/-0x128/-0x178/-0x150`|`ldp x10,x8,[x2]`、`ldp x10,x8,[x2,#0x10]`、`ldr x8,[x2,#0x20]` → 0x28 字节结构体|
|`x8`|`x29-0x120`（`0x10035dbbc`）|**间接返回（sret）指针**，在 `0x10035de10 ldur x27,[x8,#-0x100]` 取回为 `x27`|

其调用者是 `0x10035db2c`（另一个分段恢复函数）：`0x10035db44 ldp x0,x2,[x22,#0x18]; ldrb w1,[x22,#0x28]; ldr x8,[x22,#0x10]; bl 0x10035db80`；挂起侧在 `0x10035db0c: str x0,[x22,#0x10]; stp x3,x5,[x22,#0x18]; strb w4,[x22,#0x28]` → 即 `x8`(sret) 来自挂起侧的 `x0`，`w1` 来自 `w4`，`x2` 来自 `x5`。

### 5.1 call site 前后指令（`0x10035def0`–`0x10035e070`）

```asm
0x10035def0  sub  x8, x29, #0x90
0x10035def4  stp  x20, x24, [x29, #-0x90]  ; ┐ 组装 x3 实参：0x38 字节结构体
0x10035def8  stur x26, [x29, #-0x80]       ; │ （字段来自 0x10021a4a8 的返回值）
0x10035defc  sub  x9, x29, #0xc0
0x10035df00  ldur q0, [x9, #-0x100]
0x10035df04  stur q0, [x8, #0x18]
0x10035df08  sub  x9, x29, #0xd0
0x10035df0c  ldur q0, [x9, #-0x100]
0x10035df10  stur q0, [x8, #0x28]          ; ┘
0x10035df14  sub  x0, x29, #0xc8
0x10035df18  sub  x1, x29, #0x100
0x10035df1c  bl   0x100249b04
0x10035df20  sub  x3, x29, #0x90          ; x3 = 0x38 字节结构体
0x10035df24  sub  x8, x29, #0x18
0x10035df28  ldur x20, [x8, #-0x100]       ; x20 = [x29-0x118] = 入口 x0
0x10035df2c  mov  x0, x20                  ; ┐
0x10035df30  mov  x1, x28                  ; │ x1 = x28
0x10035df34  mov  x2, x23                  ; │ x2 = x23
0x10035df38  mov  x4, #0x0                 ; │ x4 = 0
0x10035df3c  mov  w5, #0x1                 ; │ w5 = 1
0x10035df40  bl   0x10021ebac              ; ★ call site 4
0x10035df44  mov  x24, x0                  ; ★ 返回值 → x24
0x10035df48  sub  x0, x29, #0xc8
0x10035df4c  bl   0x1003e8c00
0x10035df50  mov  x21, x19
0x10035df54  bl   0x1009750ec              ; Async.Cancellation.checkCancellation()
0x10035df58  cbz  x21, 0x10035dfb0         ; 无错误 → 走主路径
0x10035df5c  mov  x0, x24                  ; ┐ 错误路径
0x10035df60  mov  x19, x21                 ; │
0x10035df64  bl   0x100976d00              ; │ ★ swift_bridgeObjectRelease(x24) → 失败即丢弃
0x10035df68  sub  x0, x29, #0xc8           ; │
0x10035df6c  bl   0x1003e8c00              ; │
0x10035df70  bl   0x1009769f4              ; │ objc_release_x25
0x10035df74  mov  x0, x23                  ; │
0x10035df78  bl   0x100976d00              ; │ swift_bridgeObjectRelease(x23)
0x10035df7c  adrp x1, 0x1001bf000          ; │
0x10035df80  add  x1, x1, #0x3b0           ; │ Book 访问器
0x10035df84  mov  x0, x20                  ; │
0x10035df88  bl   0x1000295f0              ; │ destroy(x20, Book)
0x10035df8c  mov  x21, x19                 ; │
0x10035df90  ... epilogue / ret            ; ┘
0x10035dfb0  sub  x8, x29, #0x30           ; ┐ 主路径：读 w1 的位 0
0x10035dfb4  ldur w8, [x8, #-0x100]        ; │ w8 = [x29-0x130]（入口 w1）
0x10035dfb8  tbz  w8, #0x0, 0x10035dfe0    ; ┘ 位0=0 → 跳过去不发 0x10021a898
0x10035dfbc  mov  x0, x24                  ; ┐ 位0=1：x0 = 数组
0x10035dfc0  mov  x20, x25                 ; │
0x10035dfc4  mov  x19, x21                 ; │
0x10035dfc8  bl   0x10021a898              ; ★ 数组 → 0x10021a898（补证17已闭合）
0x10035dfcc  mov  x21, x19                 ; │
0x10035dfd0  sub  x8, x29, #0x18           ; │
0x10035dfd4  ldur x20, [x8, #-0x100]       ; │
0x10035dfd8  mov  x19, x0                  ; ┘ 其结果存 x19（随后作为 scrollItems 的来源之一）
0x10035dfe0  adrp x19, 0x100b1d000         ; ┐ 位0=0 时：x19 = [0x100b1d970] 全局值
0x10035dfe4  ldr  x19, [x19, #0x970]       ; ┘
0x10035dfe8  sub  x8, x29, #0x28
0x10035dfec  ldur x22, [x8, #-0x100]
0x10035dff0  bl   0x1009750ec              ; checkCancellation()
0x10035dff4  mov  x26, x21
0x10035dff8  cbz  x21, 0x10035e020         ; 无错误 → 继续
0x10035dffc  mov  x0, x24                  ; ┐ 错误路径 2
0x10035e000  bl   0x100976d00              ; │ ★ release(x24)
0x10035e004  mov  x0, x19                  ; │
0x10035e008  bl   0x100976d00              ; │ release(x19)
0x10035e018  mov  x0, x23                  ; │ …b 0x10035e744
0x10035e020  sub  x20, x29, #0xc8          ; ┐ 主路径
0x10035e024  mov  x0, x24                  ; │ ★ x0 = 数组
0x10035e028  mov  w1, #0x8000              ; │ w1 = 32768
0x10035e02c  bl   0x1001b8af4              ; ★★ 数组 → 0x1001b8af4（重切）
0x10035e030  sub  x8, x29, #0x30           ; │
0x10035e034  stur x0, [x8, #-0x100]        ; ★★ 新数组 → [x29-0x130]
0x10035e038  sub  x8, x29, #0x28           ; │
0x10035e03c  stur x23, [x8, #-0x100]       ; ┘
```

### 5.2 `0x1001b8af4(x0=[TextBlock], w1=0x8000)` 的语义（本轮闭合）

`0x1001b8af4..0x1001b9124`（1584 字节）。全量交叉引用：**只有 `0x10035e02c` 一处 `bl 0x1001b8af4`**。

- `0x1001b8b34 bl 0x1001bdce0`（TextBlock 访问器）、`0x1001b8bbc ldr x9,[x25,#0x48]`（VWT stride）、`0x1001b8bb4` 对齐 → 按元素步长遍历原数组；`0x1001b8b98 ldr x8,[x24,#0x10]` 取数组 count。
- `0x1001b8b84..0x1001b8b8c`：`cmp x23,#0x400; mov w8,#0x400; csel x27,x23,x8,gt` → `x27 = max(w1,1024)`。调用点传 `0x8000` → **单块上限 32768（UTF-16 单位）**。`0x1001b8bc0 lsr x10,x27,#1` 把它折算成字节/半区边界。
- 循环内在 `0x1001b8c30..0x1001b8c38`：`ldpsw x8,x9,[x21,#0x1c]` → `[metadata+0x1c]`=字段 idx3 `startOffset`、`[metadata+0x20]`=字段 idx4 `endOffset`（§6.1 字段表）→ `ldr x25,[x20,x8]; ldr x28,[x20,x9]`，`cmp x25,x28; b.ge` 跳过空块；期间多次 `bl 0x1009750d4`（`Async.Cancellation.isCancelled`）。
- 逐块生成新 `TextBlock`（`0x1001b8f54` 起，全部用字段偏移槽写）：`ldrsw x19,[x21,#0x14]`（idx1 `bookId`）、`[#0x18]`（idx2 `title`）、`[#0x1c]`（idx3 `startOffset` ← `x26` 累进位置）、`[#0x20]`（idx4 `endOffset` ← `x23` 块尾）、`[#0x24]`（idx5 `index` ← `[x24+0x10]` 新数组当前 count）、`[#0x28]`（idx6 `type` ← `ldrb w9,[x20,x9]` 原值）、`[#0x2c]`（idx7 `chapterStartOffset` ← `x25` + `strb wzr,[x8,#0x8]` → 写成 `.some`）、`[#0x30]`（idx8 `continuesParagraph` ← `w27`）；`0x1001b8e34 bl 0x10097280c`（`Foundation.UUID.uuid`）+ `0x1001b8f4c bl 0x100972800`（`UUID.init(uuid:)`）+ `0x1001b8f5c bl 0x100972824`（UUID 元数据）→ 给新块发新 UUID 作 idx0 `id`。
- 收尾：`0x1001b8fd0 swift_bridgeObjectRetain`、`0x1001b8fd8 swift_isUniquelyReferenced_nonNull_native`、`0x1001b8ff4 str x27,[x24,#0x10]`（append 计数）、`0x1001b9010 bl 0x10002962c`（initializeWithTake 写入新数组元素）。
- 返回：`0x1001b90b0 mov x0,x24`（`x24` = 新数组）或取消路径 `0x1001b9090..0x1001b9094 adrp x24,0x100b1d000; ldr x24,[x24,#0x970]`（与调用点 4 里 `0x10035dfe0` 用的是**同一个全局值**）。

→ **`0x1001b8af4` = 把 `[TextBlock]` 按“单块长度上限”重切成新 `[TextBlock]`（新 UUID、`index` 重编号、`startOffset/endOffset` 重算），传入 0x8000。**

### 5.3 返回值后续的两条消费 + 一个开关

|`x24`（`0x100243054` 的 `[TextBlock]`）的用途|指令|说明|
|---|---|---|
|错误路径丢弃|`0x10035df5c mov x0,x24; 0x10035df64 bl swift_bridgeObjectRelease`；`0x10035dffc..0x10035e000`|`checkCancellation()` 抛出后两级早退都先 release|
|条件传参给 `0x10021a898`|`0x10035dfb8 tbz w8,#0x0,0x10035dfe0`；`0x10035dfbc mov x0,x24; 0x10035dfc8 bl 0x10021a898`|开关 = 入口 `w1` 的位 0（`0x10035dba8 stur w1,[x29-0x130]` → `0x10035dfb4 ldur w8,[x8,#-0x100]`）。位 0=0 时改为读全局 `[0x100b1d970]` 作替代值|
|无条件传参给 `0x1001b8af4`|`0x10035e024 mov x0,x24; 0x10035e028 mov w1,#0x8000; 0x10035e02c bl 0x1001b8af4`|返回值存 `[x29-0x130]`（`0x10035e030..0x10035e034`）；该槽在错误路径 `0x10035e72c..0x10035e734` 也被 `swift_bridgeObjectRelease`|
|原样写进 `PreparedTXTReader.blocks`|见 §5.4||

`x24` 在 `0x10035e0a4` 被存进 `[x29-0x138]`（`sub x8,x29,#0x38; stur x24,[x8,#-0x100]`），然后在 `0x10035e6e4 ldur x24,[x8,#-0x100]`（同一槽）被取回——即“原数组”跨越中间一长段逻辑被保留下来。

### 5.4 最终归宿：`PreparedTXTReader` 的两个字段

写回点在 `0x10035e994..0x10035ea60`：

```asm
0x10035e994  mov  x0, #0x0
0x10035e998  bl   0x1003e9f84            ; → x19 = PreparedTXTReader 的 metadata
0x10035e99c  mov  x19, x0
0x10035e9a0  ldrsw x8, [x0, #0x34]       ; idx9 = initialMatch 的字段偏移
0x10035e9a4..0x10035e9b4  x2/x3 = 元数据对
0x10035e9b4  add  x1, x27, x8            ; x27 = sret（入口 x8）
0x10035e9b8  ldur x0, [x29, #-0x48]
0x10035e9bc  bl   0x100029998            ; 初始化 idx9
0x10035e9c8  sub  x8, x29, #0x80
0x10035e9cc  ldur x0, [x8, #-0x100]
0x10035e9d0  mov  x1, x27
0x10035e9d4  mov  x2, x20                ; x20 = 0x1001bf3b0（Book 访问器）
0x10035e9d8  bl   0x10002962c            ; initializeWithTake(dest=x27, src=Book拷贝) → idx0 book
0x10035e9dc  ldrsw x8, [x19, #0x14]      ; idx1 content
0x10035e9e0  sub  x9, x29, #0xd8
0x10035e9e4  ldur x9, [x9, #-0x100]
0x10035e9e8  str  x9, [x27, x8]
0x10035e9ec  ldrsw x8, [x19, #0x18]      ; idx2 text（String，两个字）
0x10035e9f0  add  x8, x27, x8
0x10035e9f4  sub  x9, x29, #0xe0
0x10035e9f8  ldur x10, [x9, #-0x100]
0x10035e9fc  sub  x9, x29, #0x28
0x10035ea00  ldur x9, [x9, #-0x100]
0x10035ea04  stp  x10, x9, [x8]
0x10035ea08  ldrsw x8, [x19, #0x1c]      ; idx3 index（0x38 字节结构体）
0x10035ea0c  add  x8, x27, x8
0x10035ea10  ldur q0, [x29, #-0xc8]
0x10035ea14  ldur q1, [x29, #-0xb8]
0x10035ea18  stp  q0, q1, [x8]
0x10035ea1c  ldur q0, [x29, #-0xa8]
0x10035ea20  str  q0, [x8, #0x20]
0x10035ea24  ldur x9, [x29, #-0x98]
0x10035ea28  str  x9, [x8, #0x30]
0x10035ea2c  ldrsw x8, [x19, #0x20]      ; idx4 blocks
0x10035ea30  str  x24, [x27, x8]         ; ★★ x24（0x100243054 的原数组）→ PreparedTXTReader.blocks
0x10035ea34  ldrsw x8, [x19, #0x24]      ; idx5 paginationBlocks
0x10035ea38  sub  x9, x29, #0x30
0x10035ea3c  ldur x9, [x9, #-0x100]      ; x9 = [x29-0x130] = 0x1001b8af4 的返回值
0x10035ea40  str  x9, [x27, x8]          ; ★★ → PreparedTXTReader.paginationBlocks
0x10035ea44  ldrsw x8, [x19, #0x28]      ; idx6 bookmarks
0x10035ea48  str  x25, [x27, x8]
0x10035ea4c  ldrsw x8, [x19, #0x2c]      ; idx7 annotations
0x10035ea50  str  x22, [x27, x8]
0x10035ea54  ldrsw x8, [x19, #0x30]      ; idx8 scrollItems
0x10035ea58  sub  x9, x29, #0x50
0x10035ea5c  ldur x9, [x9, #-0x100]
0x10035ea60  str  x9, [x27, x8]
0x10035ea64  sub  x8, x29, #0x18
0x10035ea68  ldur x0, [x8, #-0x100]
0x10035ea6c  mov  x1, x20
0x10035ea70  b    0x10035e754            ; 走统一尾声（destroy x20 / 返回）
```

字段编号的锚：`0x1003e9f84` 的 4 条指令是

```asm
0x1003e9f84  adrp x1, 0x100b7d000 ; add x1,x1,#0xad8   ; 单例元数据缓存槽
0x1003e9f8c  adrp x2, 0x1009db000 ; add x2,x2,#0x92c   ; 类型上下文描述符
0x1003e9f94  b    0x10002aad8                          ; swift_getSingletonMetadata 包装
```

描述符 `0x1009db92c` 解出名字 **`PreparedTXTReader`**（`0x1009db92c+8+rel → 0x10098d390`），其 fieldmd 描述符地址 = `0x1009db92c+16+0xcd8c8 = 0x100aa9204`，逐条解出的 10 个字段见 §6.2；`[metadata+0x24]` = `0x10+4*5` → **idx5**。

---

## 6. 本轮顺带闭合的类型事实（可直接用于其它报告）

### 6.1 `TextBlock` 9 字段（描述符 `0x1009d8ecc`，fieldmd 头 `0x100aa5114`，记录 `0x100aa5124` 起 12 字节/条）

|idx|字段名|mangled 类型|metadata 偏移槽|
|---|---|---|---|
|0|`id`|符号引用型；`0x1001b8f44 mov x8,x22` + `0x1001b8f4c bl 0x100972800`（`UUID.init(uuid:)`）把**新 UUID 写在结构体偏移 0**|`+0x10`|
|1|`bookId`|同上（UUID）：`0x1001b8f54..0x1001b8f74` 用 `Foundation.UUID` 元数据 + `initializeWithCopy` 从原块复制|`+0x14`|
|2|`title`|`SS`（String）|`+0x18`|
|3|`startOffset`|`Si`（Int）|`+0x1c`|
|4|`endOffset`|`Si`|`+0x20`|
|5|`index`|`Si`|`+0x24`|
|6|`type`|`BlockType`（typeref → `0x1009d90fc`，补证16）|`+0x28`|
|7|`chapterStartOffset`|`SiSg`（Optional\<Int\>，flags=2 = var）|`+0x2c`|
|8|`continuesParagraph`|`SbSg`（Optional\<Bool\>，flags=2 = var）|`+0x30`|

（偏移列 = `metadata + 0x10 + 4*idx`，与既有「动态槽公式」一致；`0x1001b8af4` 与 `0x10035e...` 的 `ldrsw xN,[metadata,#0x1c..0x30]` 逐条对应。）

### 6.2 `PreparedTXTReader` 10 字段（描述符 `0x1009db92c`，fieldmd 头 `0x100aa9204`，记录自 `0x100aa9214` 起 12 字节/条）

|idx|字段名|mangled 类型|
|---|---|---|
|0|`book`|Book 实例|
|1|`content`|符号引用型|
|2|`text`|`SS`（String）|
|3|`index`|符号引用型（0x38 字节）|
|4|`blocks`|`Say<TextBlock>`（`[TextBlock]`）|
|5|`paginationBlocks`|`Say<TextBlock>`（`[TextBlock]`）|
|6|`bookmarks`|`Say<…>`|
|7|`annotations`|`Say<…>`|
|8|`scrollItems`|`Say<…>`|
|9|`initialMatch`|`Sg`（Optional）|

### 6.3 其它被解出的类型名（本轮用于消歧）

|地址|角色|名字/解|
|---|---|---|
|`0x1001bf3b0`|类型元数据访问器（单例包装 `0x10002aad8`，描述符 `0x1009d8f2c`）|**`Book`**|
|`0x1001da4e4`|同上（描述符 `0x1009d9214`）|**`BookTextSearchResult`**|
|`0x1001d9efc`|同上（描述符 `0x1009d91ec`）|**`TextEditResult`**（3 字段）|
|`0x1003e9f84`|同上（描述符 `0x1009db92c`）|**`PreparedTXTReader`**|
|`0x1001bdce0`|同上（描述符 `0x1009d8ecc`）|**`TextBlock`**|

（`0x1000260c8` 系缓存访问器 = `swift_getTypeByMangledNameInContext2` 包装；`0x10002aad8` 系 = `swift_getSingletonMetadata` 包装；两者都在 `0x100976eec/0x100976f40` 这两个 stub 上落名。）

---

## 7. 汇总：四个调用点的“返回值 → 归宿”一览

```
0x100243054 ──► 0x10021ebac（写 textBlocks-v12.json，返回同一个 [TextBlock]）
                 │
                 ├─ 0x10021eb5c  (函数 0x10021e9a0)  x0→x19 → swift_bridgeObjectRelease → 丢弃 → ret
                 │
                 ├─ 0x1002bb430  (函数 0x1002bacbc)  x0→x25 → str x25,[x23,x20]
                 │                                    x23=[ctx+0x88]  x20=[metadata_T+0x30]（T 名字未还原）
                 │
                 ├─ 0x1002d53ec  (函数 0x1002d5398)  x0→x20 → str x20,[x21]
                 │                                    x21=[ctx+0x48]=挂起侧保存的 x0（await 结果槽指针）
                 │                                    → ldr x0,[ctx+8]; br x0 尾跳恢复
                 │
                 └─ 0x10035df40  (函数 0x10035db80)  x0→x24
                                        ├─ 错误路径：swift_bridgeObjectRelease(x24)
                                        ├─ w1.bit0=1 → 0x10021a898(x0=x24) → x19（→ scrollItems 来源）
                                        └─ 0x1001b8af4(x0=x24, w1=0x8000) → 新 [TextBlock] → [x29-0x130]
                                                  ├─ → PreparedTXTReader.paginationBlocks（idx5，[metadata+0x24]）
                                        x24 本身 → PreparedTXTReader.blocks（idx4，[metadata+0x20]）
```

---

## 本轮闭合

1. **调用点 1（`0x10021eb5c`）完全闭合**：返回值 `x0→x19→swift_bridgeObjectRelease` 后被丢弃，函数 `0x10021eb90 ret` 前无任何对 `x0` 的再赋值。附带闭合其唯一上游：`0x1002499d0 b 0x10021e9a0`（thunk `0x100249994`），以及该 thunk 的装配点 `0x10020f2e8..0x10020f2f0`（`stp 0x100249994, x24`）与 `0x10020f324 bl 0x100976604`。
2. **调用点 2（`0x1002bb430`）写到指令级闭合**：`x0→x25`，`0x1002bb458 str x25,[x23,x20]`；`x20 = ldrsw [metadata_T+0x30]`（T 由缓存槽 `0x100b6f0d40`/记录 `0x100987cb0` 取得），`x23 = [x22+0x88]`；同段 `x23` 被 `initializeWithCopy(dest=x23,src=x21,acc=TextEditResult)` 用作目标。函数由 `0x1002baca0..0x1002bacb8` 的 task 启动 thunk 进入。
3. **调用点 3（`0x1002d53ec`）闭合到 await 结果槽层**：`x0→x20`，`0x1002d53fc str x20,[x21]`，`x21=[ctx+0x48]`；`[ctx+0x48]/[ctx+0x50]` 的写入点是 `0x1002d5380 stp x0,x3,[x22,#0x48]`，由 `0x1002f315c b 0x1002d5380`（thunk `0x1002f30d8`）进入；`x0` 源 = thunk 入口 `x0`（`0x1002f30f4 mov x19,x0` → `0x1002f3138 mov x0,x19`），`x3` 源 = `x20+x24`（`0x1002f3134`，`x24` 由 Book 元数据 `flags@+0x50` 算出）。恢复后 `ldr x0,[ctx+8]; br x0`。
4. **调用点 4（`0x10035df40`）完全闭合到结构体字段**：返回值 `x0→x24`，三条去向（错误释放 / 条件 `0x10021a898` / 必走 `0x1001b8af4(w1=0x8000)`），最终 `0x10035ea30 str x24,[x27,x8]`（idx4 `blocks`）与 `0x10035ea40 str x9,[x27,x8]`（idx5 `paginationBlocks`，`x9=[x29-0x130]`=`0x1001b8af4` 的返回），`x27` 是 `0x10035db80` 的 sret（入口 `x8`），`x19` 是 `0x1003e9f84` 取的 `PreparedTXTReader` 元数据。
5. **`0x1001b8af4` 语义闭合**：输入 `[TextBlock]` + 上限（`max(w1,1024)`，本处 0x8000），输出**重切后的新 `[TextBlock]`**：逐块重算 `startOffset/endOffset`、重编 `index`（= 新数组 count）、发新 UUID 作 `id`、按比较结果写 `continuesParagraph`、`chapterStartOffset` 以 `.some` 写入；取消路径返回全局 `[0x100b1d970]`。唯一调用点 `0x10035e02c`。
6. **`TextBlock` 9 字段名 + `PreparedTXTReader` 10 字段名**从 `__swift5_fieldmd` 逐条解出（§6），并把 `Book`/`BookTextSearchResult`/`TextEditResult` 三个邻近类型名一并锚定。
7. **四个调用点传给 `0x10021ebac` 的 `x4/w5` 组合固定**：site1 = `(x19, 0)`，site2/3/4 = `(0, 1)`；`x3` 的 0x38 字节结构体在 site1/2/3 是全零、site4 是 `x2` 解构字段（§1.1）。

## 本轮未证实及已查范围

1. **调用点 2 的 `T` 类型名与 `[metadata_T+0x30]` 的字段名**。已查：`0x1000260c8` 的参数对（缓存槽 `0x100b6f0d40`、记录 `0x100987cb0`）已定位；记录解出的 mangled-name 是 16 字节**符号引用编码**（`02 3f 03 11 00 5f 53 61 79 02 2e 06 11 00 47 74`，位于 `0x100a07da8`），本机无 `swift-demangle`（`which swift-demangle` 无结果），未还原成可读类型名；也未能在 fieldmd 中唯一确定该描述符。已查范围：`full.asm` 中 `0x1000260c8`/`0x10002aad8` 全部调用点的记录解码扫描（`typerefs.py`）、`__swift5_fieldmd` 区段 0x100aa6000–0x100aaa000 全量走查。**未证实**。同理，按 `metadata+0x10+4*index` 反推的 index=8 仅作参考，不作为结论。
2. **调用点 2 里 `x23`（`[ctx+0x88]`）到底是“对象”还是“缓冲”**，以及 `TextEditResult` 拷贝与 `[x23+x20]` 写入是否属于同一结构体。已查：`0x1002bb384..0x1002bb458` 全窗口 + `0x1002bb2a8..0x1002bb350` 前半段；未见 `x23` 的分配点（上下文槽 `+0x88` 的写入点在别的分段恢复函数里，本轮未展开）。**未证实**。
3. **调用点 3 的 `x21`（await 结果槽）最终落在哪个类型/哪个属性**。已查：`0x1002d5398` 全函数、`0x1002d5380..0x1002d5394` 挂起片段、thunk `0x1002f30d8..0x1002f315c` 全段、`0x1002f315c` 的唯一引用。未追到 `0x1000c63ac`（挂在 `swift_task_alloc` 对象上的 continuation 入口）的调用者。**未证实**。
4. **调用点 4 中 `0x10021a898` 的结果（`x19`）与 `PreparedTXTReader.scrollItems`（idx8）的对应**。已查：`0x10035dfbc..0x10035dfdc` 分支与 `0x10035ea54..0x10035ea60` 写点；中间 `x19` 被 `0x10035e190..0x10035e1c0`、`0x10035e39c..0x10035e430` 一带的 range/locale 逻辑复用改写，**无法用寄存器直连证明 idx8 就是 `0x10021a898` 的返回**（idx6 `bookmarks`←`x25`、idx7 `annotations`←`x22` 同为复写后的寄存器）。已查范围：`f_site4.txt`（988 条全函数）。**未证实**。
5. **`[0x100b1d970]` 全局值的语义**（本轮在 `0x10035dfe0` 与 `0x1001b9090` 两处出现，两处都被当作“缺省/取消时的替代值”返回或存槽）。只证实是同一个全局槽，未见其初始化点；推测为共享空数组/空值单例——**未证实**。
6. **调用点 4 的入口 `w1`（位 0 开关）由谁决定**。已查到挂起侧 `0x10035db10 strb w4,[x22,#0x28]`（写入者为 `w4`），但产生该 `w4` 的上游未查（需要找 `b 0x10035db0c` 的调用者，本轮未做）。已查范围：`0x10035db0c..0x10035db80` 与 `0x1003e9f80 b 0x10035db0c`。**未证实**。
7. **`0x10021e9a0` 的上游闭包在 SwiftUI 侧的落点**。已查到 `0x10020f2f0 stp x8(0x100249994),x24` + `0x10020f324 bl 0x100976604`，未闭合 `0x100976604`/`0x100974474` 的语义与宿主视图。**未证实**。
8. **`0x10021ebac` 的 `x0`/`x1`/`x4`/`w5` 语义**（本轮只给出四个调用点的取值表）：未逐条解析 `0x10021ebac` 内部如何使用 `x25(=x4)`、`x20(=w5)`。已查：`0x10021ebac..0x10021ec40` 开头 40 条。**未证实**。

## 下一步建议

1. 给本机装一个可用的 Swift demangler（或写最小符号引用解码），把 `0x100a07da8` 的 16 字节 blob 解出 → 直接给调用点 2 的 `T` 命名。
2. 追 `0x1000c63ac`（调用点 3 的 continuation 入口）的引用，闭合“`[ctx+0x48]` 结果槽”在调用方 async 函数里的局部变量身份。
3. 找 `b 0x10035db0c` 的调用者（任务创建 thunk），闭合调用点 4 的 `w1` 开关来源；顺带确认 `PreparedTXTReader` 的消费者（`blocks` vs `paginationBlocks` 分别给谁用）。
4. 用同样的“字段偏移槽 + fieldmd 解名”方法，把 §6.2 里 `index`/`content`/`scrollItems` 的符号引用类型解出来，可补全 `PreparedTXTReader` 的完整类型图。
