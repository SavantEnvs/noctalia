// Fuzzes community/custom palette JSON loading (src/theme/fixed_palette_json.cpp):
// version detection + upgrade and colour parsing, through parsePaletteFile().
#include "scratch_file.h"
#include "theme/fixed_palette_json.h"

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  const auto path = writeScratchInput(data, size, "palette.json");
  (void)noctalia::theme::parsePaletteFile(path);
  return 0;
}
