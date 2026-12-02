// Fuzzes the sway IPC GET_TREE payload parser (src/compositors/sway/sway_workspace_backend.cpp):
// nlohmann JSON from the compositor socket -> workspace/window model. A fresh runtime + backend per
// input (no socket is ever connected), as tests/sway_workspace_backend_test.cpp does.
#include "compositors/sway/sway_runtime.h"
#include "compositors/sway/sway_workspace_backend.h"

#include <cstddef>
#include <cstdint>
#include <string_view>

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  const std::string_view payload(reinterpret_cast<const char*>(data), size);
  compositors::sway::SwayRuntime runtime;
  SwayWorkspaceBackend backend({}, runtime);
  backend.parseTree(payload);
  (void)backend.all();
  (void)backend.focusedExtToplevelIdentifier();
  (void)backend.appIdsByWorkspace(nullptr);
  return 0;
}
