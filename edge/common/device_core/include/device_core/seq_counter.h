// Request sequence for the device gateway: `seq = (boot << 32) | n`.
//
// The server rejects a `seq` that is not strictly greater than the last one it
// stored, so a reboot must never reuse numbers: the boot counter is persisted
// and incremented at start-up, before the first request. `n` restarts at 1 on
// every boot and lives only in RAM (persisting it per request would wear the
// flash for nothing: the next boot starts a new `boot` anyway).
//
// `seq` must stay a JavaScript safe integer (< 2^53) because the gateway runs
// on Deno, hence the 21-bit boot ceiling (2 million boots).
#pragma once

#include <cstdint>

#include "device_core/ports.h"

namespace device_core {

struct SeqState {
  uint32_t boot = 1;
  uint32_t n = 0;
};

class SeqCounter {
 public:
  static constexpr uint32_t kMaxBoot = (1u << 21) - 1;

  explicit SeqCounter(Storage& storage, const char* boot_key = "boot");

  // Loads the state and starts a new boot. Returns false when the persisted
  // state cannot be trusted (read error, unwritable store, boot cap reached):
  // the caller must not send. A missing key is a fresh device, not an error.
  bool begin();

  // Next value to send. Returns 0 when the counter is exhausted.
  uint64_t next();

  // The server rejected our seq: move past its `last_seq` (one retry allowed).
  // The boot counter never goes backwards; a `last_seq` whose boot is at the
  // cap leaves the counter closed (next() returns 0).
  void adopt(uint64_t last_seq);

  const SeqState& state() const { return state_; }
  uint32_t boot() const { return state_.boot; }

  static uint64_t compose(uint32_t boot, uint32_t n) {
    return (static_cast<uint64_t>(boot) << 32) | static_cast<uint64_t>(n);
  }

 private:
  Storage& storage_;
  const char* boot_key_;
  SeqState state_{};
  bool ready_ = false;
};

}  // namespace device_core
