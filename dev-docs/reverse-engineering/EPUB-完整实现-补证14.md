# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 14

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，Mach-O image base=`0x100000000`）；以下均为 vaddr。本轮只把静态指令、Swift field descriptor 和已解析的 Writer 链能共同支持的结论写为“已闭合”。Swift resilient class 的运行时 field-offset vector 未被 dump 时，动态 offset 槽不能擅自按 descriptor 字段名命名。

## 已闭合（带证据）

### 1. `displayedPageID` 的声明身份已闭合；提交写入和回滚尚未从静态代码闭合

**地址 / 原文。** `Coordinator` descriptor=`0x1009dc324`、field descriptor=`0x100aaa120`；`/tmp/txtr/meta_all.json` 的原始记录为：

```text
name='Coordinator'
fields=['parent','pageController','displayedPageID','displayedSortKey', ...]
```

补证 6 已确认该 Coordinator 调 `swift_updateClassMetadata2` 时 `w2=46`，其 field-offset vector 为运行时填充；`displayedPageID` 是 index 2 的 Swift `String`，即值表示为两机器字。

**中文解释。** 能严格确认字段名、声明顺序和类型表示；不能由 descriptor 得到其实际 byte offset。

**地址 / 指令。** 目前与 PageCurl prepared 页面通知相邻的可见写是：

```asm
0x1000f5d28  adrp x8,0x100bd8000
0x1000f5d2c  ldr  x8,[x8,#0xbd8]
0x1000f5d30  strb w19,[x0,x8]
```

**中文解释。** 这是经动态 offset 的单字节写入；它不可能是两机器字的 `String` 写入。因此不能把它误认作 `displayedPageID` 的提交，也不能说此字节是“回滚标志”。

**结论。** 本轮未发现已经与 vector[2] 对齐的 `stp x?,x?` 或成对 `str x?`；也未发现“保存旧 String→写新 String→失败分支写回旧 String”的成对 CFG。因此：谁写 `displayedPageID`、新值来自何处、什么条件恢复前值，均为**未证实**。

### 2. PageCurl 的动态 closure 调用和触发入口已闭合；其字段名尚不能命名为 `onCommitPreparedPage`

**地址 / 原文。** `PageCurlReaderView` descriptor=`0x1009dc408`、field descriptor=`0x100aaa474`；`meta_all.json` 原始字段尾部为：

```text
..., 'onForegroundRecoveryFailure', 'onManualInteraction',
'onMissingAdjacentPage', 'onCommitPreparedPage'
```

所以二者的声明 index 分别为 24、25（0-based）。

**地址 / 指令。** Objective-C bridge 在 `0x1000e9934–0x1000e993c` 把两个对象参数送入通知函数：

```asm
0x1000e9934  mov x0,x19
0x1000e9938  mov x1,x20
0x1000e993c  bl  0x1000f5c98
```

`0x1000f5c98` 先 dynamic-cast；成功后从 weak owner 取强引用，检查一个动态 byte 槽：

```asm
0x1000f5d00  adrp x8,0x100b70000
0x1000f5d04  ldr  x8,[x8,#0x5a8]
0x1000f5d08  add  x0,x20,x8
0x1000f5d0c  bl   swift_unknownObjectWeakLoadStrong
0x1000f5d10  cbz  x0,0x1000f5d78
0x1000f5d18  ldr  x8,[x8,#0x490]
0x1000f5d1c  ldrb w8,[x0,x8]
0x1000f5d20  cmp  w8,1
0x1000f5d24  b.eq 0x1000f5d74
```

通过 gate 后，函数把 `x19` 的低字节写到另一动态 byte 槽，再从第三个动态槽读取可选 closure pair，并以 `x19` 为唯一显式参数间接调用：

