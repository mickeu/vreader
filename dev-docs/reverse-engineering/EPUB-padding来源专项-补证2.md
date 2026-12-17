# 第 134 轮：EPUB padding 来源补证 2（pageSidePadding → 五元组动态槽写入边 / padding 消费复核）

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`，未加壳、已 strip）。
> 本文地址一律为 vaddr；指令原文取自 `/tmp/txtr/full.asm`（llvm-objdump 线性反汇编）；数据字节由 Mach-O 段表换算 fileoff 后直读。
> 段映射（实测，LC_SEGMENT_64）：`__TEXT` vm 0x100000000 / fileoff 0；`__DATA_CONST` vm 0x100b18000 / fileoff 0xb18000 / filesize 0x34000；`__DATA` vm 0x100b4c000 / fileoff 0xb4c000 / filesize 0x64000（其中 `__data` 节 vm 0x100b6a890 / fileoff 0xb6a890 / size 0x43d9d）；`__LINKEDIT` vm 0x100bdc000 / fileoff 0xbb0000 / filesize 0x11b240。前三个段满足 `fileoff == vaddr - 0x100000000`，`__LINKEDIT` 不满足（vm 与 fileoff 差 0x2c000）。
> 只写能以指令/字节闭合的事实；推测均标注「推断」；拿不到的写「未证实」。

---

## 已闭合（带证据）

### 1. 两个"动态槽"全局在磁盘镜像里就是 0，它们保存的是**字段偏移**而不是数值

**事实（字节）。** `0x100b70430` / `0x100b70438` 落在 `__DATA,__data`（节 vm 0x100b6a890，size 0x43d9d）。该节 `fileoff == vaddr-0x100000000`，故 `0x100b70430` 的 fileoff = `0xb70430`，原始字节：

```
100b70400  0000000000000000 0800000000000000
100b70410  1000000000000000 2000000000000000
100b70430  0000000000000000 0000000000000000
100b70440  0000000000000000 0000000000000000
```

即 `*(u64*)0x100b70430 == 0`、`*(u64*)0x100b70438 == 0`（同页邻近的 `0x100b70408/0x100b70410/0x100b70418` 分别为 8 / 0x10 / 0x20，是同类的小整数偏移常量）。

**中文解释。** 生产者里的用法是 `ldr xN,[global]; add xN, xObj, xN; ldp d?,d?,[xN]`：全局里存的是**字节偏移**，被加到对象指针上。既然磁盘镜像里这两个偏移是 0，它们必然由运行时写出（见「未证实」第 1 条：初始化点未定位）。本轮能闭合的是**这两个偏移所指向字段的写入边**（下两节）。

### 2. 写入边已闭合：`0x1000cfc30` 是唯一已定位的 store 者，指令级为两条 `stp`

函数入口 `0x1000cfc30`（prologue `stp d9,d8,[sp,#-0x70]!`，`sub sp,sp,#0x120`）。相关原文：

```asm
0x1000d0534  adrp x8, 0x100b70000
0x1000d0538  ldr  x8, [x8, #0x430]
0x1000d053c  add  x8, x27, x8
0x1000d0540  stp  d8, d9, [x8]          ; ← 写 slot(0x100b70430)：16 字节 = 2 个 Double
0x1000d0544  adrp x8, 0x100b70000
0x1000d0548  ldr  x8, [x8, #0x438]
0x1000d054c  add  x8, x27, x8
0x1000d0550  sub  x9, x29, #0x60
0x1000d0554  ldur q1, [x9, #-0x100]     ; q1 ← [x29-0x160]（本函数自己的栈槽）
0x1000d0558  sub  x9, x29, #0x40
0x1000d055c  ldur q0, [x9, #-0x100]     ; q0 ← [x29-0x140]
0x1000d0560  stp  q0, q1, [x8]          ; ← 写 slot(0x100b70438)：32 字节 = 4 个 Double
```

**中文解释。** `x27` 是本函数创建/更新的记录对象；两个 store 分别落 16 字节与 32 字节，顺序不可交换（见第 3、7 节的数值流）。这与生产者 continuation `0x1000e57a0..0x1000e5854` 的读法严格对齐：`ldp d9,d10,[x23+off(0x430)]` 取 2 个 Double，`ldp d11,d0,[x8]` + `ldp d8,d1,[x8,#0x10]` 取 4 个 Double。二者共享同一对全局偏移，故 **x27（写入对象）与 continuation 的 x23（读取对象）是同一字段布局**。

### 3. 写入值不是算出来的，是从**另一个对象**的两个字段整块拷来

同一函数 `0x1000cfc30` 内部，在写入前的取值原文：

```asm
0x1000d01f8  adrp x8, 0x100bd8000
0x1000d01fc  ldr  x8, [x8, #0xb70]
0x1000d0200  add  x8, x19, x8
0x1000d0204  ldp  d8, d9, [x8]          ; d8,d9 ← 源对象.field_b70（2 个 Double）
0x1000d0208  adrp x8, 0x100bd8000
0x1000d020c  ldr  x8, [x8, #0xb78]
0x1000d0210  add  x20, x19, x8          ; x20 = &源对象.field_b78
...
0x1000d0264  ldp  q1, q0, [x20]         ; 32 字节 = 4 个 Double
0x1000d0268  sub  x8, x29, #0x40
0x1000d026c  stur q1, [x8, #-0x100]     ; → [x29-0x140]
0x1000d0270  sub  x8, x29, #0x60
0x1000d0274  stur q0, [x8, #-0x100]     ; → [x29-0x160]
```

而 `x19` 的来源是**进入本函数时的 x20**：

```asm
0x1000cfc30  stp d9, d8, [sp, #-0x70]!
0x1000cfc54  mov x19, x20               ; x19 = 调用者留在 callee-saved 寄存器 x20 里的上下文对象
0x1000cfc58  mov x20, x5
```

**中文解释与结论。**
1) 真正写进 slot(0x100b70430 / 0x100b70438) 的数值 = 源对象 `+*(0x100bd8000+0xb70)`（2 Double）和 `+*(0x100bd8000+0xb78)`（4 Double）的逐字节拷贝；
2) 该源对象是通过 **x20（callee-saved）隐式传入**的上下文对象，不是本函数的 ABI 参数、也不是 ReaderSettings；
3) 在本函数（全范围 `0x1000cfc30..0x1000d0ab0`，末指令 `0x1000d0ab0 ret`）内，写入路径上**没有任何** `ldr d?,[x?,#0x40]`。整个函数里出现 `#0x40` 的只有 5 类，全部与 Double 字段无关：
   - `0x1000cfc84 ldr x8,[x8,#0x40]` / `0x1000cfcc4 ldr x9,[x8,#0x40]`：从 `ldur x8,[x0,#-0x8]` 取到的类 metadata 再取 `+0x40`，是 instance size（用于栈上动态分配），不是对象字段；
   - `0x1000d04d4 ldrb w9,[x20,#0x40]` / `0x1000d04dc strb w9,[x8,#0x40]`：0x41 字节结构体的标志字节搬运；
   - `sub x9,x29,#0x40` / `sub x8,x29,#0x48` 等：栈帧地址计算；
   - `stp x22,x21,[sp,#0x40]` / `ldp x22,x21,[sp,#0x40]`：callee-saved 保存/恢复。
   **即：本轮没能把 `pageSidePadding(+0x40)` 接到这条写入边上，而且该边上的指令形态已逐条排除。**

