#include "capture_window.h"

#include <QCloseEvent>
#include <QCheckBox>
#include <QComboBox>
#include <QDateTime>
#include <QDir>
#include <QDoubleSpinBox>
#include <QFileDialog>
#include <QFormLayout>
#include <QHBoxLayout>
#include <QLabel>
#include <QPushButton>
#include <QSpinBox>
#include <QStandardPaths>
#include <QVBoxLayout>

CaptureWindow::CaptureWindow(QWidget *parent)
    : QWidget(parent),
      m_startButton(new QPushButton("开始采集", this)),
      m_stopButton(new QPushButton("结束采集", this)),
      m_memoryMiB(new QSpinBox(this)),
      m_batchMiB(new QComboBox(this)),
      m_dataMode(new QComboBox(this)),
      m_initializeSession(new QCheckBox("开始前初始化新会话并清零计数", this)),
      m_windowSamples(new QSpinBox(this)),
      m_triggerDelayCycles(new QDoubleSpinBox(this)),
      m_windowTime(new QLabel(this)),
      m_delayTime(new QLabel(this)),
      m_frameLayout(new QLabel(this)),
      m_status(new QLabel("就绪。开始采集时选择数据保存位置。", this)),
      m_progress(new QLabel("已接收 0 MiB    已写入 0 MiB    等待写盘 0 MiB", this)),
      m_file(new QLabel(this))
{
    setWindowTitle("KU5P 采集与保存 · 幅相 / 原始 CHA");
    resize(860, 550);
    setMinimumSize(800, 530);
    setStyleSheet(
        "QWidget { font-family: 'Microsoft YaHei UI'; font-size: 14px; }"
        "QPushButton { min-height: 44px; padding: 0 20px; }"
        "QLabel { color: #343a40; }");
    m_startButton->setObjectName("startCaptureButton");
    m_stopButton->setObjectName("stopCaptureButton");
    m_stopButton->setEnabled(false);
    m_status->setObjectName("commandStatus");
    m_progress->setObjectName("captureProgress");
    for (QLabel *label : {m_status, m_progress, m_file}) {
        label->setWordWrap(true);
        label->setTextInteractionFlags(Qt::TextSelectableByMouse);
    }
    m_memoryMiB->setRange(64, 16384);
    m_memoryMiB->setSingleStep(256);
    m_memoryMiB->setValue(4096);
    m_memoryMiB->setSuffix(" MiB");
    m_batchMiB->addItem("8 MiB", 8);
    m_batchMiB->addItem("4 MiB", 4);
    m_batchMiB->setObjectName("dmaBatch");
    m_dataMode->setObjectName("dataMode");
    m_dataMode->addItem("幅度 / 相位（默认）", 0);
    m_dataMode->addItem("原始 CHA（int16）", 1);
    m_dataMode->setToolTip("开始前写入 DATA_MODE；结束并读完旧数据后才能切换。");
    m_frameLayout->setObjectName("frameLayout");
    m_frameLayout->setWordWrap(true);

    m_windowSamples->setObjectName("windowSamples");
    m_windowSamples->setRange(CaptureProtocol::MinWindowSamples,
                              CaptureProtocol::MaxWindowSamples);
    m_windowSamples->setSingleStep(8);
    m_windowSamples->setValue(CaptureProtocol::DefaultWindowSamples);
    m_windowSamples->setSuffix(" 点");
    m_windowSamples->setToolTip("抽取前窗口长度：8～251200 点，必须为 8 的倍数，每点 2 ns。幅相四取一后输出点数减少，窗口时长不变。");
    // QSpinBox 的有符号范围不足以表示完整的 uint32，double 可精确容纳这些整数。
    m_triggerDelayCycles->setObjectName("triggerDelayCycles");
    m_triggerDelayCycles->setDecimals(0);
    m_triggerDelayCycles->setRange(0, 4294967295.0);
    m_triggerDelayCycles->setSingleStep(1);
    m_triggerDelayCycles->setValue(0);
    m_triggerDelayCycles->setSuffix(" 周期");
    m_triggerDelayCycles->setToolTip("每周期 4 ns，范围 0～4294967295。设置的是触发后的附加延迟。");
    m_windowTime->setObjectName("windowDuration");
    m_delayTime->setObjectName("triggerDelayTime");
    auto *windowSetting = new QHBoxLayout;
    windowSetting->addWidget(m_windowSamples, 1);
    windowSetting->addWidget(m_windowTime);
    auto *delaySetting = new QHBoxLayout;
    delaySetting->addWidget(m_triggerDelayCycles, 1);
    delaySetting->addWidget(m_delayTime);
    connect(m_windowSamples, &QSpinBox::valueChanged, this, &CaptureWindow::updateTimingLabels);
    connect(m_triggerDelayCycles, &QDoubleSpinBox::valueChanged,
            this, &CaptureWindow::updateTimingLabels);
    connect(m_dataMode, &QComboBox::currentIndexChanged, this, &CaptureWindow::updateTimingLabels);
    updateTimingLabels();

    auto *settings = new QFormLayout;
    settings->addRow("数据模式", m_dataMode);
    settings->addRow("采集会话", m_initializeSession);
    m_initializeSession->setToolTip("仅停止且旧帧已全部 ACK 时允许。未勾选则保留当前会话并恢复完整位置。");
    settings->addRow("窗口样点数（抽取前）", windowSetting);
    settings->addRow("触发延迟（4 ns / 周期）", delaySetting);
    settings->addRow("主机接收缓冲", m_memoryMiB);
    settings->addRow("单次 DMA 上限", m_batchMiB);
    auto *buttons = new QHBoxLayout;
    buttons->setSpacing(16);
    buttons->addWidget(m_startButton);
    buttons->addWidget(m_stopButton);
    auto *layout = new QVBoxLayout(this);
    layout->setContentsMargins(24, 24, 24, 24);
    layout->setSpacing(16);
    layout->addLayout(settings);
    layout->addWidget(m_frameLayout);
    auto *configurationHint = new QLabel("开始前自动下发参数；START 后等待外部同步触发。", this);
    configurationHint->setWordWrap(true);
    layout->addWidget(configurationHint);
    layout->addLayout(buttons);
    layout->addWidget(m_progress);
    layout->addWidget(m_status, 1);
    layout->addWidget(m_file);

    connect(m_startButton, &QPushButton::clicked, this, &CaptureWindow::startCapture);
    connect(m_stopButton, &QPushButton::clicked, this, &CaptureWindow::stopCapture);
}

