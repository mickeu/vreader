# TXT 分页补证 18：四个无名地址定名 + 闭包盒 0x100b29098/0x100b29070 与 0x1002b78b0 元数据用途

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**本轮口径**：`full.asm` + `r197_dump2.py`（adrp/GOT/x29 折叠注释）+ `r213_idx.py`/`r214_fast.py` + `stubmap.json` + `fieldmd.txt` + `cstring_addr.txt` + 二进制直读；不用 r2 批量命令。
**收口目标**（补证 17 §五 未证实 1–8 中指定两项）：
- A. 四个无 stubmap 名地址 `0x10096f8c8` / `0x1000c8334` / `0x1002acb1c` / `0x1001bf3b0` 逐个展开定名（GOT 槽？metadata accessor？函数？），给调用点与证据。
- B. 闭包盒 `0x100b29098` / `0x100b29070` 的源级名 + `0x1002b78b0` 元数据用途（fieldmd / typeref / mangled 串还原）。

**收口状态**：
- A-1 `0x10096f8c8` **已闭合** —— clang 内联 `__isPlatformVersionAtLeast`（§一，108 个 `if #available(iOS …)` 站点）。
- A-2 `0x1002acb1c` / `0x1001bf3b0` **已闭合** —— 两枚 singleton 类型元数据访问器（§二），类型名 = `txt_reader.BookTextSearchView` / `txt_reader.Book`（§8.1）。
- A-3 `0x1000c8334` **已闭合** —— out-of-line 的 Swift `Task` 创建通用体（§三）。
- B `0x100b29098` / `0x100b29070` **已闭合到**「闭包上下文堆元数据（HeapLocalVariable, 0x400）+ 唯一消费点 `0x10020de80`/`0x10020df1c` + 销毁函数 `0x10024d140` + 捕获类型 `[BookTextSearchResult]`（§8.2）」；**源级名（闭包 #N in …）仍未得**（§六-2）。
- `0x1002b78b0` 元数据用途 **未展开**（§六-3）。

## 结论先行

1. **`0x10096f8c8` = `__isPlatformVersionAtLeast`（clang 内联的 C helper，不是 Swift 函数）**：`10096f904 lsl w8,w1,#16` / `bfi w8,w2,#8,#8` / `bfxil w8,w3,#0,#8` 把 `major/minor/patch` 压成 24 位，`10096f910 stp w0,w8,[sp]` + `mov w0,#1` + `bl _availability_version_check(1, &dyld_platform_version)`；无符号（`LC_SYMTAB` 仅 2 条有地址的 nlist，四目标均无 sym），108 个 `bl` 站点全是 `w0=2`(=iOS) + 版本号（18.0×75、26.0×11、16.0×7、17.0×6、15.4×5、18.1×3、17.5×1）。⇒ 补证 17 §五-5 的「`w0=2, w1=0x12`」= `if #available(iOS 18, *)`。
2. **`0x1002acb1c` / `0x1001bf3b0` = 两枚「singleton 类型元数据访问器」thunk**：各 5 条指令（`adrp x1` 缓存槽 + `adrp x2` 描述符 + `b 0x10002aad8`），公共体 `0x10002aad8` 先 `ldr x0,[x1]` 查槽、未命中 `bl 0x100976eec` = **`swift_getSingletonMetadata(request, descriptor)`**。槽/描述符：`0x100b77e78`+`0x1009da400`、`0x100b73880`+`0x1009d8f2c`。
3. **`0x1000c8334` = 编译器 out-of-line 的 Swift `Task` 创建通用体**（`Task.init(name:priority:executorPreference:operation:)`，`Success == Void`）：64 个调用站点，实参 `(String? 名称, TaskPriority?, AsyncFunctionPointer 记录, 外层捕获盒)`；体内依次 `TaskPriority` 元数据访问器（`0x10097508c`→`_$sScPMa`）、`TaskPriority.rawValue`（`0x100975080`）、`Actor.unownedExecutor`（`0x100975008`）、`String.utf8CString`（`0x100974b34`）、`swift_allocObject(0x100b22798,0x20,7)`、栈上 `TaskOptionRecord{Flags=7}`、`swift_task_create`（`futureResultType = _$sytN+8` = `()` 元数据）。`7 = TaskOptionRecordKind::InitialTaskName`（Swift ABI 头文件核实）。
4. **闭包盒 `0x100b29098` / `0x100b29070` = `MetadataKind::HeapLocalVariable`(=0x400) 的闭包上下文堆元数据**，各 0x28 B：`+0x08 = 0x10`（盒头长）、`+0x10` → `__swift5_capture` 描述符（`0x100abf904` / `0x100abf8f4`）、`+0x18` → `__text` 销毁函数（`0x10024d140` = 释放捕获 + `swift_deallocObject(box,0x20,7)`；`0x10024d7f4` = 4 字节跳板 `b 0x10024c0e4`）。全镜像各只有 **1 个**消费点：`0x10020de80`（任务名非空分支）/ `0x10020df1c`（任务名为空分支），都在 `0x10020dd28` 内，`swift_allocObject(…, 0x20, 7)` + `stp x22,x19,[x0,#0x10]`。
5. **对旧报告的订正**：补证 17 §五-5 的三条「无 stubmap 名、功能未定」全部定名（§五）；补证 17 §五-6 的「`kind=7` 枚举含义无符号可对照」已由 Swift ABI 头文件闭合。
6. **（§8 追加）**两枚访问器的类型名 = **`txt_reader.BookTextSearchView`**（`0x1002acb1c`，描述符 `0x1009da400`）与 **`txt_reader.Book`**（`0x1001bf3b0`，描述符 `0x1009d8f2c`），kind = 17（Struct）、isUnique = 1、父模块 `txt_reader`（`0x1009d7264`）；两枚闭包盒 `__swift5_capture` 描述的捕获类型均 = **`[BookTextSearchResult]`**（1 个捕获，自相对指针 `0x100abf8fc + (−666192)` → `0x100a1ceac` → symbolic ref → GOT `0x100b18210` → `0x1009d9214`）。


