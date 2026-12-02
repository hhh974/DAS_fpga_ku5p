# FPGA RTL working conventions

Use `$readable-verilog-generator` at `C:/Users/wxhh/.codex/skills/readable-verilog-generator/SKILL.md` for this project's RTL work.

- Preserve public module/parameter/port names and ordering, existing synchronous resets and clock domains, debug encodings, pipeline latency, sample layout, FDMA handshake semantics, and host mailbox layout unless the user requests a behavior change.
- Keep `u_fifo` and `u_writer` hierarchy and existing ADC observation signals used by verification.
- Prefer separate state register, combinational next-state, and sequential state-task logic. Do not add registers or change reset style just to satisfy a formatting rule.
- Disable automatic multi-target always splitting during formatting. A concrete START-queue counterexample was found with that transform; any future use needs independent behavioral validation.
- Keep a pre-change backup, stage structural changes, and verify relevant behavior before replacing the active source. Report native skill gates and independent validation separately and truthfully.
- The active window path defaults to 125 MS/s polar data: preserve the full-rate FIR/CORDIC and 250 MHz domain, retain window-relative source indices 0,4,8,..., and pack adjacent retained points in the existing magnitude/phase order, earlier points in low bits. WINDOW_SAMPLES remains the 500 MS/s source-time length; polar output count is N/4, payload N bytes, stride ceil(N/32)*32, with zero-filled partial tail beats. Source-valid is checked every window cycle, including discarded cycles. AXI-Lite DATA_MODE at 0x14 selects raw CHA with value 1: sign-extend each 14-bit sample to 16 bits, eight adjacent sample pairs per beat, earlier samples in low bits, and zero-pad the last beat to 32 bytes. Mode/length/delay are latched atomically by START. START arms external J8 rising-edge capture. STOP cancels a pending delay or completes an already started window and drains, preserving cumulative cursors. Window length is 8..251200 samples in multiples of 8 (default 5000 = 10 us); delay units are 4 ns. Changing length or mode requires STOP and consumption of all published frames. Active status protocol is 6 for polar and 5 for raw; flags.bit14 selects raw. Session snapshot version is 2; word19 / AXI-Lite 0xCC publishes output sample rate 125000000 for polar or 500000000 for raw. AXI-Lite 0x18..0xCC provides coherent P64/C64/session snapshots, independent INIT and session-tagged ACK64. START/STOP preserve counts; INIT requires stop/drain/empty and does not reset PCIe or MIG. DDR ACK polling is disabled in SESSION_MODE. See docs/SESSION_PROTOCOL_20261202.md. See `uisrc/06_ddr4_capture/README.md` for the complete contract.
- The live project is `D:/vivado_project/H7_KU5P/project_1.xpr`; do not confuse it with the old C-drive demo or the isolated comparison directory.

# Local Git commit workflow

- 用户已授权：以后修改 D 盘工程代码后，在与本次改动相关的验证通过后，自动提交到本地 Git，无需再次询问。
- 根据改动范围执行适当验证；验证未通过或尚未完成时，不将修改作为验证通过的版本提交。
- 提交说明使用中文，写清修改了什么、修改原因，以及实际执行的验证方法或命令和结果。明确区分静态检查、仿真、综合、实现/时序检查和上板验证，不把未执行的检查写成通过。
- 提交前检查差异，只暂存本次任务相关文件，遵守现有忽略规则；保留用户或其他任务未提交的修改。
- 只提交到本地仓库；配置远程仓库或推送需要用户另行指示。生成 bitstream 和上板验证仍按当前任务授权范围执行。
- 提交后报告提交编号和验证结果。
