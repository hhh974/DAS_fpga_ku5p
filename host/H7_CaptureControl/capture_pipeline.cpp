#include "capture_pipeline.h"
#include "capture_protocol.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QtEndian>
#include <Windows.h>
#include <io.h>
#include <algorithm>
#include <condition_variable>
#include <cstring>
#include <QUuid>
#include <deque>
#include <mutex>
#include <stdexcept>
#include <thread>
#include <vector>

using namespace CaptureProtocol;

namespace
{
void fail(const QString &text)
{
    throw std::runtime_error(text.toUtf8().constData());
}

struct Buffer
{
    explicit Buffer(quint32 capacity)
        : data(VirtualAlloc(nullptr, capacity, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE))
    {
        if (!data)
            fail("无法分配主机接收缓冲，请减小缓冲容量。");
        // START 前触碰全部页面，避免在 DMA 热路径中首次提交大块内存。
        std::memset(data, 0, capacity);
    }
    ~Buffer() { VirtualFree(data, 0, MEM_RELEASE); }
    Buffer(const Buffer &) = delete;
    Buffer &operator=(const Buffer &) = delete;

    void *data;
    quint32 bytes = 0;
};

struct DiskQueue
{
    std::mutex mutex;
    std::condition_variable changed;
    std::deque<Buffer *> free;
    std::deque<Buffer *> pending;
    bool opened = false;
    bool inputFinished = false;
    QString error;
    std::atomic<quint64> saved{0};
};

void writeFile(const QString &path, DiskQueue &queue, quint32 stride, quint32 payload)
{
    try {
        QFile file(path);
        if (!file.open(QIODevice::WriteOnly | QIODevice::NewOnly))
            fail("创建文件失败：" + file.errorString());
        {
            std::lock_guard lock(queue.mutex);
            queue.opened = true;
        }
        queue.changed.notify_all();

        for (;;) {
            Buffer *buffer;
            {
                std::unique_lock lock(queue.mutex);
                queue.changed.wait(lock, [&] {
                    return queue.inputFinished || !queue.pending.empty();
                });
                if (queue.pending.empty())
                    break;
                buffer = queue.pending.front();
                queue.pending.pop_front();
            }

            // 本线程独占缓冲，在批量写盘前就地压紧有效样点，避免每帧一次文件写入。
            const quint32 frames = buffer->bytes / stride;
            if (payload != stride) {
                auto *data = static_cast<char *>(buffer->data);
                for (quint32 frame = 1; frame < frames; ++frame)
                    std::memmove(data + size_t(frame) * payload,
                                 data + size_t(frame) * stride, payload);
            }
            const quint32 fileBytes = frames * payload;
            qint64 offset = 0;
            while (offset < fileBytes) {
                const qint64 count = file.write(static_cast<const char *>(buffer->data) + offset,
                                               fileBytes - offset);
                if (count <= 0)
                    fail("写盘失败：" + file.errorString());
                offset += count;
                queue.saved.fetch_add(quint64(count));
            }

            // 文件写入完成之前，该缓冲始终归写盘线程所有。
            {
                std::lock_guard lock(queue.mutex);
                queue.free.push_back(buffer);
            }
            queue.changed.notify_all();
        }
        if (!file.flush())
            fail("刷新文件失败：" + file.errorString());
        const intptr_t nativeHandle = _get_osfhandle(file.handle());
        if (nativeHandle == -1 || !FlushFileBuffers(reinterpret_cast<HANDLE>(nativeHandle)))
            fail(QString("磁盘刷新失败，Windows 错误 %1。").arg(GetLastError()));
    } catch (const std::exception &error) {
        std::lock_guard lock(queue.mutex);
        queue.error = QString::fromUtf8(error.what());
    }
    queue.changed.notify_all();
}

Status readStatus(CaptureTransport &transport)
{
    return sessionCommand(transport, 1);
}
} // namespace

