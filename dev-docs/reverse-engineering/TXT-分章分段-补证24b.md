# TXT-分章分段：补证 24b（第434轮 A 支窄化续跑）

> 范围严格限于点名 2 条：①`Task.create` 两簇创建点的 stripped mangled 名追证；②`0x100357e20` `and x27,x22,#~7` 语境复核。纯静态（不跑程序、不用 lldb），二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，`vaddr=fileoff+0x100000000`），反汇编 `/tmp/txtr/full.asm`，函数边界仅采 `/tmp/txtr/r176_fstarts.json`（30460 条）。证据继承 `TXT-分章分段-补证23.md` §二.2、§四-1；ABI 判据采 `/tmp/irgen_dl/GenConcurrency.cpp::emitTaskCreate`。

## 一、结论速览

|项|结论|状态|
|---|---|---|
|① A 簇（`0x100357eb8 → 0x1000c8334`）|A 簇 helper 内有 2 个 `_swift_task_create` 调用点：`0x1000c8550` 与 `0x1000c85ac`（均 `bl 0x1009770cc`，`r368_stubmap.json` 绑 `_swift_task_create`）。按 `GenConcurrency.cpp:859-862` 的实参序 `{flags, taskOptions, resultTypeMetadata, taskFunctionPtr, taskFunctionContext}`，得：`x0=flags(0x1c00\|err)`,`x1=taskOptions`,`x2=resultTypeMetadata=GOT(0x100b1d958)+8（绑 `_$sytN`）`,`x3=taskFunctionPtr=0x10097d378`（副路径 `0x10097d370`）,`x4=taskFunctionContext=bridge`。**`name` 不是寄存器裸指针**：它在 `taskOptions` 链的 option record 里（`0x1000c8524 w9=7`）；两簇 caller 的 name String? 均为 `0+0`（nil），故**不存在任何常量名串**。|实参链闭合；符号名未证实|
|① B 簇（`0x10005b280` veneer）|公共体 `0x10005b28c..0x10005b4bc` 内确有 2 个 runtime 调用点：`0x10005b468`、`0x10005b498`。`x2=PreparedTXTReader` metadata（由 veneer 固定 `x5=0x1003e9f84` → `blr x22` 取得，`0x10005b3f0 mov x22,x0`），`x3=0x10098cf0`，`x4=x19`（bridge），`x1=option record`(0x10005b448 `w9=7`) 或 0。name 同为 nil。|实参链闭合；符号名未证实|
|② `0x100357e20`|属 `r176` 函数 `0x1003575bc..0x100357f04`（size 0x948，594 insns）。调用者 2 处：`0x1003575a0`（函数 `0x10035753c..0x1003575bc`，size 0x80）与 `0x100393988`（函数 `0x100393560..0x1003939ac`，size 0x44c，内含 4 次 `_$sScT6cancelyyF`=Task.cancel）。`and x27,x22,#0xfffffffffffffff8` 是「向下 8 对齐」，**只证 `D=floor(C/8)*8`**，是布局兼容约束，不反推 C 已 8 对齐；与补证23 §四-1 一致。|维持（口径不变）|
|合计|闭合 1 条（②语境复核维持）；① 实参链闭合、mangled 符号名未证实（§三 另有 3 处对任务书 x3/槽位标注的更正）。|—|

## 二、证据链（地址 / 指令原文 / 中文解释）

### 2.1 ABI 基线：`_swift_task_create` 的五个寄存器槽位（本轮新取证）

`/tmp/irgen_dl/GenConcurrency.cpp:859-862`（`irgen::emitTaskCreate`）：

```cpp
llvm::CallInst *result = IGF.Builder.CreateCall(
    IGF.IGM.getTaskCreateFunctionPointer(),
    {flags, taskOptions, resultTypeMetadata,
     taskFunctionPtr, taskFunctionContext});
```