### 4. 源对象那两个字段的写入边：`0x1000cb1a8`，值就是它自己的 6 个 Double 入参 d0..d5

函数入口 `0x1000cb1a8`（prologue `stp d9,d8,[sp,#-0x70]!`，`sub sp,sp,#0x200`）：

```asm
0x1000cb1d0  mov  x22, x20               ; x22 = 进入本函数时的 x20（与第 3 节同一个上下文对象）
0x1000cb1d4  mov  x23, x1
0x1000cb1d8  mov  x20, x0
0x1000cb1dc  stp  q4, q5, [x19, #0x50]   ; q4 → [sp+0x50]，q5 → [sp+0x60]
0x1000cb1e0  stp  q2, q3, [x19, #0x30]   ; q2 → [sp+0x30]，q3 → [sp+0x40]
0x1000cb1e4  fmov d8, d1
0x1000cb1e8  fmov d9, d0
```

写入：

```asm
0x1000cb6cc  adrp x8, 0x100bd8000
0x1000cb6d0  ldr  x8, [x8, #0xb70]
0x1000cb6d4  add  x8, x20, x8
0x1000cb6d8  stp  d9, d8, [x8]           ; field_b70 = (d9, d8) = (入参 d0, 入参 d1)
0x1000cb6dc  adrp x8, 0x100bd8000
0x1000cb6e0  ldr  x8, [x8, #0xb78]
0x1000cb6e4  add  x8, x20, x8
0x1000cb6e8  ldp  q1, q0, [x19, #0x30]   ; q1 ← q2(原 d2…), q0 ← q3
0x1000cb6ec  stp  d1, d0, [x8]           ; field_b78+0x00 = (入参 d2, 入参 d3)
0x1000cb6f0  ldp  q2, q0, [x19, #0x50]   ; q2 ← q4, q0 ← q5
0x1000cb6f4  stp  d2, d0, [x8, #0x10]    ; field_b78+0x10 = (入参 d4, 入参 d5)
```

