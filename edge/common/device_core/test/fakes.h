// Shared host fakes for the device_core tests.
#pragma once

#include <cstdint>
#include <map>
#include <string>

#include "device_core/ports.h"

namespace fakes {

class FakeStorage : public device_core::Storage {
 public:
  bool fail_writes = false;
  bool fail_reads = false;
  int writes = 0;

  device_core::StorageResult get_u32(const char* key, uint32_t* out) override {
    if (fail_reads) return device_core::StorageResult::kError;
    auto it = u32.find(key);
    if (it == u32.end()) return device_core::StorageResult::kNotFound;
    *out = it->second;
    return device_core::StorageResult::kOk;
  }
  bool set_u32(const char* key, uint32_t value) override {
    if (fail_writes) return false;
    ++writes;
    u32[key] = value;
    return true;
  }
  device_core::StorageResult get_u64(const char* key, uint64_t* out) override {
    if (fail_reads) return device_core::StorageResult::kError;
    auto it = u64.find(key);
    if (it == u64.end()) return device_core::StorageResult::kNotFound;
    *out = it->second;
    return device_core::StorageResult::kOk;
  }
  bool set_u64(const char* key, uint64_t value) override {
    if (fail_writes) return false;
    ++writes;
    u64[key] = value;
    return true;
  }

  std::map<std::string, uint32_t> u32;
  std::map<std::string, uint64_t> u64;
};

}  // namespace fakes