---

## 一、`0x10096f8c8` = 编译器内联的 `__isPlatformVersionAtLeast(platform, major, minor, patch)`（判定：证实）

### 1.1 身份与函数边界

- `0x10096f8c8` 是 **r176 函数起点**，`0x10096f8c8..0x10096fa50`，**size 0x188**（97 条指令；`r176_fstarts.json`）。
- `LC_SYMTAB`（3263 条 nlist，仅 2 条 `n_value != 0`）里 **无任何符号覆盖它**（`r223_symtab.py`：`no sym within 0x40`）；`stubmap.json` 亦无。它是**局部（local）编译器 helper**，故只能按语义定名。
- 它不是一个「Swift 函数」：无 `orr x29` async 标记、无 Swift 上下文寄存器约定，用栈保护（`___stack_chk_guard` / `__stack_chk_fail`）与 `_availability_version_check` —— 典型的 **clang 生成 C helper**。

### 1.2 逐指令还原（关键段）

```asm
10096f8c8:  sub  sp, sp, #0x40
10096f8cc/8d0/8d4:  stp x22,x21 / x20,x19 / x29,x30
10096f8d8:  adrp x8, 0x100b19000
10096f8dc:  ldr  x8, [x8, #0xf38]          ; ___stack_chk_guard   → 栈保护
10096f8e4:  str  x8, [sp, #0x8]
10096f8e8:  adrp x8, 0x100bd8000
10096f8ec:  ldr  x8, [x8, #0x9b8]          ; ★ 读 BSS 0x100bd89b8（dispatch_once token）
10096f8f0:  cmn  x8, #0x1                  ; token == -1（已跑过）?
10096f8f4:  b.ne 0x10096f93c               ;  否 → 走下面的 lazy 初始化分支
10096f8f8:  adrp x8, 0x100bd8000
10096f8fc:  ldr  x8, [x8, #0x9c0]          ; ★ BSS 0x100bd89c0 = availability_version_check 指针
10096f900:  cbz  x8, 0x10096f96c           ;  为 NULL → 走「自己解析版本」的慢路
10096f904:  lsl  w8, w1, #16               ; ★ w8 = major << 16
10096f908:  bfi  w8, w2, #8, #8            ;   | (minor << 8)
10096f90c:  bfxil w8, w3, #0, #8           ;   | patch
10096f910:  stp  w0, w8, [sp]              ; ★ 栈上 8 字节 = { platform, packed_version }
10096f914:  mov  x1, sp                    ; 第 2 实参 = &dyld_platform_version
10096f918:  mov  w0, #0x1                  ; 第 1 实参 = count = 1
10096f91c:  bl   0x100976640               ; IMPORT _availability_version_check
10096f9a4:  cmp  x9, x8                    ; 栈保护校验
10096f9d8:  b.ne 0x10096fa1c               ;  → bl 0x100976634 IMPORT __stack_chk_fail
```

**中文解释**：
- `stp w0, w8, [sp]` + `mov w0,#1` + `mov x1,sp` + `bl _availability_version_check` 精确对应 Apple `<AvailabilityVersions.h>` 的
  `availability_version_check(int count, const struct dyld_platform_version *versions)`，其中
  `struct dyld_platform_version { uint32_t platform; uint32_t min_version; /* major<<16|minor<<8|patch */ }`。
- 参数打包（`lsl #16` / `bfi #8,8` / `bfxil #0,8`）＝ `major/ minor/ patch` 三字节压进 24 位，这是该 helper 的标志性编码。
- 返回值：`cmp w8,w1 / cset w0, ge`（`0x10096fa00` 附近）与 `mov w0,#0 / mov w0,#1` 双返回 ⇒ **返回 `bool`：宿主版本 ≥ 请求版本**。

### 1.3 慢路（无 `availability_version_check` 时）＝ 解析 `SystemVersion.plist`

`0x10096f96c..0x10096f9b8` 分支里读 BSS `0x100bd89a0/9a4/9a8` 三个 u32 与 `w1/w2/w3` 逐级 `cmp/b.gt/b.le`，即「比较缓存的宿主版本三元组」。这三个 u32 由另一条 `dispatch_once` 链填充：

| 站点 | 事实 |
|---|---|
| `0x100971be0` | `adrp x0,0x100bd8000; add x0,#0x9b0; adrp x2; add x2,#0x8c0(=0x10096f8c0); b 0x10096fd78` |
| `0x100971bcc` | `adrp x0,0x100bd8000; add x0,#0x9b8; adrp x2; add x2,#0xa50(=0x10096fa50); b 0x10096fd78` |
| `0x10096fd78`（size 8） | `mov x1,#0x0; b 0x100976718` = **`dispatch_once_f(token, NULL, block)`** |
| `0x10096f8c0`（size 8） | `mov w0,#1; b 0x10096fa58` ＝ 以「强制」模式跑 plist 版本探测 |
| `0x10096fa50`（size 8） | `mov w0,#0; b 0x10096fa58` |
| `0x10096fa58`（0x320 B） | 9 次 `dlsym(RTLD_NEXT = -2, ...)`：`kCFAllocatorNull` / `CFDataCreateWithBytesNoCopy` / `CFPropertyListCreateWithData` / `CFPropertyListCreateFromXMLData` / `CFStringCreateWithCStringNoCopy` / `CFDictionaryGetValue` / `CFGetTypeID` / `CFStringGetTypeID` / `CFStringGetCString` / `CFRelease`；字符串 `0x1009d6f47` = **`/System/Library/CoreServices/SystemVersion.plist`**、`0x1009d6f78` = **`ProductVersion`**、`0x1009d6f87` = **`%d.%d.%d`** → `sscanf` 结果写进 `0x100bd89a0/9a4/9a8` |

