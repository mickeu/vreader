# TXT 分章分段 补证 21 —— 四条点名补证（闭包盒第二类型 / 调用方宿主 / 0x28B 结构 / 路径 A Task 结果类型）

> 目标（窄范围，只做 4 条）：
> ① 闭包盒「第二类型」= `0x1003d7444` 转发（补证20 §未证实-5）：确认 `0x1003e9c98` 那处调用把 `md(ReaderView)` 当「元数据」用还是别的（读 `0x1003e9c74..0x1003e9ccc` 对 x0 的消费），给结论与盒布局更新；
> ② 调用方 `0x1003575bc` 的宿主视图/函数（补证20 §未证实-2）：读所在 fstart / 调用者、看构造闭包盒时取 `[x19+0x14]、+0x8、+0x68、+0x20、+0x28、+0x18` 的 md 访问器（函数前部 `bl` 何型号 Ma）⇒ 定宿主类型；
> ③ 0x28 字节结构体类型（补证20 §未证实-4）：`0x100357d2c..0x100357d40` 里 `x8 = x23 + md 偏移 [x27,#0x58]`：读 x23/x27 来源与 md 访问器，解 `[md,#0x58]` 字段名/类型（用 desc 字段表）；
> ④ 路径 A 另一条 Task（`0x10020e944`，AF `0x10098cd28` ctxSize 32）结果类型 + `0x10035c9ac` 续体（补证20 §未证实-3）：读 `0x10035c688` 的参数 x2..x4，读 `0x10035c9ac` 续体 fstart 区间 dump ⇒ 给 Task<…> 的 Success 类型与语义。
>
> 证据基线：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，txt-reader 1.2.10）；
> 全量反汇编 `/tmp/txtr/full.asm`（pc=vaddr，上界 0x100977344，漏 ret 已回补 0xd65f03c0，地址列冒号后带空格）；
> 函数边界只用 `/tmp/txtr/r176_fstarts.json`。
> 前置：`TXT-分章分段-补证20.md`（§未证实 1–5 / §脚本）、`TXT-分章分段-补证19.md`、`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」。
> 新已闭（直接引用）：**`0x1003d7444` = ReaderView metadata accessor（desc `0x1009db8fc`，119 字段，FOVOff=2）**（出自设置应用链补证48）；`0x10035c564` = ramp `0x10035c4b8`（AF `0x10098ccd8` ctxSize 1536）首体段入口。
> 状态：**进行中**（草稿，边查边写）。

## 方法

- **元数据访问器（Ma）识别**：Swift 里 `bl <Ma>` 返回类型元数据指针（x0）或 VWT 指针；`0x1003d7444` 已由设置应用链补证48 落名 `ReaderView`。
- **字段偏移解码**：`ldr x8,[x27,#0x58]` 这类「从 desc 取字段偏移」读法：x27 = 类型描述符记录指针（field offset vector 基址相关）；字段名/类型从 desc 字段表按序号取。
- **函数边界**：只用 `r176_fstarts.json`；续体/体段（swift_task_switch 目标）在 fstarts 里是独立记录。
- 工具：`r396c_closure.py`、`r396c_fieldowner.py`、`r387c_fov.py`、`r385b_ty.py`、`r388c_adrp2.py`、`r388c_adrp3.py`、`r369_callgraph.py`、`r391a_afrec.py`、`r391a_who2.py`、`r377_tbl.py`、`r326_dump.py`、`r387b_fstart.py`。

---
（以下各节随查随写）
