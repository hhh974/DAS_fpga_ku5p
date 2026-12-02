#pragma once

#include "capture_pipeline.h"
#include <QWidget>
#include <optional>

class QCloseEvent;
class QLabel;
class QPushButton;
class QSpinBox;
class QDoubleSpinBox;
class QComboBox;
class QCheckBox;

class CaptureWindow : public QWidget
{
public:
    explicit CaptureWindow(QWidget *parent = nullptr);
protected:
    void closeEvent(QCloseEvent *event) override;
private:
    void startCapture();
    void stopCapture();
    void updateTimingLabels();

    QPushButton *m_startButton;
    QPushButton *m_stopButton;
    QSpinBox *m_memoryMiB;
    QComboBox *m_batchMiB;
    QComboBox *m_dataMode;
    QCheckBox *m_initializeSession;
    QSpinBox *m_windowSamples;
    QDoubleSpinBox *m_triggerDelayCycles;
    QLabel *m_windowTime;
    QLabel *m_delayTime;
    QLabel *m_frameLayout;
    QLabel *m_status;
    QLabel *m_progress;
    QLabel *m_file;
    CaptureSession *m_session = nullptr;
    std::optional<quint64> m_previousCursor;
    bool m_closeWhenFinished = false;
};
