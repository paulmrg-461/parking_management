#include "device_core/seq_counter.h"

namespace device_core {

SeqCounter::SeqCounter(Storage& storage, const char* boot_key,
                       const char* n_key)
    : storage_(storage), boot_key_(boot_key), n_key_(n_key) {}

bool SeqCounter::begin() {
  uint32_t boot = 0;
  uint32_t n = 0;
  const bool had_boot = storage_.get_u32(boot_key_, &boot);
  storage_.get_u32(n_key_, &n);
  if (boot >= kMaxBoot) {
    // Out of boots: refuse rather than wrap into numbers the server already
    // saw. Re-provisioning resets the counter on the device.
    ready_ = false;
    return false;
  }
  // A fresh device starts at 1; every boot advances the counter so a reboot
  // never repeats a sequence, even after a power cut before the first send.
  state_.boot = had_boot ? boot + 1 : 1;
  state_.n = 0;
  if (!storage_.set_u32(boot_key_, state_.boot)) {
    ready_ = false;
    return false;
  }
  ready_ = true;
  return true;
}

uint64_t SeqCounter::next() {
  if (!ready_) return 0;
  if (state_.n == 0xFFFFFFFFu) {
    // The per-boot counter is exhausted; treat it as a new boot.
    if (state_.boot >= kMaxBoot) {
      ready_ = false;
      return 0;
    }
    state_.boot += 1;
    state_.n = 0;
    if (!storage_.set_u32(boot_key_, state_.boot)) {
      ready_ = false;
      return 0;
    }
  }
  state_.n += 1;
  if (!storage_.set_u32(n_key_, state_.n)) {
    ready_ = false;
    return 0;
  }
  return compose(state_.boot, state_.n);
}

void SeqCounter::adopt(uint64_t last_seq) {
  const uint64_t boot = last_seq >> 32;
  const uint64_t n = last_seq & 0xFFFFFFFFull;
  uint32_t next_boot = static_cast<uint32_t>(boot);
  if (next_boot < kMaxBoot) next_boot += 1;
  state_.boot = next_boot;
  state_.n = static_cast<uint32_t>(n);
  if (!storage_.set_u32(boot_key_, state_.boot) ||
      !storage_.set_u32(n_key_, state_.n)) {
    ready_ = false;
  }
}

}  // namespace device_core