**中文解释。** `d1/d0` 取的是 `q2/q3/q4/q5` 的低半，所以最终落盘的就是本函数的 **d0..d5 六个 Double**，顺序为 `(d0,d1)` 与 `(d2,d3,d4,d5)`。写入目标 `x20` 在该函数内被反复换手，但在该处由 `0x1000cb4bc ldr x20,[x19,#0x10]` / `0x1000cb538 ldp x20,x27,[x19,#0x10]` 从栈槽取回，而该栈槽由 `0x1000cb420 str x22,[x19,#0x10]` 写入 —— 即 `x22` = 进入时的 x20，与第 3 节同一上下文对象。

**两个语义守卫（可直接实现）：**

```asm
0x1000cb2e4  fcmp d9, #0.0
0x1000cb2e8  b.le 0x1000cb7d8            ; 入参 d0 <= 0 → 直接跳过（不写）
0x1000cb2ec  fcmp d8, #0.0
0x1000cb2f0  b.le 0x1000cb7d8            ; 入参 d1 <= 0 → 直接跳过
...
0x1000cb300  ldr  x8, [x8, #0xb70] ; 0x1000cb304 add x8,x22,x8 ; 0x1000cb308 ldp d0,d1,[x8]
0x1000cb30c  fcmp d0, d9
0x1000cb310  fccmp d1, d8, #0x0, eq
0x1000cb314  b.ne 0x1000cb350            ; 旧值不等 → 落到写入路径
0x1000cb318  ldr  x8, [x9, #0xb78] ; … ; ldp q0,q1,[x8]    ; 再比 4 个 Double
0x1000cb324  ldp  q2,q3,[x19,#0x30] ; 0x1000cb328 mov.d v2[1],v3[0]
0x1000cb32c  ldp  q3,q4,[x19,#0x50] ; 0x1000cb330 mov.d v3[1],v4[0]
0x1000cb334  fcmeq.2d v1,v1,v3
0x1000cb338  fcmeq.2d v0,v0,v2
0x1000cb33c  uzp1.4s v0,v0,v1 ; xtn.4h v0,v0 ; uminv.4h h0,v0
0x1000cb348  fmov w8, s0
0x1000cb34c  tbnz w8, #0x0, 0x1000cb7d8  ; 6 个 Double 全等 → 跳过写入
```

含义：**d0、d1 必须严格 > 0**（尺寸类正值）；**与上下文对象里已有的 6 个 Double 完全相同则不重复写**（去重）。

### 5. d0..d5 往上一跳：`0x1000cb0f0` 原样透传，并由 `0x1000f6704` 的尾分支进入

```asm
0x1000cb110  fmov d8,  d5
0x1000cb114  fmov d9,  d4
0x1000cb118  fmov d10, d3
0x1000cb11c  fmov d11, d2
0x1000cb120  fmov d12, d1
0x1000cb124  fmov d13, d0
...
0x1000cb14c..0x1000cb160  在 sp+0x20 构造 0x41 字节结构体：前 0x20 字节清零、
                           [sp+0x40]=0、[sp+0x48]=1、[sp+0x50..0x60)=0、[sp+0x60]=0
0x1000cb164  add  x1, sp, #0x20
0x1000cb168  fmov d0, d13
0x1000cb16c  fmov d1, d12
0x1000cb170  fmov d2, d11
0x1000cb174  fmov d3, d10
0x1000cb178  fmov d4, d9
0x1000cb17c  mov  w0, #0x0
0x1000cb180  fmov d5, d8
0x1000cb184  bl   0x1000cb1a8
```

