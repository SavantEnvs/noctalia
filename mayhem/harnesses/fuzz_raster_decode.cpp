// Fuzzes the image codec pack (lib/render/codecs/raster_decoder.cpp): format sniffing and dispatch
// to vendored Wuffs (PNG/JPEG/GIF/BMP/...), noctalia's own ICO decoder, libwebp and libjxl — used for
// wallpapers, notification/tray icons and data: URIs. The first byte selects the API so that
// noctalia's GIF animation compositor (decodeAnimatedGif) is reached too.
#include "render/codecs/codecs.h"

#include <cstddef>
#include <cstdint>

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  if (size < 1) {
    return -1;
  }
  const std::uint8_t mode = data[0];
  ++data;
  --size;
  if (mode & 1) {
    (void)codecs::decodeAnimatedGif(data, size, 64, std::size_t{64} << 20);
  } else {
    // 16 Mpx cap, as the app passes for decoded images.
    (void)codecs::decodeRasterImage(data, size, std::size_t{16} << 20);
  }
  return 0;
}