（`0x10096fa58` 的 adrp+add 目标由 `r223_adrpadd.py` 折叠得出；CF 符号名逐条读自 `__cstring`，见 §七 证据索引。）
⇒ BSS 语义闭合：`0x100bd89b8` / `0x100bd89b0` = 两个 `dispatch_once_t`；`0x100bd89c0` = `availability_version_check` 函数指针；`0x100bd89a0/9a4/9a8` = 宿主 (major, minor, patch)。

### 1.4 108 个调用站点全是 `if #available`（本轮全量扫描）

`r223_avail.py` 全镜像扫 `bl 0x10096f8c8`：**108 个站点**，全部形如

```asm
mov w0, #0x2      ; platform = 2 = PLATFORM_IOS
mov w1, #0x12     ; major = 18
mov w2, #0x0      ; minor = 0
mov w3, #0x0      ; patch = 0
bl  0x10096f8c8
cbz w0, <else 分支>
```

**逐站点解出的 (w0, w1, w2, w3) 统计（108/108 站点 w0 均为 2 = iOS）**：

| 请求版本 | (w0,w1,w2,w3) | 站点数 | 代表站点 |
|---|---|---:|---|
| iOS 18.0 | (2,0x18,0,0) | **75** | `0x100046940`、`0x1000c7270`、… 含 **`0x1002b8aec`（函数 `0x1002b87d4`，补证 17 §四 的搜索 Task 父 resume）** |
| iOS 26.0 | (2,0x1a,0,0) | 11 | `0x1000180a0`、`0x1000181d8`、`0x1001ead20`、`0x1002cba48`、`0x1002d30bc`、`0x10032f08c`、`0x10032f61c`、`0x100331058`、`0x10033136c`、`0x10033176c`、`0x1003318b8` |
| iOS 16.0 | (2,0x10,0,0) | 7 | `0x1004bafc8`、`0x10059c164`、`0x1007aca20`、`0x1007acb14`、`0x10086eb10`、`0x1008c46e8`、`0x1008c4754` |
| iOS 17.0 | (2,0x11,0,0) | 6 | `0x1004fb410`、`0x10050ff8c`、`0x100511a24`、`0x100515ee0`、`0x1005184a8`、`0x1005b9384` |
| iOS 15.4 | (2,0xf,4,0) | 5 | `0x10046eeb4`、`0x10056cd8c`、`0x10056edd8`、`0x1006ba22c`、`0x1009166c4` |
| iOS 18.1 | (2,0x18,1,0) | 3 | `0x100026000`、`0x10002607c`、`0x10025fd54` |
| iOS 17.5 | (2,0x11,5,0) | 1 | `0x100439494` |
| **合计** |  | **108** | `w0` 恒 2（iOS），`w3` 恒 0 |

（计数由 `r223_avail.py` 输出逐项汇总，脚本输出存 `/tmp/txtr/r223_avail.out`。）

**结论**：`0x10096f8c8` = **`__isPlatformVersionAtLeast`**（clang 为 `if #available(iOS N, *)` 生成的内联 helper）。补证 17 §五-5 记的「`w0=2, w1=0x12`」即是「`if #available(iOS 18, *)`」判定，不是 Swift 函数调用。
**对上一轮的直接补充**：`0x1002b8aec` 该站点位于 `0x1002b87d4`（搜索 Task 父 resume）体内 → 该处有一段「iOS 18+ 才走」的分支（`cbz w0, 0x1002b8b7c`），紧跟其后就是 `0x1002b8af8 ldr [0x100b1e118] = _$ss27withTaskCancellationHandler…`。这与「搜索结果/高亮落在 iOS 18 API 上」一致，不影响补证 17 的搜索子 Task 判定。

---

## 二、`0x1002acb1c` / `0x1001bf3b0` = 两枚「singleton 类型元数据访问器」（判定：证实）

### 2.1 两枚都是 5 条指令的 thunk，尾跳同一个 `0x10002aad8`

```asm
; 0x1002acb1c  (r176: 0x1002acb1c..0x1002acb30, size 0x14, 5 insns)
1002acb1c:  adrp x1, 0x100b77000
1002acb20:  add  x1, x1, #0xe78          ; x1 = 0x100b77e78  ← 元数据缓存槽
1002acb24:  adrp x2, 0x1009da000
1002acb28:  add  x2, x2, #0x400          ; x2 = 0x1009da400  ← TypeContextDescriptor
1002acb2c:  b    0x10002aad8

; 0x1001bf3b0  (r176: 0x1001bf3b0..0x1001bf3c4, size 0x14, 5 insns)
1001bf3b0:  adrp x1, 0x100b73000
1001bf3b4:  add  x1, x1, #0x880          ; x1 = 0x100b73880  ← 元数据缓存槽
1001bf3b8:  adrp x2, 0x1009d8000
1001bf3bc:  add  x2, x2, #0xf2c          ; x2 = 0x1009d8f2c  ← TypeContextDescriptor
1001bf3c0:  b    0x10002aad8
```

公共体 `0x10002aad8`（r176：`0x10002aad8..0x10002ab08`，size 0x30）逐指令：

```asm
10002aad8:  mov  x8, x0                  ; 保存 MetadataRequest（x0 = 0 完整态 / 1 仅布局）
10002aadc:  ldr  x0, [x1]                ; ★ 读缓存槽：已缓存？
10002aae0:  cbz  x0, 0x10002aaec         ; 空 → 走下面打补丁
10002aae4:  mov  x1, #0x0
10002aae8:  ret                          ; （full.asm 漏 ret；cbz 落空后返回缓存值）
10002aaec:  stp  x29, x30, [sp, #-0x10]!
10002aaf0:  mov  x29, sp
10002aaf4:  mov  x0, x8                  ; 第 1 实参 = MetadataRequest
10002aaf8:  mov  x1, x2                  ; 第 2 实参 = TypeContextDescriptor
10002aafc:  bl   0x100976eec             ; IMPORT swift_getSingletonMetadata
10002ab00:  ldp  x29, x30, [sp], #0x10
10002ab04:  str  x0, [x1_?] → 回写缓存槽（见 2.3）
```