`0x1000cb0f0` 的唯一到达点（全二进制仅一处引用）：

```asm
0x1000f6700  mov  x0, x20
0x1000f6704  b    0x1000cb0f0
```

**中文解释。** `0x1000cb0f0` 不做任何算术，只把 d0..d5 重排进 d8..d13 后再原样放回 d0..d5 调 `0x1000cb1a8`；进入点是一个「同签名尾分支」块（`mov x0,x20; b …`）。该块在其所在流里**没有对 d0..d5 的任何赋值**，所以这 6 个 Double 的值由更上一层（caller / 恢复入口）决定 —— 本轮未再上溯（见「未证实」5）。

### 6. `0x1000cfc30` 的 7 个调用点（写入触发条件）

```
0x1000cf25c  0x1000d2f7c  0x1000d4188  0x1000d5c70  0x1000d5e2c  0x1000d5fc0  0x1000d6124
```

（`blrefs.txt` 与 `full.asm` 双向一致，无其他 `bl 0x1000cfc30`。）调用点 `0x1000cf25c` 的参数装配为：`x0=[x24]`（0x1000cf224 取 0x41 字节结构体的首字 = 身份对象）、`x1=0`、`w2=1`、`x3=&结构体副本(x29-0x100)`、`x4=x22`、`w5=1`；`0x1000cf038`（外层）的 prologue 也用 `mov x19, x20` 继承同一个隐式上下文对象，并在 `0x1000cf258 mov x20,x19` 把它原样交给 `0x1000cfc30`。故第 3 节的 `x19` = 外层 `0x1000cf038` 的 x20 = `0x1000cb1a8` 的 x20。

### 7. 五元组 → JS 参数字典（消费者侧逐指令复核）

生产者把 5 个 Double 写进 task frame：

```asm
0x1000e5a9c  str  d9,  [x22, #0x770]
0x1000e5aa0  str  d10, [x22, #0x778]
0x1000e5aa4  str  d12, [x22, #0x780]
0x1000e5aa8  str  d11, [x22, #0x788]
0x1000e5aac  str  d0,  [x22, #0x790]
0x1000e5ab0  add  x20, x22, #0x770
0x1000e5ab4  bl   0x1000c96d4
0x1000e5ab8  str  x0,  [x22, #0xb30]     ; ← 字典存回 task frame
```

`0x1000c96d4` 用 `x20`（= `x22+0x770`）的 5 个 Double 造字典，键由立即数逐个拼出（Swift small-string）：

```asm
0x1000c9714  mov  x8,#0x6973 ; movk …,#0x6564,lsl#16 ; …,#0x6150,lsl#32 ; …,#0x6464,lsl#48
0x1000c9728  str  x8, [x19, #0x20]!      ; "sidePadd"
0x1000c972c..0x1000c9738  movk 拼 "ing"  ; → 键 "sidePadding"
0x1000c9744  ldp  d0, d1, [x20, #0x10]
0x1000c9748  str  d0, [x0, #0x30]        ; sidePadding   = [x20+0x10]
0x1000c976c  str  d1, [x0, #0x60]        ; topPadding    = [x20+0x18]
0x1000c9798  ldr  d0, [x20, #0x20]
0x1000c979c  str  d0, [x0, #0x90]        ; bottomPadding = [x20+0x20]
0x1000c97c8  ldp  d0, d1, [x20]
0x1000c97cc  str  d0, [x0, #0xc0]        ; viewportWidth = [x20+0x00]
0x1000c97ec  str  d1, [x0, #0xf0]        ; viewportHeight= [x20+0x08]
```