void CaptureWindow::updateTimingLabels()
{
    const quint32 samples = quint32(m_windowSamples->value());
    m_windowTime->setText(QString("%1 µs%2")
        .arg(samples / 500.0, 0, 'f', 3)
        .arg(CaptureProtocol::validWindowSamples(samples) ? "" : "（须为 8 的倍数）"));
    const quint64 delayNs = quint64(m_triggerDelayCycles->value()) * 4;
    m_delayTime->setText(QString("%1 ns").arg(delayNs));
    const auto mode = CaptureProtocol::DataMode(m_dataMode->currentData().toUInt());
    const quint32 payload = CaptureProtocol::payloadBytes(samples, mode);
    const quint32 stride = CaptureProtocol::slotBytes(samples, mode);
    m_frameLayout->setText(QString("输出 %1 点，%2 MS/s；每帧文件数据：%3 字节；DDR 槽跨度：%4 字节。写盘去除 %5 字节填充。%6")
        .arg(CaptureProtocol::outputSamples(samples, mode))
        .arg(CaptureProtocol::sampleRateHz(mode) / 1000000)
        .arg(payload).arg(stride).arg(stride - payload)
        .arg(mode == CaptureProtocol::DataMode::RawCha
                 ? QString("保存小端 int16 原始样点。")
                 : QString("每点依次保存 16 位幅度、16 位相位，相邻输出点间隔 8 ns。")));
}