**中文解释**：`0x10002aad8` = 「**取 singleton 元数据**：先查 8 字节缓存槽，未命中则 `swift_getSingletonMetadata(request, descriptor)`」。因此两枚 thunk 的语义与编译器生成的 `type metadata accessor for X` 完全一致（形参约定 `x0 = MetadataRequest`，返回 `Metadata*`）。

### 2.2 身份判定依据（三条独立证据）

1. **调用的是 `swift_getSingletonMetadata`**（`0x100976eec`，`stubmap.json` 命名，GOT 绑定名 `_swift_getSingletonMetadata`）：这是 Swift 对「resilient/singleton 类型」元数据访问的唯一入口，访问器的标准形态就是「查槽 → 未命中调它 → 回填」。
2. **参数形态**：`x0` 全程未改（`mov x0, x8`），说明是 `MetadataRequest` 直通；`x1` 是「&缓存槽」，`x2` 是「类型上下文描述符」的地址 —— 这正是 `metadata accessor` 的 ABI。
3. **被大量 `adrp+add` 引用**（`r213_idx.pkl`）：`0x1002acb1c` 有 20+ 站点（`0x1002ae30c`、`0x1002ae75c`、`0x1002b16d8`、`0x1002b21a0` …），`0x1001bf3b0` 有 20+ 站点（`0x10002c030`、`0x10002c560`、`0x1002b77f4` …），均满足「先物化访问器地址再 `blr`/`bl`」的访问器调用式。

### 2.3 未闭合的细节（未证实）

- `0x10002ab00` 之后的回写指令未逐条读（`full.asm` 漏 `ret`，反汇编到 `0x10002ab04` 之后边界需按 r176 0x30 再核）。
- 两个描述符 `0x1009da400` / `0x1009d8f2c` 的**类型名未解码**（本轮时间用尽）：需读 `+0x08 name rel` 到 `__TEXT,__cstring`/`__constg_swiftt` 串。二者落在 `__TEXT,__constg_swiftt`（`0x1009d70d4..0x1009ea3e0`）→ 均为 **Swift 类型描述符**（`0x1009da400` 与 `0x1009d8f2c` 在该节内偏移 0x3312c / 0x1e58）。

---

## 三、`0x1000c8334` = 编译器 out-of-line 的「Task 创建」通用 helper（`Task.init(name:priority:executorPreference:operation:)` 一族）（判定：强证实）

### 3.1 边界与规模

- r176：`0x1000c8334..0x1000c85d0`，**size 0x29c**，166 条指令。
- `bl 0x1000c8334` 全镜像 **64 个调用站点**（`r223_avail` 同法扫描：`0x100035a40`、`0x100035ddc`、`0x100036570`、`0x10003e52c`、`0x100048338`、`0x10004d6f0`、`0x100062910` …）→ **共享 out-of-line 模板**，不是普通 Swift 函数。

### 3.2 参数约定（由 64 个站点反推 + 体内用法确认）

| 实参 | 站点写法 | 体内用法 | 语义 |
|---|---|---|---|
| x0, x1 | `mov x0,#0; mov x1,#0`（或真 String 两字） | `0x1000c8474 cbz x21`；命中时 `0x1000c8480 bl 0x100974b34`（`_$sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg` = `String.utf8CString`） | **任务名字符串 `String?`**（两寄存器 ABI；x1==0 即空/无） |
| x2 | `ldr x2, [x19, #0x60]` / `mov x2, x25` | `0x1000c83bc bl 0x100029c5c` 按 VWT 拷进动态栈缓冲；随后 `cmp w25,#1` 判 Optional tag | **`TaskPriority?`**（泛型类型元数据来自 `0x1000260c8(0x100b6e2f0, 0x10097b470)`，与补证 16/17 同一对「缓存槽 / holder」） |
| x3 | `adrp x3, 0x10097c000; add x3,#0x820`（本站点） | `0x1000c84a4 stp x23, x19, [x0, #0x10]` 存进闭包盒 | **AsyncFunctionPointer 记录（闭包入口）** |
| x4 | `mov x4, x23`（外层捕获盒） | `swift_retain`、`ldp x27, x26, [x19, #0x10]`、`Swift.Actor.unownedExecutor` | **外层闭包捕获盒（内含 actor 身份 + witness）** |

### 3.3 关键指令链（每步都有名字）

