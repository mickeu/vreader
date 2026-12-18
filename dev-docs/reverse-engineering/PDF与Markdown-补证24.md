# PDF 与 Markdown 补证 24：`AppLanguage` 协议一致性与 `0x100337548`/`0x100337c74` 语义（第 218 轮）

> 轮次：218。接 `PDF与Markdown-补证23.md` §3 未证实 5 / 6 / 2。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 `0x100000000`，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信）、`r197_dump2.py` / `r215_lib.py` / `r217_lib.py`。
> 主攻：(1) `AppLanguage`（描述符 `0x1009d8c1c`）的 `__swift5_proto` 一致性条目与见证表；(2) `0x100337548` / `0x100337c74` 函数体与语义；附带 `0x10004e654` / `0x100034a64` 的边界+大小+callee 抄录。

（本节为开工草稿，正文随分析逐节补入。）