```asm
0x1000f5d30  strb w19,[x0,x8]
0x1000f5d38  ldr  x8,[x8,#0xbe8]
0x1000f5d3c  add  x8,x0,x8
0x1000f5d40  ldr  x21,[x8]       ; invoke
0x1000f5d44  cbz  x21,0x1000f5d74
0x1000f5d48  ldr  x20,[x8,#8]    ; context
0x1000f5d50  mov  x0,x20
0x1000f5d54  bl   swift_retain
0x1000f5d58  mov  x0,x19
0x1000f5d5c  blr  x21
0x1000f5d64  mov  x0,x21
0x1000f5d68  mov  x1,x20
0x1000f5d6c  bl   0x10009ce30
```

**中文解释。** 已经闭合的是：外部 bridge → `0x1000f5c98` → dynamic-cast / weak-owner / byte gate → 一个可选 closure 的 invoke。`x19` 是传给 closure 的实参；closure context 先 retain、调用后 destroy/release。

但 `0x100bd8be8` 是**运行时** field-offset cache，静态 file bytes 不是已填偏移；没有该 offset 与 PageCurlReaderView index 24/25 的映射，也没有 closure store 点。因此本轮不能把 `blr x21` 命名为 `onCommitPreparedPage`，更不能由其推出该回调已经抵达 Writer。

### 3. Writer 真正被调用的链及参数形态已闭合；其 caller 仍没有 EPUB 身份证据

**地址 / 指令。** 调用点 `0x10013ec94–0x10013ecb0`：

```asm
0x10013ec94  ldr  x0,[x24]
0x10013ec98  ldrb w1,[x24,#8]
0x10013ec9c  bl   0x10043a764
0x10013eca0  mov  x23,x0
0x10013eca4  mov  x0,x25
0x10013eca8  mov  x1,x23
0x10013ecb0  bl   0x1001a696c
```

**中文解释。** ABI 上，`0x1001a696c` 接收来自 `x25` 和 `x23` 的两个参数；其中 `x23` 是 `0x10043a764` 返回值。该段还在此前通过 SwiftUI `State.wrappedValue` 取值（`0x10013ec2c`、`0x10013ec64`），所以这是 UI state 参与的提交调用，不能仅凭寄存器把单位命名为 EPUB 页号、比例或 offset。

**地址 / 指令。** `0x1001a696c` 确实读取 Writer singleton 并调用实际 Writer 工作函数：

```asm
0x1001a6aa4  adrp x8,0x100bd8000
0x1001a6aa8  ldr  x27,[x8,#0xcf8]      ; ReaderProgressWriter singleton
0x1001a6ab8  mov  x0,x24
0x1001a6abc  mov  x1,x25
0x1001a6ac0  mov  x20,x27
0x1001a6ac4  mov  x21,x19
0x1001a6ac8  bl   0x1001b5118
```

**中文解释。** Writer singleton 由 `0x100bd8cf8` 读取；`0x1001b5118` 是此路径的下游写工作入口。既有 Writer 取证已闭合其异步 journal/JSON/Data.write 链，故“该 caller 能进入 Writer”成立。

**地址 / 指令。** 在 `0x1001a6b84–0x1001a6b8c`，一项动态 offset 指向的 `Double` 被从一个记录拷至另一记录：

```asm
0x1001a6b84  ldrsw x8,[x28,#0x20]
0x1001a6b88  ldr d0,[x24,x8]
0x1001a6b8c  str d0,[x27,x8]
```

**中文解释。** Writer 路径至少搬运一个 `Double`，但本片段未给字段名或上游业务对象身份，故其单位不能命名为“EPUB 页号/阅读比例/字符 offset”。

**结论。** 已定位 EPUB/PageCurl 路径 `0x1000e5020`、`0x1000e5620`、`0x1000f5c98` 中未出现 `bl 0x1001a696c` 或对 `0x100bd8cf8` 的读入。全量 `bl` 扫描亦只见 `0x10013ecb0` 这一 direct caller。因 `0x10013ecb0` 的 capture/owner 未静态绑定 `EPUBPageController`、`PageCurlReaderView`、`PagedEPUBView` 或 `ContinuousEPUBView`，**EPUB → Writer 的调用者、参数和单位仍未证实**。