```asm
1000c8380:  bl   0x1000260c8          ; (0x100b6e2f0, 0x10097b470) → 优先级泛型元数据
1000c8384:  ldur x8, [x0, #-0x8]      ; 类型上下文描述符
1000c8388:  ldr  x9, [x8, #0x40]      ; VWT size
1000c8390:  and  x8, x8, #~0xf        ; 16 字节对齐
1000c8398:  ldr  x16, [0x100b19f28]   ; ___chkstk_darwin  → 动态栈分配（x20 = 缓冲）
1000c83bc:  bl   0x100029c5c          ; 把 TaskPriority? 值拷入栈缓冲
1000c83c0:  mov  x0, #0x0
1000c83c4:  bl   0x10097508c          ; stub → GOT 0x100b1e000 → bind _$sScPMa = TaskPriority 元数据访问器
1000c83d0:  ldr  x8, [x27, #0x30]     ; VWT+0x30 槽（Optional tag 读）
1000c83d8:  mov  w1, #0x1             ; 值 1（Optional 满态 tag 参数）
1000c83e0:  blr  x8
1000c83f0:  cmp  w25, #0x1
1000c83f4:  b.ne 0x1000c8408          ; tag≠1 → 取 rawValue
1000c83f8..: bl  0x100029a38          ; tag==1（.none）→ 释放缓冲，flags = 0x1c00
1000c8408:  bl   0x100975080          ; _$sScP8rawValues5UInt8Vvg = TaskPriority.rawValue
1000c8410:  mov  w24, #0x1c00         ; flags 常量
1000c8434:  bfxil x24, x26, #0, #8    ; flags = 0x1c00 | (rawValue & 0xff)
1000c8454:  bl   0x100976ec8          ; swift_getObjectType
1000c8460:  bl   0x100975008          ; _$sScA15unownedExecutorScevgTj = Actor.unownedExecutor
1000c8480:  bl   0x100974b34          ; String.utf8CString（仅名字非空时）
1000c849c:  bl   0x100976ca0          ; swift_allocObject(0x100b22798, 0x20, 7)
1000c84a4:  stp  x23, x19, [x0, #0x10]  ; 闭包盒 +0x10 = 记录, +0x18 = 外层盒
1000c8528:  stp  x9, x8, [x29, #-0xa8]  ; w9 = 7 → TaskOptionRecord.Flags = 7
1000c852c:  stur x28, [x29, #-0x98]     ; 同记录 +0x10 = TaskName (utf8 C 串)
1000c8534:  ldr  x8, [0x100b1d958]      ; bind _$sytN  （空元组类型描述符）
1000c8544:  add  x2, x8, #0x8           ; ★ futureResultType = () 的元数据
1000c854c:  mov  x4, x27                ; 闭包盒
1000c8550:  bl   0x1009770cc           ; swift_task_create(flags, options, (), record, box)
```

**Flags 的 `7` 得到 ABI 命名**：Swift 官方 `include/swift/ABI/MetadataValues.h`（本轮在线核对）里
`enum class TaskOptionRecordKind : uint8_t { InitialSerialExecutor = 0, TaskGroup = 1, AsyncLetWithBuffer = 3, ResultTypeInfo = 4, InitialTaskExecutorUnowned = 5, InitialTaskExecutorOwned = 6, InitialTaskName = 7, RunInline = 0xFF }`
⇒ 栈块 `{Flags=7, Parent=…, +0x10=TaskName}` = **`InitialTaskNameTaskOptionRecord`**（`include/swift/ABI/TaskOptions.h`：`const char* TaskName` 就在 Flags/Parent 之后）。
⇒ `0x10020dd28`（补证 17 §2.4）里同形栈块 `{7, ...}` 也由此**定名**：那是任务名选项记录（补证 17 只写「kind=7」未定名）。

**另一个记录（Executor）**：`0x1000c84b8 stp xzr,xzr,[x29,#-0x90]` + `0x1000c84c0 stp x20,x26,[x29,#-0x80]` 组成 `{Flags=0 = InitialSerialExecutor, Parent=0, Executor={identity, impl}}`，其值来自 `Actor.unownedExecutor`（`0x1000c8460`）→ 这与 Swift 的 `Task { }` 在 actor 内「继承 actor 串行执行器」的行为一致。

**x2 的 `+0x8`**：`0x1000c8530 adrp x8, 0x100b1d000 / ldr x8,[x8,#0x958]` 绑到 `_$sytN`（空元组 `()` 的名义类型描述符），`add x2, x8, #0x8` 取到 `()` 的元数据，作为 `swift_task_create` 的 `futureResultType` ⇒ **任务结果类型 = `Void`**（`Task<Void, Never>`）。

### 3.4 结论

`0x1000c8334` = **编译器 out-of-line 的 Swift `Task` 创建通用体**（对应 `Task.init(name:priority:executorPreference:operation:)` 在 `Success == Void` 上的展开），签名可写为：
```
outlined @_inheritActorContext Task<Void, Never>(name: String?, priority: TaskPriority?, record: AsyncFunctionPointer*, outerBox: HeapObject*)
```
它与 `0x10020dd28`（补证 16/17 的「Task 创建站点」）**同一族但不同实例**：`0x10020dd28` 把闭包入口记录写死成 `0x100984f28 / 0x100984f18`，且 flags 常量是 `0x1000`（`0x10020de00 mov w21,#0x1000`）；`0x1000c8334` 把记录当参数，flags 常量是 `0x1c00`。**补证 17 §五-5 里「另一路 Task 创建 helper」的说法成立，并可正式定名。**

---

## 四、闭包盒 `0x100b29098` / `0x100b29070`（判定：已确认为「闭包上下文元数据（HeapLocalVariable）」+ 各自唯一站点）

### 4.1 直接消费点（`r213_idx.pkl` 全镜像 adrp+add 折叠，各 **1** 处）

| 站点 | 指令原文 | 解读 |
|---|---|---|
| `0x10020de7c..0x10020de8c` | `adrp x0,0x100b29000; add x0,#0x98; mov w1,#0x20; mov w2,#0x7; bl 0x100976ca0` | `swift_allocObject(0x100b29098, 0x20, 7)` → **分支 A（任务名非空）** 的闭包盒 |
| `0x10020df18..0x10020df28` | `adrp x0,0x100b29000; add x0,#0x70; mov w1,#0x20; mov w2,#0x7; bl 0x100976ca0` | `swift_allocObject(0x100b29070, 0x20, 7)` → **分支 B（任务名为空）** 的闭包盒 |

两处随后都是 `stp x22, x19, [x0, #0x10]`（`0x10020de94` / `0x10020df30`）→ 盒是 **0x20 字节 = 16 字节头 + 2 个捕获槽**（`+0x10 = x22` = 调用方 x3 传进来的值，`+0x18 = x19` = 外层闭包盒）。盒再作为 `swift_task_create` 的第 5 实参（`mov x4, x24` / `mov x4, x23`）。

### 4.2 两枚记录本体（`__DATA_CONST,__const`，各 0x28 字节，chained-fixup 解码，`r171_got.py`）

