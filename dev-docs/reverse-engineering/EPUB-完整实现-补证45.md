# EPUB 完整实现 · 补证45（第 395 轮）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证，只做点名的 4 条。

## 方法

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，__TEXT vmaddr 0x100000000，vaddr→fileoff = vaddr-0x100000000）
- 全量反汇编：`/tmp/txtr/full.asm`（ret 已回补 0xd65f03c0，地址列冒号后带空格，上界 0x100977344）
- 函数边界：只采信 `/tmp/txtr/r176_fstarts.json`
- 工具：`r387c_fov.py`（FOV 槽距布局离线计算）、`r377_tbl.py`（类型表）、`r385b_ty.py`/`r389a_ty2.py`（字段类型流）、`r371_symref.py`（符号引用）、`r371_who.py`（交叉引用）、`r394c_vwt.py`（静态 VWT）
- 规则：**vaddr→fileoff 用 Python 计算**；FOV_byte = md+0x10+8×NumKeyArguments；struct FOV 槽距 4 B；mi=0 静态 metadata/VWT 可直接读，mi=1 走 completer 仿真或锚点验证；对称字段偏移反推尺寸
- 源码副本：`/tmp/irgen_dl/`（swift IRGen）、`/tmp/rt_dl/`（swift runtime/ABI）、`/tmp/r380/`

（正文随取证进度追加）
