# 静页阅读反汇编取证 · TXT 分页 补证32

（第 383 轮，脚本前缀 `r383c_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证31.md` §四 未证实 1–7。二进制 `Payload/txt-reader.app/txt-reader`，vaddr = 0x100000000 + fileoff；函数边界只取 `r176_fstarts.json`；全量反汇编 `/tmp/txtr/full.asm`。）

## 一、结论汇总（先给结果，证据见 §二）

| 补证31 §四 编号 | 本轮结论 |
|---|---|
| 1 `0x10097508c` 定义 | **闭合**：不是「Optional some 包装函数」，是 `__stubs` 里的 **`$sScPMa` = `_Concurrency.TaskPriority` 元数据访问器**（GOT 槽 `0x100b1e000`，`r368_stubmap.json` + `r358_binds.json` 双证）。两处调用（`0x1002b9fa4` / `0x1002b89d0`）都是「先 `bl 0x100975068`(=TaskPriority.userInitiated) 写载荷，再取 md→VWT`+0x38`=storeEnumTagSinglePayload(buf, 0, 1) ⇒ tag 0 = .some」⇒ **`.some(TaskPriority.userInitiated)` 的 Optional 注入**（§2-1） |
| 2 段 6 `0x1002ba81c` 4 处 setter | （待填） |
| 3 `0x10020dd28` size + 两个 `+0x18` 元数据 | （待填） |
| 4/5/6/7 调用者 / 门控字段 / b87d4 语义 | （待填） |

## 二、逐条证据

### 2-1 补证31 §四-1：`0x10097508c` = `$sScPMa`（TaskPriority 元数据访问器），闭合

**（a）thunk 本体（`r326_dump.py 100974ff0 100975140`，84 行 = 84 指令，核对通过）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `10097508c` | `adrp x16, 0x100b1e000` | — |
| `100975090` | `ldr x16, [x16]` | 槽 `0x100b1e000`（`adrp+ldr` 页基+偏移=0x100b1e000+0x0） |
| `100975094` | `br x16` | `__stubs` 12B 标准条（`adrp;ldr;br`） |

**（b）名字（`r368_stubmap.json` 直查）**：`0x10097508c → ['_$sScPMa', '0x100b1e000']`；`r358_binds.json[0x100b1e000] = ['_$sScPMa', 0]`。mangled 解：`$s` ABI 前缀 / `Sc` = Swift 模块 `_Concurrency` / `P` = `TaskPriority` / `Ma` = type metadata accessor。⇒ **`_Concurrency.TaskPriority` 元数据访问器**（`x0` 传 0 是行内约定，非泛型类型无需缓存参数）。

**（c）同族槽位对照（证明 `ScP` 族归属，`r368_stubmap.json` 节选）**：`0x100975068→_$sScP13userInitiatedScPvgZ`（`static TaskPriority.userInitiated.getter`）、`0x100975074→_$sScP7utilityScPvgZ`、`0x100975080→_$sScP8rawValues5UInt8Vvg`（`TaskPriority.rawValue: UInt8` getter）⇒ `TaskPriority` 是 `UInt8` 载荷的 `RawRepresentable` 小结构/枚举，非 Optional 类型本身。

**（d）调用点 1 `0x1002b9fa4`（`r380b_c_ba140` 段 3 `0x1002b9f68` 内）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b9f88` | `ldp x19, x20, [x22, #0x160]` | `x20` = async 帧槽 `0x168` = 段 2 用 `swift_task_alloc` 配出的 **`Optional<TaskPriority>` 缓冲**（typeref `0x10097b470`） |
| `1002b9f98` | `mov x8, x20` | getter 的间接返回缓冲 = x8 = 该 Optional 缓冲（载荷首址） |
| `1002b9f9c` | `bl 0x100975068` | **`TaskPriority.userInitiated.getter`** → 把 1B 优先级值写进 `*x20` |
| `1002b9fa0` | `mov x0, #0x0` | 元数据访问器实参 0 |
| `1002b9fa4` | `bl 0x10097508c` | **`$sScPMa`** → `x0 = TaskPriority 元数据` |
| `1002b9fa8` | `mov x3, x0` | 元数据转 `x3`（VWT 调用约定：x3 传 metadata） |
| `1002b9fac..9fb0` | `ldur x8, [x0, #-0x8]` / `ldr x8, [x8, #0x38]` | `md[-8]`=VWT；`VWT+0x38` = **storeEnumTagSinglePayload**（补证31 §2-1 已按同表解释，本轮确认口径：x0=缓冲、w1=whichCase、w2=numEmptyCases） |
| `1002b9fb4..9fc0` | `mov x0,x20` / `mov w1,#0x0` / `mov w2,#0x1` / `blr x8` | **`storeEnumTagSinglePayload(Optional<TaskPriority> 缓冲, whichCase=0, numEmptyCases=1)`** |

语义：`whichCase=0` = 有载荷 case、`numEmptyCases=1` = 恰好一个空 case（`nil`）⇒ 该调用做的是 **把 `Optional<TaskPriority>` 打成 `.some`**（tag=0；`.none` 才是 tag 1）。源码形态 = `Optional<TaskPriority>.some(.userInitiated)`（或隐式 `.userInitiated` 赋给 `TaskPriority?`）。IRGen 侧对应 `storeFixedTypeEnumTagSinglePayload`（`/tmp/irgen_dl/GenType.cpp:780-856`：`whichCase<=numExtraInhabitants` 且 `whichCase==0` ⇒ 只清零 tag 位，即「载荷 case」）。
⇒ 与 `0x100975068`（userInitiated 取值器）**确实成对**，但 `0x10097508c` 本身**不是**包装函数，只是提供 VWT 的元数据入口——**补证31「Optional some 包装」的推断结论正确、机制说明需更正**（见 §三-1）。

**（e）调用点 2 `0x1002b89d0`（`0x1002b87d4` 内，同型）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b89b4..89bc` | `add x8,x8,#0xf` / `and x0,x8,#~0xf` / `bl 0x1009770c0` | `swift_task_alloc` 出 task 局部缓冲（`x0`） |
| `1002b89c0..89c8` | `mov x25, x0` / `mov x8, x0` / `bl 0x100975068` | `TaskPriority.userInitiated` getter 写入该缓冲 |
| `1002b89cc..89d0` | `mov x0, #0x0` / `bl 0x10097508c` | 同 `$sScPMa` |
| `1002b89d8..89ec` | `ldur x8,[x0,#-0x8]` / `ldr x8,[x8,#0x38]` / `mov x0,x25` / `mov w1,#0` / `mov w2,#1` / `blr x8` | 同 `storeEnumTagSinglePayload(buf,0,1)` = `.some` |

⇒ 两处（`0x1002b9fa4`、`0x1002b89d0`）**逐条同型**，`x0=#0` 都是元数据访问器的实参 0，与「可选值包装」无关。

## 三、更正

1. **更正补证31 §四-1 的表述**：`0x10097508c` 不是「未命名的局部 thunk / Optional some 包装函数」，而是 `__stubs` 标准桩 → **`_$sScPMa`（TaskPriority 类型元数据访问器）**；「`.some` 包装」的动作由 `VWT[TaskPriority]+0x38 storeEnumTagSinglePayload` 完成（`0x1002b9fc0`/`0x1002b89ec` 的 `blr x8`），不是被调函数自身。§四-1 该项**闭合**。

## 四、未证实

（待填）

## 五、脚本清单

（待填）
