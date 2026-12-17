# TOC 目录跳转专项 · 补证 5（第 174 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，strip，VA = 0x100000000 + fileoff，基址 0x100000000）。
承接：`TOC目录跳转专项-补证4.md`（第 169 轮）§5 未证实 1/2/3。
本轮**只做两件事**：

1. 追 `0x1000688dc` `str x22,[x0,#0x38]`（写入 `arguments` 的 value）的 `x22` 上游 → 定位「读 `item.fragment`（`EbookNavigationItem` +0x20）」那条 load 指令地址，并连上「点击回调 → `0x1000681c4`（宿主 `0x1000681c4..0x100068da8`）」的调用链（含函数边界）。
2. 解 `0x1000681c4` 的 `x20/x28` 对象身份（入口 `mov x28,x20` 后 `ldr x9,[x28,#0x18]` 被当作 JS 字面量 count/flags 位）。

函数边界来源：`/tmp/txtr/r168_fs_starts.json`（按 `LC_FUNCTION_STARTS` 解，**不使用 `__unwind_info`**）。
禁止 r2 批量扫；本轮只用 python 读 `full.asm` / 解码 `__text` 机器码。

---

## 0. 本轮已确认前提（沿用补证 4 §4）

| 项 | 值 |
|---|---|
| 宿主函数边界 | `0x1000681c4 .. 0x100068da8`（size 0xbe4） |
| JS 正文 | `0x1009af850`（171 字节 = 0xAB），`getElementById(fragment) \|\| getElementsByName(fragment)[0]` |
| JS 字面量装载 | `0x10006886c ldr x9,[x28,#0x18]`；`0x10006887c stp x8,x9,[x19,#0x50]` |
| arguments 键 | `0x1000688ac..0x1000688c0` 拼 `"fragment"`（8 ASCII 字节） |
| arguments value | `0x1000688dc str x22,[x0,#0x38]`（★ 本轮目标 1） |
| 发 JS | `0x100068a34 bl 0x10097553c` = `WKWebView.callAsyncJavaScript(_:arguments:in:in:completionHandler:)` |
| 滚动 | `0x100068aac` `setContentOffset:animated:` / `0x100068ac8` `layoutIfNeeded` |
| 6 个调用点 | `0x100067dd8` / `0x100069014` / `0x10006dc54` / `0x10006e3c8` / `0x10007357c` / `0x1000745a0`，全部由 `Equatable.==` 把关 |

（以下各节随分析追加）
