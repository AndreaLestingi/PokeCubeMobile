#include "Platform.h"
#include <CommonCrypto/CommonCryptor.h>
#include <zlib.h>
#include <limits.h>

void *pc_cipher(const uint8_t *key, const uint8_t *iv, int decrypt) {
    CCCryptorRef state = NULL;
    CCCryptorStatus status = CCCryptorCreateWithMode(decrypt ? kCCDecrypt : kCCEncrypt,
        kCCModeCFB8, kCCAlgorithmAES, ccNoPadding, iv, key, 16, NULL, 0, 0, 0, &state);
    return status == kCCSuccess ? state : NULL;
}
int pc_update(void *state, const uint8_t *input, size_t count, uint8_t *output) {
    size_t written = 0;
    return CCCryptorUpdate(state, input, count, output, count, &written) == kCCSuccess
        && written == count;
}
void pc_release(void *state) { if (state) CCCryptorRelease(state); }
int pc_deflate(const uint8_t *input, size_t count, uint8_t *output, size_t *capacity) {
    uLongf length = *capacity;
    int status = compress2(output, &length, input, count, Z_DEFAULT_COMPRESSION);
    *capacity = length;
    return status == Z_OK;
}
int pc_inflate(const uint8_t *input, size_t count, uint8_t *output, size_t expected) {
    if (count > UINT_MAX || expected > UINT_MAX) return 0;
    z_stream stream = {0};
    stream.next_in = (Bytef *)input;
    stream.avail_in = (uInt)count;
    stream.next_out = output;
    stream.avail_out = (uInt)expected;
    if (inflateInit(&stream) != Z_OK) return 0;
    int status = inflate(&stream, Z_FINISH);
    int valid = status == Z_STREAM_END && stream.total_out == expected && stream.avail_in == 0;
    inflateEnd(&stream);
    return valid;
}
