# EPUB 完整实现 · 补证44（第 394 轮）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证，只做点名的 4 条。

## 方法

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，__TEXT vmaddr 0x100000000，vaddr→fileoff = vaddr-0x100000000）
- 全量反汇编：`/tmp/txtr/full.asm`（ret 已回补 0xd65f03c0，上界 0x100977344）
- 函数边界：只采信 `/tmp/txtr/r176_fstarts.json`
- 工具：`r371_symref.py`（符号引用/类型描述符）、`r385b_ty.py`（类型记录）、`r387c_fov.py`（FOV 槽距布局离线计算）、`r369_callgraph.py`/`r371_who.py`（交叉引用）、`r377_tbl.py`（表）、`r369_blprof.py`
- 源码副本：`/tmp/irgen_dl/`（swift IRGen）、`/tmp/rt_dl/`（swift runtime/ABI）
- 规则：**vaddr→fileoff 用 Python 计算，不用 busybox dd 的 32 位算术**

（正文随取证进度追加）

## 1. `0x1009e0c14` 存在类型协议名 + `AnyURL` 尺寸判定

（待填）

## 2. `Locator` FOV 独立锚点验证

（待填）

## 3. `ImageContentElement` / `SVGContentElement` FOV 独立锚点验证

（待填）

## 4. `ContentAttribute`（desc 0x1009dddd0）字段布局与 `AnyHashable` 尺寸复核

（待填）

## 更正

（待填）

## 未证实

（待填）

## 脚本清单

（待填）
