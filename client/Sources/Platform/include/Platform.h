#include <stddef.h>
#include <stdint.h>
void *pc_cipher(const uint8_t *key, const uint8_t *iv, int decrypt);
int pc_update(void *state, const uint8_t *input, size_t count, uint8_t *output);
void pc_release(void *state);
int pc_deflate(const uint8_t *input, size_t count, uint8_t *output, size_t *capacity);
int pc_inflate(const uint8_t *input, size_t count, uint8_t *output, size_t expected);