中文解释：callee 侧寄存器槽位即 `x0=flags`、`x1=taskOptions(TaskOptionRecord*)`、`x2=resultTypeMetadata`、`x3=taskFunctionPtr(async function pointer 记录地址)`、`x4=taskFunctionContext(闭包 box)`；返回值是 `{task, newContext}` 两元组（`CreateExtractValue(result,{0})/{1}`）。同函数 `:807-813` 说明 `taskName` 是以 **option record** 形式追加（`maybeAddTaskNameOptionRecord(...)` → `TaskOptionKind::InitialTaskName`，`GenConcurrency.cpp:750-758` 的 `InitialTaskNameRecordTraits`，record 第 2 字存 name 指针），所以 **name 不是独立寄存器参数**。

### 2.2 ① A 簇：caller 实参、bridge、两个 runtime 调用点

caller（`r176` 函数 `0x1003575bc`，`bl` 在 `0x100357eb8`）：

```asm
100357ea0  adrp x3,0x10098c000
100357ea4  add  x3,x3,#0xce0        ; x3 = 0x10098cce0（async function pointer 记录）
100357ea8  mov  x0,#0x0             ; name String? word0 = 0
100357eac  mov  x1,#0x0             ; name String? word1 = 0  → nil
100357eb0  ldr  x2,[x19,#0x80]      ; TaskPriority?
100357eb4  mov  x4,x28              ; closure box
100357eb8  bl   0x1000c8334
```

helper 五实参落位（与补证23 §二.2.1 逐条一致）：

```asm
1000c8354  mov x19,x4               ; box
1000c8358  mov x23,x3               ; 0x10098cce0
1000c835c  mov x22,x2               ; priority
1000c8360  mov x21,x1               ; name 高字 = 0
1000c8364  mov x25,x0               ; name 低字 = 0
```

name 复制的守卫：`0x1000c8474 cbz x21,0x1000c84d4` —— 高字为 0 直接跳到「无 name」路径（`0x1000c8478-8480` 的 `bl 0x100974b34`（String 相关）只在非 nil 时执行），**证明两个簇都没有 name 常量串**。

bridge 构造（AFP + context）：

```asm
1000c84ec  adrp x0,0x100b22000
1000c84f0  add  x0,x0,#0x770        ; box metadata
1000c84f4  mov  w1,#0x20            ; size 0x20
1000c84f8  mov  w2,#0x7             ; alignMask 7 → align 8
1000c84fc  bl   0x100976ca0         ; _swift_allocObject
1000c8500  mov  x4,x0
1000c8504  stp  x23,x19,[x0,#0x10]  ; +0x10 = 0x10098cce0(AFP)，+0x18 = box
```

runtime 调用点 1（主路径，`0x1000c8550`）：

```asm
1000c8524  mov  w9,#0x7
1000c8528  stp  x9,x8,[x29,#-0xa8]  ; taskOptions：record kind = 7（name 槽），word1 = x8
1000c852c  stur x28,[x29,#-0x98]    ; 该记录的第 3 字（name 指针槽；非 nil 路径才写 0x100974b34 结果+0x20）
1000c8530  adrp x8,0x100b1d000
1000c8534  ldr  x8,[x8,#0x958]      ; GOT 0x100b1d958 → r358_binds.json: "_$sytN"（Void 类型名符号）
1000c8538  adrp x3,0x10097d000
1000c853c  add  x3,x3,#0x378        ; x3 = 0x10097d378  ← taskFunctionPtr
1000c8540  sub  x1,x29,#0xa8        ; x1 = taskOptions（栈上记录）
1000c8544  add  x2,x8,#0x8          ; x2 = GOT槽值 + 8   ← resultTypeMetadata
1000c8548  mov  x0,x24              ; x0 = flags（0x1000c8410/8430: 0x1c00 | 错误位）
1000c854c  mov  x4,x27              ; x4 = bridge（taskFunctionContext）
1000c8550  bl   0x1009770cc         ; _swift_task_create
```

runtime 调用点 2（无 options 分支，`0x1000c85ac`）：

