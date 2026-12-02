#include "capture_pipeline.h"
#include "capture_protocol.h"
#include "capture_window.h"

#include <QApplication>
#include <QFontDatabase>
#include <QComboBox>
#include <QSpinBox>
#include <QDoubleSpinBox>
#include <QLabel>
#include <QPushButton>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QtEndian>
#include <algorithm>
#include <array>
#include <cstring>
#include <functional>
#include <iostream>
#include <stdexcept>
#include <vector>

using namespace CaptureProtocol;

// UI 测试不能实例化真实 XDMA 后端。
std::unique_ptr<CaptureTransport> makeXdmaTransport()
{
    throw std::runtime_error("UI tests must not open hardware");
}

namespace
{
void require(bool condition, const char *description)
{
    if (!condition)
        throw std::runtime_error(description);
}

struct FakeState
{
    quint64 first = 0;
    quint64 produced = 0;
    quint64 received = 0;
    quint64 consumed = 0;
    quint32 publishOnStart = 12;
    quint32 publishOnStop = 3;
    quint32 initialPending = 0;
    quint32 frameBytes = 5024;
    quint32 windowSamples = 5000;
    quint32 triggerDelayCycles = 0;
    quint32 requestedSamples = 5000;
    quint32 requestedDelay = 0;
    quint32 dataMode = 0;
    DataMode requestedMode = DataMode::Polar;
    quint32 initialFrameBytes = 5024;
    quint32 initialProtocolVersion = 6;
    bool modeChangeOnRun = false;
    bool modeFlagMismatch = false;
    bool wrongAppliedMode = false;
    quint32 maxBatchBytes = 8 * MiB;
    quint32 protocolVersion = 6;
    quint32 sessionVersion = 2;
    quint32 forcedSampleRate = 0;
    quint32 failedRegister = 0xffffffff;
    quint32 ignoredRegister = 0xffffffff;
    quint32 initialSoftFlags = 0;
    int startupLegacyPolls = 0;
    bool lastStartupLegacy = false;
    bool prematureActivation = false;
    bool configurationReadFailure = false;
    int configurationPolls = 0;
    int delayPolls = 0;
    bool stopDuringDelay = false;
    int stopBusyPolls = 0;
    int stopBusyReads = 0;
    bool overrunOnStart = false;
    bool geometryChangeOnRun = false;
    quint16 sequence = 0;
    quint16 initialSequence = 0;
    quint64 stopAfterBlocks = 1;
    quint32 dataCalls = 0;
    int startCalls = 0;
    int stopCalls = 0;
    int statusCalls = 0;
    int staleStopPolls = 0;
    bool running = false;
    bool stopped = false;
    bool shortRead = false;
    bool ackFailure = false;
    bool readyFailure = false;
    bool sequenceFailure = false;
    bool preparationChange = false;
    bool ringFullOnStart = false;
    bool initialGeometryFailure = false;
    bool initialize = false;
    bool sessionChange = false;
    CaptureSession *session = nullptr;
    std::vector<quint32> readBlocks;
    std::vector<quint64> acknowledgements;
    std::vector<std::pair<quint32, quint32>> registerWrites;

    quint32 slotCount() const { return RingDataBytes / frameBytes; }
};

class FakeTransport final : public CaptureTransport
{
public:
    explicit FakeTransport(std::shared_ptr<FakeState> state) : s(std::move(state)) {}
    void open() override {}

    quint32 readRegister(quint32 offset) override
    {
        if(offset==0x20) return s->protocolVersion>=4 ? 0x31534553 : 0;
        if(offset==0x1c) return 0;
        if(offset==0x24) return requestSequence;
        if(offset>=0x80 && offset<0xd0 && offset%4==0) return reply[(offset-0x80)/4];
        if (offset == 0x08 || offset == 0x0c || offset == 0x14) {
            if (s->configurationReadFailure)
                throw std::runtime_error("simulated configuration read failure");
            if (offset == 0x14)
                return s->dataMode;
            return offset == 0x08 ? s->windowSamples : s->triggerDelayCycles;
        }
        require(offset == 0x10, "unexpected AXI-Lite read address");
        if (s->lastStartupLegacy)
            return 3 | ((s->initialSoftFlags & ConfigError) ? 16 : 0);
        if (s->stopped && s->stopBusyPolls > 0) {
            --s->stopBusyPolls;
            ++s->stopBusyReads;
            return 3;
        }
        return 2 | (s->running ? 1 | (s->delayPolls > 0 ? 0 : 4) : 0);
    }

