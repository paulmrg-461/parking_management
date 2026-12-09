#include "device_core/seq_counter.h"

namespace device_core {

SeqCounter::SeqCounter(Storage& storage, const char* boot_key)
    : storage_(storage), boot_key_(boot_key) {}

bool SeqCounter::begin() {
  ready_ = false;
  uint32_t boot = 0;
  uint32_t next_boot = 1;  // fresh device
  switch (storage_.get_u32(boot_key_, &boot)) {
    case StorageResult::kOk:
      // Out of boots: refuse rather than wrap into numbers the server already
      // saw. Re-provisioning resets the counter on the device.
      if (boot >= kMaxBoot) return false;
      next_boot = boot + 1;
      break;
    case StorageResult::kNotFound:
      break;
    case StorageResult::kError:
      // Corrupt/unreadable store: restarting at 1 would reuse sequences.
      return false;
  }
  // Persist before the first send so a power cut never repeats a sequence.
  if (!storage_.set_u32(boot_key_, next_boot)) return false;
  state_.boot = next_boot;
  state_.n = 0;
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
    if (!storage_.set_u32(boot_key_, state_.boot + 1)) {
      ready_ = false;
      return 0;
    }
    state_.boot += 1;
    state_.n = 0;
  }
  state_.n += 1;
  return compose(state_.boot, state_.n);
}

void SeqCounter::adopt(uint64_t last_seq) {
  if (!ready_) return;
  const uint64_t adopted_boot = last_seq >> 32;
  if (adopted_boot >= kMaxBoot) {
    ready_ = false;  // over the cap: cannot produce a greater safe seq
    return;
  }
  const uint32_t target = static_cast<uint32_t>(adopted_boot) + 1;
  if (target <= state_.boot) return;  // already past the server's value
  if (!storage_.set_u32(boot_key_, target)) {
    ready_ = false;
    return;
  }
  state_.boot = target;
  state_.n = 0;
}

}  // namespace device_core