```text
0x100b29070:  +0x00 = 0x100000400   +0x08 = 0x100000010
              +0x10 = 0x100abf8f4   +0x18 = 0x10024d7f4   +0x20 = 0x0
0x100b29098:  +0x00 = 0x100000400   +0x08 = 0x100000010
              +0x10 = 0x100abf904   +0x18 = 0x10024d140   +0x20 = 0x0
```

| 字段 | 值 | 解读 |
|---|---|---|
| `+0x00` | `0x400` | `MetadataKind::HeapLocalVariable`（Swift 闭包上下文堆对象专用的元数据 kind） |
| `+0x08` | `0x10` | 盒头长度（16 B）＝捕获槽起始偏移（与 `stp …, [x0,#0x10]` 吻合） |
| `+0x10` | `0x100abf8f4` / `0x100abf904` | → `__TEXT,__swift5_capture`（`0x100abca00..0x100ac33d8`）闭包捕获描述符 |
| `+0x18` | `0x10024d140` / `0x10024d7f4` | → `__text` 里的闭包盒销毁/辅助函数 |
| `+0x20` | 0 | 父盒指针（无） |

**`+0x18` 定性（`0x10024d140`，r176 `0x10024d140..0x10024d16c`，0x2c B）**：

```asm
10024d140:  stp  x29, x30, [sp, #-0x10]!
10024d148:  ldr  x8, [x20, #0x10]         ; 捕获槽 0
10024d14c:  cbz  x8, 0x10024d158
10024d150:  ldr  x0, [x20, #0x18]         ; 捕获槽 1
10024d154:  bl   0x100977030              ; swift_release
10024d158:  mov  x0, x20
10024d15c:  mov  w1, #0x20                ; 大小 0x20
10024d160:  mov  w2, #0x7                 ; 对齐 2^7
10024d168:  b    0x100976d84              ; swift_deallocObject
```
⇒ **`0x10024d140` = 该 0x20 字节闭包盒的「销毁」函数**（释放 +0x18 的捕获对象后 `swift_deallocObject(box, 0x20, 7)`），与 `swift_allocObject(…, 0x20, 7)` 的大小/对齐逐字对应。
`0x10024d7f4`（r176 size **0x4**）只有一条 `b 0x10024c0e4`（4 字节跳板）；其目标 `0x10024c0e4`（size 0x24）本轮未及展开 → 见「未证实」。

### 4.3 「源级名」能说到什么程度

- **可以证实**：两者都是 **闭包上下文类型（closure context）的堆元数据**，分别属于 `0x10020dd28` 里「任务名非空 / 为空」两个分支各自创建的 async 闭包；对应 `__swift5_capture` 捕获描述符 `0x100abf8f4`（空名分支）/ `0x100abf904`（有名分支）。
- **不能证实（不下结论）**：Swift 闭包上下文的「源级名字」在 stripped 二进制里没有符号（`LC_SYMTAB` 3263 条 nlist 中仅 2 条有地址，全是 import），本轮未把 `__swift5_capture` 两枚描述符逐字节解出以反推「闭包 #N in …」；见「未证实 2」。

---

## 五、更正（对旧报告的订正）

1. **补证 17 §五-5**：把 `0x10096f8c8` 记作「无 stubmap 名字，功能未定名」→ 本轮**定名**：它是 clang 内联的 `__isPlatformVersionAtLeast`（§一），不是 Swift 函数，因此本来就不该出现在 stubmap。
2. **补证 17 §五-5**：把 `0x1000c8334` 记作「另一路 Task 创建 helper（未定名）」→ 本轮**定名**：out-of-line 的 `Task.init(name:priority:executorPreference:operation:)`（`Success == Void`）通用体（§三）。
3. **补证 17 §五-5**：把 `0x1002acb1c` / `0x1001bf3b0` 记作「两次 `mov x0,#0; bl` 取『类型元数据』，功能未定名」→ 本轮**定名**：两枚 `singleton 类型元数据访问器`（thunk → `0x10002aad8` → `swift_getSingletonMetadata`，§二）。注意补证 17 描述的 `mov x0,#0` 调用点属于访问器的**调用方**（请求完整元数据），不是这两枚 thunk 本身。
4. **补证 17 §2.4 关于 `TaskOptionRecord {kind=7}` 的表述**：本轮据 Swift ABI 头文件定名 `TaskOptionRecordKind::InitialTaskName = 7`（`InitialTaskNameTaskOptionRecord`，字段 `const char* TaskName`），因此「`kind=7` 的枚举含义无符号可对照」（补证 17 §五-6）**已闭合**。
5. **`0x10020dd28` 与 `0x1000c8334` 的 flags 常量不同**（`0x1000` vs `0x1c00`）——补证 17 未记；记此以免下一轮把两者当同一份模板。

---

## 六、未证实 / 待验证

1. **`0x1002acb1c` / `0x1001bf3b0` 的**类型名**未解：其描述符 `0x1009da400` / `0x1009d8f2c` 的 `+0x08 name rel` 尚未读；也尚未确认这两个「singleton 元数据」类型是 app 类型还是 SwiftUI/Foundation 类型。**下一步**：对两描述符读 flags/name/accessFunction/numFields（可复用补证 17 §2.3 的 StructDescriptor 解字段法）。
2. **`0x100b29098` / `0x100b29070` 的「源级名」未得**：`__swift5_capture` 描述符 `0x100abf904` / `0x100abf8f4` 未逐字节解（`TargetCaptureDescriptor` 头 = NumCaptureTypes/NumMetadataSources/NumBindings + 相对偏移表），`0x10024d7f4 → 0x10024c0e4` 的 0x24 B 体未读；因此「闭包 #N in 哪个函数」还不能写死。
3. **`0x1002b78b0` 元数据的用途本轮未展开**（补证 17 §五-8 原样保留）：已知该站点 `x23 = 元数据` 后 `bl 0x100972824 = Foundation.UUID.Ma`，但仍未读它取自哪个 holder/fieldmd。
4. **`0x10002aad8` 的回写指令**（缓存槽 `str`）未逐条确认（`full.asm` 漏 `ret` 导致边界处指令易漏读）。
5. **`0x10096fa58` 的 plist 慢路完整控制流**只读到 `dlsym` 段与 `sscanf("%d.%d.%d")` 写 `0x100bd89a0/9a4/9a8`；`0x10096fc74`(`ProductVersion`) 之后到 `0x10096fd3c` 的完整分支未逐条读。
6. **`0x1000c8334` 的 `VWT+0x30` 槽语义**：本轮按「Optional tag 读（值 1 → `.none`）」解释（依据 `cmp w25,#1` + `bfxil` + 另一分支调 `TaskPriority.rawValue`），**未对照 ValueWitnessTable 头文件逐槽核**。

