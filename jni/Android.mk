LOCAL_PATH := $(call my-dir)
include $(CLEAR_VARS)
LOCAL_MODULE    := sbhide
LOCAL_SRC_FILES := main.cpp
LOCAL_CPPFLAGS  := -std=c++17 -fno-exceptions -fno-rtti -fvisibility=hidden -Wall -Wextra -Wno-unused-parameter
LOCAL_LDLIBS    := -llog
LOCAL_LDFLAGS   := -Wl,--hash-style=both
include $(BUILD_SHARED_LIBRARY)
