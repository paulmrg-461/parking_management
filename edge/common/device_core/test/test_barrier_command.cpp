// Host tests for the barrier command verifier, driven by the shared vector
// edge/barrier/test/vectors/command_v1.json (signed by the gateway test key).
#include <unity.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

#include "device_core/barrier_command.h"
#include "fakes.h"

#ifdef DEVICE_CORE_TEST_OPENSSL
#include <openssl/evp.h>
#endif

#ifndef COMMAND_VECTOR_PATH
#error "COMMAND_VECTOR_PATH must point at command_v1.json"
#endif

using device_core::BarrierCommand;
using device_core::BarrierCommandVerifier;
using device_core::BarrierConfig;
using device_core::CommandResult;

namespace {

// ---- vector loading (tiny extractor: the file is flat, hand-controlled) ----

std::string read_file(const char* path) {
  std::string text;
  FILE* f = std::fopen(path, "rb");
  if (f == nullptr) return text;
  char buf[512];
  size_t n;
  while ((n = std::fread(buf, 1, sizeof(buf), f)) > 0) text.append(buf, n);
  std::fclose(f);
  return text;
}

std::string json_string(const std::string& doc, const char* key) {
  const std::string needle = std::string("\"") + key + "\"";
  size_t at = doc.find(needle);
  if (at == std::string::npos) return "";
  at = doc.find('"', doc.find(':', at));
  const size_t end = doc.find('"', at + 1);
  return doc.substr(at + 1, end - at - 1);
}

long long json_number(const std::string& doc, const char* key) {
  const std::string needle = std::string("\"") + key + "\"";
  const size_t at = doc.find(needle);
  return std::strtoll(doc.c_str() + doc.find(':', at) + 1, nullptr, 10);
}

struct Vector {
  BarrierCommand command;
  std::string message;
  std::string signature_b64;
  std::string public_key_b64;
};

Vector load_vector() {
  const std::string doc = read_file(COMMAND_VECTOR_PATH);
  TEST_ASSERT_TRUE_MESSAGE(!doc.empty(), "command_v1.json not readable");
  Vector v;
  const std::string id = json_string(doc, "id");
  const std::string nonce = json_string(doc, "nonce");
  std::snprintf(v.command.id, sizeof(v.command.id), "%s", id.c_str());
  std::snprintf(v.command.nonce, sizeof(v.command.nonce), "%s", nonce.c_str());
  v.command.device_id = static_cast<uint32_t>(json_number(doc, "device_id"));
  v.command.issued_at = json_number(doc, "issued_at");
  v.command.expires_at = json_number(doc, "expires_at");
  v.command.hold_ms = static_cast<uint32_t>(json_number(doc, "hold_ms"));
  v.command.max_open_s = static_cast<uint32_t>(json_number(doc, "max_open_s"));
  v.message = json_string(doc, "message");
  v.signature_b64 = json_string(doc, "signature_b64");
  v.public_key_b64 = json_string(doc, "public_key_spki_b64");
  return v;
}

// ---- ports -----------------------------------------------------------------

class FakeClock : public device_core::Clock {
 public:
  int64_t epoch = 1731247410;  // inside the vector's validity window
  uint32_t now_ms() override { return 0; }
  int64_t now_epoch_s() override { return epoch; }
};

// Real Ed25519 through OpenSSL when available; otherwise fails closed so no
// test can pass on a fake "valid".
class HostVerifier : public device_core::SignatureVerifier {
 public:
  bool verify_ed25519(const uint8_t* key, const uint8_t* msg, size_t len,
                      const uint8_t* sig) override {
#ifdef DEVICE_CORE_TEST_OPENSSL
    EVP_PKEY* pkey =
        EVP_PKEY_new_raw_public_key(EVP_PKEY_ED25519, nullptr, key, 32);
    if (pkey == nullptr) return false;
    EVP_MD_CTX* ctx = EVP_MD_CTX_new();
    bool ok = ctx != nullptr &&
              EVP_DigestVerifyInit(ctx, nullptr, nullptr, nullptr, pkey) == 1 &&
              EVP_DigestVerify(ctx, sig, 64, msg, len) == 1;
    EVP_MD_CTX_free(ctx);
    EVP_PKEY_free(pkey);
    return ok;
#else
    (void)key; (void)msg; (void)len; (void)sig;
    return false;
#endif
  }
};

// Accepts every signature: isolates the non-crypto checks from the crypto.
class AcceptAll : public device_core::SignatureVerifier {
 public:
  bool verify_ed25519(const uint8_t*, const uint8_t*, size_t,
                      const uint8_t*) override {
    return true;
  }
};

struct Rig {
  Vector vec = load_vector();
  fakes::FakeStorage storage;
  FakeClock clock;
  HostVerifier host;
  AcceptAll accept_all;
  BarrierConfig config;

