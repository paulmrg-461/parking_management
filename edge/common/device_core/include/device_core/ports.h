// Ports the device firmware implements; the core never touches hardware.
#pragma once

#include <cstddef>
#include <cstdint>

namespace device_core {

// Monotonic milliseconds since boot and the wall clock (for `at` timestamps).
class Clock {
 public:
  virtual ~Clock() = default;
  virtual uint32_t now_ms() = 0;
  virtual int64_t now_epoch_s() = 0;
};

// Outcome of a storage read. "Not found" (a fresh device) and "error" (corrupt
// or unreadable store) are different: callers start from defaults on the first
// and must fail closed on the second, never reuse sequences or counters.
enum class StorageResult { kOk, kNotFound, kError };

// Small persistent key/value store (encrypted NVS on the device). Writes must
// survive a power cut: the implementations commit before returning true.
class Storage {
 public:
  virtual ~Storage() = default;
  virtual StorageResult get_u32(const char* key, uint32_t* out) = 0;
  virtual bool set_u32(const char* key, uint32_t value) = 0;
  virtual StorageResult get_u64(const char* key, uint64_t* out) = 0;
  virtual bool set_u64(const char* key, uint64_t value) = 0;
};

// Ed25519 signature check (RFC 8032), injected so the core carries no crypto
// library: the device wires mbedTLS/libsodium, the host test wires OpenSSL.
class SignatureVerifier {
 public:
  virtual ~SignatureVerifier() = default;
  // public_key: 32 raw bytes. signature: 64 bytes. True only when valid.
  virtual bool verify_ed25519(const uint8_t* public_key,
                              const uint8_t* message, size_t message_len,
                              const uint8_t* signature) = 0;
};

// Random source for retry jitter and nonces.
class Rng {
 public:
  virtual ~Rng() = default;
  // Uniform in [0, 1).
  virtual double unit() = 0;
};

}  // namespace device_core