**中文解释。** 字典恰好 5 项，对应 `x22+0x770/778/780/788/790` 五个槽：`viewportWidth=d9`、`viewportHeight=d10`、`sidePadding=d12`、`topPadding=d11+d13`、`bottomPadding=d8+加数+回归值`。`0x1000c97f0 bl 0x10019fd44` 之后 `0x1000c9824 mov x0,x20` 返回，`0x1000e5ab8 str x0,[x22,#0xb30]` 落回 task frame。该帧槽后来在 `0x1000e6390` / `0x1000e641c` / `0x1000e65f4` / `0x1000e6634` 被读出（后两处随后 `bl 0x100976d00` 释放），属于 await 之后的收尾块。

### 8. JS 侧消费（脚本正文，可直接对照）

分页脚本正文在 `0x1009b5630` 起（C 字符串，逐字节读出）：

```javascript
// Adding an EPUB viewport meta tag and attaching a preloaded WebView can update
// WebKit's viewport asynchronously. Never paginate the temporary 980px viewport.
if (typeof viewportWidth === 'number' && typeof viewportHeight === 'number') {
    for (let attempt = 0; attempt < 40; attempt++) {
        if (Math.abs(innerWidth - viewportWidth) < 1 && Math.abs(innerHeight - viewportHeight) < 1) break;
        await new Promise(resolve => setTimeout(resolve, 50));
    }
    if (Math.abs(innerWidth - viewportWidth) >= 1 || Math.abs(innerHeight - viewportHeight) >= 1) {
        throw new Error('EPUB viewport has not settled');
    }
}
// Keep column geometry tied to UIKit while WebKit attaches its viewport.
const pageWidth = typeof viewportWidth === 'number' ? viewportWidth : innerWidth;
const canvasHeight = typeof viewportHeight === 'number' ? viewportHeight : innerHeight;
window.jingyeEPUBPageWidth = pageWidth;
document.getElementById('jingye-epub-extent')?.remove();
const pageTop = typeof topPadding === 'number' ? topPadding : 32;
const pageBottom = typeof bottomPadding === 'number' ? bottomPadding : 12;
const pageHeight = Math.max(canvasHeight - pageTop - pageBottom, 1);
...
```

**中文解释。** JS 的参数名与本轮读出的字典键**完全一致**（`viewportWidth / viewportHeight / topPadding / bottomPadding`，`sidePadding` 在后续 `style.textContent` 的模板里用于 `padding:0 ${sidePadding}px!important; column-width:${Math.max(pageWidth-2*sidePadding,1)}px!important; column-gap:${2*sidePadding}px!important;`，与上级专项一致）。JS 里的 `32` / `12` 只是缺参 fallback，不是 native 数值来源。

### 9. 与 `pageSidePadding(+0x40)` 的关系：本链路上**不存在**这条边（否定范围）

**否定范围与依据（逐条复查）**

