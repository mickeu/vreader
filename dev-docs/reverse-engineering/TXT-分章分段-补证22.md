# TXT 分章分段 补证 22 —— 四条点名补证（w21 两对串 / initialSearchTarget Optional 性 / 盒内 8B 空洞 / ctx+0x538/+0x540 生命周期）

> 范围（只做点名的 4 条，来自 `TXT-分章分段-补证21.md` §未证实 2/4/5/6）：
> 1（主攻·未证实-2）`0x100357cc4 bl 0x100975ea8` `_stringCompareWithSmolCheck` 比较的两对串；常量按 Swift 小字符串规则解码；对照 `0x1001a442c` 的 5 条串表与 `0x10009c7b8` 的身份；给出 `ctx+0xe5` 可读表达式。
> 2（主攻·未证实-4）ReaderView 字段 #18 `initialSearchTarget` 是否 Optional：fieldmd 流侧 + `LibraryTXTSearchTarget` 描述符/VWT + `0x1003d7444` 元数据访问器槽序交叉。
> 3（次攻·未证实-5）盒内 `[D, D+8)` 8 字节空洞：两处盒的 `swift_allocObject` 参数、回收者、随后字段 init 序列、对齐预算。
> 4（次攻·未证实-6）`ctx+0x540`（ReaderView*）与 `ctx+0x538`（Book*）在体段中的生命周期：全部读写点 + retain/release。
>
> 证据基线：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr=0x100000000+fileoff）；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，漏 ret=0xd65f03c0）；函数边界只用 `/tmp/txtr/r176_fstarts.json`。
> 前置：`TXT-分章分段-补证21.md`（§未证实 1–6、§2–4）、`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「399 起新增/更正规则」。
> 状态：**草稿（边查边写）**。

## 一、结论汇总表（待填）

|#|点名项|结论|闭合度|
|---|---|---|---|
|1|`w21` 两对串|待查|—|
|2|字段 #18 Optional 性|待查|—|
|3|盒内 8B 空洞|待查|—|
|4|`ctx+0x538/+0x540` 生命周期|待查|—|
