// Fuzzes the clock/date format path (src/time/time_format.cpp): the user-configured clock format
// string (widget config) and timezone name. Input = "<format>\n<timezone>"; an empty format is
// allowed on purpose (upstream fix 90a8cd4799 guarded blank clock formats).
#include "time/time_format.h"

#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <string>
#include <string_view>

extern "C" int LLVMFuzzerInitialize(int*, char***) {
  // Fixed zone so every input's result depends only on the input.
  ::setenv("TZ", "UTC", 1);
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t* data, std::size_t size) {
  const std::string_view in(reinterpret_cast<const char*>(data), size);
  const auto nl = in.find('\n');
  const std::string fmt(in.substr(0, nl));
  const std::string tz(nl == std::string_view::npos ? std::string_view{} : in.substr(nl + 1));
  if (fmt.find('\0') != std::string::npos) {
    return -1; // the const char* APIs take NUL-terminated strings
  }
  (void)formatShowsSeconds(fmt);
  (void)formatLocalTime(fmt.c_str());
  (void)formatTimezoneTime(fmt.c_str(), tz);
  (void)formatLocalUnixTime(1700020700, fmt);
  (void)formatTimezoneUnixTime(1700020700, fmt, tz);
  (void)formatIsoTime(tz, fmt.c_str());
  return 0;
}
