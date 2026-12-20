# TOC 目录跳转专项 · 补证25（第 408 轮 A）

> 承接 `TOC目录跳转专项-补证24.md` §二.2 U-23-A / §四 未证实。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`。
> 本轮只做点名 3 条：① `onBookmark` 闭包本体（`EPUBMarksLibraryView` memberwise 构造点/注入点）；② `EPUBMarksLibraryView` 13 字段表复核 + 同批回调注入点对照；③ `Environment<DismissAction>.Content` size（lldb 域一行判定）。
> 不涉 EPUB/TXT 分页 / 卷曲 / 设置 / 进度写入 / 返回书架 / PDF / 恢复 / 签名 / 安装 / 设备操作。

## 一、结论汇总表

（草稿，待填）

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | U-23-A `onBookmark` 闭包本体 | 进行中 | — |
| 2 | 13 字段表复核 + 注入点对照 | 进行中 | — |
| 3 | U-23-B `Environment<DismissAction>.Content` size | lldb 域，不深挖 | 未证实（lldb 域） |

