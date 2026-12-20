# TXT 分章分段 补证 20 —— 四条点名补证（ctx 槽位写入 / 外层 async 函数 / Bool 分支 / 闭包盒尾部结构体）

> 目标（窄范围，只做 4 条）：
> ①「`ctx+0x88`（x23 元组值缓冲）的写入指令」——补证19 §未证实-1；
> ②「`0x10035c564` 身份 + `[ctx+0xe6]` Bool 语义名」——补证19 §未证实-2；
> ③「`[ctx+0xe5]==1` 分支链」——补证19 §未证实-3；
> ④「闭包盒尾 0x28 字节结构体（`x24=[ctx+0x548]`）类型名」——补证19 §未证实-5。
>
> 证据基线：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，txt-reader 1.2.10）；
> 全量反汇编 `/tmp/txtr/full.asm`（pc=vaddr，上界 0x100977344，漏 ret 已用 r308_raw.py 回补 0xd65f03c0）；
> 函数边界只用 `/tmp/txtr/r176_fstarts.json`。
> 前置：`TXT-分章分段-补证19.md`（§未证实 1–5 / §更正 / §脚本）、`TXT-分章分段-补证18.md`、`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」。
> 状态：**进行中**（草稿，边查边写）。

## 方法

- **ctx 基址寄存器**：Swift async 函数体内 `x22` 恒为当前 async 上下文（ctx）指针（ramp `stp x22,x9,[x0]` 之后由 runtime 恢复）。因此「ctx 槽写入」= `str/strb/stp ... [x22, #off]`，或 `add xA, x22, #off` 后再写 `[xA]`。跨段续体共享同一 ctx，所以写入点可能落在**同函数的其它分段**（各自是 `r176_fstarts.json` 里的独立函数起点）。
- **AF 记录（async function pointer）** = `{i32 rel32→ramp, u32 初始上下文尺寸}`，`rel32` 基准 = 记录自身地址；读 ctxSize 有两种形态：`ldr w0,[rec,#4]` 与 `adrp+ldr w0,[page,#low12]`（后者需靠 `r391a_fold.py` 折叠）。
- **tuple 元组**：元素偏移槽 = `md+0x20+0x10i`（359/370 规则）。
- **symref**：`0x01`+rel32 = 直接指本镜像描述符；`0x02`+rel32 = 间接（→GOT 槽，fixup bind/rebase）；rel32 基准 = 该 rel32 字段自身地址。
- 工具：`r391a_afrec.py`（AF 记录扫描/引用反查）、`r391a_fold.py`（adrp+add / adrp+ldr 折叠）、`r391a_who2.py`（四合一反查）、`r391a_tuple.py`、`r385a_gen.py`、`r385b_ty.py`、`r389a_ty2.py`、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`r176_fstarts.json`。

（本节写于开工 ~4 分钟，后续各节结论随查随写。）
