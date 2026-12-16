#ifndef RUNNER_FILE_BRIDGE_H_
#define RUNNER_FILE_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

class FileDropTarget;

class FileBridge {
 public:
  FileBridge(flutter::BinaryMessenger* messenger, HWND window, HWND content);
  ~FileBridge();

  FileBridge(const FileBridge&) = delete;
  FileBridge& operator=(const FileBridge&) = delete;

 private:
  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  FileDropTarget* drop_target_ = nullptr;
  bool registered_ = false;
};

#endif