void CaptureWindow::startCapture()
{
    if (!CaptureProtocol::validWindowSamples(quint32(m_windowSamples->value()))) {
        m_status->setStyleSheet("color: #b42318;");
        m_status->setText("窗口样点数须在 8～251200 范围内，且为 8 的倍数。");
        m_windowSamples->setFocus();
        return;
    }
    const QString defaultFile = QDir(QStandardPaths::writableLocation(
        QStandardPaths::DocumentsLocation)).filePath(
        (m_dataMode->currentData().toUInt() == 1 ? "capture_raw_cha_" : "capture_polar_")
            + QDateTime::currentDateTime().toString("yyyyMMdd_HHmmss") + ".bin");
    const QString file = QFileDialog::getSaveFileName(
        this, "保存采集数据", defaultFile, "原始采集数据 (*.bin)");
    if (file.isEmpty())
        return;

    CaptureConfig config;
    config.outputFile = file;
    config.memoryBytes = quint64(m_memoryMiB->value()) * 1024 * 1024;
    config.batchBytes = m_batchMiB->currentData().toUInt() * 1024 * 1024;
    config.previousCursor = m_previousCursor;
    config.initializeSession = m_initializeSession->isChecked();
    config.windowSamples = quint32(m_windowSamples->value());
    config.triggerDelayCycles = quint32(m_triggerDelayCycles->value());
    config.dataMode = CaptureProtocol::DataMode(m_dataMode->currentData().toUInt());
    m_session = new CaptureSession(config, makeXdmaTransport(), this);
    m_startButton->setEnabled(false);
    m_stopButton->setEnabled(true);
    m_memoryMiB->setEnabled(false);
    m_batchMiB->setEnabled(false);
    m_dataMode->setEnabled(false);
    m_initializeSession->setEnabled(false);
    m_windowSamples->setEnabled(false);
    m_triggerDelayCycles->setEnabled(false);
    m_status->setStyleSheet({});
    m_file->setText(file);
    m_progress->setText("已接收 0 MiB    已写入 0 MiB    等待写盘 0 MiB");

    connect(m_session, &CaptureSession::stageChanged, m_status, &QLabel::setText);
    connect(m_session, &CaptureSession::progressChanged, this,
            [this](quint64 received, quint64 saved, quint64 queued) {
        constexpr double MiB = 1024.0 * 1024.0;
        m_progress->setText(QString("已接收 %1 MiB    已写入 %2 MiB    等待写盘 %3 MiB")
                               .arg(received / MiB, 0, 'f', 1)
                               .arg(saved / MiB, 0, 'f', 1)
                               .arg(queued / MiB, 0, 'f', 1));
    });
    connect(m_session, &QThread::finished, this, [this] {
        const CaptureResult result = m_session->result();
        if (result.cursorValid)
            m_previousCursor = result.nextBlock;
        m_status->setStyleSheet(result.error.isEmpty() ? "color: #166534;" : "color: #b42318;");
        QString text = result.error.isEmpty() ? "采集结束，数据和写盘队列均已排空。"
                                              : "采集未正常完成。\n" + result.error;
        if (!result.warning.isEmpty())
            text += "\n" + result.warning;
        m_status->setText(text);
        if (!result.file.isEmpty())
            m_file->setText(result.file);
        m_startButton->setEnabled(true);
        m_stopButton->setEnabled(false);
        m_memoryMiB->setEnabled(true);
        m_batchMiB->setEnabled(true);
        m_dataMode->setEnabled(true);
        m_initializeSession->setEnabled(true);
        m_windowSamples->setEnabled(true);
        m_triggerDelayCycles->setEnabled(true);
        m_session->deleteLater();
        m_session = nullptr;
        if (m_closeWhenFinished && result.error.isEmpty())
            close();
        m_closeWhenFinished = false;
    });
    m_session->start();
}

void CaptureWindow::stopCapture()
{
    if (m_session) {
        m_session->requestStop();
        m_stopButton->setEnabled(false);
        m_status->setText("已请求结束，正在等待 FPGA 收尾、最终数据读取和写盘完成…");
    }
}

void CaptureWindow::closeEvent(QCloseEvent *event)
{
    if (m_session) {
        m_closeWhenFinished = true;
        stopCapture();
        event->ignore();
        return;
    }
    QWidget::closeEvent(event);
}
