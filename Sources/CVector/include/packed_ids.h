#ifndef KMAP_PACKED_IDS_H
#define KMAP_PACKED_IDS_H

#include <stddef.h>
#include <stdint.h>

// Ascending ids in blocks of 64. A block has the offsets of its ids from the first one, each in
// 1, 2, 4 or 8 bytes, as many as the last one takes. Blocks are searched without unpacking.

enum { KMAP_BLOCK_IDS = 64, KMAP_LARGEST_BLOCK = KMAP_BLOCK_IDS * 8 };

typedef struct {
    // The first id of each block, and every 64th of those.
    const int64_t *firsts, *fences;
    // The place of each block in `bytes`, in units of 64 bytes, shifted left by 2. The 2 low
    // bits are the binary logarithm of the bytes per id.
    const uint32_t *spots;
    const uint8_t *bytes;
    // `count` is without the copies of the last id that fill the last block.
    size_t count, blocks, count_fences;
} kmap_packed_ids;

// Packs 64 ids, which may repeat but not descend, into at most KMAP_LARGEST_BLOCK bytes. Returns
// the binary logarithm of the bytes per id.
int kmap_pack_ids(const int64_t *ids, uint8_t *out);

// Writes 64 ids, for the last block too.
void kmap_unpack_ids(const kmap_packed_ids *packed, size_t block, int64_t *out);

// `at` is below `count`.
int64_t kmap_packed_id(const kmap_packed_ids *packed, size_t at);

// The block that may have the id, or -1 for an id below all. `near` is a guess of any value: the
// search is quick where it is the block or the one before.
int64_t kmap_packed_block(const kmap_packed_ids *packed, int64_t id, size_t near);

// The place of the id, or -1.
int64_t kmap_packed_index(const kmap_packed_ids *packed, int64_t id);

// The places of many ids, or -1. 64 searches run in step, so that their cache misses overlap.
void kmap_packed_find(const kmap_packed_ids *packed, const int64_t *ids, size_t count, int64_t *out);

#endif