    void writeRegister(quint32 offset, quint32 value) override
    {
        if(offset>=0x40 && offset<=0x54) {arguments[(offset-0x40)/4]=value;return;}
        if(offset==0x18) {
            ++requestSequence;
            if(s->sessionChange && s->dataCalls>0) token={99,0,0,0};
            const std::array<quint32,4> id={arguments[0],arguments[1],arguments[2],arguments[3]};
            const quint64 ack=(quint64(arguments[5])<<32)|arguments[4];
            quint32 result=0;
            if(value==3) {
                if(id!=token) result=3;
                else if(ack<s->consumed || ack>s->produced) result=4;
                else {
                    alignas(4096) auto legacyAck=encodeAck(ack);
                    write(AckAddress,legacyAck.data(),32);
                }
            } else if(value==2) {
                if(s->running || s->produced!=s->consumed) result=1;
                else {token=id;s->produced=s->consumed=s->received=s->first=0;}
            }
            alignas(4096) std::array<quint32,8> snapshot{};
            read(StatusAddress,snapshot.data(),32);
            for(auto &word:snapshot) word=qFromLittleEndian(word);
            reply={0x31534553,s->sessionVersion,requestSequence,result,quint32(s->produced),quint32(s->produced>>32),
                quint32(s->consumed),quint32(s->consumed>>32),token[0],token[1],token[2],token[3],
                s->windowSamples,s->triggerDelayCycles,snapshot[3],snapshot[4],snapshot[7],
                snapshot[1]==5?1U:0U,1,s->forcedSampleRate ? s->forcedSampleRate : (snapshot[1]==5 ? 500000000U : 125000000U)};
            return;
        }
        s->registerWrites.emplace_back(offset, value);
        if (offset == s->failedRegister)
            throw std::runtime_error("simulated AXI-Lite write failure");
        if (offset == s->ignoredRegister)
            return; // posted BAR 写成功返回，但 FPGA 拒绝更新。
        if (offset == 0x08) {
            require(!s->running, "window changed during acquisition");
            s->windowSamples = value;
            return;
        }
        if (offset == 0x0c) {
            require(!s->running, "delay changed during acquisition");
            s->triggerDelayCycles = value;
            return;
        }
        if (offset == 0x14) {
            require(!s->running && value <= 1, "invalid mode write");
            s->dataMode = value;
            return;
        }
        require(value == 1, "START/STOP register value was not 1");
        require(offset == 0x00 || offset == 0x04, "unexpected AXI-Lite write address");
        if (offset == 0x00) {
            ++s->startCalls;
            require(QFile::exists(output + ".partial"), "START preceded disk-file preparation");
            require(s->registerWrites.size() == 4, "START preceded all configuration writes");
            require(s->registerWrites[0] == std::make_pair(0x08U, s->requestedSamples),
                    "window register offset/value mismatch");
            require(s->registerWrites[1] == std::make_pair(0x0cU, s->requestedDelay),
                    "delay register offset/value mismatch");
            require(s->registerWrites[2] == std::make_pair(0x14U, quint32(s->requestedMode)),
                    "mode register offset/value mismatch");
            const bool raw = s->wrongAppliedMode ? !bool(s->dataMode) : bool(s->dataMode);
            // 独立于被测协议辅助函数计算 FPGA 发布的布局。
            s->frameBytes = raw ? ((s->windowSamples * 2 + 31) / 32) * 32 : ((s->windowSamples + 31) / 32) * 32;
            s->protocolVersion = raw ? 5 : 6;
            s->running = true;
            s->produced = s->first + s->publishOnStart;
        } else {
            ++s->stopCalls;
            s->running = false;
            s->stopped = true;
            s->staleStopPolls = 2;
        }
        ++s->sequence;
    }

    void read(quint64 address, void *buffer, quint32 length) override
    {
        require(reinterpret_cast<uintptr_t>(buffer) % 4096 == 0,
                "DMA buffer was not page aligned");
        if (address == StatusAddress) {
            require(length == 32, "status read length was not 32 bytes");
            ++s->statusCalls;
            quint16 sequence = s->sequence;
            quint32 flags = 1 | (s->running ? 6 | Armed : 0);
            s->lastStartupLegacy = false;
            if (s->running && s->delayPolls > 0) {
                --s->delayPolls;
                flags = 5; // 等待延迟时 busy=1，armed=0，尚未采样。
                s->produced = s->first;
                if (s->stopDuringDelay)
                    s->session->requestStop();
            } else if (s->running) {
                s->produced = s->first + s->publishOnStart;
            }
            if (s->stopped) {
                if (s->staleStopPolls-- > 0) {
                    sequence = quint16(s->sequence - 1);
                } else {
                    s->produced = s->first + s->publishOnStart + s->publishOnStop;
                }
            }
            if (s->readyFailure && s->startCalls)
                flags &= ~1U;
            if (s->sequenceFailure && s->startCalls)
                sequence = quint16(s->sequence + 4);
            if (s->preparationChange && !s->startCalls && s->statusCalls > 1)
                ++sequence;
            if (s->ringFullOnStart && s->startCalls)
                flags |= RingFull;
            if (s->overrunOnStart && s->startCalls)
                flags |= TriggerOverrun;
            quint32 frameBytes = s->frameBytes;
            quint32 version = s->protocolVersion;
            if (s->startCalls && s->configurationPolls > 0) {
                --s->configurationPolls;
                flags = (flags & ~(Armed | 2)) | ConfigBusy;
                frameBytes = s->initialFrameBytes;
                version = s->initialProtocolVersion; // 配置发布前仍保持旧模式及几何。
            }
            if (s->geometryChangeOnRun && s->dataCalls)
                frameBytes = 40000;
            if (!s->startCalls)
                flags |= s->initialSoftFlags;
            if (s->startCalls && !s->stopped && s->startupLegacyPolls > 0) {
                --s->startupLegacyPolls;
                s->lastStartupLegacy = true;
                s->produced = s->first + s->initialPending;
                flags = 1 | s->initialSoftFlags; // 新命令序号先到，配置/ADC 尚未启动。
                frameBytes = s->initialFrameBytes;
                version = s->initialProtocolVersion;
            }
            if (s->modeChangeOnRun && s->dataCalls)
                version = version == 4 ? 5 : 4;
            if (version == 5)
                flags |= RawAdc;
            if (s->modeFlagMismatch)
                flags ^= RawAdc;
            const quint32 count = RingDataBytes / frameBytes + (s->initialGeometryFailure ? 1 : 0);
            std::array<quint32, 8> words{
                0x31504143, version, MiB, frameBytes, count,
                quint32(s->produced), quint32(s->consumed),
                flags | (quint32(sequence) << 16)};
            for (quint32 &word : words)
                word = qToLittleEndian(word);
            std::memcpy(buffer, words.data(), 32);
            return;
        }

        require(s->configurationPolls == 0, "data read preceded configuration publication");
        require(length != 0 && length % s->frameBytes == 0 && length <= s->maxBatchBytes,
                "data transfer length exceeded batching limits");
        const quint32 blocks = length / s->frameBytes;
        require(address == MiB + (s->received % s->slotCount()) * s->frameBytes,
                "ring address did not use the extended logical cursor");
        require(s->received % s->slotCount() + blocks <= s->slotCount(), "data read crossed ring boundary");
        require(s->received + blocks <= s->produced, "read included unpublished data");
        ++s->dataCalls;
        if (s->shortRead) {
            std::memset(buffer, 0xee, length / 2);
            throw std::runtime_error("simulated short C2H read");
        }

        for (quint32 block = 0; block < blocks; ++block) {
            auto *frame = static_cast<char *>(buffer) + size_t(block) * s->frameBytes;
            if (s->protocolVersion == 5) {
                std::memset(frame, 0, s->frameBytes);
                for (quint32 sample = 0; sample < s->windowSamples; ++sample) {
                    const qint16 value = qint16(int(((s->received + block) * 97 + sample) % 16384) - 8192);
                    qToLittleEndian<qint16>(value, frame + sample * 2);
                }
            } else {
                std::memset(frame, 0xcc, s->frameBytes);
                std::memset(frame, int((s->received + block) % 251), s->windowSamples);
            }
        }
        s->received += blocks;
        s->readBlocks.push_back(blocks);
        if (s->session && s->received - s->first >= s->stopAfterBlocks)
            s->session->requestStop();
    }

