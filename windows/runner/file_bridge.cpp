#include "file_bridge.h"

#include <flutter/standard_method_codec.h>
#include <ole2.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>

#include <cstring>
#include <string>

#include "utils.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

std::wstring Utf16FromUtf8(const std::string& text) {
  if (text.empty()) {
    return std::wstring();
  }
  const int length = MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                         static_cast<int>(text.size()),
                                         nullptr, 0);
  std::wstring result(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      result.data(), length);
  return result;
}

EncodableList PathsFromDrop(HDROP drop) {
  EncodableList paths;
  const UINT count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
  for (UINT i = 0; i < count; ++i) {
    const UINT length = DragQueryFileW(drop, i, nullptr, 0);
    std::wstring buffer(length + 1, L'\0');
    DragQueryFileW(drop, i, buffer.data(), length + 1);
    buffer.resize(length);
    paths.push_back(EncodableValue(Utf8FromUtf16(buffer.c_str())));
  }
  return paths;
}

UINT PreferredDropEffectFormat() {
  static const UINT format = RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT);
  return format;
}

FORMATETC FileFormat() {
  return FORMATETC{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
}

bool WriteClipboardFiles(HWND owner, const EncodableList& paths, bool cut) {
  std::wstring list;
  for (const auto& value : paths) {
    if (const auto* path = std::get_if<std::string>(&value)) {
      list += Utf16FromUtf8(*path);
      list.push_back(L'\0');
    }
  }
  if (list.empty()) {
    return false;
  }
  list.push_back(L'\0');

  const size_t list_bytes = list.size() * sizeof(wchar_t);
  HGLOBAL files = GlobalAlloc(GHND, sizeof(DROPFILES) + list_bytes);
  HGLOBAL effect = GlobalAlloc(GHND, sizeof(DWORD));
  if (!files || !effect) {
    if (files) GlobalFree(files);
    if (effect) GlobalFree(effect);
    return false;
  }

  auto* header = static_cast<DROPFILES*>(GlobalLock(files));
  header->pFiles = sizeof(DROPFILES);
  header->fWide = TRUE;
  std::memcpy(reinterpret_cast<BYTE*>(header) + sizeof(DROPFILES), list.data(),
              list_bytes);
  GlobalUnlock(files);

  *static_cast<DWORD*>(GlobalLock(effect)) =
      cut ? DROPEFFECT_MOVE : (DROPEFFECT_COPY | DROPEFFECT_LINK);
  GlobalUnlock(effect);

  if (!OpenClipboard(owner)) {
    GlobalFree(files);
    GlobalFree(effect);
    return false;
  }
  EmptyClipboard();
  if (!SetClipboardData(CF_HDROP, files)) {
    GlobalFree(files);
  }
  if (!SetClipboardData(PreferredDropEffectFormat(), effect)) {
    GlobalFree(effect);
  }
  CloseClipboard();
  return true;
}

EncodableValue ReadClipboardFiles(HWND owner) {
  if (!IsClipboardFormatAvailable(CF_HDROP) || !OpenClipboard(owner)) {
    return EncodableValue();
  }
  EncodableList paths;
  bool cut = false;
  if (HANDLE data = GetClipboardData(CF_HDROP)) {
    paths = PathsFromDrop(static_cast<HDROP>(data));
  }
  if (HANDLE effect = GetClipboardData(PreferredDropEffectFormat())) {
    if (auto* value = static_cast<DWORD*>(GlobalLock(effect))) {
      cut = (*value & DROPEFFECT_MOVE) != 0 && (*value & DROPEFFECT_COPY) == 0;
      GlobalUnlock(effect);
    }
  }
  CloseClipboard();
  return EncodableValue(EncodableMap{
      {EncodableValue("paths"), EncodableValue(paths)},
      {EncodableValue("cut"), EncodableValue(cut)},
  });
}

EncodableValue PickFiles(HWND owner, bool multiple, const std::wstring& title) {
  EncodableList paths;
  IFileOpenDialog* dialog = nullptr;
  if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog)))) {
    return EncodableValue(paths);
  }
  DWORD options = 0;
  dialog->GetOptions(&options);
  options |= FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST | FOS_PATHMUSTEXIST;
  if (multiple) {
    options |= FOS_ALLOWMULTISELECT;
  }
  dialog->SetOptions(options);
  if (!title.empty()) {
    dialog->SetTitle(title.c_str());
  }
  if (SUCCEEDED(dialog->Show(owner))) {
    IShellItemArray* items = nullptr;
    if (SUCCEEDED(dialog->GetResults(&items))) {
      DWORD count = 0;
      items->GetCount(&count);
      for (DWORD i = 0; i < count; ++i) {
        IShellItem* item = nullptr;
        if (SUCCEEDED(items->GetItemAt(i, &item))) {
          PWSTR path = nullptr;
          if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path))) {
            paths.push_back(EncodableValue(Utf8FromUtf16(path)));
            CoTaskMemFree(path);
          }
          item->Release();
        }
      }
      items->Release();
    }
  }
  dialog->Release();
  return EncodableValue(paths);
}

