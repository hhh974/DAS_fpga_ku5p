QT += core gui widgets concurrent
TEMPLATE = app
TARGET = capture_control
CONFIG += c++17
DEFINES += WIN32_LEAN_AND_MEAN NOMINMAX
LIBS += -lsetupapi

SOURCES += \
    main.cpp \
    capture_window.cpp \
    xdma_user.cpp \
    capture_protocol.cpp \
    capture_pipeline.cpp

HEADERS += \
    capture_window.h \
    xdma_user.h \
    capture_protocol.h \
    capture_pipeline.h
