#include "device_core/barrier_command.h"

#include <cinttypes>
#include <cstdio>
#include <cstring>

namespace device_core {

const char kTestPublicKeySpkiB64[] =
    "MCowBQYDK2VwAyEAbk49EEZ4exPyZAQ3uvD+S5CQWw52X9NbcTY+i6ZQWBs=";

namespace {

constexpr uint8_t kSpkiPrefix[12] = {0x30, 0x2a, 0x30, 0x05, 0x06, 0x03,
                                     0x2b, 0x65, 0x70, 0x03, 0x21, 0x00};

bool is_hex(char c, bool allow_upper) {
  return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') ||
         (allow_upper && c >= 'A' && c <= 'F');
}

bool valid_uuid(const char* s) {
  if (std::strlen(s) != 36) return false;
  for (int i = 0; i < 36; ++i) {
    const bool dash = i == 8 || i == 13 || i == 18 || i == 23;
    if (dash ? s[i] != '-' : !is_hex(s[i], true)) return false;
  }
  return true;
}

bool valid_nonce(const char* s) {
  if (std::strlen(s) != 32) return false;
  for (int i = 0; i < 32; ++i) {
    if (!is_hex(s[i], false)) return false;
  }
  return true;
}

bool is_test_key(const uint8_t key[32]) {
  uint8_t test[32];
  return public_key_from_spki_b64(kTestPublicKeySpkiB64, test) &&
         std::memcmp(test, key, 32) == 0;
}

}  // namespace

bool base64_decode(const char* text, uint8_t* out, size_t cap, size_t* len) {
  uint32_t acc = 0;
  int bits = 0;
  size_t n = 0;
  int pad = 0;
  for (const char* p = text; *p; ++p) {
    const char c = *p;
    if (c == ' ' || c == '\n' || c == '\r' || c == '\t') continue;
    if (c == '=') {
      ++pad;
      continue;
    }
    if (pad > 0) return false;  // data after padding
    int v;
    if (c >= 'A' && c <= 'Z') v = c - 'A';
    else if (c >= 'a' && c <= 'z') v = c - 'a' + 26;
    else if (c >= '0' && c <= '9') v = c - '0' + 52;
    else if (c == '+') v = 62;
    else if (c == '/') v = 63;
    else return false;
    acc = (acc << 6) | static_cast<uint32_t>(v);
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      if (n >= cap) return false;
      out[n++] = static_cast<uint8_t>((acc >> bits) & 0xFF);
    }
  }
  if (pad > 2) return false;
  *len = n;
  return true;
}

bool public_key_from_spki_b64(const char* spki_b64, uint8_t out[32]) {
  uint8_t der[64];
  size_t len = 0;
  if (!base64_decode(spki_b64, der, sizeof(der), &len)) return false;
  if (len != sizeof(kSpkiPrefix) + 32) return false;
  if (std::memcmp(der, kSpkiPrefix, sizeof(kSpkiPrefix)) != 0) return false;
  std::memcpy(out, der + sizeof(kSpkiPrefix), 32);
  return true;
}

size_t canonical_message(const BarrierCommand& c, char* out, size_t cap) {
  if (!valid_uuid(c.id) || !valid_nonce(c.nonce)) return 0;
  if (c.issued_at < 0 || c.expires_at <= c.issued_at) return 0;
  const int n = std::snprintf(
      out, cap, "parking-barrier-v1|%s|%" PRIu32 "|open|%" PRId64 "|%" PRId64
                "|%s|%" PRIu32 "|%" PRIu32,
      c.id, c.device_id, c.issued_at, c.expires_at, c.nonce, c.hold_ms,
      c.max_open_s);
  if (n <= 0 || static_cast<size_t>(n) >= cap) return 0;
  return static_cast<size_t>(n);
}

BarrierCommandVerifier::BarrierCommandVerifier(const BarrierConfig& config,
                                               SignatureVerifier& crypto,
                                               Clock& clock, Storage& storage)
    : config_(config), crypto_(crypto), clock_(clock), storage_(storage) {}

CommandResult BarrierCommandVerifier::verify(const BarrierCommand& command,
                                             const char* signature_b64,
                                             uint32_t* open_ms) {
  *open_ms = 0;
  if (config_.release_build && is_test_key(config_.public_key)) {
    return CommandResult::kTestKeyInRelease;
  }
  char message[256];
  const size_t length = canonical_message(command, message, sizeof(message));
  if (length == 0) return CommandResult::kMalformed;

  uint8_t signature[64];
  size_t sig_len = 0;
  if (signature_b64 == nullptr ||
      !base64_decode(signature_b64, signature, sizeof(signature), &sig_len) ||
      sig_len != sizeof(signature)) {
    return CommandResult::kMalformed;
  }
  if (!crypto_.verify_ed25519(config_.public_key,
                              reinterpret_cast<const uint8_t*>(message), length,
                              signature)) {
    return CommandResult::kBadSignature;
  }

  if (command.device_id != config_.device_id) return CommandResult::kWrongDevice;
  if (command.hold_ms == 0 || command.max_open_s == 0 ||
      command.max_open_s > config_.max_open_ceiling_s ||
      command.hold_ms > command.max_open_s * 1000u) {
    return CommandResult::kLimitsRejected;
  }

  uint64_t high_water = 0;
  const StorageResult read = storage_.get_u64(config_.high_water_key, &high_water);
  if (read == StorageResult::kError) return CommandResult::kStorageError;
  const bool have_mark = read == StorageResult::kOk;

  const int64_t now = clock_.now_epoch_s();
  if (now >= kMinSyncedEpochS) {
    if (now >= command.expires_at) return CommandResult::kExpired;
  } else if (!have_mark) {
    return CommandResult::kClockUnsynced;
  }

  if (have_mark && static_cast<uint64_t>(command.issued_at) <= high_water) {
    return CommandResult::kReplay;
  }
  // Commit before actuating: a power cut after "open" must not allow a replay.
  if (!storage_.set_u64(config_.high_water_key,
                        static_cast<uint64_t>(command.issued_at))) {
    return CommandResult::kStorageError;
  }
  *open_ms = command.hold_ms;
  return CommandResult::kAccepted;
}

}  // namespace device_core