CaptureSession::CaptureSession(CaptureConfig config, std::unique_ptr<CaptureTransport> transport,
                               QObject *parent)
    : QThread(parent), m_config(std::move(config)), m_transport(std::move(transport))
{
}

void CaptureSession::requestStop()
{
    m_stopRequested.store(true);
}

CaptureResult CaptureSession::result() const
{
    return m_result;
}

void CaptureSession::run()
{
    DiskQueue queue;
    std::vector<std::unique_ptr<Buffer>> buffers;
    std::thread writer;
    const QString partialPath = m_config.outputFile + ".partial";
    quint64 cursor = 0;
    quint64 firstBlock = 0;
    bool startAttempted = false;
    bool stopSent = false;
    bool configurationWritten = false;
    bool configurationReady = false;
    bool activationObserved = false;
    bool previousConfigError = false;
    quint32 initialProduced = 0;
    quint32 initialPendingFrames = 0;
    quint32 frameBytes = 0;
    quint32 frameSlots = 0;
    Status status{};
    std::array<quint32,4> activeSession{};
    QString captureError;
    QElapsedTimer progressTimer;
    progressTimer.start();

    const auto report = [&] {
        const quint64 saved = queue.saved.load();
        emit progressChanged(m_result.receivedBytes, saved, m_result.receivedBytes - saved);
        progressTimer.restart();
    };
    const auto checkDisk = [&] {
        std::lock_guard lock(queue.mutex);
        if (!queue.error.isEmpty())
            fail(queue.error);
    };

    try {
        if (!validDataMode(m_config.dataMode))
            fail("数据模式必须为幅度/相位或原始 CHA。");
        if (!validWindowSamples(m_config.windowSamples))
            fail("窗口样点数须在 8～251200 范围内，且为 8 的倍数。");
        if (m_config.batchBytes != 4 * MiB && m_config.batchBytes != 8 * MiB)
            fail("DMA 批量必须为 4 MiB 或 8 MiB。");
        if (m_config.memoryBytes < m_config.batchBytes
            || m_config.memoryBytes % m_config.batchBytes != 0)
            fail("主机缓冲容量必须是 DMA 批量的整数倍。");
        if (m_config.outputFile.isEmpty() || QFile::exists(m_config.outputFile)
            || QFile::exists(partialPath))
            fail("请选择新的输出文件，目标文件或 .partial 文件已经存在。");

        emit stageChanged("正在打开 XDMA 并等待状态邮箱就绪…");
        m_transport->open();
        QElapsedTimer readyTimer;
        readyTimer.start();
        for (;;) {
            if (m_stopRequested.load())
                fail("准备已取消，尚未发送 START。");
            {
                status = readStatus(*m_transport);
                if (!status.ready()) {
                    if (status.flags & HardFaults) fail("FPGA 邮箱或采集存在硬故障。");
                    if (readyTimer.elapsed() > 5000) fail("等待 FPGA 邮箱初始化超时。");
                    QThread::msleep(1);
                    continue;
                }
                if (!status.sessionValid || m_config.initializeSession) {
                    if (!status.idle() || status.producedTotal != status.consumedTotal)
                        fail("会话初始化要求停止且旧数据全部读取并 ACK；未执行清零。");
                    const QByteArray uuid=QUuid::createUuid().toRfc4122();
                    std::array<quint32,4> token{};
                    for (size_t i=0;i<4;++i) token[i]=qFromLittleEndian<quint32>(reinterpret_cast<const uchar*>(uuid.constData())+i*4);
                    status=sessionCommand(*m_transport,2,token);
                    if (!status.sessionValid || status.sessionId!=token || status.producedTotal || status.consumedTotal)
                        fail("FPGA 新会话初始化结果不一致。");
                    m_config.initializeSession=false;
                }
                activeSession=status.sessionId;
                if (status.flags & HardFaults)
                    fail(QString("FPGA 状态存在故障（flags=0x%1），请先处理后重新采集。")
                             .arg(status.flags, 8, 16, QChar('0')));
                if (status.ready()) {
                    const quint32 control = m_transport->readRegister(CaptureRegister::Status);
                    if (control & CaptureRegister::HardFaults)
                        fail("FPGA 存在采集或邮箱硬故障，请复位采集链后重试。");
                    if (control & CaptureRegister::Ready) {
                        if (control & CaptureRegister::Busy)
                            fail("FPGA 尚在采集、配置或收尾，无法修改窗口参数。");
                        break;
                    }
                }
            }
            if (readyTimer.elapsed() > 5000)
                fail("等待 CAP1 状态邮箱就绪超时。");
            QThread::msleep(1);
        }
        if (!status.idle())
            fail("FPGA 尚在采集或收尾，无法安全开始新的文件。");

        initialProduced = status.produced;
        initialPendingFrames = status.produced - status.consumed;
        frameBytes = status.blockBytes;
        frameSlots = status.blockCount;
        previousConfigError = status.flags & ConfigError;
        if (initialPendingFrames != 0) {
            // 原始 8/16 点的跨度同为 32 字节，必须另外核对有效点数，不能只比较跨度。
            if (!matchesLayout(status, m_config.windowSamples, m_config.dataMode)
                || m_transport->readRegister(CaptureRegister::WindowSamples) != m_config.windowSamples
                || m_transport->readRegister(CaptureRegister::DataMode) != quint32(m_config.dataMode))
                fail("DDR 仍有未消费的旧窗口。请先用原数据模式和原样点数完成读取、ACK，再切换格式或长度。");
        }

        // 新进程直接恢复FPGA公布的完整位置，无需旧进程内存中的高位记录。
        cursor = status.consumedTotal;
        firstBlock = cursor;
        m_result.cursorValid = true;
        m_result.nextBlock = cursor;

        MEMORYSTATUSEX memory{};
        memory.dwLength = sizeof(memory);
        if (!GlobalMemoryStatusEx(&memory)
            || memory.ullAvailPhys < m_config.memoryBytes + 256ULL * MiB)
            fail("可用物理内存不足，请减小接收缓冲或释放内存后重试。");

        const quint64 count = m_config.memoryBytes / m_config.batchBytes;
        emit stageChanged(QString("正在预分配 %1 MiB 接收缓冲…")
                              .arg(m_config.memoryBytes / MiB));
        buffers.reserve(size_t(count));
        for (quint64 index = 0; index < count; ++index) {
            if (m_stopRequested.load())
                fail("准备已取消，尚未发送 START。");
            buffers.push_back(std::make_unique<Buffer>(m_config.batchBytes));
            queue.free.push_back(buffers.back().get());
        }

        writer = std::thread(writeFile, partialPath, std::ref(queue),
                             slotBytes(m_config.windowSamples, m_config.dataMode),
                             payloadBytes(m_config.windowSamples, m_config.dataMode));
        {
            std::unique_lock lock(queue.mutex);
            queue.changed.wait(lock, [&] { return queue.opened || !queue.error.isEmpty(); });
            if (!queue.error.isEmpty())
                fail(queue.error);
        }
        if (m_stopRequested.load())
            fail("准备已取消，尚未发送 START。");

        const Status fresh = readStatus(*m_transport);
        if (!fresh.sessionValid || fresh.sessionId != activeSession
            || fresh.producedTotal != status.producedTotal || fresh.consumedTotal != status.consumedTotal
            || !fresh.ready() || !fresh.idle() || fresh.flags != status.flags
            || fresh.produced != status.produced || fresh.consumed != status.consumed
            || fresh.blockBytes != status.blockBytes || fresh.blockCount != status.blockCount
            || fresh.version != status.version)
            fail("准备期间 FPGA 状态发生变化，请确认只有一个上位机控制采集。");
        const quint32 preparedControl = m_transport->readRegister(CaptureRegister::Status);
        if (!(preparedControl & CaptureRegister::Ready)
            || (preparedControl & (CaptureRegister::Busy | CaptureRegister::HardFaults)))
            fail("准备期间 FPGA 已不满足空闲、就绪且无硬故障的条件，未下发参数。");

        // 三项配置均在工作线程内写入 user BAR，读回一致后才允许 START。
        emit stageChanged("正在下发数据模式、窗口样点数和触发延迟…");
        const auto writeSetting = [&](quint32 offset, quint32 value) {
            try {
                m_transport->writeRegister(offset, value);
            } catch (const std::exception &error) {
                fail(QString("配置寄存器 0x%1 写入失败，尚未发送 START。\n%2")
                         .arg(offset, 2, 16, QChar('0')).arg(QString::fromUtf8(error.what())));
            }
        };
        writeSetting(CaptureRegister::WindowSamples, m_config.windowSamples);
        writeSetting(CaptureRegister::TriggerDelayCycles, m_config.triggerDelayCycles);
        writeSetting(CaptureRegister::DataMode, quint32(m_config.dataMode));
        // Windows 驱动以 posted BAR 写提交；WriteFile 完成不等于 AXI-Lite 接受参数。
        // START 前读回实际配置寄存器，确认 FPGA 接受了模式、长度和延迟。
        const quint32 acceptedSamples = m_transport->readRegister(CaptureRegister::WindowSamples);
        const quint32 acceptedDelay = m_transport->readRegister(CaptureRegister::TriggerDelayCycles);
        const quint32 acceptedMode = m_transport->readRegister(CaptureRegister::DataMode);
        if (acceptedSamples != m_config.windowSamples || acceptedDelay != m_config.triggerDelayCycles
            || acceptedMode != quint32(m_config.dataMode))
            fail(QString("FPGA 配置读回不一致，尚未发送 START。样点数：请求 %1，读回 %2；延迟周期：请求 %3，读回 %4；模式：请求 %5，读回 %6。")
                     .arg(m_config.windowSamples).arg(acceptedSamples)
                     .arg(m_config.triggerDelayCycles).arg(acceptedDelay)
                     .arg(quint32(m_config.dataMode)).arg(acceptedMode));
        configurationWritten = true;
        if (m_stopRequested.load())
            fail("准备已取消，参数已写入，尚未发送 START。");

        // 内存和文件写线程已准备完毕，才开始接收 FPGA 数据。
        const quint16 originalSequence = status.sequence();
        quint16 expectedSequence = quint16(originalSequence + 1);
        startAttempted = true;
        m_transport->command(CaptureCommand::Start);
        emit stageChanged("START 已发送，正在等待窗口配置生效和 FPGA 武装…");

        QElapsedTimer commandTimer;
        QElapsedTimer drainProgress;
        commandTimer.start();
        drainProgress.start();
        quint32 lastProduced = status.produced;
        quint64 lastSaved = 0;
        int idleObservations = 0;

        while (true) {
            checkDisk();
            status = readStatus(*m_transport);
            if (!status.sessionValid || status.sessionId != activeSession)
                fail("采集会话变化或失效，停止读取并禁止推进 ACK。");
            if (status.flags & MailboxFaults)
                fail(QString("FPGA 邮箱故障（flags=0x%1），停止推进 ACK。")
                         .arg(status.flags, 8, 16, QChar('0')));
            if (!status.ready())
                fail("状态邮箱 ready 失效，可能发生 FPGA 复位。");

            if ((status.flags & (HardFaults & ~MailboxFaults)) && captureError.isEmpty()) {
                captureError = QString("FPGA 采集故障（flags=0x%1），已保留完整帧。")
                                   .arg(status.flags, 8, 16, QChar('0'));
            }
            const bool startSeen = status.sequence() == quint16(originalSequence + 1)
                || (stopSent && status.sequence() == expectedSequence);
            if (!(status.flags & ConfigError))
                previousConfigError = false;

            if (!stopSent && (m_stopRequested.load() || !captureError.isEmpty()
                              || !m_result.warning.isEmpty())) {
                m_transport->command(CaptureCommand::Stop);
                stopSent = true;
                expectedSequence = quint16(expectedSequence + 1);
                commandTimer.restart();
                drainProgress.restart();
                emit stageChanged("STOP 已发送，正在读取最终数据并排空写盘队列…");
            }

            const bool commandConfirmed = status.sequence() == expectedSequence;
            if (!commandConfirmed) {
                const bool stale = status.sequence() == originalSequence
                    || (stopSent && status.sequence() == quint16(originalSequence + 1));
                if (!stale)
                    fail("检测到非本会话的启停命令或 FPGA 命令序号复位。");
                if (commandTimer.elapsed() > 5000)
                    fail("FPGA 未通过状态邮箱确认启停命令。");
            }

            if (!configurationReady) {
                const quint32 control = m_transport->readRegister(CaptureRegister::Status);
                if (control & CaptureRegister::HardFaults)
                    fail("等待窗口配置期间出现 FPGA 采集或邮箱硬故障。");
                if (startSeen && !previousConfigError && (status.flags & ConfigError))
                    fail("FPGA 报告配置错误，窗口参数未安全生效。");
                // 命令序号和主机 busy 会早于配置跨域完成，不能作为武装完成证据。
                // 邮箱 bit2 来自 ADC enable/延迟/FIFO 活动，长延迟时仍为 1。
                const bool samplingObserved = (status.flags & (Armed | 2))
                    || (status.flags & 4) || status.produced != initialProduced;
                if (startSeen && !(status.flags & ConfigBusy) && samplingObserved
                    && !matchesLayout(status, m_config.windowSamples, m_config.dataMode))
                    fail("FPGA 实际数据模式或槽跨度与本次配置不一致，未读取新窗口。");
                const bool stoppedBeforeActivation = stopSent && commandConfirmed && status.idle()
                    && !(control & CaptureRegister::Busy);
                if (startSeen && !(status.flags & ConfigBusy)
                    && matchesLayout(status, m_config.windowSamples, m_config.dataMode)
                    && (samplingObserved || stoppedBeforeActivation)) {
                    configurationReady = true;
                    activationObserved = samplingObserved;
                    frameBytes = status.blockBytes;
                    frameSlots = status.blockCount;
                    if (!stopSent)
                        emit stageChanged("窗口配置已生效，等待外部触发并持续读取已完成窗口…");
                } else if (stopSent && commandConfirmed && status.idle()
                           && !(control & CaptureRegister::Busy)
                           && status.produced == quint32(cursor)
                           && status.consumed == quint32(cursor)) {
                    // START 武装完成前被取消，此时没有新数据需要读取。
                    if (++idleObservations >= 2)
                        break;
                    QThread::msleep(1);
                    continue;
                } else {
                    idleObservations = 0;
                    if (commandTimer.elapsed() > 5000) {
                        if (status.flags & ConfigError)
                            fail("FPGA 配置错误持续存在，窗口参数未安全生效。");
                        fail("等待 FPGA 武装及窗口帧长度生效超时，尚未读取新窗口。");
                    }
                    QThread::msleep(1);
                    continue;
                }
            }
            if (!matchesLayout(status, m_config.windowSamples, m_config.dataMode)
                || status.blockCount != frameSlots)
                fail("采集中数据模式、协议或 DDR 槽布局发生变化，停止读取以避免错位。");

            // ADC 新运行状态确认后才解释可由 START 清除的故障，避免旧快照误停。
            if ((status.flags & TriggerOverrun) && captureError.isEmpty())
                captureError = "窗口或延迟尚未完成时收到新的触发，本次同步事件不完整。";
            if ((status.flags & ConfigError) && captureError.isEmpty())
                captureError = "FPGA 无法安全提交窗口配置，已停止本次采集。";
            if ((status.flags & RingFull) && m_result.warning.isEmpty())
                m_result.warning = "FPGA 环形缓冲已满，本次采集提前结束。";
            if (!captureError.isEmpty() || !m_result.warning.isEmpty())
                m_stopRequested.store(true);

            const quint32 blocks = nextBatchBlocks(status, cursor,
                                                   m_config.batchBytes / status.blockBytes);
            if (blocks != 0) {
                idleObservations = 0;
                Buffer *buffer = nullptr;
                {
                    std::lock_guard lock(queue.mutex);
                    if (!queue.free.empty()) {
                        buffer = queue.free.front();
                        queue.free.pop_front();
                    }
                }
                if (!buffer) {
                    if (!stopSent) {
                        m_result.warning = "主机接收缓冲已满，已提前停止采集并继续排空数据。";
                        m_stopRequested.store(true);
                    }
                    const quint64 saved = queue.saved.load();
                    if (saved != lastSaved) {
                        lastSaved = saved;
                        drainProgress.restart();
                    }
                    if (stopSent && drainProgress.elapsed() > 10000)
                        fail("STOP 后写盘长时间没有进展，保留已写入的 .partial 文件。");
                    if (progressTimer.elapsed() >= 100)
                        report();
                    std::unique_lock lock(queue.mutex);
                    queue.changed.wait_for(lock, std::chrono::milliseconds(1));
                    continue;
                }

                buffer->bytes = blocks * status.blockBytes;
                const quint64 address = status.base
                    + (cursor % status.blockCount) * status.blockBytes;
                m_transport->read(address, buffer->data, buffer->bytes);
                cursor += blocks;
                m_result.nextBlock = cursor;
                m_result.dmaBytes += buffer->bytes;
                m_result.receivedBytes += quint64(blocks) * payloadBytes(m_config.windowSamples, m_config.dataMode);
                {
                    std::lock_guard lock(queue.mutex);
                    queue.pending.push_back(buffer);
                }
                queue.changed.notify_all();

                // C2H 成功并转交独占主机缓冲后才推进 ACK，磁盘仍可并行写入。
                const Status confirmed = sessionCommand(*m_transport, 3, activeSession, cursor);
                if (!confirmed.sessionValid || confirmed.sessionId != activeSession || confirmed.consumedTotal != cursor)
                    fail("累计 ACK 未被当前会话正确接受。");
                drainProgress.restart();
            } else {
                if (stopSent && commandConfirmed && status.idle()
                    && status.produced == quint32(cursor)
                    && status.consumed == quint32(cursor)
                    && !(m_transport->readRegister(CaptureRegister::Status) & CaptureRegister::Busy)) {
                    // 两次空闲快照间隔一次轮询，避免把旧快照作为 STOP 完成。
                    if (++idleObservations >= 2)
                        break;
                } else {
                    idleObservations = 0;
                }
                QThread::msleep(1);
            }

            const quint64 saved = queue.saved.load();
            if (status.produced != lastProduced || saved != lastSaved) {
                lastProduced = status.produced;
                lastSaved = saved;
                drainProgress.restart();
            }
            if (stopSent && drainProgress.elapsed() > 10000)
                fail("STOP 后数据或 ACK 长时间没有进展，保留已写入的 .partial 文件。");
            if (progressTimer.elapsed() >= 100)
                report();
        }
        m_result.error = captureError;
    } catch (const std::exception &error) {
        m_result.error = QString::fromUtf8(error.what());
        if (startAttempted && !stopSent) {
            try {
                m_transport->command(CaptureCommand::Stop);
            } catch (const std::exception &stopError) {
                m_result.error += "\nSTOP 也失败：" + QString::fromUtf8(stopError.what());
            }
        }
    }

    {
        std::lock_guard lock(queue.mutex);
        queue.inputFinished = true;
    }
    queue.changed.notify_all();
    if (writer.joinable()) {
        emit stageChanged("正在等待写盘队列和磁盘刷新完成…");
        writer.join();
    }
    {
        std::lock_guard lock(queue.mutex);
        if (!queue.error.isEmpty())
            m_result.error += (m_result.error.isEmpty() ? "" : "\n") + queue.error;
    }
    m_result.savedBytes = queue.saved.load();
    report();

    if (queue.opened) {
        m_result.file = partialPath;
        if (m_result.error.isEmpty()) {
            if (QFile::rename(partialPath, m_config.outputFile))
                m_result.file = m_config.outputFile;
            else
                m_result.error = "数据已写完，但无法将 .partial 重命名为目标文件。";
        }

        // 与原始二进制并存，记录累计块边界，便于核对连续性和回卷。
        QJsonObject metadata{
            {"sessionId", QString("%1%2%3%4").arg(activeSession[3],8,16,QChar('0')).arg(activeSession[2],8,16,QChar('0')).arg(activeSession[1],8,16,QChar('0')).arg(activeSession[0],8,16,QChar('0'))},
            {"protocol", "CAP1"},
            {"protocolVersion", int(protocolVersion(m_config.dataMode))},
            {"dataMode", int(m_config.dataMode)},
            {"dataFormat", m_config.dataMode == DataMode::RawCha ? "raw_cha_int16_le" : "magnitude_u16_phase16_le"},
            {"byteOrder", "little-endian"},
            {"blockBytes", int(frameBytes)},
            {"ddrSlotBytes", int(slotBytes(m_config.windowSamples, m_config.dataMode))},
            {"frameBytes", int(payloadBytes(m_config.windowSamples, m_config.dataMode))},
            {"fileFrameBytes", int(payloadBytes(m_config.windowSamples, m_config.dataMode))},
            {"paddingBytesPerSlot", int(slotBytes(m_config.windowSamples, m_config.dataMode)
                                         - payloadBytes(m_config.windowSamples, m_config.dataMode))},
            {"fileContainsPadding", false},
            {"sampleBytes", m_config.dataMode == DataMode::RawCha ? 2 : 4},
            {"sessionInterfaceVersion", int(SessionInterfaceVersion)},
            {"sourceSampleRateHz", int(SourceSampleRateHz)},
            {"sampleRateHz", int(sampleRateHz(m_config.dataMode))},
            {"decimationFactor", int(decimationFactor(m_config.dataMode))},
            {"outputSamples", int(outputSamples(m_config.windowSamples, m_config.dataMode))},
            {"slotCount", int(frameSlots)},
            {"windowSamples", int(m_config.windowSamples)},
            {"windowSamplesMeaning", "source_samples_at_500MSps"},
            {"windowDurationNs", qint64(m_config.windowSamples) * 2},
            {"triggerDelayCycles", qint64(m_config.triggerDelayCycles)},
            {"triggerDelayNs", qint64(m_config.triggerDelayCycles) * 4},
            {"configurationWritten", configurationWritten},
            {"configurationApplied", activationObserved},
            {"frameLayoutConfirmed", configurationReady},
            {"pendingFramesAtStart", int(initialPendingFrames)},
            {"configurationAppliesFromFrame", QString::number(firstBlock + initialPendingFrames)},
            {"firstLogicalBlock", QString::number(firstBlock)},
            {"nextLogicalBlock", QString::number(cursor)},
            {"receivedBytes", QString::number(m_result.receivedBytes)},
            {"dmaBytes", QString::number(m_result.dmaBytes)},
            {"savedBytes", QString::number(m_result.savedBytes)},
            {"complete", m_result.error.isEmpty()},
            {"warning", m_result.warning},
            {"error", m_result.error}
        };
        QSaveFile info(m_result.file + ".json");
        const QByteArray json = QJsonDocument(metadata).toJson();
        if (!info.open(QIODevice::WriteOnly) || info.write(json) != json.size() || !info.commit()) {
            m_result.warning += "\n采集记录文件写入失败：" + info.errorString();
        }
    }
}
