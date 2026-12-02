// Fuzzes noctalia's theme template language ({{token | filter}}, loops, conditionals, colour filters)
// used for user and community theme templates — src/theme/template_engine.cpp via
// TemplateEngine::render(). Only render() is called: it never runs hooks or commands.
#include "theme/template_engine.h"

#include <cstddef>
#include <cstdint>
#include <string_view>

using noctalia::theme::TemplateEngine;

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  const std::string_view text(reinterpret_cast<const char*>(data), size);
  // ThemeData is mode -> (color role -> hex), as tests/template_output_test.cpp builds it.
  TemplateEngine::ThemeData theme{
      {"dark", {{"primary", "#d0bcff"}, {"on_primary", "#381e72"}, {"surface", "#141218"}, {"error", "#f2b8b5"}}},
      {"light", {{"primary", "#6750a4"}, {"on_primary", "#ffffff"}, {"surface", "#fef7ff"}, {"error", "#b3261e"}}},
  };
  TemplateEngine::Options options;
  options.verbose = false;
  TemplateEngine engine(std::move(theme), std::move(options));
  (void)engine.render(text);
  return 0;
}
