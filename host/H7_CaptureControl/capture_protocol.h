#pragma once

#include <QtGlobal>
#include <array>

class CaptureTransport;

namespace CaptureProtocol
{
constexpr quint32 MiB = 1024 * 1024;
constexpr quint32 PolarStatusVersion = 6;
constexpr quint32 RawStatusVersion = 5;
constexpr quint32 SessionInterfaceVersion = 2;
constexpr quint32 SourceSampleRateHz = 500000000;
constexpr quint32 PolarDecimation = 4;
enum class DataMode : quint32 { Polar = 0, RawCha = 1 };
constexpr quint32 MinWindowSamples = 8;
constexpr quint32 MaxWindowSamples = 251200;
constexpr quint32 DefaultWindowSamples = 5000;
constexpr quint32 RingDataBytes = 0x7ff00000;
constexpr quint64 StatusAddress = 0x20;
constexpr quint64 AckAddress = 0x00;
constexpr quint32 HardFaults = 0x3b8; // bits 3,4,5,7,8,9
constexpr quint32 MailboxFaults = 0x380;
constexpr quint32 RingFull = 1U << 6;
constexpr quint32 Armed = 1U << 10;
constexpr quint32 TriggerOverrun = 1U << 11;
constexpr quint32 ConfigError = 1U << 12;
constexpr quint32 ConfigBusy = 1U << 13;
constexpr quint32 RawAdc = 1U << 14;

inline bool validDataMode(DataMode mode)
{
    return mode == DataMode::Polar || mode == DataMode::RawCha;
}

inline quint32 protocolVersion(DataMode mode)
{
    return mode == DataMode::RawCha ? RawStatusVersion : PolarStatusVersion;
}

inline quint32 decimationFactor(DataMode mode)
{
    return mode == DataMode::RawCha ? 1U : PolarDecimation;
}

inline quint32 sampleRateHz(DataMode mode)
{
    return SourceSampleRateHz / decimationFactor(mode);
}

inline quint32 outputSamples(quint32 sourceSamples, DataMode mode)
{
    return sourceSamples / decimationFactor(mode);
}

inline quint32 payloadBytes(quint32 samples, DataMode mode)
{
    return outputSamples(samples, mode) * (mode == DataMode::RawCha ? 2U : 4U);
}

inline quint32 slotBytes(quint32 samples, DataMode mode)
{
    return (payloadBytes(samples, mode) + 31U) & ~31U;
}

inline bool validWindowSamples(quint32 samples)
{
    return samples >= MinWindowSamples && samples <= MaxWindowSamples && samples % 8 == 0;
}

struct Status
{
    quint32 base;
    quint32 blockBytes; // DDR 槽跨度，两种模式均可能包含末拍填充。
    quint32 blockCount;
    quint32 produced;
    quint32 consumed;
    quint32 flags;
    quint32 version = PolarStatusVersion;
    quint64 producedTotal = 0;
    quint64 consumedTotal = 0;
    std::array<quint32,4> sessionId{};
    bool sessionValid = false;
    quint32 samples = 0; // 500 MS/s源时间网格的窗口点数，幅相输出点数为其四分之一。
    quint32 delayCycles = 0;
    quint32 outputSampleRateHz = 0;

    DataMode dataMode() const { return (flags & RawAdc) ? DataMode::RawCha : DataMode::Polar; }
    quint16 sequence() const { return quint16(flags >> 16); }
    bool ready() const { return flags & 1; }
    bool idle() const { return !(flags & (6 | Armed | ConfigBusy)); }
};

Status sessionCommand(CaptureTransport &transport, quint32 operation,
                      const std::array<quint32,4> &sessionId = {}, quint64 ack = 0);
bool matchesLayout(const Status &status, quint32 samples, DataMode mode);
Status decodeStatus(const std::array<quint32, 8> &mailbox);
std::array<quint32, 8> encodeAck(quint64 cursor);
quint32 nextBatchBlocks(const Status &status, quint64 cursor, quint32 maxBlocks);
} // namespace CaptureProtocol
