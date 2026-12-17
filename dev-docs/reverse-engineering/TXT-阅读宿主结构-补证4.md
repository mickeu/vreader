# TXT 阅读宿主结构 · 补证 4（第 208 轮）：`_viewListCount` 垫片本体、`Body` 关联类型绑定、bundle 内其它 Mach-O、TextReaderPageView 残留代码

（草稿，随分析持续追加；最后更新见文末「本轮收尾」）

## 结论先行（待补全）

1. `0x10005bce0` = `_viewListCount` 共享前跳垫片，r176 函数表内为**独立函数边界**（`0x10005bce0` 起、到 `0x10005bcf8` 止，size `0x18` = 6 条指令）。正文见 §一。
2. app bundle 内**只有 1 个 Mach-O**（主二进制 `txt-reader`），无 Frameworks/PlugIns/appex/dylib。正文见 §三。
3. `TextReaderPageView` 的 metadata/VWT/一致性引用计数：待正文 §四。

---

## 一、`0x10005bce0`（`_viewListCount` 见证落地点）全函数

### 1.1 r176 函数边界

`/tmp/txtr/r176_fstarts.json` 第 839 项 = `0x10005bce0`，下一项第 840 = `0x10005bcf8` ⇒ **size = 0x18（24 字节 / 6 指令）**，且 `0x10005bce0` 是**精确函数起点**（不是别的函数内部）。

### 1.2 全函数反汇编（`r197_dump2.py 0x10005bce0`）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x10005bce0` | `stp x29, x30, [sp, #-0x10]!` | 标准帧建立（保存 fp/lr，压栈 0x10 字节）。 |
| `0x10005bce4` | `mov x29, sp` | 帧指针。 |
| `0x10005bce8` | `bl 0x100973c7c` | 调用 `__stubs` 项 → 外部符号 `$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ`（= `extension SwiftUI.View { static func _viewListCount(inputs: SwiftUI._ViewListCountInputs) -> Swift.Int? }` 的协议扩展默认实现，位于 SwiftUI 框架）。 |
| `0x10005bcec` | `and w1, w1, #0x1` | 把返回值第二寄存器 `x1`（`Int?` 的 Optional tag 字节）掩到 1 位，即归一化 tag ∈ {0,1}。 |
| `0x10005bcf0` | `ldp x29, x30, [sp], #0x10` | 恢复 fp/lr。 |
| `0x10005bcf4` | `ret` | 返回（`x0` = `Int` 载荷、`x1` = Optional tag，均直接来自上一条 `bl`）。 |

### 1.3 定性

待正文补全（协议扩展默认实现的编译器合成前跳垫片 / 近 104 个一致性表共用）。

---

## 三、app bundle 内其它 Mach-O

（待正文补全）

---

## 四、TextReaderPageView 残留代码引用计数

（待正文补全）
