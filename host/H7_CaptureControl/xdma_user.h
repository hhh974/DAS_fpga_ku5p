#pragma once

#include <QtGlobal>
#include <memory>

enum class CaptureCommand
{
    Start,
    Stop
};

namespace CaptureRegister
{
constexpr quint32 Start = 0x00;
constexpr quint32 Stop = 0x04;
constexpr quint32 WindowSamples = 0x08;
constexpr quint32 TriggerDelayCycles = 0x0c;
constexpr quint32 Status = 0x10;
constexpr quint32 DataMode = 0x14;
constexpr quint32 Busy = 1U << 0;
constexpr quint32 Ready = 1U << 1;
constexpr quint32 Armed = 1U << 2;
constexpr quint32 ConfigError = 1U << 4;
constexpr quint32 ConfigBusy = 1U << 5;
constexpr quint32 HardFaults = 0x1dc0; // 溢出、缺拍、写超时、ACK/邮箱错误。
}

// 每个实例由采集线程独占，失败时抛出 UTF-8 文本的 std::runtime_error。
class CaptureTransport
{
public:
    virtual ~CaptureTransport() = default;
    virtual void open() = 0;
    void command(CaptureCommand command)
    {
        writeRegister(command == CaptureCommand::Start ? CaptureRegister::Start
                                                       : CaptureRegister::Stop, 1);
    }
    // AXI-Lite user BAR 与 DDR 的 C2H/H2C 地址空间分开。
    virtual quint32 readRegister(quint32 offset) = 0;
    virtual void writeRegister(quint32 offset, quint32 value) = 0;
    virtual void read(quint64 address, void *buffer, quint32 length) = 0;
    virtual void write(quint64 address, const void *buffer, quint32 length) = 0;
};

std::unique_ptr<CaptureTransport> makeXdmaTransport();
