#include "capture_window.h"

#include <QApplication>

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);
    QCoreApplication::setApplicationName("KU5P Capture Control");

    CaptureWindow window;
    window.show();
    return app.exec();
}