```asm
1000c8590  mov  x1,#0x0             ; taskOptions = NULL（0x1000c8508 的 orr x8,x26,x20 判零后走到这里）
1000c859c  adrp x3,0x10097d000
1000c85a0  add  x3,x3,#0x370        ; x3 = 0x10097d370
1000c85a4  add  x2,x8,#0x8
1000c85a8  mov  x0,x24
1000c85ac  bl   0x1009770cc         ; x4 仍为 bridge（0x1000c8500 后未改）
```

`x3` 指向记录的字节级解码（`r426a_afp.py` / `r434a2_tasktrace.py`）：

|记录地址|来源指令|`rel` / `frame`|目标|
|---|---|---|---|
|`0x10097d378`|`0x1000c853c add x3,x3,#0x378`|`-8418184` / `0x20`|`0x1000f6018`（`fstart=True`）|
|`0x10097d370`|`0x1000c85a0 add x3,x3,#0x370`|`-8418184` / `0x20`|`0x1000f6018`（`fstart=True`）|
|`0x10098cce0`|caller `0x100357ea4`；bridge `+0x10`|`-5910672` / `0x20`|`0x1003e9c50`（`fstart=True`，size 0xe0）|
|`0x10097f140`|（任务书误标为 x3）|`-8418184` / `0x20`|`0x100177db8`（`fstart=True`，size 0x78）|

`0x1000f6018` 本体（28 insns）尾部：

```asm
1000f6038  adrp x23,0x10097d000
1000f603c  add  x23,x23,#0x348      ; x23 = 0x10097d348（{i32 rel32; u32 frameSize}）
1000f6040  ldr  w0,[x23,#0x4]
1000f6044  bl   0x1009770c0         ; _swift_task_alloc(frame)
1000f604c  str  x0,[x22,#0x10]
1000f6050  adrp x9,0x1000c000
1000f6054  add  x9,x9,#0x3ac        ; 续体 0x1000c3ac
1000f6058  stp  x22,x9,[x0]
1000f605c  ldrsw x9,[x23]
1000f6060  add  x3,x9,x23           ; x3 = 0x10097d348 + rel32
1000f6084  br   x3                  ; alloc 完直接尾跳 async 体
```

中文解释：`taskFunctionPtr` 的落点 `0x1000f6018` 是「`_swift_task_alloc` + 尾跳 AFP 目标」的 async 入口形 thunk；任务书「Task 记录 = `{i32 rel32; u32 frame}` 形态的 AFP 或 record entry」在此得到第二次实例验证。

`0x1003e9c50`（caller x3=0x10098cce0 解出的 async 体）业务语义：

```asm
1003e9c7c  bl 0x1001bf3b0           ; Book metadata accessor（→0x10002aad8，desc 0x1009d8f2c = txt_reader.Book）
1003e9c98  bl 0x1003d7444           ; ReaderView metadata accessor（desc 0x1009db8fc = txt_reader.ReaderView）
1003e9cbc  ldp x21,x23,[x20,#0x10]  ; box 两字
1003e9cc0  ldrb w24,[x20,#0x20]
1003e9cd4  bl 0x1009770c0           ; _swift_task_alloc
1003e9d2c  b  0x10035c4b8           ; 续体把 x4..x7 写 ctx+0x538..0x548
10035c4d8  str x5,[x22,#0x540]      ; ReaderView*（与补证23 §2.3 ctx+0x540 一致）
```

### 2.3 ① B 簇：veneer、公共体、两个 runtime 调用点（本轮补齐）

两处 caller（`0x10035c858` 属 `0x10035c564`；`0x10035cda0` 属 `0x10035c9f8`）：

```asm
10035c840  adrp x3,0x10098c000 / 10035c844 add x3,x3,#0xcf0   ; 0x10098cf0
10035c848  mov x0,#0x0 / 10035c84c mov x1,#0x0                ; name = nil
10035c850  mov x2,x23 / 10035c854 mov x4,x25 / 10035c858 bl 0x10005b280
10035cd88  adrp x3,0x10098c000 / 10035cd8c add x3,x3,#0xcf0
10035cd90  mov x0,#0x0 / 10035cd94 mov x1,#0x0
10035cd98  mov x2,x23 / 10035cd9c mov x4,x25 / 10035cda0 bl 0x10005b280
```

