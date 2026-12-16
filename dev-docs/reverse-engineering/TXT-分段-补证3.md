# TXT 分段补证 3（排队）

> 分析启动时间：2026-12-16。证据标准：仅记录可由 Mach-O 文件偏移/虚拟地址、反汇编指令及交叉引用直接支持的结论；未闭合处显式标为“未证实”。

## 一、`w28`、清零路径与一次一般 TextBlock append 的状态序列

### 结论

1. **`w28` 不是数组下标，也不是 `ctx+0x40` 的值；到达清零比较 `0x10022c61c` 的这条路径上，它等于一次 `0x10023fc50` 返回的 `x0`。** 证据是：`0x10022c63c: bl 0x10023fc50` 后 `0x10022c640: mov x23,x0; 0x10022c644: mov x20,x1; 0x10022c648: mov x28,x22`；其中 `x22` 刚在 `0x10022c610: mov x22,x1` 保存自**前一**次 `0x100974b40` 的返回第二 word。因此此处 `w28` 的最终值来自该前一返回的 `x1`，不是 `0x10023fc50` 的返回值。其源级类型/业务含义**未证实**。
2. **清零的机器条件完整为：前一对返回第二 word的 `w28` 与常数 1 不相等时，清 `ctx+0x40`。** `0x10022c61c: cmp w28,#1`（bytes `9f070071`）→ `0x10022c620: cset w20,eq`（`f4179f1a`）→ 中间调用未覆写保存的 `w20` → `0x10022c654: tbz w20,#0,0x10022c6e0`（`74040036`）→ `0x10022c6e0: str wzr,[x19,#0x40]`（`7f4200b9`）。所以“何时清零”的寄存器条件已证实；`w28==1` 的文本业务语义未证实。
3. **对一般 append，`ctx+0x40` 的读写全序列可还原为：规则匹配路径可置 1；随后按 `w28 != 1` 清 0；最后低位写入新 TextBlock 的 `continuesParagraph` payload。** 它不是“置 1 后跳过 append”：置位后 `0x10022c47c: cmp w22,#3`，`0x10022c480: b.ne 0x10022c6fc`，而 `0x10022c6fc` 直接读取状态并流向后续一般 append；append 在 `0x10022cb84..cbd8`。

### 逐指令数据流

`x19` 为扫描函数 `0x10022b890` 的栈帧基址：`0x10022b8ac: sub sp,sp,#0x270`（`ffc309d1`），`0x10022b8b0: mov x19,sp`（`f3030091`）。所以 `ctx+0x40` 是 frame-local 32-bit 槽，不是 TextBlock 的 `+0x40`。

规则表每项 0x20 bytes：`0x10022c2f0: ldr x8,[x19,#0x50]`，`0x10022c2f4: add x8,x8,x24,lsl#5`，`0x10022c2f8: ldrb w27,[x8]`（kind），`0x10022c300: ldrb w25,[x8,#0x18]`（flagB）。置位块为：

```asm
0x10022c470  mov  x23,#0
0x10022c474  mov  w8,#1                 ; 28 00 80 52
0x10022c478  str  w8,[x19,#0x40]         ; 68 42 00 b9
```

清零后的读与写入为：

```asm
0x10022c6e0  str  wzr,[x19,#0x40]        ; w28 != 1 的路径
0x10022c6fc  ldr  w27,[x19,#0x40]
...
0x10022c964  and  w24,w27,#1
...
0x10022cbd4  strb w24,[x8,#0x50]         ; x8=当前 0x38-byte TextBlock
```

### 严格伪代码

```c
// 仅为寄存器/控制流等价物；w28 的业务命名未证实。
if (((rule.flagB & 1) && rule.kind != 2) ||
    (!(rule.flagB & 1) && x23 >= objc_message_result && rule.kind != 2)) {
    ctx->state40 = 1;                         // 0x10022c470..c478
}

// 路径 0x10022c5f0..c670：w28 = 前一 String/helper 返回的 x1；
// 不能将它命名为“行号”“匹配数”或“是否标题”。
if ((uint32_t)w28 != 1) ctx->state40 = 0;     // 0x10022c61c..c620,c654,c6e0
block->continuesParagraph_payload = ctx->state40 & 1; // c6fc,c964,cbd4
```

`x23 >= objc_message_result` 的比较可证实在 `0x10022c40c: cmp x23,x0`、`0x10022c414: b.ge 0x10022c458`；但 selector 经 GOT 取址（`0x10022c3fc..c408`），本轮未由 Mach-O bind 信息复原，故“matches 数/章节标题/上一候选”的解释均**未证实**。

