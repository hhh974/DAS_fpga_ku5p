# FPGA RTL working conventions

Use `$readable-verilog-generator` at `C:/Users/wxhh/.codex/skills/readable-verilog-generator/SKILL.md` for this project's RTL work.

- Preserve public module/parameter/port names and ordering, existing synchronous resets and clock domains, debug encodings, pipeline latency, sample layout, FDMA handshake semantics, and host mailbox layout unless the user requests a behavior change.
- Keep `u_fifo` and `u_writer` hierarchy and existing ADC observation signals used by verification.
- Prefer separate state register, combinational next-state, and sequential state-task logic. Do not add registers or change reset style just to satisfy a formatting rule.
- Disable automatic multi-target always splitting during formatting. A concrete START-queue counterexample was found with that transform; any future use needs independent behavioral validation.
- Keep a pre-change backup, stage structural changes, and verify relevant behavior before replacing the active source. Report native skill gates and independent validation separately and truthfully.
- The continuous data path packs `{ph1, mag1, ph0, mag0}` into each 64-bit pair, four pairs per 256-bit beat; normal STOP completes a block and drains without resetting cumulative cursors or slot addresses.
- The live project is `D:/vivado_project/H7_KU5P/project_1.xpr`; do not confuse it with the old C-drive demo or the isolated comparison directory.