veneer 与固定 `x5`：

```asm
10005b280  adrp x5,0x1003e9000
10005b284  add  x5,x5,#0xf84        ; x5 = 0x1003e9f84
10005b288  b    0x10005b28c         ; 进公共体（r176 起点 0x10005b28c）
10005b3e8  mov  x0,#0x0
10005b3ec  blr  x22                 ; 调 x5 = 0x1003e9f84
10005b3f0  mov  x22,x0              ; x22 ← PreparedTXTReader metadata
```

`0x1003e9f84` 本体（5 insns，`r176` 起点）：

```asm
1003e9f84  adrp x1,0x100b7d000 / 1003e9f88 add x1,x1,#0xad8
1003e9f8c  adrp x2,0x1009db000 / 1003e9f90 add x2,x2,#0x92c   ; desc 0x1009db92c
1003e9f94  b    0x10002aad8                                   ; 通用 metadata accessor
```

`r412c_desc.py 0x1009db92c`：`flags=0x00010051 kind=17(Struct) generic=False unique=True`，`fullname` 尾段 `PreparedTXTReader`；字段 `[0..9]= book/content/text/index/blocks/paginationBlocks/bookmarks/annotations/scrollItems/initialMatch`。故 B 簇 `x2` 就是 **`PreparedTXTReader` metadata**。

公共体内的两个 `_swift_task_create` 调用点（本轮补取证，之前缺）：

```asm
10005b444  mov  x8,#0x0
10005b448  mov  w9,#0x7
10005b44c  stp  x9,x8,[x29,#-0xa8]   ; taskOptions：kind=7（name 槽）
10005b450  stur x25,[x29,#-0x98]
10005b454  sub  x1,x29,#0xa8         ; x1 = taskOptions
10005b458  mov  x0,x24               ; flags
10005b45c  mov  x2,x22               ; resultTypeMetadata = PreparedTXTReader
10005b460  mov  x3,x21               ; taskFunctionPtr = 0x10098cf0
10005b464  mov  x4,x19               ; taskFunctionContext = bridge
10005b468  bl   0x1009770cc          ; _swift_task_create ①
...
10005b488  mov  x1,#0x0              ; taskOptions = NULL
10005b48c  mov  x0,x24
10005b490  mov  x3,x21
10005b494  mov  x4,x19
10005b498  bl   0x1009770cc          ; _swift_task_create ②
```

`0x10098cf0` 记录（`0x10098cce0` 起 64 B dump 的 +0x10 处）：`e8d1a5ff 20000000` → `rel=-5910040`、`frame=0x20` → `0x1003e9ed8`。

### 2.4 ② `0x100357e20` 语境复核

函数身份（`r176_fstarts.json` 二分）：

|地址|所属函数起点|下一函数起点|是否精确起点|
|---|---|---|---|
|`0x100357e20`|`0x1003575bc`|`0x100357f04`|否|
|`0x100357eb8`|`0x1003575bc`|`0x100357f04`|否|
|`0x1000c8550`|`0x1000c8334`|（见下）|否|

`r426a_fn.py 0x100357e20` 头行：`# func 0x1003575bc .. 0x100357f04  size 0x948  (594 insns)`。

调用者 / 被调用者：

|方向|地址|所在函数|说明|
|---|---|---|---|
|调用者|`0x1003575a0 bl 0x1003575bc`|`0x10035753c..0x1003575bc`（32 insns）|该函数先 `bl 0x1003d7444`（ReaderView accessor）、读 FOV `[x0,#0xf8]`、`bl 0x1009740f0`（`State.wrappedValue.set`），再依次 `bl 0x1003575bc` / `0x100357f04` / `0x100358778`（三连体，典型 body/onChange 刷新组）|
|调用者|`0x100393988 bl 0x1003575bc`|`0x100393560..0x1003939ac`（275 insns）|内含 4 次 `bl 0x1009750bc`（`_$sScT6cancelyyF` = Task.cancel）与多次 `State.wrappedValue` get/set，属「取消任务 + 复位状态」路径|
|上游|`0x1003658a0 bl 0x100393560`|`0x1003656c0..0x1003658c8`|`0x100393560` 的唯一直接调用者|
|被调用（函数内）|`0x100357e34 bl 0x100976ca0`|—|`_swift_allocObject`（盒 size = `D+0x30`）|

