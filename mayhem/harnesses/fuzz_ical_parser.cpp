// Fuzzes the iCalendar parser used for CalDAV server responses and vdir .ics files
// (src/calendar/ical_parser.cpp): libical parse, VEVENT/VALARM extraction, RRULE/EXDATE expansion.
#include "calendar/ical_parser.h"

#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <string_view>

extern "C" int LLVMFuzzerInitialize(int*, char***) {
  ::setenv("TZ", "UTC", 1);
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  using namespace std::chrono;
  const std::string_view ics(reinterpret_cast<const char*>(data), size);
  // Fixed window: 2023-11-14 22:13:20 UTC +/- one year.
  const system_clock::time_point center{seconds{1'700'000'000}};
  calendar::ICalParseControl control; // default recurrence work budget, as the app uses
  auto result = calendar::parseICalEvents(ics, center - days{365}, center + days{365}, control);
  std::size_t total = 0;
  for (const auto& ev : result.events) {
    total += ev.title.size() + ev.location.size() + ev.url.size();
  }
  (void)total;
  return 0;
}
