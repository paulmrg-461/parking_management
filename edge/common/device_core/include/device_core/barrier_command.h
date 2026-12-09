// Verification of the signed "open" command the gateway sends to the barrier.
//
// Wire contract: supabase/volumes/functions/device-gateway/signing.ts and the
// shared vector edge/barrier/test/vectors/command_v1.json. The signed bytes are
//
//   parking-barrier-v1|<uuid>|<device id>|open|<issued s>|<expires s>|<nonce>|<hold_ms>|<max_open_s>
//
// Checks, in order (first failure wins, nothing is actuated on any failure):
//   1. release build must not carry the public TEST key,
//   2. canonical message builds (uuid / 32-hex nonce shape),
//   3. Ed25519 signature (via the injected SignatureVerifier port),
//   4. device id matches,
//   5. hold_ms / max_open_s sane: 0 < hold_ms <= max_open_s*1000 and
//      max_open_s <= the device ceiling,
//   6. expiry, when the wall clock is synced (epoch >= 2024-01-01),
//   7. replay: issued_at must be strictly greater than the persisted
//      high-water mark. The mark is committed to storage BEFORE the result is
//      returned, so a power cut right after "open" cannot replay it.
//
// Unsynced clock (SNTP not done): expiry cannot be checked, so the command is
// accepted only when the high-water mark exists (the device has executed at
// least one command) and the replay check passes; otherwise kClockUnsynced.
// Residual risk: a never-delivered captured command can still be played during
// that window, bounded by max_open_s and killed by the next executed command.
//
// Two commands signed within the same second collide on the high-water mark;
// the second is rejected as a replay and the server must re-issue it.
#pragma once

#include <cstddef>
#include <cstdint>

#include "device_core/ports.h"

namespace device_core {

constexpr int64_t kMinSyncedEpochS = 1704067200;  // 2024-01-01T00:00:00Z

#ifdef DEVICE_CORE_RELEASE
constexpr bool kReleaseBuild = true;
#else
constexpr bool kReleaseBuild = false;
#endif

// Public half of the shared test key pair (signing_fixtures.ts). Never trust
// it on a real barrier.
extern const char kTestPublicKeySpkiB64[];

struct BarrierCommand {
  char id[37] = {0};       // UUID text
  uint32_t device_id = 0;
  int64_t issued_at = 0;   // epoch s
  int64_t expires_at = 0;  // epoch s
  char nonce[33] = {0};    // 32 lowercase hex
  uint32_t hold_ms = 0;
  uint32_t max_open_s = 0;
};

enum class CommandResult {
  kAccepted,
  kTestKeyInRelease,
  kMalformed,
  kBadSignature,
  kWrongDevice,
  kLimitsRejected,
  kExpired,
  kClockUnsynced,
  kReplay,
  kStorageError,
};

struct BarrierConfig {
  uint8_t public_key[32] = {0};  // raw Ed25519 key baked into the firmware
  uint32_t device_id = 0;
  uint32_t max_open_ceiling_s = 60;  // device-side hard limit
  bool release_build = kReleaseBuild;
  const char* high_water_key = "cmd_hw";
};

class BarrierCommandVerifier {
 public:
  BarrierCommandVerifier(const BarrierConfig& config, SignatureVerifier& crypto,
                         Clock& clock, Storage& storage);

  // `signature_b64` is the 64-byte Ed25519 signature, base64. On kAccepted,
  // `*open_ms` is how long the barrier may stay open (== command.hold_ms,
  // already bounded by max_open_s and the device ceiling).
  CommandResult verify(const BarrierCommand& command, const char* signature_b64,
                       uint32_t* open_ms);

 private:
  BarrierConfig config_;
  SignatureVerifier& crypto_;
  Clock& clock_;
  Storage& storage_;
};

// Canonical signed message into `out`. Returns its length, 0 when the command
// is malformed or `cap` is too small.
size_t canonical_message(const BarrierCommand& command, char* out, size_t cap);

// Standard base64 (RFC 4648, padded, whitespace ignored). False on bad input or
// overflow of `cap`.
bool base64_decode(const char* text, uint8_t* out, size_t cap, size_t* len);

// Extracts the raw 32-byte key from an Ed25519 SPKI DER in base64.
bool public_key_from_spki_b64(const char* spki_b64, uint8_t out[32]);

}  // namespace device_core
