# EPUB 完整实现 · 补证55（第427c轮）

> 目标：静页阅读（txt-reader 1.2.10，iOS arm64）的纯静态反汇编取证。二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`；镜像基址 `0x100000000`，故 `fileoff = vaddr - 0x100000000`。本轮窄化至 `__swift5_typeref` 的一条 substitution 建表，以及 `0x100409dec` 的动态 `x1`/线程入口问题。
>
> 证据纪律：symbolic reference 固定按 `kind(1)+rel32(4)` 解析，绝不以该 rel32 中的 `00` 截断；记录终止 NUL 仅在结构化跳过全部 symbolic reference 后识别。地址均为 vaddr。

## 一、结论速览

草稿已建立。以下三项待按原始字节、Swift mangling grammar、函数边界与反汇编逐项封闭：

1. `0x100a796cc..0x100a797da` 将给出逐字节结构表、record 边界、symbolic-reference kind/rel32 目标和 padding。
2. 将对该记录的完整 mangled 串按 compiler 的共享 `NextSubstitutionIndex` 建立 substitution 槽表，明确 `A0_`、`A2_` 各自实体。
3. 将审计 `0x100409dec` 所在函数、调用者、`0x100a796c5=07` 的 associated-conformance-access-function 目标与所有静态可达链；静态材料不能封闭的动态 `x1` 明示为未证实并给 lldb 停点。

## 二、证据链

本节将依序记录原始 bytes、record 语法、substitution 入槽事件、函数控制流与数据流。所有表格中的“字节依据”均保持地址与原文，保证可由同一二进制复算。

## 三、更正

本节保留。本轮若发现此前以 NUL 截断 `__swift5_typeref` 或遗漏 identifier substitution 的结论，一律以本节的结构化记录边界和共享索引规则为准。

## 四、未证实

1. 在尚未完成静态交叉引用前，不把 `0x100409dec` 调用点传入的寄存器值臆断为固定实体；若数据来自 Swift runtime/线程启动 trampoline 而非静态常量，将标记为未证实。

## 五、脚本与产物清单

### 5.1 本轮新增脚本

待列入 `/tmp/txtr/r427c_*.py`。脚本仅放临时目录，不写共享目录。

### 5.2 复用材料

`r393a_mangling.rst`、`r176_fstarts.json`、`full.asm`、`r171_fixups.pkl`、`r358_binds.json`、`r368_stubmap.json`、`r408a_fn.py`、`r426b_rd.py`、`r424c_ann.py`、`r424e_mangle.py` 与补证54、返回书架动画补证56 §二。