    void write(quint64 address, const void *buffer, quint32 length) override
    {
        require(address == AckAddress && length == 32, "ACK address/length mismatch");
        require(reinterpret_cast<uintptr_t>(buffer) % 4096 == 0, "ACK was not page aligned");
        std::array<quint32, 8> words{};
        std::memcpy(words.data(), buffer, 32);
        for (quint32 &word : words)
            word = qFromLittleEndian(word);
        require(words[0] == 0x314b4341 && words[1] == 1, "ACK magic/version mismatch");
        require(words[2] == quint32(s->received), "ACK advanced before completed C2H");
        for (size_t index = 3; index < words.size(); ++index)
            require(words[index] == 0, "ACK reserved words were not zero");
        if (s->ackFailure)
            throw std::runtime_error("simulated H2C failure");
        s->consumed = s->received;
        s->acknowledgements.push_back(s->consumed);
    }

    QString output;
private:
    std::shared_ptr<FakeState> s;
    quint32 requestSequence=0;
    std::array<quint32,6> arguments{};
    std::array<quint32,20> reply{};
    std::array<quint32,4> token{1,0,0,0};
};

struct Run
{
    CaptureResult result;
    std::shared_ptr<FakeState> state;
};

Run runSession(const QString &path, std::shared_ptr<FakeState> state,
               std::optional<quint64> previous = {}, quint32 batchBytes = 8 * MiB,
               quint32 windowSamples = 5000, quint32 delayCycles = 0,
               DataMode mode = DataMode::Polar)
{
    state->requestedSamples = windowSamples;
    state->requestedDelay = delayCycles;
    state->requestedMode = mode;
    state->initialFrameBytes = state->frameBytes;
    state->initialProtocolVersion = state->protocolVersion;
    state->maxBatchBytes = batchBytes;
    state->produced = state->first + state->initialPending;
    state->received = state->first;
    state->consumed = state->first;
    state->initialSequence = state->sequence;
    auto transport = std::make_unique<FakeTransport>(state);
    transport->output = path;
    CaptureConfig config;
    config.outputFile = path;
    config.memoryBytes = 16 * MiB;
    config.batchBytes = batchBytes;
    config.previousCursor = previous;
    config.initializeSession=state->initialize;
    config.windowSamples = windowSamples;
    config.triggerDelayCycles = delayCycles;
    config.dataMode = mode;
    CaptureSession session(config, std::move(transport));
    QObject::connect(&session, &CaptureSession::stageChanged, &session,
        [state](const QString &stage) {
            if (stage.startsWith("窗口配置已生效") && state->lastStartupLegacy)
                state->prematureActivation = true;
        }, Qt::DirectConnection);
    state->session = &session;
    session.start();
    if (!session.wait(20000)) {
        session.requestStop();
        require(session.wait(20000), "capture test did not terminate after STOP");
        throw std::runtime_error("capture test exceeded deadline");
    }
    state->session = nullptr;
    return {session.result(), state};
}

void checkSavedData(const Run &run, quint64 expectedBlocks)
{
    const CaptureResult &result = run.result;
    require(result.error.isEmpty(), result.error.toUtf8().constData());
    const bool raw = run.state->requestedMode == DataMode::RawCha;
    const quint32 payload = run.state->requestedSamples * (raw ? 2 : 1);
    require(result.receivedBytes == expectedBlocks * payload, "received payload byte count mismatch");
    require(result.dmaBytes == expectedBlocks * run.state->frameBytes, "DMA byte count mismatch");
    require(result.savedBytes == result.receivedBytes, "writer was not fully drained");
    require(result.nextBlock == run.state->first + expectedBlocks, "final cursor mismatch");
    require(result.cursorValid, "final cursor was not valid");
    require(run.state->stopCalls == 1, "STOP was duplicated or missing");
    require(run.state->consumed == result.nextBlock, "final ACK was not confirmed");
    require(!result.file.endsWith(".partial"), "successful file was not finalized");
    QFile file(result.file);
    require(file.open(QIODevice::ReadOnly), "cannot read saved data");
    require(quint64(file.size()) == expectedBlocks * payload, "file size mismatch");
    for (quint64 block = 0; block < expectedBlocks; ++block) {
        const QByteArray data = file.read(payload);
        if (raw) {
            for (quint32 sample = 0; sample < run.state->requestedSamples; ++sample) {
                const qint16 expected = qint16(int(((run.state->first + block) * 97 + sample) % 16384) - 8192);
                require(qFromLittleEndian<qint16>(data.constData() + sample * 2) == expected,
                        "raw signed sample order or padding removal is wrong");
            }
        } else {
            const QByteArray expected(payload, char((run.state->first + block) % 251));
            require(data == expected, "saved bytes were reordered or a queued buffer was reused");
        }
    }
    require(QFile::exists(result.file + ".json"), "capture metadata missing");
    QFile info(result.file + ".json");
    require(info.open(QIODevice::ReadOnly), "cannot read capture metadata");
    const QJsonObject metadata = QJsonDocument::fromJson(info.readAll()).object();
    require(metadata["protocolVersion"].toInt() == (raw ? 5 : 6), "metadata protocol version mismatch");
    require(metadata["dataMode"].toInt() == (raw ? 1 : 0), "metadata mode mismatch");
    require(metadata["frameBytes"].toInt() == int(payload), "metadata file frame size mismatch");
    require(metadata["fileFrameBytes"].toInt() == int(payload), "explicit file stride missing");
    require(metadata["ddrSlotBytes"].toInt() == int(run.state->frameBytes), "metadata DDR stride mismatch");
    require(metadata["paddingBytesPerSlot"].toInt() == int(run.state->frameBytes - payload),
            "metadata padding mismatch");
    require(!metadata["fileContainsPadding"].toBool(true), "file padding declaration mismatch");
    require(metadata["dmaBytes"].toString().toULongLong() == result.dmaBytes, "metadata DMA size mismatch");
    require(metadata["windowSamples"].toInt() == int(run.state->requestedSamples), "metadata window mismatch");
    require(metadata["outputSamples"].toInt() == int(run.state->requestedSamples / (raw ? 1 : 4)), "output sample count mismatch");
    require(metadata["sampleRateHz"].toInt() == (raw ? 500000000 : 125000000), "output sample rate mismatch");
    require(metadata["decimationFactor"].toInt() == (raw ? 1 : 4), "decimation metadata mismatch");
    require(metadata["sourceSampleRateHz"].toInt() == 500000000, "source sample rate changed");
    require(metadata["sessionInterfaceVersion"].toInt() == 2, "snapshot interface metadata mismatch");
    require(metadata["windowDurationNs"].toInteger() == qint64(run.state->requestedSamples) * 2, "window duration changed");
    require(metadata["triggerDelayCycles"].toInteger() == run.state->requestedDelay,
            "metadata truncated unsigned delay");
    require(metadata["triggerDelayNs"].toInteger() == qint64(run.state->requestedDelay) * 4,
            "metadata delay units mismatch");
    require(metadata["configurationApplied"].toBool(), "successful configuration not recorded");
}

void protocolCases()
{
    Status status{MiB, 20000, 107321, 107331, 107319, 1};
    status.producedTotal=107331;
    require(nextBatchBlocks(status, 107319, 8) == 2, "ring-end request was not split");
    require(nextBatchBlocks(status, 107321, 8) == 8, "batching was not used");
    require(nextBatchBlocks(status, 107329, 8) == 2, "partial batch waited for more frames");

    const quint64 cursor = (1ULL << 32) - 2;
    status.produced = 4;
    status.producedTotal=(1ULL<<32)+4;
    require(nextBatchBlocks(status, cursor, 8) == 6, "modular produced delta failed");
    const auto ack = encodeAck((1ULL << 32) + 9);
    require(qFromLittleEndian(ack[2]) == 9, "ACK cursor did not wrap to uint32");
    bool rejected = false;
    try {
        status.produced = 3;
        status.producedTotal=3;
        nextBatchBlocks(status, 10, 8);
    } catch (const std::runtime_error &) {
        rejected = true;
    }
    require(rejected, "backwards produced count was accepted");
}
} // namespace

