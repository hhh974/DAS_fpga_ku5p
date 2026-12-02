#pragma once

#include "xdma_user.h"
#include "capture_protocol.h"

#include <QThread>
#include <QString>
#include <optional>
#include <memory>
#include <atomic>

struct CaptureConfig
{
    QString outputFile;
    quint64 memoryBytes = 4ULL * 1024 * 1024 * 1024;
    quint32 batchBytes = 8U * 1024 * 1024;
    quint32 windowSamples = CaptureProtocol::DefaultWindowSamples;
    quint32 triggerDelayCycles = 0; // 250 MHz 周期，每单位 4 ns。
    CaptureProtocol::DataMode dataMode = CaptureProtocol::DataMode::Polar;
    bool initializeSession = false; // 开始前显式建立新会话，要求旧数据全部ACK。
    std::optional<quint64> previousCursor; // 兼容旧调用；完整位置以FPGA快照为准。
};

struct CaptureResult
{
    QString error;
    QString warning;
    QString file;
    quint64 receivedBytes = 0; // 有效数据字节数，与文件字节数使用同一口径。
    quint64 dmaBytes = 0;      // C2H 实际传输字节数，包含 DDR 槽末尾填充。
    quint64 savedBytes = 0;
    quint64 nextBlock = 0;
    bool cursorValid = false;
};

// DMA/邮箱在本线程中处理，文件写入在 run() 创建的独立线程中处理。
class CaptureSession : public QThread
{
    Q_OBJECT
public:
    CaptureSession(CaptureConfig config, std::unique_ptr<CaptureTransport> transport,
                   QObject *parent = nullptr);
    void requestStop();
    CaptureResult result() const; // 仅在线程结束后读取。

signals:
    void stageChanged(QString text);
    void progressChanged(quint64 receivedBytes, quint64 savedBytes, quint64 queuedBytes);

protected:
    void run() override;

private:
    CaptureConfig m_config;
    std::unique_ptr<CaptureTransport> m_transport;
    CaptureResult m_result;
    std::atomic_bool m_stopRequested{false};
};
