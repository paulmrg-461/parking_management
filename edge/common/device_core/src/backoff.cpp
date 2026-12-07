#include "device_core/backoff.h"

namespace device_core {

Backoff::Backoff(Rng& rng, BackoffConfig config) : rng_(rng), config_(config) {
  if (config_.base_ms == 0) config_.base_ms = 1;
  if (config_.cap_ms < config_.base_ms) config_.cap_ms = config_.base_ms;
  if (config_.jitter < 0.0) config_.jitter = 0.0;
  if (config_.jitter > 1.0) config_.jitter = 1.0;
}

uint32_t Backoff::delay_ms(uint32_t attempt) {
  if (attempt < 1) attempt = 1;
  if (attempt > 31) attempt = 31;  // 2^31 overflows the cap long before
  attempts_ = attempt;
  // Shift with saturation so a long outage never wraps around.
  uint64_t delay = config_.base_ms;
  for (uint32_t i = 1; i < attempt && delay < config_.cap_ms; ++i) {
    delay *= 2;
  }
  if (delay > config_.cap_ms) delay = config_.cap_ms;
  if (config_.jitter > 0.0) {
    const double factor = 1.0 + config_.jitter * (2.0 * rng_.unit() - 1.0);
    const double scaled = static_cast<double>(delay) * factor;
    if (scaled <= 0.0) return 1;
    const uint64_t rounded = static_cast<uint64_t>(scaled + 0.5);
    if (rounded < 1) return 1;
    return static_cast<uint32_t>(rounded > config_.cap_ms ? config_.cap_ms
                                                          : rounded);
  }
  return static_cast<uint32_t>(delay);
}

void Backoff::reset() { attempts_ = 0; }

}  // namespace device_core
