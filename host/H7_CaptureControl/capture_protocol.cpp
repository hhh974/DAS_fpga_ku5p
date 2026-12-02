#include "capture_protocol.h"

#include "xdma_user.h"
#include <QElapsedTimer>
#include <QThread>
#include <QtEndian>
#include <algorithm>
#include <stdexcept>

namespace CaptureProtocol
{
Status decodeStatus(const std::array<quint32, 8> &mailbox)
{
    std::array<quint32, 8> words;
    std::transform(mailbox.begin(), mailbox.end(), words.begin(),
                   [](quint32 word) { return qFromLittleEndian(word); });
    if (words[0] != 0x31504143
        || (words[1] != PolarStatusVersion && words[1] != RawStatusVersion))
        throw std::runtime_error("需要 CAP1 协议 6（125 MS/s 幅相）或 5（原始 CHA），请更新 FPGA 固件。");
    const bool raw = words[1] == RawStatusVersion;
    if (raw != bool(words[7] & RawAdc))
        throw std::runtime_error("状态邮箱协议版本与数据模式标志不一致，停止读取。");
    const quint32 maxStride = slotBytes(MaxWindowSamples, raw ? DataMode::RawCha : DataMode::Polar);
    if (words[2] != MiB || words[3] < 32 || words[3] > maxStride || words[3] % 32 != 0
        || words[4] != RingDataBytes / words[3])
        throw std::runtime_error("DDR 槽布局无效：跨度须按 32 字节对齐、符合模式范围，槽数须匹配数据区容量。");
    if (quint32(words[5] - words[6]) > words[4])
        throw std::runtime_error("邮箱 produced / consumed 超出环形区容量，可能发生复位或协议错误。");
    return {words[2], words[3], words[4], words[5], words[6], words[7], words[1]};
}

Status sessionCommand(CaptureTransport &transport, quint32 operation,
                      const std::array<quint32,4> &sessionId, quint64 ack)
{
    if (transport.readRegister(0x20) != 0x31534553)
        throw std::runtime_error("FPGA 不支持会话协议，请下载匹配的新固件。");
    if (transport.readRegister(0x1c) != 0)
        throw std::runtime_error("另一个会话管理请求尚未完成。");
    const quint32 expected = transport.readRegister(0x24) + 1;
    for (quint32 i=0; i<4; ++i) transport.writeRegister(0x40+i*4, sessionId[i]);
    transport.writeRegister(0x50, quint32(ack));
    transport.writeRegister(0x54, quint32(ack >> 32));
    transport.writeRegister(0x18, operation);
    QElapsedTimer timer;
    timer.start();
    while (transport.readRegister(0x24) != expected || transport.readRegister(0x1c) != 0
           || transport.readRegister(0x88) != expected) {
        if (timer.elapsed()>5000) throw std::runtime_error("会话请求完成超时，停止采集后检查 FPGA 状态。");
        QThread::msleep(1);
    }
    std::array<quint32,20> w{};
    for (quint32 i=0;i<w.size();++i) w[i]=transport.readRegister(0x80+i*4);
    if (w[0]!=0x31534553 || w[1]!=SessionInterfaceVersion || w[2]!=expected
        || transport.readRegister(0x24)!=expected || transport.readRegister(0x1c)!=0)
        throw std::runtime_error("需要会话快照版本 2；快照格式、版本或序号不一致。");
    if (w[17] > 1 || w[19] != sampleRateHz(DataMode(w[17])))
        throw std::runtime_error("会话快照的数据模式与输出采样率不匹配。");
    if(w[3]!=0) throw std::runtime_error(QString("FPGA 会话命令被拒绝，错误码 %1（1条件不满足 2无效新ID 3会话不符 4非法ACK 5操作非法 6超时）。").arg(w[3]).toStdString());
    const quint64 p=(quint64(w[5])<<32)|w[4];
    const quint64 c=(quint64(w[7])<<32)|w[6];
    if(p<c || p-c>w[15]) throw std::runtime_error("完整产生/消费计数超出有效范围。");
    std::array<quint32,8> mailbox={qToLittleEndian<quint32>(0x31504143),
        qToLittleEndian<quint32>(w[17]?RawStatusVersion:PolarStatusVersion),
        qToLittleEndian<quint32>(MiB),qToLittleEndian(w[14]),qToLittleEndian(w[15]),
        qToLittleEndian<quint32>(quint32(p)),qToLittleEndian<quint32>(quint32(c)),qToLittleEndian(w[16])};
    Status s=decodeStatus(mailbox);
    s.producedTotal=p;s.consumedTotal=c;s.sessionId={w[8],w[9],w[10],w[11]};
    s.sessionValid=w[18]!=0;s.samples=w[12];s.delayCycles=w[13];
    s.outputSampleRateHz=w[19];
    return s;
}

bool matchesLayout(const Status &status, quint32 samples, DataMode mode)
{
    return status.version == protocolVersion(mode) && status.dataMode() == mode
        && status.blockBytes == slotBytes(samples, mode)
        && status.outputSampleRateHz == sampleRateHz(mode);
}

std::array<quint32, 8> encodeAck(quint64 cursor)
{
    return {qToLittleEndian<quint32>(0x314b4341), qToLittleEndian<quint32>(1),
            qToLittleEndian<quint32>(quint32(cursor)), 0, 0, 0, 0, 0};
}

quint32 nextBatchBlocks(const Status &status, quint64 cursor, quint32 maxBlocks)
{
    if (status.producedTotal < cursor || status.producedTotal - cursor > status.blockCount)
        throw std::runtime_error("完整产生计数回退或读取位置超出环形区。");
    const quint32 available = quint32(status.producedTotal - cursor);
    if (available > status.blockCount)
        throw std::runtime_error("已发布计数回退或超过环形区容量，停止推进 ACK。");
    const quint32 untilEnd = status.blockCount - quint32(cursor % status.blockCount);
    return std::min({available, untilEnd, maxBlocks});
}
} // namespace CaptureProtocol
