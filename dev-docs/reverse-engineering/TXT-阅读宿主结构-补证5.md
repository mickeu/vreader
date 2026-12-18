# TXT 阅读宿主结构 · 补证 5（第 225 轮）：`0x10005bce0` 返回值语义/调用约定/调用点，typeref 记录头对齐样本统计

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。
函数边界一律取自 `/tmp/txtr/r176_fstarts.json`（30460 条）。本轮新增脚本 `/tmp/txtr/r225_*.py`。

> **状态：草稿（随挖随写，本节以下内容持续追加）**

## 一、`0x10005bce0` 逐条指令（已核对原始机器码）

### 1.1 原始字节（幂等可复现）

`r176_fstarts.json` 边界：`0x10005bce0` 起、下一函数 `0x10005bcf8` 起 ⇒ 函数体 24 字节 = 6 条指令。
文件偏移 `0x10005bce0 - 0x100000000 = 0x5bce0`，`od` 读出的 24 字节：

```
fd 7b bf a9  fd 03 00 91  e5 5f 24 94  21 00 00 12  fd 7b c1 a8  c0 03 5f d6
```

4 字节小端字：

| 地址 | 32 位字 | 反汇编 | 说明 |
|---|---|---|---|
| `0x10005bce0` | `0xa9bf7bfd` | `stp x29, x30, [sp, #-0x10]!` | 建帧，压 fp/lr |
| `0x10005bce4` | `0x910003fd` | `mov x29, sp` | `add x29, sp, #0` 别名 |
| `0x10005bce8` | `0x94245fe5` | `bl 0x100973c7c` | `imm26 = 0x245fe5`，`0x10005bce8 + 0x245fe5*4 = 0x100973c7c` |
| `0x10005bcec` | `0x12000021` | `and w1, w1, #0x1` | 只改 `w1` 低位 |
| `0x10005bcf0` | `0xa8c17bfd` | `ldp x29, x30, [sp], #0x10` | 撤帧 |
| `0x10005bcf4` | `0xd65f03c0` | `ret` | 返回 |

> 注：`full.asm` 漏 `ret` 行（工具链已知缺陷），`r197_dump2.py` 因此只显示 5 条指令；第 6 条 `ret` 由原始字 `0xd65f03c0` 复原。

## 二、`bl` 目标 `0x100973c7c` 是标准 `__stubs` 蹦床（不是本地实现）

`0x100973c7c` 位于 `__TEXT,__stubs`（`0x100971bf4..0x100977348`），3 条指令：

| 地址 | 指令 | 说明 |
|---|---|---|
| `0x100973c7c` | `adrp x16, 0x100b1b000` | 取 GOT 页 |
| `0x100973c80` | `ldr x16, [x16, #0xb58]` | 载 GOT 槽 `0x100b1b000+0xb58 = 0x100b1bb58` |
| `0x100973c84` | `br x16` | 尾跳 |

GOT 槽 `0x100b1bb58` 的 chained-fixup 绑定（`r172_symref.slot_decode`）：
`('bind', '_$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ')`
⇒ 目标 = **SwiftUI 框架** 里 `extension SwiftUI.View { static func _viewListCount(inputs: _ViewListCountInputs) -> Int? }` 的协议扩展默认实现（外部 dylib，本镜像无机器码）。名字来自 `stubmap.json["0x100973c7c"] = "$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ"`。

（后续章节持续追加中）
