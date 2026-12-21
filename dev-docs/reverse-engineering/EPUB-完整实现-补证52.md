# EPUB 完整实现 · 补证52（第 425f 轮）

目标：静页阅读（txt-reader 1.2.10，arm64）纯静态反汇编取证。本轮只做点名 6 条（第 6 条为可选）。

| # | 点名条目 | 状态 |
|---|---|---|
| 1 | `0x1009dbe00` 的 `nP=3/nR=3/nK=6` 与「本函数只读 4 word」的差异 → 逐字节复核 GenericParamDescriptor/flags/ksf | 草稿中 |
| 2 | `IDView` 泛型约束是 `Content: View` 还是 `Content: Identifiable` | 草稿中 |
| 3 | `ACt` / `AEt` / `yA2_` 等 substitution 段逐 token 语义（给一例全表） | 草稿中 |
| 4 | `0x100029b60` 的 36 个本地 conformance descriptor 站点：flags / conditional requirements | 草稿中 |
| 5 | `0x10040fc44` 内 16 站 `swift_getWitnessTable` 缺 x2 者逐个核对 | 草稿中 |
| 6 | `0x10040fec0 ldr x28,[x23,#8]` 的静态佐证（可选） | 草稿中 |

---

## 一、结论速览

（待填）

---

## 二、证据链

（待填）

---

## 三、更正

（待填）

---

## 四、未证实 / 待验证

（待填）

---

## 五、脚本与产物清单

（待填）
