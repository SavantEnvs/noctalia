// Fuzzes string handling for untrusted text: notification body markup sanitising (remote apps over
// D-Bus), shell-word splitting (Exec= lines from .desktop files), search normalisation and URI
// decoding/normalisation (lib/util/string_utils.h, src/net/uri.cpp).
#include "net/uri.h"
#include "util/string_utils.h"

#include <cstddef>
#include <cstdint>
#include <string_view>

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  const std::string_view in(reinterpret_cast<const char*>(data), size);
  (void)StringUtils::sanitizeMarkup(in);
  (void)StringUtils::splitShellWords(in);
  (void)StringUtils::normalizeForSearch(in);
  (void)StringUtils::urlEncode(in);
  (void)uri::decodeComponent(in);
  (void)uri::encodeComponent(in);
  (void)uri::isRemoteUrl(in);
  (void)uri::normalizeFileUrl(in);
  return 0;
}
