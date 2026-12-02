# 会话协议配套上位机源码

本目录为 D:/vivado_project/H7_CaptureControl 的同版源码副本，纳入 FPGA 本地 Git。
运行 build.ps1 构建 Release，tests/run-tests.ps1 执行模拟 DMA 与真实临时文件写盘测试。
需要 Qt 6.8.3 MSVC2022 x64 与 VS2022 Build Tools；脚本保留本机路径，异机使用前调整。

当前要求会话接口2：幅相状态协议6（125 MS/s），原始CHA状态协议5（500 MS/s）。旧接口1及旧BIT不兼容。
窗口配置仍按500 MS/s源点计时；5000表示10us，幅相输出1250点，RAW输出5000点。
幅相每帧文件5000字节，DDR槽5024字节；两种模式均按有效payload去除尾部填充。
文件JSON提供sourceSampleRateHz、sampleRateHz、decimationFactor、outputSamples和窗口时长。
START/STOP保留会话计数，初始化选项仅在停止、排空且旧帧全部ACK后允许清零。
