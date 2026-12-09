// Host tests for the shared device core (no hardware, no network).
#include <unity.h>

#include <cstdint>
#include <cstring>
#include <map>
#include <string>

#include "device_core/backoff.h"
#include "device_core/ports.h"
#include "device_core/seq_counter.h"
#include "fakes.h"

using fakes::FakeStorage;

namespace {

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

void test_a_storage_failure_after_begin_does_not_touch_next() {
  // `n` is RAM-only: only the boot counter is persisted, once, in begin().
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  storage.fail_writes = true;
  TEST_ASSERT_EQUAL_UINT64((1ull << 32) | 1, seq.next());
}

void test_adopting_the_server_sequence_moves_past_it() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  const uint64_t rejected = (9ull << 32) | 5;
  seq.adopt(rejected);
  TEST_ASSERT_GREATER_THAN_UINT64(rejected, seq.next());
}

void test_adopt_moves_to_the_boot_after_the_servers() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  const uint64_t last = (5ull << 32) | 0xFFFFFFFFull;
  seq.adopt(last);
  const uint64_t next = seq.next();
  TEST_ASSERT_GREATER_THAN_UINT64(last, next);
  TEST_ASSERT_EQUAL_UINT64((6ull << 32) | 1, next);
  TEST_ASSERT_EQUAL_UINT32(6, storage.u32["boot"]);
}

void test_adopt_never_moves_the_boot_backwards() {
  FakeStorage storage;
  storage.u32["boot"] = 40;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());  // boot 41
  seq.adopt((3ull << 32) | 9);
  TEST_ASSERT_EQUAL_UINT32(41, seq.boot());
  TEST_ASSERT_EQUAL_UINT32(41, storage.u32["boot"]);
  TEST_ASSERT_EQUAL_UINT64((41ull << 32) | 1, seq.next());
}

void test_adopt_over_the_cap_closes_the_counter() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  seq.adopt((static_cast<uint64_t>(device_core::SeqCounter::kMaxBoot) << 32) | 1);
  TEST_ASSERT_EQUAL_UINT64(0, seq.next());
  device_core::SeqCounter huge(storage);
  TEST_ASSERT_TRUE(huge.begin());
  huge.adopt(0xFFFFFFFFFFFFFFFFull);  // boot 2^32-1 must not truncate
  TEST_ASSERT_EQUAL_UINT64(0, huge.next());
}

void test_next_does_not_write_to_flash() {
  FakeStorage storage;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_TRUE(seq.begin());
  const int after_begin = storage.writes;
  for (int i = 0; i < 100; ++i) seq.next();
  TEST_ASSERT_EQUAL_INT(after_begin, storage.writes);
  TEST_ASSERT_EQUAL_INT(1, after_begin);
}

void test_unreadable_storage_fails_closed_without_writing() {
  FakeStorage storage;
  storage.u32["boot"] = 7;
  storage.fail_reads = true;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_FALSE(seq.begin());
  TEST_ASSERT_EQUAL_UINT64(0, seq.next());
  TEST_ASSERT_EQUAL_INT(0, storage.writes);
  TEST_ASSERT_EQUAL_UINT32(7, storage.u32["boot"]);
}

void test_boot_at_the_cap_refuses_to_start() {
  FakeStorage storage;
  storage.u32["boot"] = device_core::SeqCounter::kMaxBoot;
  device_core::SeqCounter seq(storage);
  TEST_ASSERT_FALSE(seq.begin());
}

void test_compose_matches_the_gateway_formula() {
  TEST_ASSERT_EQUAL_UINT64(0x0000000200000003ull,
                           device_core::SeqCounter::compose(2, 3));
}

void run_barrier_command_tests();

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
  RUN_TEST(test_a_storage_failure_after_begin_does_not_touch_next);
  RUN_TEST(test_adopting_the_server_sequence_moves_past_it);
  RUN_TEST(test_adopt_moves_to_the_boot_after_the_servers);
  RUN_TEST(test_adopt_never_moves_the_boot_backwards);
  RUN_TEST(test_adopt_over_the_cap_closes_the_counter);
  RUN_TEST(test_next_does_not_write_to_flash);
  RUN_TEST(test_unreadable_storage_fails_closed_without_writing);
  RUN_TEST(test_boot_at_the_cap_refuses_to_start);
  RUN_TEST(test_compose_matches_the_gateway_formula);
  run_barrier_command_tests();
  return UNITY_END();
}