  Rig() {
    TEST_ASSERT_TRUE(device_core::public_key_from_spki_b64(
        vec.public_key_b64.c_str(), config.public_key));
    config.device_id = vec.command.device_id;
    config.release_build = false;
  }
  CommandResult run(device_core::SignatureVerifier& crypto,
                    const BarrierCommand& c, uint32_t* open_ms) {
    BarrierCommandVerifier verifier(config, crypto, clock, storage);
    return verifier.verify(c, vec.signature_b64.c_str(), open_ms);
  }
};

}  // namespace

// ---- tests -----------------------------------------------------------------

static void test_canonical_message_matches_the_gateway_vector() {
  Vector v = load_vector();
  char out[256];
  const size_t n = device_core::canonical_message(v.command, out, sizeof(out));
  TEST_ASSERT_EQUAL_STRING(v.message.c_str(), out);
  TEST_ASSERT_EQUAL_UINT32(v.message.size(), n);
}

static void test_vector_key_is_the_published_test_key() {
  Vector v = load_vector();
  TEST_ASSERT_EQUAL_STRING(device_core::kTestPublicKeySpkiB64,
                           v.public_key_b64.c_str());
}

static void test_vector_signature_verifies_with_real_ed25519() {
#ifndef DEVICE_CORE_TEST_OPENSSL
  TEST_IGNORE_MESSAGE("built without OpenSSL: signature not verified on host");
#endif
  Rig rig;
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kAccepted,
                    rig.run(rig.host, rig.vec.command, &open_ms));
  TEST_ASSERT_EQUAL_UINT32(1000, open_ms);
  TEST_ASSERT_EQUAL_UINT64(1731247401ull, rig.storage.u64["cmd_hw"]);
}

static void test_a_tampered_field_breaks_the_signature() {
#ifndef DEVICE_CORE_TEST_OPENSSL
  TEST_IGNORE_MESSAGE("built without OpenSSL");
#endif
  Rig rig;
  BarrierCommand c = rig.vec.command;
  c.hold_ms = 1500;  // a MITM lengthening the opening
  uint32_t open_ms = 99;
  TEST_ASSERT_EQUAL(CommandResult::kBadSignature, rig.run(rig.host, c, &open_ms));
  TEST_ASSERT_EQUAL_UINT32(0, open_ms);
  TEST_ASSERT_EQUAL_INT(0, rig.storage.writes);
}

static void test_a_corrupted_signature_is_rejected() {
#ifndef DEVICE_CORE_TEST_OPENSSL
  TEST_IGNORE_MESSAGE("built without OpenSSL");
#endif
  Rig rig;
  rig.vec.signature_b64[4] = rig.vec.signature_b64[4] == 'A' ? 'B' : 'A';
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kBadSignature,
                    rig.run(rig.host, rig.vec.command, &open_ms));
}