对齐语义原文（`0x100357df0..0x100357e38`）：

```asm
100357df0  ldrb w8,[x8,#0x50]       ; VWT +0x50 = alignMask
100357df4  add  x9,x8,#0x21
100357df8  bic  x24,x9,x8           ; 首字段偏移（对齐修正）
100357e00  ldrb w9,[x9,#0x50]       ; 另一类型 alignMask
100357e04  add  x10,x28,x9
100357e08  add  x10,x10,x24
100357e10  bic  x21,x10,x9
100357e18  add  x22,x21,x10         ; C
100357e1c  orr  x8,x8,x9            ; 合成 alignMask
100357e20  and  x27,x22,#0xfffffffffffffff8   ; D = floor(C/8)*8
100357e24  adrp x0,0x100b2e000 / 100357e28 add x0,x0,#0xdb8   ; box metadata
100357e2c  add  x1,x27,#0x30        ; 盒 size = D + 0x30
100357e30  orr  x2,x8,#0x7
100357e34  bl   0x100976ca0         ; _swift_allocObject
100357e7c  strb w8,[x28,x22]        ; Bool 落在 C 处（D 之后）
100357e8c  stp  x10,x9,[x8,#0x8]    ; 40 B payload 从 D+8 起
```

裁定（与补证23 §四-1 一致，本轮无新证据推翻）：`and x27,x22,#~7` 是**向下 8 对齐**，只证 `D=floor(C/8)*8`；`D+0x30` 分配与 `D+8` 放 payload 属**布局兼容约束**，不能反推 C 已 8 对齐，因此也不能单独证明 `sizeof(ReaderView)%8==0`。

## 三、更正

1. **更正任务书 A 簇 `x3` 标注。** 任务书写「`0x1000c8550` 调 `_swift_task_create`，x3=record `0x10097f140`」。实测 `0x1000c8538 adrp x3,0x10097d000` + `0x1000c853c add x3,x3,#0x378` → **x3=0x10097d378**（副路径 `0x1000c859c-5a0` → **0x10097d370**）。`0x10097f140` 只是另一条无关记录：`{rel=-8418184, frame=0x20} → 0x100177db8`，其体尾部 `b 0x10007b7d8`，后者取 `ContinuousClock` metadata 并 `b _swift_task_switch`，属时钟/延时类 async 体。**且 `0x10097f140` 不以任何 `bl`/`adrp` 形式被 `0x1003575bc` 或 `0x1000c8334` 引用**（`rg '10097f140' full.asm` 无命中）。
2. **更正任务书的寄存器槽位映射（依据 `GenConcurrency.cpp:859-862`）。** 任务书写「x3（result-type metadata 指针）与 x1（name 指针）」。真实 ABI：**x2=resultTypeMetadata、x3=taskFunctionPtr(AFP)、x1=taskOptions（TaskOptionRecord 链）、x4=taskFunctionContext**；`name` 只作为 option record 的一个字段存在（`InitialTaskNameRecordTraits`，`GenConcurrency.cpp:750-758`），不是一个独立寄存器指针。A 簇实测 record `0x1000c8524 w9=7`（kind=7，name 槽）落栈，B 簇 `0x10005b448 w9=7` 同形。
3. **更正「A 簇 x3 是类型 metadata」的理解。** x3 指向 `{i32 rel32; u32 frame}` 记录（→`0x1000f6018` alloc+尾跳 thunk），是 **async function pointer 记录地址**而非 metadata 本体；本镜像 `x2`（resultTypeMetadata）才是 metadata 相关指针：A 簇为 `[GOT 0x100b1d958] + 8`（`r358_binds.json`: `0x100b1d958 → "_$sytN"`），B 簇为 `PreparedTXTReader` metadata（accessor `0x1003e9f84`）。

