#include "xdma_user.h"

#include <QScopeGuard>
#include <QString>
#include <QStringList>
#include <QtEndian>
#include <stdexcept>
#include <vector>

#include <Windows.h>
#include <SetupAPI.h>

namespace
{
// 与 Xilinx XDMA 驱动公布的 GUID_DEVINTERFACE_XDMA 一致。
const GUID XdmaInterfaceGuid = {
    0x74c7e4a9, 0x6d5d, 0x4a70, {0xbc, 0x0d, 0x20, 0x69, 0x1d, 0xff, 0x9e, 0x9d}
};
constexpr DWORD IoTimeoutMilliseconds = 5000;

[[noreturn]] void fail(const QString &message)
{
    throw std::runtime_error(message.toUtf8().constData());
}

[[noreturn]] void failWindows(const QString &operation, DWORD code)
{
    wchar_t *buffer = nullptr;
    FormatMessageW(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM
                       | FORMAT_MESSAGE_IGNORE_INSERTS,
                   nullptr, code, 0, reinterpret_cast<wchar_t *>(&buffer), 0, nullptr);
    const QString detail = buffer ? QString::fromWCharArray(buffer).trimmed() : QString();
    LocalFree(buffer);
    fail(QString("%1失败，Windows 错误 %2。%3").arg(operation).arg(code).arg(detail));
}

QString findDevice()
{
    const HDEVINFO devices = SetupDiGetClassDevsW(
        &XdmaInterfaceGuid, nullptr, nullptr, DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
    if (devices == INVALID_HANDLE_VALUE)
        failWindows("枚举设备", GetLastError());
    const auto cleanup = qScopeGuard([devices] {
        SetupDiDestroyDeviceInfoList(devices);
    });

    QStringList paths;
    for (DWORD index = 0; ; ++index) {
        SP_DEVICE_INTERFACE_DATA deviceInterface = {};
        deviceInterface.cbSize = sizeof(deviceInterface);
        if (!SetupDiEnumDeviceInterfaces(devices, nullptr, &XdmaInterfaceGuid,
                                         index, &deviceInterface)) {
            const DWORD code = GetLastError();
            if (code != ERROR_NO_MORE_ITEMS)
                failWindows("枚举设备接口", code);
            break;
        }

        DWORD requiredBytes = 0;
        if (SetupDiGetDeviceInterfaceDetailW(devices, &deviceInterface, nullptr, 0,
                                             &requiredBytes, nullptr)
            || GetLastError() != ERROR_INSUFFICIENT_BUFFER
            || requiredBytes < sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W))
            fail("无法获取 XDMA 设备接口的路径长度。");

        std::vector<BYTE> buffer(requiredBytes);
        auto *detail = reinterpret_cast<SP_DEVICE_INTERFACE_DETAIL_DATA_W *>(buffer.data());
        detail->cbSize = sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W);
        if (!SetupDiGetDeviceInterfaceDetailW(devices, &deviceInterface, detail,
                                              requiredBytes, nullptr, nullptr))
            failWindows("读取设备路径", GetLastError());

        const QString path = QString::fromWCharArray(detail->DevicePath);
        // 当前 Gen3 x8 工程使用 9038，也接受先前 Gen3 x4 工程的 9034。
        if (path.contains("ven_10ee&dev_9038", Qt::CaseInsensitive)
            || path.contains("ven_10ee&dev_9034", Qt::CaseInsensitive))
            paths.append(path);
    }

    if (paths.isEmpty())
        fail("未找到 KU5P XDMA 设备（10EE:9038 / 9034），请检查 PCIe 连接和 XDMA 驱动。");
    if (paths.size() > 1)
        fail("检测到多块匹配的 XDMA 设备，无法确定采集目标。");
    return paths.first();
}

class XdmaTransport final : public CaptureTransport
{
public:
    ~XdmaTransport() override
    {
        close();
    }

    void open() override
    {
        close();
        const QString device = findDevice();
        try {
            m_user = openNode(device + "\\user");
            m_c2h = openNode(device + "\\c2h_0");
            m_h2c = openNode(device + "\\h2c_0");
            m_event = CreateEventW(nullptr, TRUE, FALSE, nullptr);
            if (!m_event)
                failWindows("创建 DMA 完成事件", GetLastError());
        } catch (...) {
            close();
            throw;
        }
    }