---

## 七、证据索引（可复核）

| 主题 | 地址 | 关键原文 / 事实 |
|---|---|---|
| `__isPlatformVersionAtLeast` | `0x10096f8c8`（r176 0x188 B） | `10096f904 lsl w8,w1,#16` / `10096f908 bfi w8,w2,#8,#8` / `10096f90c bfxil w8,w3,#0,#8` / `10096f910 stp w0,w8,[sp]` / `10096f918 mov w0,#1` / `10096f91c bl _availability_version_check` |
| 其 dispatch_once 家族 | `0x100971bcc` / `0x100971be0` / `0x10096fd78` | `dispatch_once_f(&0x100bd89b8, NULL, 0x10096fa50)` / `dispatch_once_f(&0x100bd89b0, NULL, 0x10096f8c0)`；`10096fd78 mov x1,#0; b 0x100976718` |
| plist 慢路 | `0x10096fa58`（0x320 B） | dlsym 9 个 CF 符号；串 `0x1009d6f47`=`/System/Library/CoreServices/SystemVersion.plist`、`0x1009d6f78`=`ProductVersion`、`0x1009d6f87`=`%d.%d.%d` → 写 `0x100bd89a0/9a4/9a8` |
| 108 个 `if #available` 站点 | 全镜像 | `r223_avail.py`；分布 18.0×75、26.0×11、16.0×7、17.0×6、15.4×5、18.1×3、17.5×1；代表 `0x1002b8aec`（`cbz w0,0x1002b8b7c`） |
| 两枚元数据访问器 | `0x1002acb1c` / `0x1001bf3b0` | 各 5 条指令；尾跳 `0x10002aad8`；槽 `0x100b77e78` / `0x100b73880`；描述符 `0x1009da400` / `0x1009d8f2c` |
| 公共体 | `0x10002aad8`（0x30 B） | `10002aadc ldr x0,[x1]` / `10002aafc bl 0x100976eec (swift_getSingletonMetadata)` |
| `Task` 创建通用体 | `0x1000c8334`（0x29c B，64 站点） | `1000c83c4 bl 0x10097508c`(=`_$sScPMa`) / `1000c8408 bl 0x100975080`(=`rawValue`) / `1000c8460 bl 0x100975008`(=`Actor.unownedExecutor`) / `1000c8480 bl 0x100974b34`(=String.utf8CString) / `1000c849c bl swift_allocObject(0x100b22798,0x20,7)` / `1000c8528 stp x9(#7),x8` / `1000c8550 bl swift_task_create` |
| stub→GOT→bind 解码 | `0x10097508c`→`0x100b1e000`=`_$sScPMa`；`0x100975080`→`0x100b1dff8`=`_$sScP8rawValues5UInt8Vvg`；`0x100974b34`→`0x100b1c768`=`_$sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg`；`0x100975008`→`0x100b1df90`=`_$sScA15unownedExecutorScevgTj`；`0x1009770cc`→`0x100b1e1a0`=`_swift_task_create` | `r223_stub.py`（读 `adrp x16 / ldr x16 / br x16` 三指令） |
| 闭包盒元数据 | `0x100b29098` / `0x100b29070` | 各 0x28 B：`0x400`(HeapLocalVariable)、`0x10`、`→0x100abf904`/`→0x100abf8f4`（`__swift5_capture`）、`→0x10024d140`/`→0x10024d7f4`（`__text`）、`0` |
| 盒销毁函数 | `0x10024d140`（0x2c B） | `10024d148 ldr x8,[x20,#0x10]` / `10024d150 ldr x0,[x20,#0x18]; bl swift_release` / `10024d168 b swift_deallocObject`（0x20, 7） |
| 盒唯一消费点 | `0x10020de80` / `0x10020df1c` | `adrp x0,0x100b29000; add x0,#0x98 / #0x70` → `bl swift_allocObject`（w1=0x20, w2=7） |
| ABI 依据（在线） | `include/swift/ABI/MetadataValues.h`（存 `/tmp/txtr/r223_metadatavalues.h`） | `TaskOptionRecordKind::InitialTaskName = 7`；`include/swift/ABI/TaskOptions.h`（存 `/tmp/txtr/r223_taskoptions.h`）：`TaskOptionRecord{Flags, Parent}`、`InitialTaskNameTaskOptionRecord{const char* TaskName}`、`InitialSerialExecutorTaskOptionRecord{SerialExecutorRef}` |
| 符号表（无本地符号） | `LC_SYMTAB` 3263 条 nlist | `r223_symtab.py`：仅 2 条 `n_value != 0`，四枚目标地址「no sym within 0x40」→ 均为 local/编译器产物 |

**本轮脚本**（`/tmp/txtr/`）：`r223_fs.py`（r176 边界查找）、`r223_symtab.py`（nlist 解析）、`r223_stub.py`（stub→GOT→bind 解码）、`r223_adrpadd.py`（区间 adrp+add 目标 + cstring 预览）、`r223_avail.py`（`bl 0x10096f8c8` 全量站点 + w0..w3 立即数，输出 `r223_avail.out`）、`r223_segs.py`（段/节表：`__bss` fileoff=0 故读文件得 0 值，勿当数据）、`r223_desc.py`（描述符名解码）。

