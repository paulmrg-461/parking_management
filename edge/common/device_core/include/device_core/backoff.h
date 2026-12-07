// Exponential backoff with a cap and jitter, shared by every device request.
//
// The server is the source of truth: a retryable failure (network, 5xx, 429)
// backs off, a success resets the attempt counter, and a 400-family answer is
// never retried (the caller decides that, not this class).
#pragma once

#include <cstdint>

#include "device_core/ports.h"

namespace device_core {

struct BackoffConfig {
  uint32_t base_ms = 1000;
  uint32_t cap_ms = 30000;
  // Fraction of the delay added or removed: 0.2 means [0.8, 1.2) of it.
  double jitter = 0.2;
};

class Backoff {
 public:
  Backoff(Rng& rng, BackoffConfig config = {});

  // Delay to wait before the next attempt. `attempt` is 1-based: attempt 1 is
  // the first retry after the original failure.
  uint32_t delay_ms(uint32_t attempt);

  // A success clears the history: the next failure starts at the base again.
  void reset();

  uint32_t attempts() const { return attempts_; }

 private:
  Rng& rng_;
  BackoffConfig config_;
  uint32_t attempts_ = 0;
};

}  // namespace device_core
