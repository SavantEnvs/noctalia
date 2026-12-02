// Fuzzes the user config path behind `noctalia config validate <file>`
// (src/config/config_validate.cpp): toml++ parse, legacy migration, merge and schema validation.
#include "config/config_validate.h"
#include "scratch_file.h"

#include <string>

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  const auto path = writeScratchInput(data, size, "config.toml");
  const std::string p = path.string();
  (void)noctalia::config::validateConfigFile(p);
  return 0;
}
