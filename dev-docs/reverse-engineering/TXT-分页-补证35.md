# 静页阅读反汇编取证 · TXT 分页 补证35

（第 396 轮，脚本前缀 `r396b_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证34.md` §四 未证实 2/3/4 与 `补证33.md`。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344），函数边界只取 `r176_fstarts.json`。已知：`BookTextSearchView` desc `0x1009da400`，25 字段 @State 15，FOV 基址 = md+0x10，index = (off−0x10)/4。）

## 方法

- `r326_dump.py <lo> <hi>` 取区间反汇编；`r377_tbl.py <desc>` 出字段表；`r380b_states.py <dump> --n N` 数 State 站点；`r369_blprof.py <lo> <hi>` 列 bl 目标语义；`r388c_adrp2.py` / `r388c_adrp3.py` / `r371_who.py` 追 adrp+add 物化点（函数值引用）。
- 每条结论按「地址 + 指令/字节原文 + 中文解释」给出，闭合 / 强推断 / 未证实分节。

（本报告在 396 轮开工 10 分钟内建草稿，此后每条结论一经确定即以 file_edit 追加。）

## 一、结论汇总

（待填）

## 二、逐条证据

（待填）

## 三、更正

（待填）

## 四、未证实

（待填）

## 五、脚本清单

（待填）
