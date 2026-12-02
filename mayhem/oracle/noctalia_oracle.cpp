// Known-answer oracle for mayhem/test.sh: prints one "name: value" line per case from the parsers the
// fuzz targets exercise; test.sh diffs the output against mayhem/oracle/expected.txt.
#include "calendar/ical_parser.h"
#include "render/codecs/codecs.h"
#include "system/freedesktop_key_file.h"
#include "theme/template_engine.h"
#include "time/time_format.h"

#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <print>
#include <string>
#include <vector>

int main() {
  ::setenv("TZ", "UTC", 1);
  std::println("time.unix: {}", formatLocalUnixTime(1700000000, "{:%Y-%m-%d %H:%M}"));
  std::println("time.bare: {}", formatLocalUnixTime(1700000000, "%-I:%M %p"));
  std::println("time.seconds: {} {}", formatShowsSeconds("%T"), formatShowsSeconds("{:%H:%M}"));
  std::println("time.blank: [{}]", formatLocalUnixTime(1700000000, ""));

  auto kf = freedesktop::parseKeyFileContents("[Desktop Entry]\nName=Foo Bar\nExec=foo %u\n[X]\nK=a\\sb\\tc\n");
  if (kf) {
    std::println("keyfile.sections: {}", kf->file.sectionNames().size());
    std::println("keyfile.name: {}", kf->file.value("Desktop Entry", "Name").value_or("<none>"));
    std::println("keyfile.unescape: [{}]", freedesktop::unescapeValue(kf->file.value("X", "K").value_or("")));
  } else {
    std::println("keyfile: error");
  }

  using namespace std::chrono;
  const char* ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//o//o//EN\r\nBEGIN:VEVENT\r\nUID:a1\r\n"
                    "SUMMARY:Standup\r\nLOCATION:Room 4\r\nDTSTART:20231115T090000Z\r\nDTEND:20231115T091500Z\r\n"
                    "RRULE:FREQ=DAILY;COUNT=3\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n";
  calendar::ICalParseControl control;
  const system_clock::time_point c{seconds{1'700'000'000}};
  auto r = calendar::parseICalEvents(ics, c - days{30}, c + days{30}, control);
  std::println("ical.count: {}", r.events.size());
  for (const auto& e : r.events) {
    std::println("ical.event: {} | {} | {} | {}", e.title, e.location,
                 duration_cast<seconds>(e.start.time_since_epoch()).count(),
                 duration_cast<seconds>(e.end - e.start).count());
  }

  // 2x1 24-bit BMP: red, then blue (bottom-up rows, BGR order).
  std::vector<std::uint8_t> bmp = {'B', 'M', 62, 0, 0, 0, 0, 0, 0, 0, 54, 0, 0, 0, 40, 0, 0, 0, 2, 0, 0, 0, 1, 0, 0,
                                   0, 1, 0, 24, 0, 0, 0, 0, 0, 8, 0, 0, 0, 0x13, 0x0b, 0, 0, 0x13, 0x0b, 0, 0, 0, 0,
                                   0, 0, 0, 0, 0, 0, 0, 0, 255, 255, 0, 0, 0, 0};
  auto img = codecs::decodeRasterImage(bmp.data(), bmp.size(), 0);
  if (img && img->pixels.size() >= 8) {
    std::println("bmp: {}x{} px0={},{},{},{} px1={},{},{},{}", img->width, img->height, img->pixels[0],
                 img->pixels[1], img->pixels[2], img->pixels[3], img->pixels[4], img->pixels[5], img->pixels[6],
                 img->pixels[7]);
  } else {
    std::println("bmp: error {}", img ? std::string("short") : img.error());
  }

  using noctalia::theme::TemplateEngine;
  TemplateEngine::Options options;
  options.verbose = false;
  TemplateEngine engine(TemplateEngine::ThemeData{{"dark", {{"surface", "#123456"}}}}, options);
  auto out = engine.render("surface = {{ colors.surface.default.hex }}");
  std::println("template: [{}] errors={}", out.text, out.errorCount);
  return 0;
}