int main(int argc, char **argv)
{
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QApplication app(argc, argv);
    // Windows 的 offscreen 插件不会枚举系统字体；仅为无窗口的布局快照加载本机字体。
    QFontDatabase::addApplicationFont("C:/Windows/Fonts/msyh.ttc");
    QFontDatabase::addApplicationFont("C:/Windows/Fonts/segoeui.ttf");
    QTemporaryDir directory;
    require(directory.isValid(), "cannot create test directory");
    int passed = 0;
    int failed = 0;
    const auto test = [&](const char *name, const std::function<void()> &body) {
        try {
            body();
            ++passed;
            std::cout << "PASS " << name << std::endl;
        } catch (const std::exception &error) {
            std::cerr << "FAIL " << name << ": " << error.what() << std::endl;
            ++failed;
        }
    };
    const auto file = [&](const char *name) { return directory.filePath(name); };

    try {
        test("protocol boundaries and modular ACK", protocolCases);
        test("UI mode, window length, delay and DMA choices", [&] {
            CaptureWindow window;
            window.show();
            app.processEvents();
            auto *mode = window.findChild<QComboBox *>("dataMode");
            auto *samples = window.findChild<QSpinBox *>("windowSamples");
            auto *delay = window.findChild<QDoubleSpinBox *>("triggerDelayCycles");
            auto *layout = window.findChild<QLabel *>("frameLayout");
            auto *batch = window.findChild<QComboBox *>("dmaBatch");
            require(mode && samples && delay && layout && batch, "UI setting missing");
            require(mode->currentData().toUInt() == 0 && samples->value() == 5000, "UI defaults changed");
            require(layout->text().contains("5024") && layout->text().contains("1250"), "polar layout missing");
            mode->setCurrentIndex(1);
            require(layout->text().contains("10000") && layout->text().contains("10016"),
                    "raw payload and DDR stride are not distinct in UI");
            app.processEvents();
            require(window.grab().save("raw_mode_ui.png"), "UI preview save failed");
            samples->setValue(8);
            require(layout->text().contains("16") && layout->text().contains("32"), "minimum raw layout wrong");
            delay->setValue(4294967295.0);
            require(window.findChild<QLabel *>("triggerDelayTime")->text().contains("17179869180"),
                    "UI delay truncated uint32");
            batch->setCurrentIndex(1);
            require(batch->currentData().toInt() == 4, "4 MiB switch failed");
            batch->setCurrentIndex(0);
            require(batch->currentData().toInt() == 8, "8 MiB switch failed");
            samples->setValue(5001);
            window.findChild<QPushButton *>("startCaptureButton")->click();
            require(window.findChild<QLabel *>("commandStatus")->text().contains("8 的倍数"),
                    "invalid window reached file selection or hardware");
            samples->setValue(5000);
            delay->setValue(0);
            app.processEvents();
            mode->setCurrentIndex(0);
            require(layout->text().contains("5024") && layout->text().contains("1250"), "switch back to polar failed");
        });
        test("protocol version, raw flag and stride are validated together", [&] {
            for (const auto &words : std::vector<std::array<quint32, 8>>{
                     {0x31504143, 3, MiB, 0, 1, 0, 0, 1 | RawAdc},
                     {0x31504143, 3, MiB, 502432, 4272, 0, 0, 1 | RawAdc},
                     {0x31504143, 3, MiB, 10000, 214643, 0, 0, 1 | RawAdc},
                     {0x31504143, 2, MiB, 20000, 107321, 0, 0, 1 | RawAdc},
                     {0x31504143, 3, MiB, 10016, 214300, 0, 0, 1},
                     {0x31504143, 4, MiB, 10016, 214300, 0, 0, 1 | RawAdc}}) {
                auto encoded = words;
                for (auto &word : encoded) word = qToLittleEndian(word);
                bool rejected = false;
                try { decodeStatus(encoded); } catch (const std::runtime_error &) { rejected = true; }
                require(rejected, "invalid mailbox accepted");
            }
        });
        test("decimated polar payload, all tails and batch compaction", [&] {
            for (quint32 samples : {8U, 16U, 24U, 32U, 40U, 48U, 56U, 5000U, 251200U}) {
                auto state = std::make_shared<FakeState>();
                checkSavedData(runSession(directory.filePath(QString("polar-tail-%1.bin").arg(samples)),
                    state, {}, 4 * MiB, samples, 13), 15);
            }
            for (quint32 batch : {4U * MiB, 8U * MiB}) {
                auto state = std::make_shared<FakeState>();
                state->publishOnStart = 1800;
                state->stopAfterBlocks = 1800;
                const Run run = runSession(directory.filePath(QString("polar-batch-%1.bin").arg(batch)),
                    state, {}, batch);
                checkSavedData(run, 1803);
                require(state->frameBytes == 5024 && state->readBlocks.front() == batch / 5024,
                        "polar DMA batching used payload instead of padded stride");
            }
        });
        test("legacy snapshot and inconsistent output rate are rejected before START", [&] {
            for (int fault : {0, 1}) {
                auto state = std::make_shared<FakeState>();
                if (fault == 0) state->sessionVersion = 1;
                else state->forcedSampleRate = 500000000;
                const Run run = runSession(directory.filePath(QString("rate-reject-%1.bin").arg(fault)), state);
                require(!run.result.error.isEmpty() && state->startCalls == 0 && state->dataCalls == 0,
                        "incompatible sample-rate protocol reached acquisition");
            }
        });
        test("raw default strips per-frame padding for both DMA batch sizes", [&] {
            for (quint32 batch : {4U * MiB, 8U * MiB}) {
                auto state = std::make_shared<FakeState>();
                state->publishOnStart = 1200;
                state->stopAfterBlocks = 1200;
                state->configurationPolls = 3;
                state->startupLegacyPolls = 3;
                const Run run = runSession(directory.filePath(QString("raw-batch-%1.bin").arg(batch)),
                                          state, {}, batch, 5000, 13, DataMode::RawCha);
                checkSavedData(run, 1203);
                require(state->frameBytes == 10016 && state->readBlocks.front() == batch / 10016,
                        "raw batch did not use padded stride");
                require(!state->prematureActivation, "raw mode activated on an old mailbox");
            }
        });
        test("raw minimum aligned and maximum windows preserve signed samples", [&] {
            for (quint32 samples : {8U, 16U, 24U, 251200U}) {
                const Run run = runSession(directory.filePath(QString("raw-window-%1.bin").arg(samples)),
                    std::make_shared<FakeState>(), {}, 4 * MiB, samples, 0xffffffffU, DataMode::RawCha);
                checkSavedData(run, 15);
            }
        });
        test("raw ring end and cumulative counter wrap use padded addresses", [&] {
            for (quint64 first : {quint64(214299), (1ULL << 32) - 2}) {
                auto state = std::make_shared<FakeState>();
                state->first = first;
                state->sequence = 65534;
                const Run run = runSession(directory.filePath(QString("raw-wrap-%1.bin").arg(first)),
                    state, first, 8 * MiB, 5000, 0, DataMode::RawCha);
                checkSavedData(run, 15);
                if (first == 214299) require(state->readBlocks.front() == 1, "raw ring end not split");
            }
        });
        test("raw to polar transition accepts the previous mailbox then waits for new layout", [&] {
            auto state = std::make_shared<FakeState>();
            state->protocolVersion = 5;
            state->dataMode = 1;
            state->frameBytes = 10016;
            state->first = 42;
            state->sequence = 2;
            state->startupLegacyPolls = 3;
            state->configurationPolls = 3;
            checkSavedData(runSession(file("raw-to-polar.bin"), state, state->first), 15);
        });
        test("unread raw windows forbid same-stride length and mode changes", [&] {
            for (DataMode mode : {DataMode::RawCha, DataMode::Polar}) {
                auto state = std::make_shared<FakeState>();
                state->protocolVersion = 5;
                state->dataMode = 1;
                state->windowSamples = 8;
                state->frameBytes = 32;
                state->initialPending = 2;
                const Run run = runSession(directory.filePath(QString("unread-raw-%1.bin").arg(quint32(mode))),
                    state, 0, 8 * MiB, mode == DataMode::RawCha ? 16 : 8, 0, mode);
                require(!run.result.error.isEmpty() && state->registerWrites.empty()
                        && state->dataCalls == 0, "ambiguous old raw frames were reinterpreted");
            }
        });
        test("same raw configuration can recover unread frames in this process", [&] {
            auto state = std::make_shared<FakeState>();
            state->protocolVersion = 5;
            state->dataMode = 1;
            state->frameBytes = 10016;
            state->first = 4;
            state->initialPending = 2;
            state->sequence = 2;
            checkSavedData(runSession(file("raw-pending.bin"), state, 4, 4 * MiB,
                                      5000, 10, DataMode::RawCha), 15);
        });
        test("ignored DATA_MODE write prevents START", [&] {
            auto state = std::make_shared<FakeState>();
            state->ignoredRegister = 0x14;
            const Run run = runSession(file("ignored-mode.bin"), state, {}, 8 * MiB, 5000, 0, DataMode::RawCha);
            require(!run.result.error.isEmpty() && state->startCalls == 0 && state->dataCalls == 0,
                    "ignored mode write reached START");
        });
        test("confirmed START with wrong applied mode never reads data", [&] {
            auto state = std::make_shared<FakeState>();
            state->wrongAppliedMode = true;
            const Run run = runSession(file("wrong-mode.bin"), state, {}, 8 * MiB, 8, 0, DataMode::RawCha);
            require(!run.result.error.isEmpty() && state->dataCalls == 0
                    && state->stopCalls == 1, "wrong applied mode was read");
        });
        test("mid-run mode change stops before further C2H", [&] {
            auto state = std::make_shared<FakeState>();
            state->modeChangeOnRun = true;
            const Run run = runSession(file("mode-changed.bin"), state, {}, 8 * MiB, 5000, 0, DataMode::RawCha);
            require(!run.result.error.isEmpty() && state->dataCalls == 1 && state->stopCalls == 1,
                    "data read after mode changed");
            require(run.result.savedBytes == 120000, "completed raw payload was not preserved");
        });
        test("raw STOP during trigger delay publishes no invented samples", [&] {
            auto state = std::make_shared<FakeState>();
            state->delayPolls = 100;
            state->stopDuringDelay = true;
            state->publishOnStart = state->publishOnStop = 0;
            const Run run = runSession(file("raw-delay-cancel.bin"), state, {}, 4 * MiB,
                                      5000, 0xffffffffU, DataMode::RawCha);
            require(run.result.error.isEmpty() && state->dataCalls == 0 && run.result.savedBytes == 0,
                    "raw delay cancellation invented data");
        });
        test("raw short read is never saved or acknowledged", [&] {
            auto state = std::make_shared<FakeState>();
            state->shortRead = true;
            const Run run = runSession(file("raw-short.bin"), state, {}, 8 * MiB, 5000, 0, DataMode::RawCha);
            require(!run.result.error.isEmpty() && run.result.savedBytes == 0
                    && state->acknowledgements.empty(), "partial raw DMA was saved or ACKed");
        });
        test("raw ACK failure retains compacted data in partial file", [&] {
            auto state = std::make_shared<FakeState>();
            state->ackFailure = true;
            const Run run = runSession(file("raw-ack-failure.bin"), state, {}, 8 * MiB, 5000, 0, DataMode::RawCha);
            require(!run.result.error.isEmpty() && run.result.file.endsWith(".partial")
                    && run.result.savedBytes == 120000 && run.result.dmaBytes == 120192
                    && state->acknowledgements.empty(), "raw data lost after ACK failure");
        });
        test("posted configuration writes require matching register values", [&] {
            for (quint32 offset : {0x08U, 0x0cU}) {
                auto state = std::make_shared<FakeState>();
                state->ignoredRegister = offset;
                const Run run = runSession(directory.filePath(QString("ignored-%1.bin").arg(offset)),
                                          state, {}, 8 * MiB, 10000, 7);
                require(!run.result.error.isEmpty(), "ignored configuration write was accepted");
                require(state->startCalls == 0, "START sent despite rejected configuration");
                require(state->dataCalls == 0, "data read with unconfirmed settings");
            }
        });
        test("configuration read failure prevents START", [&] {
            auto state = std::make_shared<FakeState>();
            state->configurationReadFailure = true;
            const Run run = runSession(file("readback-failed.bin"), state);
            require(!run.result.error.isEmpty(), "configuration read failure accepted");
            require(state->startCalls == 0, "START sent after configuration read failure");
        });
        test("new command sequence alone does not imply activation", [&] {
            auto state = std::make_shared<FakeState>();
            state->startupLegacyPolls = 3;
            checkSavedData(runSession(file("early-sequence.bin"), state), 15);
            require(!state->prematureActivation, "host reported activation before ADC started");
        });
        test("previous segment soft faults can outlive the new command sequence", [&] {
            for (quint32 fault : {RingFull, TriggerOverrun, ConfigError}) {
                auto state = std::make_shared<FakeState>();
                state->initialSoftFlags = fault;
                state->startupLegacyPolls = 3;
                const Run run = runSession(directory.filePath(QString("old-flag-%1.bin").arg(fault)), state);
                checkSavedData(run, 15);
                require(run.result.warning.isEmpty(), "old ring-full snapshot stopped the new session");
            }
        });
        test("fresh process restores full counter epoch without previous cursor", [&] {
            for (quint64 first : {quint64(123), (1ULL << 32) + 123}) {
                auto state = std::make_shared<FakeState>();
                state->first = first;
                state->sequence = 2;
                const Run run = runSession(directory.filePath(QString("unknown-epoch-%1.bin").arg(first)), state);
                checkSavedData(run,15);
                require(state->dataCalls>0,"fresh process did not resume full cursor");
            }
        });
        test("explicit INIT zeros complete old counters before START", [&] {
            auto state=std::make_shared<FakeState>();state->first=(1ULL<<32)+8419;state->initialize=true;
            checkSavedData(runSession(file("init-empty.bin"),state),15);
        });
        test("explicit INIT refuses unread data", [&] {
            auto state=std::make_shared<FakeState>();state->first=50;state->initialPending=2;state->initialize=true;
            const Run run=runSession(file("init-unread.bin"),state);
            require(!run.result.error.isEmpty() && state->startCalls==0 && state->consumed==50,"INIT discarded unread frames");
        });
        test("foreign session prevents ACK even with matching low counters", [&] {
            auto state=std::make_shared<FakeState>();state->sessionChange=true;
            const Run run=runSession(file("session-changed.bin"),state);
            require(!run.result.error.isEmpty() && state->acknowledgements.empty(),"foreign session ACK accepted");
        });
        test("default settings are written before START", [&] {
            const Run run = runSession(file("defaults.bin"), std::make_shared<FakeState>());
            checkSavedData(run, 15);
            require(run.state->registerWrites[0] == std::make_pair(0x08U, 5000U),
                    "default window is not 5000 samples");
            require(run.state->registerWrites[1] == std::make_pair(0x0cU, 0U),
                    "default trigger delay is not zero");
        });
        test("full uint32 delay and new stride survive metadata and DMA", [&] {
            auto state = std::make_shared<FakeState>();
            state->configurationPolls = 3;
            checkSavedData(runSession(file("configured.bin"), state, {}, 8 * MiB,
                                      10000, 0xffffffffU), 15);
        });
        test("minimum window saves complete 32-byte frames", [&] {
            checkSavedData(runSession(file("minimum.bin"), std::make_shared<FakeState>(),
                                      {}, 4 * MiB, 8, 1), 15);
        });
        test("trigger delay does not require armed to remain high", [&] {
            auto state = std::make_shared<FakeState>();
            state->delayPolls = 6;
            checkSavedData(runSession(file("delay-wait.bin"), state, {}, 8 * MiB,
                                      5000, 2000000000U), 15);
        });
        test("STOP during trigger delay completes without inventing a frame", [&] {
            auto state = std::make_shared<FakeState>();
            state->delayPolls = 100;
            state->stopDuringDelay = true;
            state->publishOnStart = 0;
            state->publishOnStop = 0;
            const Run run = runSession(file("delay-cancel.bin"), state, {}, 8 * MiB,
                                       5000, 0xffffffffU);
            require(run.result.error.isEmpty(), "STOP during delay failed");
            require(state->stopCalls == 1, "delay cancellation did not send exactly one STOP");
            require(state->dataCalls == 0 && run.result.savedBytes == 0,
                    "delay cancellation invented a completed window");
        });
        test("maximum window splits batches on whole frame boundaries", [&] {
            auto state = std::make_shared<FakeState>();
            state->publishOnStart = 40;
            const Run run = runSession(file("maximum.bin"), state, {}, 4 * MiB, 251200, 10);
            checkSavedData(run, 43);
            require(state->readBlocks.front() == 16, "4 MiB request did not contain sixteen decimated maximum frames");
        });
        test("invalid window values prevent device writes", [&] {
            for (quint32 samples : {0U, 7U, 5001U, 251208U}) {
                auto state = std::make_shared<FakeState>();
                const Run run = runSession(directory.filePath(QString("invalid-%1.bin").arg(samples)),
                                          state, {}, 8 * MiB, samples);
                require(!run.result.error.isEmpty(), "invalid window was accepted");
                require(state->registerWrites.empty(), "invalid window touched hardware registers");
            }
        });
        test("any configuration write failure prevents START", [&] {
            for (quint32 offset : {0x08U, 0x0cU, 0x14U}) {
                auto state = std::make_shared<FakeState>();
                state->failedRegister = offset;
                const Run run = runSession(directory.filePath(QString("write-failed-%1.bin").arg(offset)), state);
                require(!run.result.error.isEmpty(), "failed configuration was accepted");
                require(state->startCalls == 0 && state->stopCalls == 0,
                        "failed configuration sent START or unnecessary STOP");
                require(state->dataCalls == 0 && state->acknowledgements.empty(),
                        "failed configuration transferred or acknowledged data");
            }
        });
        test("old firmware is rejected before writing new registers", [&] {
            auto state = std::make_shared<FakeState>();
            state->protocolVersion = 1;
            const Run run = runSession(file("legacy.bin"), state);
            require(!run.result.error.isEmpty(), "legacy mailbox was accepted as window protocol");
            require(state->registerWrites.empty(), "new registers written on legacy firmware");
        });
        test("pending old frames prevent a geometry change", [&] {
            auto state = std::make_shared<FakeState>();
            state->initialPending = 2;
            const Run run = runSession(file("pending-geometry.bin"), state, {}, 8 * MiB, 10000);
            require(!run.result.error.isEmpty(), "window changed with unread old frames");
            require(state->registerWrites.empty(), "unsafe geometry change reached AXI-Lite");
            require(state->acknowledgements.empty(), "unread old frames were discarded");
        });
        test("STOP waits for AXI-Lite busy to clear", [&] {
            auto state = std::make_shared<FakeState>();
            state->stopBusyPolls = 3;
            checkSavedData(runSession(file("stop-busy.bin"), state), 15);
            require(state->stopBusyReads == 3, "session completed while FPGA control remained busy");
        });
        test("trigger overrun stops and marks incomplete synchronization", [&] {
            auto state = std::make_shared<FakeState>();
            state->overrunOnStart = true;
            const Run run = runSession(file("overrun.bin"), state);
            require(!run.result.error.isEmpty(), "overrun was reported as successful capture");
            require(run.result.file.endsWith(".partial"), "overrun lost incomplete marker");
            require(run.result.savedBytes == 15 * 5000, "overrun dropped completed frames");
            require(state->stopCalls == 1, "overrun did not send exactly one STOP");
        });
        test("geometry change during capture stops without misaddressed reads", [&] {
            auto state = std::make_shared<FakeState>();
            state->geometryChangeOnRun = true;
            const Run run = runSession(file("geometry-changed.bin"), state);
            require(!run.result.error.isEmpty(), "mid-run geometry change accepted");
            require(state->dataCalls == 1, "data read after geometry changed");
        });
        test("ring split, late STOP publication and disk buffer ownership", [&] {
            auto state = std::make_shared<FakeState>();
            state->first = 427234;
            state->publishOnStart = 4096;
            state->publishOnStop = 3;
            const Run run = runSession(file("ring.bin"), state, state->first);
            checkSavedData(run, 4099);
            require(state->readBlocks.front() == 2, "first request did not end at ring boundary");
            require(std::find(state->readBlocks.begin(), state->readBlocks.end(), 1669)
                        != state->readBlocks.end(), "no 8 MiB batch was issued");
        });
        test("counter and command sequence wrap", [&] {
            auto state = std::make_shared<FakeState>();
            state->first = (1ULL << 32) - 2;
            state->sequence = 65535;
            state->publishOnStart = 6;
            state->publishOnStop = 1;
            checkSavedData(runSession(file("wrap.bin"), state, state->first), 7);
        });
        test("normal session preserves extended cursor", [&] {
            auto state = std::make_shared<FakeState>();
            state->first = (1ULL << 32) + 100;
            state->publishOnStart = 5;
            state->publishOnStop = 0;
            checkSavedData(runSession(file("resume.bin"), state, state->first, 4 * MiB), 5);
        });
        test("lagged ACK resumes from FPGA confirmed cursor", [&] {
            auto state = std::make_shared<FakeState>();
            state->first = (1ULL << 32) + 100;
            state->sequence = 9;
            state->initialPending = 8;
            state->publishOnStart = 13;
            state->publishOnStop = 0;
            checkSavedData(runSession(file("lagged-ack.bin"), state,
                                      state->first + 8), 13);
        });
        test("short C2H never ACKs partial memory", [&] {
            auto state = std::make_shared<FakeState>();
            state->shortRead = true;
            const Run run = runSession(file("short.bin"), state);
            require(!run.result.error.isEmpty(), "short read was reported successful");
            require(state->acknowledgements.empty(), "short read was acknowledged");
            require(run.result.receivedBytes == 0, "short read advanced host cursor");
            require(run.result.savedBytes == 0, "short buffer was written to disk");
            require(state->stopCalls == 1, "failed DMA did not issue STOP");
            require(run.result.file.endsWith(".partial"), "failed capture lost partial marker");
        });
        test("H2C failure retains received data and stops", [&] {
            auto state = std::make_shared<FakeState>();
            state->ackFailure = true;
            const Run run = runSession(file("ack-failure.bin"), state);
            require(!run.result.error.isEmpty(), "failed ACK was reported successful");
            require(run.result.receivedBytes == 12 * 5000, "completed C2H was not retained");
            require(run.result.savedBytes == run.result.receivedBytes, "disk queue lost completed C2H");
            require(run.result.file.endsWith(".partial"), "failed ACK capture was finalized");
            require(state->stopCalls == 1, "failed ACK did not issue STOP");
        });
        test("ready loss stops without ACK", [&] {
            auto state = std::make_shared<FakeState>();
            state->readyFailure = true;
            const Run run = runSession(file("ready.bin"), state);
            require(!run.result.error.isEmpty(), "ready loss was accepted");
            require(state->acknowledgements.empty(), "ready loss caused ACK");
            require(state->stopCalls == 1, "ready loss did not STOP");
        });
        test("ring full drains complete blocks and reports early stop", [&] {
            auto state = std::make_shared<FakeState>();
            state->ringFullOnStart = true;
            state->publishOnStart = 9;
            state->publishOnStop = 0;
            state->stopAfterBlocks = 100;
            const Run run = runSession(file("ring-full.bin"), state);
            checkSavedData(run, 9);
            require(!run.result.warning.isEmpty(), "ring-full early stop was not reported");
        });
        test("foreign command sequence stops capture", [&] {
            auto state = std::make_shared<FakeState>();
            state->sequenceFailure = true;
            const Run run = runSession(file("sequence.bin"), state);
            require(!run.result.error.isEmpty(), "foreign command sequence was accepted");
            require(state->acknowledgements.empty(), "foreign command caused ACK");
        });
        test("invalid geometry prevents START", [&] {
            auto state = std::make_shared<FakeState>();
            state->initialGeometryFailure = true;
            const Run run = runSession(file("geometry.bin"), state);
            require(!run.result.error.isEmpty(), "invalid geometry accepted");
            require(state->startCalls == 0, "START sent before geometry validation");
        });
        test("state change during allocation prevents START", [&] {
            auto state = std::make_shared<FakeState>();
            state->preparationChange = true;
            const Run run = runSession(file("preparation.bin"), state);
            require(!run.result.error.isEmpty(), "changed initial state accepted");
            require(state->startCalls == 0, "START sent after initial state changed");
            require(state->acknowledgements.empty(), "initial-state change caused ACK");
        });
        test("disk open failure prevents START", [&] {
            auto state = std::make_shared<FakeState>();
            const Run run = runSession(file("missing-parent/capture.bin"), state);
            require(!run.result.error.isEmpty(), "disk open failure accepted");
            require(state->startCalls == 0, "START sent before disk readiness");
        });
        test("existing output is preserved", [&] {
            const QString output = file("existing.bin");
            QFile existing(output);
            require(existing.open(QIODevice::WriteOnly), "cannot create existing output");
            existing.write("keep");
            existing.close();
            const Run run = runSession(output, std::make_shared<FakeState>());
            require(!run.result.error.isEmpty(), "existing output was overwritten");
            require(run.state->startCalls == 0, "START issued for existing output");
            require(existing.open(QIODevice::ReadOnly), "cannot reread existing output");
            require(existing.readAll() == "keep", "existing output content changed");
        });
        test("existing partial and metadata are preserved", [&] {
            const QString output = file("existing-partial.bin");
            QFile partial(output + ".partial");
            QFile metadata(output + ".partial.json");
            require(partial.open(QIODevice::WriteOnly), "cannot create existing partial");
            partial.write("keep partial");
            partial.close();
            require(metadata.open(QIODevice::WriteOnly), "cannot create existing metadata");
            metadata.write("keep metadata");
            metadata.close();
            const Run run = runSession(output, std::make_shared<FakeState>());
            require(!run.result.error.isEmpty(), "existing partial was accepted");
            require(run.state->startCalls == 0, "START issued for existing partial");
            require(run.result.file.isEmpty(), "existing partial was claimed by this session");
            require(partial.open(QIODevice::ReadOnly), "cannot reread existing partial");
            require(metadata.open(QIODevice::ReadOnly), "cannot reread existing metadata");
            require(partial.readAll() == "keep partial", "existing partial changed");
            require(metadata.readAll() == "keep metadata", "existing metadata changed");
        });
    } catch (...) {
        return 1;
    }
    std::cout << passed << " regression cases passed, " << failed
              << " failed; no XDMA device accessed." << std::endl;
    return failed ? 1 : 0;
}