void ClearClipboard(HWND owner) {
  if (OpenClipboard(owner)) {
    EmptyClipboard();
    CloseClipboard();
  }
}

}

class FileDropTarget : public IDropTarget {
 public:
  FileDropTarget(flutter::MethodChannel<EncodableValue>* channel, HWND content)
      : channel_(channel), content_(content) {}

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid,
                                           void** object) override {
    if (riid == IID_IUnknown || riid == IID_IDropTarget) {
      *object = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *object = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef() override {
    return InterlockedIncrement(&references_);
  }

  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG remaining = InterlockedDecrement(&references_);
    if (remaining == 0) {
      delete this;
    }
    return remaining;
  }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data,
                                      DWORD,
                                      POINTL point,
                                      DWORD* effect) override {
    FORMATETC format = FileFormat();
    accepts_ = data && data->QueryGetData(&format) == S_OK;
    return DragOver(0, point, effect);
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD,
                                     POINTL point,
                                     DWORD* effect) override {
    *effect = accepts_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    if (accepts_) {
      channel_->InvokeMethod("dragOver",
                             std::make_unique<EncodableValue>(Position(point)));
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    if (accepts_) {
      channel_->InvokeMethod("dragLeave", nullptr);
    }
    accepts_ = false;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data,
                                 DWORD,
                                 POINTL point,
                                 DWORD* effect) override {
    *effect = DROPEFFECT_NONE;
    if (!accepts_ || !data) {
      return S_OK;
    }
    accepts_ = false;
    FORMATETC format = FileFormat();
    STGMEDIUM medium{};
    if (SUCCEEDED(data->GetData(&format, &medium))) {
      EncodableMap arguments = Position(point);
      arguments[EncodableValue("paths")] =
          EncodableValue(PathsFromDrop(static_cast<HDROP>(medium.hGlobal)));
      ReleaseStgMedium(&medium);
      channel_->InvokeMethod("drop",
                             std::make_unique<EncodableValue>(arguments));
      *effect = DROPEFFECT_COPY;
    } else {
      channel_->InvokeMethod("dragLeave", nullptr);
    }
    return S_OK;
  }

 private:
  EncodableMap Position(POINTL point) {
    POINT client{point.x, point.y};
    ScreenToClient(content_, &client);
    return EncodableMap{
        {EncodableValue("x"), EncodableValue(static_cast<double>(client.x))},
        {EncodableValue("y"), EncodableValue(static_cast<double>(client.y))},
    };
  }

  LONG references_ = 1;
  bool accepts_ = false;
  flutter::MethodChannel<EncodableValue>* channel_;
  HWND content_;
};

FileBridge::FileBridge(flutter::BinaryMessenger* messenger,
                       HWND window,
                       HWND content)
    : window_(window) {
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "celestial/files",
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [window](const flutter::MethodCall<EncodableValue>& call,
               std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        const std::string& method = call.method_name();
        if (method == "readClipboard") {
          result->Success(ReadClipboardFiles(window));
        } else if (method == "hasClipboardFiles") {
          result->Success(
              EncodableValue(IsClipboardFormatAvailable(CF_HDROP) != 0));
        } else if (method == "writeClipboard") {
          const auto* arguments = std::get_if<EncodableMap>(call.arguments());
          if (!arguments) {
            result->Error("bad-arguments", "Expected a map");
            return;
          }
          const auto paths = arguments->find(EncodableValue("paths"));
          const auto cut = arguments->find(EncodableValue("cut"));
          const auto* list = paths == arguments->end()
                                 ? nullptr
                                 : std::get_if<EncodableList>(&paths->second);
          const bool is_cut = cut != arguments->end() &&
                              std::get_if<bool>(&cut->second) &&
                              std::get<bool>(cut->second);
          result->Success(EncodableValue(
              list != nullptr && WriteClipboardFiles(window, *list, is_cut)));
        } else if (method == "pickFiles") {
          bool multiple = false;
          std::wstring title;
          if (const auto* arguments =
                  std::get_if<EncodableMap>(call.arguments())) {
            const auto many = arguments->find(EncodableValue("multiple"));
            if (many != arguments->end()) {
              if (const auto* flag = std::get_if<bool>(&many->second)) {
                multiple = *flag;
              }
            }
            const auto caption = arguments->find(EncodableValue("title"));
            if (caption != arguments->end()) {
              if (const auto* text =
                      std::get_if<std::string>(&caption->second)) {
                title = Utf16FromUtf8(*text);
              }
            }
          }
          result->Success(PickFiles(window, multiple, title));
        } else if (method == "clearClipboard") {
          ClearClipboard(window);
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  drop_target_ = new FileDropTarget(channel_.get(), content);
  registered_ = SUCCEEDED(RegisterDragDrop(window_, drop_target_));
}

FileBridge::~FileBridge() {
  if (registered_) {
    RevokeDragDrop(window_);
  }
  if (drop_target_) {
    drop_target_->Release();
  }
}
