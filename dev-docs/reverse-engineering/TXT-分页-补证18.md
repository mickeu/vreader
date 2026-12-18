# TXT 分页补证 18：四个无名地址定名 + 闭包盒 0x100b29098/0x100b29070 与 0x1002b78b0 元数据用途

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**本轮口径**：`full.asm` + `r197_dump2.py`（adrp/GOT/x29 折叠注释）+ `r213_idx.py`/`r214_fast.py` + `stubmap.json` + `fieldmd.txt` + `cstring_addr.txt` + 二进制直读；不用 r2 批量命令。
**收口目标**（补证 17 §五 未证实 1–8 中指定两项）：
- A. 四个无 stubmap 名地址 `0x10096f8c8` / `0x1000c8334` / `0x1002acb1c` / `0x1001bf3b0` 逐个展开定名（GOT 槽？metadata accessor？函数？），给调用点与证据。
- B. 闭包盒 `0x100b29098` / `0x100b29070` 的源级名 + `0x1002b78b0` 元数据用途（fieldmd / typeref / mangled 串还原）。

**收口状态**（草稿，逐节追加中）：A-1 `0x10096f8c8` 已闭合（§一，`__isPlatformVersionAtLeast` 编译器内联体，108 个 `if #available(iOS ...)` 站点）。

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


