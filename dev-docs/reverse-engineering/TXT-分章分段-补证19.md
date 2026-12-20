# TXT 分章分段 补证 19 —— 勘旧线（4 条点名补证）

> 目标（窄范围，只做 4 条）：① 调用点 2 的 `T` 类型名与 `[metadata_T+0x30]` 字段名；② 调用点 3 的 continuation 入口 `0x1000c63ac` 的调用者与 `[ctx+0x48]` 结果槽身份；③ 调用点 4 的 `w1` 开关来源 + `[0x100b1d970]` 全局值；④ `PreparedTXTReader` 符号引用类型补全（含 `TextBlock` 各字段类型、调用点 2 `x23` 是否对象指针）。
> 证据基线：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，txt-reader 1.2.10）；全量反汇编 `/tmp/txtr/full.asm`（pc=vaddr，上界 0x100977344，漏 ret 已回补）；函数边界只用 `/tmp/txtr/r176_fstarts.json`。
> 前置：`TXT-分章分段-补证18.md`（§未证实 1–8、§下一步建议、§6 类型事实）；`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」。
> 状态：**进行中**（草稿，边查边写）。

## 方法

- 符号引用（symref）解码沿用既有互证规则：`0x01`+rel32 = 直接指本镜像描述符（rel 基准 = 该 rel32 字段自身地址）；`0x02`+rel32 = 间接（→GOT 槽，fixup bind/rebase）。
- 小串（Swift 小字符串）最高字节 = `(判别<<4)|长度`；常量字符串对象指针 = 字符起点 − 0x20。
- 工具：`r385b_ty.py`（mangled 流解码）、`r389a_ty2.py`（FieldDescriptor 解码）、`r385a_gen.py`、`r382b_bytes.py`、`r387f_fov.py`、`r171_fixups.pkl`、`r358_binds.json`、`r371_who.py`、`r369_callgraph.py`。

## 结论汇总

（待填）

## 逐条证据

（待填）

## 更正

（待填）

## 未证实

（待填）

## 脚本清单

（待填）