static void test_a_replayed_command_is_rejected() {
  Rig rig;
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kAccepted,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
  TEST_ASSERT_EQUAL(CommandResult::kReplay,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
  TEST_ASSERT_EQUAL_UINT32(0, open_ms);
}

static void test_the_high_water_mark_survives_a_reboot() {
  Rig rig;
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kAccepted,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
  // New verifier object, same storage: the NVS content is all that persists.
  TEST_ASSERT_EQUAL(CommandResult::kReplay,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
}

static void test_an_older_command_is_rejected_after_a_newer_one() {
  Rig rig;
  rig.storage.u64["cmd_hw"] = 1731247500ull;
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kReplay,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
}

static void test_an_expired_command_is_rejected_when_synced() {
  Rig rig;
  rig.clock.epoch = rig.vec.command.expires_at;  // boundary: not valid at ==
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kExpired,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
  TEST_ASSERT_EQUAL_INT(0, rig.storage.writes);
}

static void test_unsynced_clock_without_a_mark_is_rejected() {
  Rig rig;
  rig.clock.epoch = 12345;  // SNTP not done
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kClockUnsynced,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
}

static void test_unsynced_clock_accepts_only_past_the_high_water_mark() {
  Rig rig;
  rig.clock.epoch = 12345;
  rig.storage.u64["cmd_hw"] = 1731247000ull;
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kAccepted,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
  TEST_ASSERT_EQUAL(CommandResult::kReplay,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
}

static void test_wrong_device_is_rejected() {
  Rig rig;
  rig.config.device_id = 8;
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kWrongDevice,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
}

static void test_hold_beyond_max_open_is_rejected() {
  Rig rig;
  BarrierCommand c = rig.vec.command;
  c.hold_ms = 20001;  // max_open_s = 20
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kLimitsRejected,
                    rig.run(rig.accept_all, c, &open_ms));
  c.hold_ms = 20000;
  TEST_ASSERT_EQUAL(CommandResult::kAccepted,
                    rig.run(rig.accept_all, c, &open_ms));
  TEST_ASSERT_EQUAL_UINT32(20000, open_ms);
}

static void test_device_ceiling_overrides_a_generous_command() {
  Rig rig;
  rig.config.max_open_ceiling_s = 10;  // command says 20
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kLimitsRejected,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
}

static void test_zero_hold_is_rejected() {
  Rig rig;
  BarrierCommand c = rig.vec.command;
  c.hold_ms = 0;
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kLimitsRejected,
                    rig.run(rig.accept_all, c, &open_ms));
}

static void test_release_build_refuses_the_test_key() {
  Rig rig;
  rig.config.release_build = true;  // what -DDEVICE_CORE_RELEASE sets
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kTestKeyInRelease,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
  TEST_ASSERT_EQUAL_UINT32(0, open_ms);
  TEST_ASSERT_EQUAL_INT(0, rig.storage.writes);
}

static void test_release_build_accepts_a_production_key() {
  Rig rig;
  rig.config.release_build = true;
  rig.config.public_key[0] ^= 0xFF;  // any key that is not the test key
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kAccepted,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
}

static void test_malformed_command_or_signature_is_rejected() {
  Rig rig;
  BarrierCommand c = rig.vec.command;
  c.nonce[0] = 'G';
  uint32_t open_ms = 0;
  TEST_ASSERT_EQUAL(CommandResult::kMalformed,
                    rig.run(rig.accept_all, c, &open_ms));
  rig.vec.signature_b64 = "AAAA";  // decodes to 3 bytes, not 64
  TEST_ASSERT_EQUAL(CommandResult::kMalformed,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
}

static void test_unreadable_or_unwritable_storage_fails_closed() {
  Rig rig;
  uint32_t open_ms = 0;
  rig.storage.fail_reads = true;
  TEST_ASSERT_EQUAL(CommandResult::kStorageError,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
  rig.storage.fail_reads = false;
  rig.storage.fail_writes = true;
  TEST_ASSERT_EQUAL(CommandResult::kStorageError,
                    rig.run(rig.accept_all, rig.vec.command, &open_ms));
  TEST_ASSERT_EQUAL_UINT32(0, open_ms);
}

static void test_base64_rejects_garbage() {
  uint8_t out[8];
  size_t len = 0;
  TEST_ASSERT_FALSE(device_core::base64_decode("ab$d", out, sizeof(out), &len));
  TEST_ASSERT_FALSE(device_core::base64_decode("QUJD", out, 2, &len));
  TEST_ASSERT_TRUE(device_core::base64_decode("QUJD", out, sizeof(out), &len));
  TEST_ASSERT_EQUAL_UINT32(3, len);
}

void run_barrier_command_tests() {
  RUN_TEST(test_canonical_message_matches_the_gateway_vector);
  RUN_TEST(test_vector_key_is_the_published_test_key);
  RUN_TEST(test_vector_signature_verifies_with_real_ed25519);
  RUN_TEST(test_a_tampered_field_breaks_the_signature);
  RUN_TEST(test_a_corrupted_signature_is_rejected);
  RUN_TEST(test_a_replayed_command_is_rejected);
  RUN_TEST(test_the_high_water_mark_survives_a_reboot);
  RUN_TEST(test_an_older_command_is_rejected_after_a_newer_one);
  RUN_TEST(test_an_expired_command_is_rejected_when_synced);
  RUN_TEST(test_unsynced_clock_without_a_mark_is_rejected);
  RUN_TEST(test_unsynced_clock_accepts_only_past_the_high_water_mark);
  RUN_TEST(test_wrong_device_is_rejected);
  RUN_TEST(test_hold_beyond_max_open_is_rejected);
  RUN_TEST(test_device_ceiling_overrides_a_generous_command);
  RUN_TEST(test_zero_hold_is_rejected);
  RUN_TEST(test_release_build_refuses_the_test_key);
  RUN_TEST(test_release_build_accepts_a_production_key);
  RUN_TEST(test_malformed_command_or_signature_is_rejected);
  RUN_TEST(test_unreadable_or_unwritable_storage_fails_closed);
  RUN_TEST(test_base64_rejects_garbage);
}