### 4. `pageSidePadding` 到五元组 continuation 的最后“写入边”仍未闭合；五元组的确切生产和消费继续成立

**地址 / 原文。** `ReaderSettings` descriptor=`0x1009d8e38`、field descriptor=`0x100aa5304`，原始 field list 含 `pageSidePadding`。其 value ABI copy 在 `+0x40`：

```asm
0x1001bc0ac  ldr q0,[x20,#0x30]
0x1001bc0b0  str q0,[x19,#0x30]
0x1001bc0b4  ldr d0,[x20,#0x40]
0x1001bc0b8  str d0,[x19,#0x40]
```

**中文解释。** 已证 `pageSidePadding` 是 ReaderSettings value 内的 `Double +0x40`；该证据不是 EPUB continuation 的读边。

**地址 / 指令。** EPUB async continuation `0x1000e5620` 从 task frame 复原对象，再从两个 runtime offset 槽取布局 Double：

```asm
0x1000e5650  ldr x8,[x22,#0xa50]
0x1000e5654  ldr x21,[x22,#0xa48]
0x1000e5658  add x23,x21,x8
...
0x1000e57a0  adrp x10,0x100b70000
0x1000e57a4  ldr  x10,[x10,#0x430]
0x1000e57a8  add  x10,x23,x10
0x1000e57ac  ldp  d9,d10,[x10]
...
0x1000e5844  adrp x8,0x100b70000
0x1000e5848  ldr  x8,[x8,#0x438]
0x1000e584c  add  x8,x23,x8
0x1000e5850  ldp  d11,d0,[x8]
0x1000e5854  ldp  d8,d1,[x8,#0x10]
```

**中文解释。** 五元组输入来自 `x23 + *(0x100b70430)` 与 `x23 + *(0x100b70438)`；二者静态初值均为零，属运行时 metadata 填充的 offset cache，不能直接命名为 ReaderSettings 或 safe-area 字段。

**地址 / 指令。** `d12` 不是直读 settings 值：

```asm
0x1000e5858  fcmp d0,d1
0x1000e585c  fcsel d0,d1,d0,ls
0x1000e5860  ldr  d13,[x22,#0x298]
0x1000e5864  fadd d0,d13,d0
0x1000e5868  fadd d0,d0,d0
0x1000e5870  fmov d12,1.0
...
0x1000e5884  fsub d12,d9,d0       ; 仅一条控制流
```

最终五元组写入及 consumer：

```asm
0x1000e5a74  fmul d12,d12,d1      ; d1=0.5
0x1000e5a9c  str d9,[x22,#0x770]
0x1000e5aa0  str d10,[x22,#0x778]
0x1000e5aa4  str d12,[x22,#0x780]
0x1000e5aa8  str d11,[x22,#0x788]
0x1000e5aac  str d0,[x22,#0x790]
0x1000e5ab0  add x20,x22,#0x770
0x1000e5ab4  bl  0x1000c96d4

0x1000c9744  ldp d0,d1,[x20,#0x10]
0x1000c9748  str d0,[x0,#0x30]    ; sidePadding
0x1000c976c  str d1,[x0,#0x60]    ; topPadding
0x1000c9798  ldr d0,[x20,#0x20]
0x1000c979c  str d0,[x0,#0x90]    ; bottomPadding
```

**中文解释。** 可实施的已证公式是：`sidePadding=0.5*d12_final`；`topPadding=d11+d13`；`bottomPadding=d8+(8或24)+ret(0x10023b9b0)`。但这只是 continuation 的生产/消费边，不证明 `pageSidePadding(+0x40)` 曾写入上述动态槽、`[x22+0x298]` 或 `d12`。

## 未证实