---

## 八、追加（时间延长段）——两处「未证实」补闭

### 8.1 两枚访问器的类型名（闭合 §六-1）

`r223_desc.py` 读 TypeContextDescriptor 的 `flags` / `name rel` / `parent rel`：

| 访问器 | 描述符 | flags | kind | name rel → 地址 | 串 | parent |
|---|---|---|---|---|---|---|
| `0x1002acb1c` | `0x1009da400` | `0x00010051` | `0x51 & 0x1f` = **0x11 = 17 = Struct** | `0x1009da408 + 0xffffd8c4?` → `0x100987020` | **`BookTextSearchView`** | `0x1009d7264` |
| `0x1001bf3b0` | `0x1009d8f2c` | `0x00010051` | **17 = Struct** | → `0x100980ba0` | **`Book`** | `0x1009d7264` |

父上下文 `0x1009d7264`：`flags = 0x0`（kind = 0 = **Module**）、`name → 0x1009792d2 = 'txt_reader'`
⇒ 两枚访问器分别定名：
- **`0x1002acb1c` = `type metadata accessor for txt_reader.BookTextSearchView`（SwiftUI View 结构体）**
- **`0x1001bf3b0` = `type metadata accessor for txt_reader.Book`（结构体）**

**附带更正补证 17 §2.3 的 kind 判读口径**：`ContextDescriptorFlags::getKind()` 是 **`Value & 0x1F`**（本轮在线核对 `include/swift/ABI/MetadataValues.h` 第 2026-2056 行：`getKind() { return ContextDescriptorKind(Value & 0x1Fu); }`，且 `Type_First = 16 ⇒ Class = 16, Struct = 17, Enum = 18`）；同头还给出 `isUnique() = Value & 0x40`、`isGeneric() = Value & 0x80`、`hasInvertibleProtocols() = Value & 0x20`、`kindSpecificFlags = (Value >> 16) & 0xFFFF`。
⇒ 对 `0x00010051`：kind = 17（Struct，**补证 17 §2.3 的结论正确**）、`isUnique = 1`、`isGeneric = 0`、`kindSpecificFlags = 1`。

### 8.2 两枚闭包盒的**捕获类型** = `[BookTextSearchResult]`（补强 §四）

`__swift5_capture` 两枚描述符逐 8 字节读出（16 字节/枚）：

```text
0x100abf8f4（← 盒 0x100b29070 的 +0x10）: 01 00 00 00 00 00 00 00 | 00 00 00 00 b0 d5 f5 ff
0x100abf904（← 盒 0x100b29098 的 +0x10）: 01 00 00 00 00 00 00 00 | 00 00 00 00 a0 d5 f5 ff
```

- 第 1 word `01 00 00 00` = **NumCaptureTypes = 1**；随后 8 字节零 = NumMetadataSources / NumBindings（各 0）。
- 第 4 word（`0xfff5d5b0` / `0xfff5d5a0`，位于 `0x100abf8fc` / `0x100abf90c`）是 **自相对指针**，基准取字段自身地址：
  - `0x100abf8fc + (−666192) = 0x100a1ceac`
  - `0x100abf90c + (−666208) = 0x100a1ceac`（两枚盒**同一捕获类型**）
- `0x100a1ceac` 起的载荷 `53 61 79 02 5c b3 0f 00 47` = mangled 名：`S a y`（`Swift.Array`）+ `0x02`（symbolic ref）+ rel32 `0x000fb35c` + `G`。
  符号引用自相对解码：`0x100a1ceb4 + 0x000fb35c = 0x100b18210` —— **与补证 17 §2.3 完全同一个 GOT 槽**（`0x100b18210` → rebase `0x1009d9214` = `BookTextSearchResult` 的 StructDescriptor，8 字段）。
⇒ **两枚闭包盒声明的捕获类型 = `[BookTextSearchResult]`（1 个捕获）**，与补证 17 判定的「该 Task 的 `futureResultType = [BookTextSearchResult]`」自洽。

### 8.3 追加的未证实项（§六 的补充，需下一轮收）

7. **捕获槽「声明类型 vs 实际写入值」不一致待解**：唯一调用点 `0x1002b8a9c mov x4, x19` / `0x1002b8a8c add x3, ... #0xc50` 传的是 `x3 = 0x100987c50`，而 `0x100987c50` 的字节是 `58 b4 93 ff 20 00 00 00 | fc 13 93 ff 30 00 00 00 | 08 b5 93 ff 20 00 00 00` = **两枚 AsyncFunctionPointer 记录**（`{rel32 → 0x1002c30a8, aux 0x20}` @`0x100987c50`、`{rel32 → 0x1002b9054, aux 0x30}` @`0x100987c58`，第三枚 `0x100987c60`→`0x100bbcb18` 非代码区），即 **闭包盒 `+0x10` 实际写入的是 async 入口记录**，而 `__swift5_capture` 声明该槽类型为 `[BookTextSearchResult]`。可能解释（**均为待验证推断**）：(a) `CaptureTypeRecord` 的低 2 位 `IsDirect` 标志 = 0（`0xfff5d5b0 & 3 == 0`）表示「间接捕获」，槽里放的是指针而非值；(b) 该 0x20 字节对象是「async 上下文」而非标准闭包上下文（`+0x10 = resume 入口 / +0x18 = 父上下文`），捕获值在别处。下一轮可对 `0x1002c30a8`（thunk）与 `0x1002b8ff4` 的 `swift_task_alloc` 尺寸做一次交叉验证。
8. **`0x10024c0e4`（`0x10024d7f4` 跳板的目标，size 0x24）未读**：盒 0x100b29070 的 `+0x18` 指向它，定性未完成（盒 0x100b29098 的 `+0x18`=`0x10024d140` 已确认为销毁函数）。




