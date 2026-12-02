// Fuzzes the freedesktop key-file parser (.desktop entries, icon theme index.theme, KDE color
// schemes) — src/system/freedesktop_key_file.cpp — plus value unescaping.
#include "system/freedesktop_key_file.h"

#include <cstddef>
#include <cstdint>
#include <string_view>

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  const std::string_view in(reinterpret_cast<const char*>(data), size);
  auto result = freedesktop::parseKeyFileContents(in);
  if (!result) {
    return 0;
  }
  const auto& file = result->file;
  for (const auto& name : file.sectionNames()) {
    const auto* section = file.section(name);
    if (section == nullptr) {
      continue;
    }
    for (const auto& [key, value] : *section) {
      (void)file.value(name, key);
      (void)freedesktop::unescapeValue(value);
    }
  }
  (void)file.value("Desktop Entry", "Exec");
  return 0;
}
