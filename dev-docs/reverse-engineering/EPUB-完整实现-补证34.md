# 静页阅读反汇编取证 · EPUB 完整实现 补证34

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（101 MB，列 `addr<TAB>mnemonic<TAB>operands`，覆盖上界 `0x100977344`）
- 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）
- 承接：`EPUB-完整实现-补证33.md` §7「未证实」（7 条）+ §5「半闭合」+ `EPUB-完整实现-补证30.md` §4–§5
- 本轮目标（5 条）：
  1. `ConformanceFlags 0x30000` 位含义（判据：libswiftCore 不可静态证；除非镜像内自证例）
  2. 一致性描述符 `+0x08` 恒 0 的含义
  3. VWT `Flags 0x02000000` 位
  4. 补证30 §4.3 的 `NumFields=8` vs `swift_initStructMetadata w2=6` 矛盾
  5. 补证33 其它残留细节（`0x201` 头 / `0x40000000` / A 点落在函数中段 等）

（草稿骨架，随取证进度逐节 file_edit 追加）

## 一、闭合

（待填）

## 二、更正

（待填）

## 三、未证实

（待填）

## 四、本轮脚本与命令（可复现）

（待填）

## 五、统计

（待填）
