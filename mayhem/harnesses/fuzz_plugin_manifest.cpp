// Fuzzes third-party plugin manifests (plugin.toml from plugin git repos) —
// src/scripting/plugin_manifest.cpp via parsePluginManifest(), with lint problem collection on.
#include "scratch_file.h"
#include "scripting/plugin_manifest.h"

#include <string>
#include <vector>

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  const auto path = writeScratchInput(data, size, "plugin.toml");
  std::string error;
  std::vector<std::string> problems;
  (void)scripting::parsePluginManifest(path, &error, &problems);
  return 0;
}
