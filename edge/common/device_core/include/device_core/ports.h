// Ports the device firmware implements; the core never touches hardware.
#pragma once

#include <cstdint>

namespace device_core {

// Monotonic milliseconds since boot and the wall clock (for `at` timestamps).
class Clock {
 public:
  virtual ~Clock() = default;
  virtual uint32_t now_ms() = 0;
  virtual int64_t now_epoch_s() = 0;
};

// Small persistent key/value store (encrypted NVS on the device). Writes must
// survive a power cut: the implementations commit before returning true.
class Storage {
 public:
  virtual ~Storage() = default;
  virtual bool get_u32(const char* key, uint32_t* out) = 0;
  virtual bool set_u32(const char* key, uint32_t value) = 0;
  virtual bool get_u64(const char* key, uint64_t* out) = 0;
  virtual bool set_u64(const char* key, uint64_t value) = 0;
};

// Random source for retry jitter and nonces.
class Rng {
 public:
  virtual ~Rng() = default;
  // Uniform in [0, 1).
  virtual double unit() = 0;
};

}  // namespace device_core