| 复查窗口 | 结论 |
|---|---|
| `0x1000cfc30..0x1000d0ab0`（写入者本体，末指令 `0x1000d0ab0 ret`） | 无 `ldr d?,[x?,#0x40]`；`#0x40` 只出现在 metadata instance-size 读（0x1000cfc84 / 0x1000cfcc4）、0x41 字节结构体标志字节（0x1000d04d4 ldrb w9,[x20,#0x40] / 0x1000d04dc strb w9,[x8,#0x40]）、栈帧地址（sub x?,x29,#0x40/#0x48）与 callee-saved 保存恢复 |
| `0x1000cb1a8..0x1000cb720`（源字段写入者） | 写入值只来自 d0..d5；无任何 `+0x40` Double 读 |
| `0x1000cb0f0..0x1000cb1a4`（透传包装） | 只有 `fmov` 重排与 `0x1000cb14c..0x1000cb160` 对 0x41 字节结构体的清零/置 1；无 `+0x40` 读 |
| `0x1000cf038..0x1000cf260`（外层调用者） | `0x1000cf13c ldrb w9,[x24,#0x40]` / `0x1000cf140 strb w9,[x21,#0x40]` 是同一 0x41 字节结构体的标志字节；`0x1000cf078..0x1000cf07c`、`0x1000cf144..0x1000cf150` 是 0x41 字节结构体整块拷贝 |
| 消费者 `0x1000c96d4..0x1000c9838` | 只读 `x20+0x00/0x08/0x10/0x18/0x20`（五个 Double），无 `+0x40` |

**中文解释。** 这两条动态槽的数值是「另一个上下文对象的 6 个 Double」整块搬运，不是 `ReaderSettings.pageSidePadding(+0x40)` 的读值；`+0x40` 在本链路中唯一出现的地方是那个 0x41 字节结构体的 **Bool 标志字节**（偏移 0x40），与 Double 字段同名纯属巧合。因此上一轮文档里「`pageSidePadding → 五元组写入边`」这一缺口，本轮不但没有找到正例，反而在指令层给出了否定范围。

**另一个副产品：** `0x1000cb1a8` 会把这个 6-Double 组合缓存进上下文对象（去重比较），说明该组合是某种**全局几何配置的缓存快照**，而不是每页/每章的临时量。

---

## 未证实

1. **`0x100b70430` / `0x100b70438` 两个偏移全局的初始化点。** 已做全量扫描：对 `full.asm` 跟踪 `adrp` 到页 `0x100b70000` 的寄存器值、再经 `add #imm` 传递，检测所有 `ldr/str/ldrb/strb/ldp/stp/ldur/stur` 到 `[0x100b70000,0x100b70600)`。结果：**这两个地址只被 LOAD，从未被 STORE**（同页的加载点如 `0x1000cd698/0x1000cda8c/0x1000ceefc/0x1000d0534/0x1000d6e60/0x1000d8530/0x1000daf14/0x1000db5e4/0x1000e10f4/0x1000e2930/0x1000e57a0/0x1000e5844`）。扫描另在 `0x1000fc110` 报出一条 `str x25,[x26,#0x20]!` 命中 `0x100b70020`，复核为误报：该处 `x26` 来自 `0x1000fc0e4 bl 0x1000260c8`（metadata accessor 返回值），不是 adrp 物化的地址。另用 8 字节字面指针（`struct.pack('<Q',0x100b70430)` / `0x100b70438`）全文件搜索 0 命中，即不存在 `__TEXT` 字面量间接寻址。因此它可能由运行时（Swift 运行时/元数据，例如 resilient 字段偏移表）写入，也可能是扫描器在 `bl`/`b` 处清空寄存器状态导致漏检 —— 需运行态写 watchpoint 确认。
2. **写入目标 `x27` 的类型名**。字段布局与生产者 continuation 一致（同一对全局偏移 + 16/32 字节两块），但本轮未从 metadata 把该类定为 `EPUBPageController` 或别的类；也没有取得它的字段偏移向量。
3. **源对象（隐式 x20）的类型名与 6 个 Double 的业务命名**。只证明了：d0、d1 必须 > 0（尺寸语义）、d2 进 topPadding、d4 进 bottomPadding、min(d3,d5) 参与 sidePadding 的扣减。是否等于 `(width, height, insetTop, insetLeft, insetBottom, insetRight)` 属推断，未证实。
4. **`0x1000e5ab8` 之后这个字典在哪个 `callAsyncJavaScript` 调用点被传入。** 本二进制里该 ObjC 方法只有 Swift 导入符号 `_$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlery…`（`llvm-nm` 显示 `U`，未定义），且其 selector 字符串在文件里未以 ASCII 命中（`callAsyncJavaScript:arguments:inFrame:inContentWorld:completionHandler:` 返回 -1）。本轮的已知：字典 → `[x22+0xb30]` → 被 `0x1000e6390/0x1000e641c/0x1000e65f4/0x1000e6634` 读出/释放；真正的 await 挂起点未定位，故「传进 callAsyncJavaScript」的最后 3 条指令未闭合。
5. **`0x1000cb0f0` 的 d0..d5 由谁装载。** `0x1000f6704` 是 `mov x0,x20; b` 的尾分支块，块内无 d 寄存器赋值；需上溯到该尾分支块所在的调度函数入口（`x20` 即其上下文）才能闭合。
6. **`x19`（生产者 0x1000e5860 一带的分支开关）以及 8/24 的语义**：维持上一轮结论（24/8 是 `"EPUB"`/`"TXT"` 字符串比较分支选出的 bottomPadding 加数），本轮无新增证据。
7. **`0x10023b9b0` 的返回值语义**（bottomPadding 的最后加数）仍未命名。

---

## 证据索引

| 地址 | 指令 / 字节原文 | 中文解释 |
|---|---|---|
| `0x100b70430`（fileoff `0xb70430`） | `0000000000000000` | 全局偏移槽 1，磁盘值为 0（运行时写） |
| `0x100b70438`（fileoff `0xb70438`） | `0000000000000000` | 全局偏移槽 2，磁盘值为 0 |
| `0x1000d0534..0x1000d0540` | `adrp/ldr #0x430/add/stp d8,d9,[x8]` | **写 slot1（16 字节）** |
| `0x1000d0544..0x1000d0560` | `adrp/ldr #0x438/add/ldur q1/ldur q0/stp q0,q1,[x8]` | **写 slot2（32 字节）** |
| `0x1000cfc54` | `mov x19, x20` | 源对象 = 进入本函数的 x20（隐式） |
| `0x1000d01fc..0x1000d0204` | `ldr x8,[x8,#0xb70] / add / ldp d8,d9,[x8]` | 值来自源对象 field_b70 |
| `0x1000d020c..0x1000d0274` | `ldr x8,[x8,#0xb78] / add x20 / ldp q1,q0,[x20] / stur` | 值来自源对象 field_b78 |
| `0x1000cb6d8` | `stp d9, d8, [x8]` | 写源对象 field_b70 = (入参 d0, d1) |
| `0x1000cb6ec` / `0x1000cb6f4` | `stp d1,d0,[x8]` / `stp d2,d0,[x8,#0x10]` | 写源对象 field_b78 = (d2,d3,d4,d5) |
| `0x1000cb1e4` / `0x1000cb1e8` | `fmov d8,d1` / `fmov d9,d0` | 入参 d0/d1 直接进 d9/d8 |
| `0x1000cb2e4..0x1000cb2f0` | `fcmp d9,#0.0 / b.le`；`fcmp d8,#0.0 / b.le` | d0>0 且 d1>0 的守卫 |
| `0x1000cb30c..0x1000cb34c` | `fcmp/fccmp/fcmeq.2d/uminv/tbnz` | 6 Double 全等则跳过写入（去重） |
| `0x1000cb420` / `0x1000cb4bc` / `0x1000cb538` | `str x22,[x19,#0x10]` / `ldr x20,[x19,#0x10]` / `ldp x20,x27,[x19,#0x10]` | 写入目标 x20 就是隐式上下文 x22 |
| `0x1000cb110..0x1000cb124`、`0x1000cb168..0x1000cb184` | `fmov d8..d13 ← d5..d0`，再 `fmov d0..d5 ← d13..d8`，`bl 0x1000cb1a8` | d0..d5 原样透传 |
| `0x1000f6700` / `0x1000f6704` | `mov x0,x20` / `b 0x1000cb0f0` | 唯一进入路径（尾分支块） |
| `0x1000cf25c` 等 7 处 | `bl 0x1000cfc30` | 写入者的全部调用点 |
| `0x1000cf038` 入口 | `mov x19,x20` … `mov x20,x19` … `bl 0x1000cfc30` | 外层同样用 x20 传上下文 |
| `0x1000cf13c` / `0x1000cf140` | `ldrb w9,[x24,#0x40]` / `strb w9,[x21,#0x40]` | **唯一的 `+0x40` 访问：0x41 字节结构体的 Bool 字节** |
| `0x1000e5a9c..0x1000e5aac` | `str d9/d10/d12/d11/d0,[x22,#0x770..0x790]` | 五元组落 task frame |
| `0x1000e5ab0` / `0x1000e5ab4` / `0x1000e5ab8` | `add x20,x22,#0x770` / `bl 0x1000c96d4` / `str x0,[x22,#0xb30]` | 五元组 → 字典 → 帧槽 |
| `0x1000c9714..0x1000c97ec` | 立即数拼键 + `str d?,[x0,#0x30/0x60/0x90/0xc0/0xf0]` | 字典 5 键：side/top/bottomPadding、viewportWidth/Height |
| `0x1009b5630+` | JS 正文 | `typeof viewportWidth … typeof viewportHeight … topPadding … bottomPadding … pageHeight` |

---

## 可直接实现的部分

### A. 六元组几何快照（替代 `pageSidePadding` 拼凑）

```swift
// 等价的 Swift 结构（字段顺序已被指令锁定，不可调换）
struct GeometrySnapshot {
    var sizeW: Double        // d0  → 写进 field_b70 的第 1 个 Double，生产者里 d9（viewportWidth）
    var sizeH: Double        // d1  → field_b70 第 2 个 Double，生产者里 d10（viewportHeight）
    var topInset: Double     // d2  → field_b78[0]，生产者里 d11（topPadding 的加数）
    var insetC: Double       // d3  → field_b78[1]，参与 min(d3,d5)
    var bottomInset: Double  // d4  → field_b78[2]，生产者里 d8（bottomPadding 的加数）
    var insetD: Double       // d5  → field_b78[3]，参与 min(d3,d5)
}
```

写入规则（照抄 `0x1000cb1a8`）：

```text
if !(d0 > 0 && d1 > 0) { return }                 // 0x1000cb2e4 / 0x1000cb2ec
if snapshot == oldSnapshot(d0,d1,d2,d3,d4,d5) { return }   // 0x1000cb30c..0x1000cb34c
oldSnapshot = (d0, d1, d2, d3, d4, d5)            // 0x1000cb6d8 / 0x1000cb6ec / 0x1000cb6f4
```

### B. 五元组 → JS 参数（照抄 `0x1000c96d4` + 生产者尾部）

```text
viewportWidth  = snap.sizeW
viewportHeight = snap.sizeH
sidePadding    = 0.5 * d12_final            // d12_final 由 sizeW、min(insetC, insetD)、task[0x298]、x19 分支算出
topPadding     = snap.topInset + task[0x298]                       // 0x1000e5a6c fadd d11,d11,d13
bottomPadding  = snap.bottomInset + (EPUB ? 24.0 : 8.0) + f(0x10023b9b0)  // 0x1000e5a80 + 0x1000e5a98
```

JS 端（脚本正文，原样可用）：

```javascript
const pageWidth    = typeof viewportWidth  === 'number' ? viewportWidth  : innerWidth;
const canvasHeight = typeof viewportHeight === 'number' ? viewportHeight : innerHeight;
const pageTop      = typeof topPadding     === 'number' ? topPadding     : 32;
const pageBottom   = typeof bottomPadding  === 'number' ? bottomPadding  : 12;
const pageHeight   = Math.max(canvasHeight - pageTop - pageBottom, 1);
// padding:0 ${sidePadding}px!important;
// column-width:${Math.max(pageWidth - 2*sidePadding, 1)}px!important;
// column-gap:${2*sidePadding}px!important;
```

### C. 禁止事项（依据第 9 节）

- 不得把 `sidePadding` 写成 `ReaderSettings.pageSidePadding(+0x40)`；生成这条值的链路（`0x1000cfc30` / `0x1000cb1a8` / `0x1000cb0f0`）里没有对 `+0x40` Double 的任何读取，`+0x40` 只作为 0x41 字节结构体的 Bool 字节出现。
- 若自研实现需要「与系统一致的左右留白」，只能按 `sidePadding = 0.5*d12_final`（其中 d12_final 由 `sizeW`、`min(insetC, insetD)`、`task[0x298]`、分支开关共同决定）复现，或在运行态读出 `0x100b70430/0x100b70438` 对应的两个字段后再复算。

### D. 运行态最小验证方案（下一步，静态已到边界）

1. 在 `0x1000cb1a8` 入口（`0x1000cb1a8` 处）断点，打印 `x20`（上下文对象）与 `d0..d5`；与 `ReaderView` 的 `pageSize / safeAreaTop / safeAreaBottom / containerSize` 对照，直接给 6 个 Double 定名。
2. 在 `0x1000cb6d8`、`0x1000cb6ec` 与 `0x1000d0540`、`0x1000d0560` 各下写 watchpoint，确认运行时 `*(0x100b70430)`、`*(0x100b70438)` 的实际偏移值，同时抓这两个全局的初始化写者（本轮静态未找到）。
3. 在 `0x1000e5ab8` 后对 `[x22+0xb30]` 的读取点设 watchpoint，顺带抓 `callAsyncJavaScript` 接收方（该符号在本 binary 为未定义导入）。
