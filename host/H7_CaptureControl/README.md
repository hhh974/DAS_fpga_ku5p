# 会话协议配套上位机源码
+
+本目录为 D:/vivado_project/H7_CaptureControl 的同版源码副本，纳入 FPGA 本地 Git。
+运行 build.ps1 构建 Release，tests/run-tests.ps1 执行模拟 DMA 与写盘测试。
+需要 Qt 6.8.3 MSVC2022 x64 与 VS2022 Build Tools；脚本保留本机路径，异机使用前调整。
+协议 4/5 仅匹配新增会话功能的固件，不支持旧协议 2/3 BIT。
+窗口默认保留会话计数，勾选初始化选项后才在下一次开始前安全清零。
+