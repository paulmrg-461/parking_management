// Host tests for the shared device core (no hardware, no network).
#include <unity.h>

#include <cstdint>
#include <cstring>
#include <map>
#include <string>

#include "device_core/backoff.h"
#include "device_core/ports.h"
#include "device_core/seq_counter.h"

namespace {

class FakeStorage : public device_core::Storage {
 public:
  bool fail_writes = false;

  bool get_u32(const char* key, uint32_t* out) override {
    auto it = values.find(key);
    if (it == values.end()) return false;
    *out = it->second;
    return true;
  }
  bool set_u32(const char* key, uint32_t value) override {
    if (fail_writes) return false;
    values[key] = value;
    return true;
  }
  bool get_u64(const char* key, uint64_t* out) override {
    auto it = values.find(key);
    if (it == values.end()) return false;
    *out = it->second;
    return true;
  }
  bool set_u64(const char* key, uint64_t value) override {
    if (fail_writes) return false;
    values[key] = static_cast<uint32_t>(value);
    return true;
  }

  std::map<std::string, uint32_t> values;
};

class FakeRng : public device_core::Rng {
 public:
  double value = 0.5;
  double unit() override { return value; }
};

}  // namespace

void setUp() {}
void tearDown() {}

// --- backoff ---------------------------------------------------------------

void test_backoff_doubles_until_the_cap() {
  FakeRng rng;
  device_core::Backoff backoff(rng, {1000, 30000, 0.0});
  TEST_ASSERT_EQUAL_UINT32(1000, backoff.delay_ms(1));
  TEST_ASSERT_EQUAL_UINT32(2000, backoff.delay_ms(2));
  TEST_ASSERT_EQUAL_UINT32(4000, backoff.delay_ms(3));
  TEST_ASSERT_EQUAL_UINT32(16000, backoff.delay_ms(5));
  TEST_ASSERT_EQUAL_UINT32(30000, backoff.delay_ms(6));
  TEST_ASSERT_EQUAL_UINT32(30000, backoff.delay_ms(40));
}

void test_backoff_reset_returns_to_the_base() {
  FakeRng rng;
  device_core::Backoff backoff(rng, {1000, 30000, 0.0});
  backoff.delay_ms(4);
  TEST_ASSERT_EQUAL_UINT32(4, backoff.attempts());
  backoff.reset();
  TEST_ASSERT_EQUAL_UINT32(0, backoff.attempts());
  TEST_ASSERT_EQUAL_UINT32(1000, backoff.delay_ms(1));
}

void test_backoff_jitter_stays_inside_the_band() {
  FakeRng rng;
  device_core::Backoff backoff(rng, {1000, 30000, 0.2});
  rng.value = 0.0;
  TEST_ASSERT_EQUAL_UINT32(800, backoff.delay_ms(1));
  rng.value = 0.5;
  TEST_ASSERT_EQUAL_UINT32(1000, backoff.delay_ms(1));
  rng.value = 0.999999;
  TEST_ASSERT_EQUAL_UINT32(1200, backoff.delay_ms(1));
}

void test_backoff_never_exceeds_the_cap_with_jitter() {
  FakeRng rng;
  device_core::Backoff backoff(rng, {1000, 30000, 0.5});
  rng.value = 0.999999;
  TEST_ASSERT_EQUAL_UINT32(30000, backoff.delay_ms(20));
}

void test_backoff_treats_attempt_zero_as_one() {
  FakeRng rng;
  device_core::Backoff backoff(rng, {1000, 30000, 0.0});
  TEST_ASSERT_EQUAL_UINT32(1000, backoff.delay_ms(0));
}

// --- sequence --------------------------------------------------------------

void test_fresh_device_starts_at_boot_one() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  TEST_ASSERT_EQUAL_UINT32(1, seq.boot());
  TEST_ASSERT_EQUAL_UINT64((1ull << 32) | 1, seq.next());
  TEST_ASSERT_EQUAL_UINT64((1ull << 32) | 2, seq.next());
}

void test_a_reboot_never_repeats_a_sequence() {
  FakeStorage storage;
  uint64_t last = 0;
  {
    device_core::SeqCounter first(storage);
    TEST_ASSERT_TRUE(first.begin());
    last = first.next();
  }
  device_core::SeqCounter second(storage);
  TEST_ASSERT_TRUE(second.begin());
  TEST_ASSERT_EQUAL_UINT32(2, second.boot());
  TEST_ASSERT_GREATER_THAN_UINT64(last, second.next());
}

void test_next_before_begin_sends_nothing() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_EQUAL_UINT64(0, seq.next());
}

void test_an_unwritable_boot_counter_fails_closed() {
  FakeStorage storage;
  storage.fail_writes = true;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_FALSE(seq.begin());
  TEST_ASSERT_EQUAL_UINT64(0, seq.next());
}

void test_a_failed_write_stops_the_next_value() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  TEST_ASSERT_EQUAL_UINT64((1ull << 32) | 1, seq.next());
  storage.fail_writes = true;
  TEST_ASSERT_EQUAL_UINT64(0, seq.next());
}

void test_adopting_the_server_sequence_moves_past_it() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  const uint64_t rejected = (9ull << 32) | 5;
  seq.adopt(rejected);
  TEST_ASSERT_GREATER_THAN_UINT64(rejected, seq.next());
}

void test_exhausted_per_boot_counter_moves_to_a_new_boot() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  const uint64_t last = (5ull << 32) | 0xFFFFFFFFull;
  seq.adopt(last);
  const uint64_t next = seq.next();
  TEST_ASSERT_GREATER_THAN_UINT64(last, next);
  TEST_ASSERT_EQUAL_UINT32(7, static_cast<uint32_t>(next >> 32));
  TEST_ASSERT_EQUAL_UINT32(1, static_cast<uint32_t>(next & 0xFFFFFFFFull));
}

void test_compose_matches_the_gateway_formula() {
  TEST_ASSERT_EQUAL_UINT64(0x0000000200000003ull,
                           device_core::SeqCounter::compose(2, 3));
}

int main(int, char**) {
  UNITY_BEGIN();
  RUN_TEST(test_backoff_doubles_until_the_cap);
  RUN_TEST(test_backoff_reset_returns_to_the_base);
  RUN_TEST(test_backoff_jitter_stays_inside_the_band);
  RUN_TEST(test_backoff_never_exceeds_the_cap_with_jitter);
  RUN_TEST(test_backoff_treats_attempt_zero_as_one);
  RUN_TEST(test_fresh_device_starts_at_boot_one);
  RUN_TEST(test_a_reboot_never_repeats_a_sequence);
  RUN_TEST(test_next_before_begin_sends_nothing);
  RUN_TEST(test_an_unwritable_boot_counter_fails_closed);
  RUN_TEST(test_a_failed_write_stops_the_next_value);
  RUN_TEST(test_adopting_the_server_sequence_moves_past_it);
  RUN_TEST(test_exhausted_per_boot_counter_moves_to_a_new_boot);
  RUN_TEST(test_compose_matches_the_gateway_formula);
  return UNITY_END();
}