1. **`displayedPageID` 提交/回滚。** 尚无 vector[2] 的 runtime offset，亦无已对齐 String pair store；新 ID 来源、旧值暂存位置、成功提交条件、失败/取消/相邻页缺失时是否恢复旧 ID，全部未证实。
2. **`onCommitPreparedPage` 的 store target / invoke。** field descriptor 只能证明其为 PageCurlReaderView 的 index 25；`0x1000f5d5c blr x21` 的动态槽未和该 index 对齐，故不能命名。其 closure store 位置与捕获体亦未证实。
3. **`onCommitPreparedPage → ReaderProgressWriter`。** 不存在已证的连续调用链；`0x10013ecb0 → 0x1001a696c → 0x1001b5118` 是已证 Writer 链，却未证为 EPUB/PageCurl caller。
4. **EPUB 页面进度到保存的参数/单位。** Writer 片段出现 `Double` copy，却无字段名和 EPUB owner；不能说它是页号、0..1 比例或 readingOffset，不能报告 EPUB caller 地址。
5. **`pageSidePadding → continuation 动态槽`。** 未找到 `ReaderSettings+0x40` 到 `x23+*(0x100b70430/438)`、`[x22+0x298]` 或 `d12` 的 store/load 边；不得以名称或同为 Double 推导。

## 证据索引

|主题|地址|关键原文/作用|
|---|---|---|
|Coordinator 字段|`0x1009dc324` / `0x100aaa120`|`displayedPageID` 为 descriptor index 2；46-slot runtime layout。|
|PageCurl 字段|`0x1009dc408` / `0x100aaa474`|`onMissingAdjacentPage` index 24、`onCommitPreparedPage` index 25。|
|prepared 通知入口|`0x1000e993c`|`bl 0x1000f5c98`。|
|动态 closure invoke|`0x1000f5d40–0x1000f5d6c`|load invoke/context、retain、`blr x21`、destroy；字段名未对齐。|
|Writer direct caller|`0x10013ec94–0x10013ecb0`|两参数调用 `0x1001a696c`。|
|Writer singleton/工作入口|`0x1001a6aa4–0x1001a6ac8`|读 `0x100bd8cf8`，调用 `0x1001b5118`。|
|Writer Double copy|`0x1001a6b84–0x1001a6b8c`|动态 Double 字段从源记录复制到目标记录。|
|settings padding ABI|`0x1001bc0ac–0x1001bc0b8`|`ReaderSettings+0x40` Double copy。|
|五元组输入|`0x1000e57a0–0x1000e5854`|两个 metadata 动态槽加载 Double。|
|五元组/JS consumer|`0x1000e5a74–0x1000e5ab4`、`0x1000c9744–0x1000c979c`|写 aggregate，再映射 `sidePadding/topPadding/bottomPadding`。|

## 可直接实现的部分

以下仅复刻已被指令闭合的行为，不填补未证实的字段映射：

```c
// PageCurl 动态通知的已证控制形态；closure 的属性名未证实。
void notifyPrepared(BridgeObject arg, WeakBox *box) {
    Owner *owner = weakLoadStrong(box);       // 0x1000f5d08..d10
    if (!owner) return;
    if (owner->dynamicByteGate == 1) { release(owner); return; }
    owner->dynamicByteState = low8(arg);      // 0x1000f5d30
    Closure c = owner->dynamicClosure;
    if (c.invoke) { retain(c.context); c.invoke(arg); destroyClosure(c); }
    release(owner);
}

// EPUB pagination 已证的 JS bridge 侧 aggregate 消费。
struct PaginationInsets { double a, b, side, top, bottom; };
// producer：side=0.5*d12_final；top=d11+d13；bottom=d8+(8/24)+helperRet。
// 不可将 d12 或任一输入替换成 ReaderSettings.pageSidePadding，直到抓到写入边。
```

下一步应在运行态完成两项 watchpoint：

1. `swift_updateClassMetadata2` 返回后 dump Coordinator vector[2]，对其两字 String 槽设读写 watchpoint，抓取成功与失败/取消两条完整调用栈；
2. 读取 `0x100b70430/0x100b70438` 实际 offset 后，对 `x23+offset` 的 Double 设写 watchpoint；只有命中 `ReaderSettings+0x40` 的复制链，才能关闭 `pageSidePadding` 的最后写入边。
