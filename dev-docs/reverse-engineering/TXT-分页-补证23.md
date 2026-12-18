# TXT 分页 补证 23：捕获 #3（needle String）上游链路闭合 + `0x1002b5c40` 的 `w2` = `_userSubmittedSearch` 置位开关

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次**：第 276 轮（草稿，施工中）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）+ `bisect`（`r276_fn.py`）。

## 结论速览（草稿，随取证推进补充）

| 补证 22 未证实项 | 本轮进展 | 关键证据 |
|---|---|---|
| A（`0x1002b5c40` 的 `w2` 语义 + 3 个调用点身份） | 待补 | — |
| B（捕获 #3 = `(ctx+0x68, ctx+0x70)` 的上游取值） | **闭合**：捕获 #3 = `needle.trimmingCharacters(in: .whitespacesAndNewlines)`，在 `0x1002b5db4` 生成、`0x1002b5f74` 写入闭包箱 | `1002b5db4 bl 0x100975638 $sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF`；`1002b5f74 stp x28, x27, [x8]`（`x8 = 箱 + alignUp(0x20+Size,8)`） |

### 初步链路（①）

```text
0x1002b5c40 (x0:x1 = String, w2 = Bool)
  └─ 1002b5db4 bl trimmingCharacters(in: .whitespacesAndNewlines) → x28:x27 = 修剪后的 needle
  └─ 1002b5f54 bl swift_allocObject(闭包箱, size = alignUp(0x20+Size,8)+0x10)
  └─ 1002b5f5c stp  x20, x19, [x0, #0x10]        ; 箱+0x10 = (MainActor.shared, MainActor:Actor 见证表) = any Actor
  └─ 1002b5f6c bl 0x10002962c                     ; VWT[0x20] initializeWithTake(箱+0x20, self 视图值)
  └─ 1002b5f74 stp  x28, x27, [x24+x25]           ; ★ 箱+alignUp(0x20+Size,8) = 修剪后的 needle String
  └─ 1002b5f90 bl 0x1000c8334                     ; swift_task_create_common（x3 = AF 记录 0x100987c30，x4 = 箱）

0x1002c2e38（闭包体，x20 = 上一行的箱；AF 记录 0x100987c30 aux=0x20）
  └─ 1002c2e84 ldp  x21, x23, [x20, #0x10]        ; → 被调 x1:x2 = (MainActor.shared, 见证表)
  └─ 1002c2e88 add  x8, x20, x8                   ; x8 = alignUp(0x20 + VWT.Size, 8)
  └─ 1002c2e8c ldp  x24, x25, [x8]                ; ★ → 被调 x4:x5 = 捕获 #3
  └─ 1002c2e90/94 ldr w0,[0x100987c2c] = 0x110 → swift_task_alloc → 1002c2ea0 str x0,[x22,#0x10]
  └─ 1002c2eb0..c8 x0=x19 / x1=x21 / x2=x23 / x3=x20+0x20 / x4=x24 / x5=x25
  └─ 1002c2ee4 b 0x1002b8738

0x1002b8738（async 入口）
  └─ 1002b8750 stp x4, x5, [x22, #0x68]           ; ★ ctx+0x68/+0x70 = 捕获 #3
  └─ 1002b8754 str x3, [x22, #0x60]               ; ctx+0x60 = &self（视图值的箱内地址）
```

（草稿完，后续节：② `w2` 语义、3 个调用点身份、全文证据链、更正、未证实。）