## 四、未证实

1. **两簇 helper 的完整 mangled 符号名：未证实。** A 簇 helper `0x1000c8334`、B 簇 veneer `0x10005b280` 与公共体 `0x10005b28c` 在符号表均已 strip；`r368_stubmap.json`（stub）与 `r358_binds.json`（GOT bind）只覆盖 runtime 导入与 stub，不含这两个 helper 的名字。停点：只有 dSYM / 未 strip 构建 / 运行时 backtrace 的符号服务器能补。
2. **`name` 常量串：已确认不存在**（非「未证实」）。A 簇 caller 为 `0x100357ea8 mov x0,#0` / `0x100357eac mov x1,#0`，B 簇为 `0x10035c848`+`0x10035c84c`；`0x10035cd90`+`0x10035cd94`，均两字全 0；且 helper `0x1000c8474 cbz x21,0x1000c84d4` 走 nil 路径。因此无 name 文本可填。
3. **`_$sytN + 8` 作为 resultTypeMetadata 的结构含义：未证实（低优先级）。** `r358_binds.json` 只说 GOT `0x100b1d958` 绑 `_$sytN`（`_$syXlN`/`_$sypN`/`_$sytN`/`_$sytWV` 四个相邻绑定见 `0x100b1d948/950/958/960`）。`_$sytN` 是 Void 的类型名符号（Mangling 后缀 `N`），但「+8」后指向的 metadata 结构字段未在本轮本地源码里找到逐字对应，只报事实 `ldr x8,[x8,#0x958]; add x2,x8,#8`。
4. **TaskOptionRecord kind 编号 7 的枚举名：未证实。** `GenConcurrency.cpp` 只给出 `TaskOptionRecordKind::InitialTaskName` 等枚举名（`/tmp/irgen_dl/GenConcurrency.cpp:571/656/681/703/728/758`），枚举的数值定义（`include/swift/ABI/TaskOptions.h`）不在本地下载集内，故只报「kind=7（name 槽，由紧邻的 name 缓冲写入与 `w9=7` 形态判定）」，不写 `InitialTaskName == 7`。
5. **`0x10035753c` 的直接调用者：未证实。** `rg '10035753c' full.asm` 只命中函数自身首指令；说明该函数经函数指针/SwiftUI 闭包装配器间接调用，非 `bl` 直接可达。
6. **B 簇 `0x1003e9ed8`（`0x10098cf0` 记录解出）的业务语义：未取证。** 本轮只解到目标地址，未展开其函数体（A 簇对应体已展开为 ReaderView 内容加载）。

## 五、本轮新脚本与产物清单

|文件|作用|关键输出|
|---|---|---|
|`/tmp/txtr/r434a2_tasktrace.py`|读 AFP/记录 `{i32 rel32; u32 frame}`，判目标是否 `r176` 起点，并打印两簇实参摘要|`A call=0x100357eb8 … x3/AFP=0x10097f140…`→指向 `0x100177db8`；B 簇 `x3=0x10098cf0`|
|/tmp/txtr/r434a2_notes.txt|本轮命令行取证摘要（可用同法复跑）|见下方复现命令|

**复现命令：**

```sh
cd /tmp/txtr
python3 r426a_afp.py 0x10097f140
python3 r426a_afp.py 0x10098cce0
python3 r426b_rd.py 0x1000c8520 0x1000c85b0 --ann     # A 簇两个 _swift_task_create 调用点
python3 r426b_rd.py 0x10005b414 0x10005b4c0 --ann     # B 簇两个 _swift_task_create 调用点
python3 r426a_fn.py 0x100357e20                       # ② 所在函数 0x1003575bc..0x100357f04
python3 r426a_fn.py 0x10035753c                       # 调用者 0x1003575a0 所在函数
python3 r426a_fn.py 0x100393560                       # 调用者 0x100393988 所在函数
python3 r412c_desc.py 0x1009db92c                     # PreparedTXTReader 描述符
rg -n -A40 'emitTaskCreate' /tmp/irgen_dl/GenConcurrency.cpp | head -60
```