    quint32 readRegister(quint32 offset) override
    {
        quint32 value = 0;
        transfer(m_user, offset, &value, sizeof(value), false);
        return qFromLittleEndian(value);
    }

    void writeRegister(quint32 offset, quint32 value) override
    {
        quint32 word = qToLittleEndian(value);
        // user 节点使用 BAR 内的偏移，FPGA 侧 AXI 基址由 XDMA 映射。
        transfer(m_user, offset, &word, sizeof(word), true);
    }

    void read(quint64 address, void *buffer, quint32 length) override
    {
        transfer(m_c2h, address, buffer, length, false);
    }

    void write(quint64 address, const void *buffer, quint32 length) override
    {
        transfer(m_h2c, address, const_cast<void *>(buffer), length, true);
    }

private:
    static HANDLE openNode(const QString &path)
    {
        const std::wstring nativePath = path.toStdWString();
        const HANDLE node = CreateFileW(nativePath.c_str(), GENERIC_READ | GENERIC_WRITE,
                                         0, nullptr, OPEN_EXISTING,
                                         FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OVERLAPPED, nullptr);
        if (node == INVALID_HANDLE_VALUE)
            failWindows("打开 " + path.section('\\', -1), GetLastError());
        return node;
    }

    void close()
    {
        // transfer 返回前已等待完成或取消完成，所以这里没有在途请求。
        for (HANDLE node : {m_user, m_c2h, m_h2c}) {
            if (node != INVALID_HANDLE_VALUE)
                CloseHandle(node);
        }
        m_user = m_c2h = m_h2c = INVALID_HANDLE_VALUE;
        if (m_event)
            CloseHandle(m_event);
        m_event = nullptr;
    }

    void transfer(HANDLE node, quint64 address, void *buffer, quint32 length, bool writing)
    {
        if (node == INVALID_HANDLE_VALUE || !m_event)
            fail("XDMA 设备尚未打开。");
        if (!buffer || length == 0 || address > Q_UINT64_C(0x7fffffffffffffff)
            || length - 1 > Q_UINT64_C(0x7fffffffffffffff) - address)
            fail("XDMA 传输地址或缓冲区参数无效。");

        if (!ResetEvent(m_event))
            failWindows("重置 DMA 完成事件", GetLastError());
        OVERLAPPED request = {};
        request.Offset = static_cast<DWORD>(address);
        request.OffsetHigh = static_cast<DWORD>(address >> 32);
        request.hEvent = m_event;
        const BOOL completed = writing
            ? WriteFile(node, buffer, length, nullptr, &request)
            : ReadFile(node, buffer, length, nullptr, &request);
        if (!completed) {
            const DWORD code = GetLastError();
            if (code != ERROR_IO_PENDING)
                failWindows(writing ? "XDMA 写入" : "XDMA 读取", code);

            const DWORD waitResult = WaitForSingleObject(m_event, IoTimeoutMilliseconds);
            if (waitResult != WAIT_OBJECT_0) {
                const DWORD waitError = waitResult == WAIT_FAILED ? GetLastError() : ERROR_TIMEOUT;
                CancelIoEx(node, &request);
                DWORD ignored = 0;
                // 取消请求并不意味着 DMA 已离开缓冲区。必须等驱动完成取消，
                // 才能销毁 OVERLAPPED 或允许调用者回收这块内存。
                GetOverlappedResult(node, &request, &ignored, TRUE);
                failWindows("XDMA 传输等待", waitError);
            }
        }

        DWORD transferred = 0;
        if (!GetOverlappedResult(node, &request, &transferred, FALSE))
            failWindows(writing ? "完成 XDMA 写入" : "完成 XDMA 读取", GetLastError());
        if (transferred != length)
            fail(QString("XDMA 传输不完整，预期 %1 字节，实际 %2 字节。")
                     .arg(length).arg(transferred));
    }

    HANDLE m_user = INVALID_HANDLE_VALUE;
    HANDLE m_c2h = INVALID_HANDLE_VALUE;
    HANDLE m_h2c = INVALID_HANDLE_VALUE;
    HANDLE m_event = nullptr;
};
} // namespace

std::unique_ptr<CaptureTransport> makeXdmaTransport()
{
    return std::make_unique<XdmaTransport>();
}
