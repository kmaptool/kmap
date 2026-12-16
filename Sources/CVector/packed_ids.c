#include "packed_ids.h"

#include <string.h>

#include "vector_support.h"

// Called for every node, and not always inlined by the compiler itself.
#define ALWAYS static inline __attribute__((always_inline))

// LANES is the number of searches in step. With 16, scattered ids take 1.5 times as long on an
// Apple M4.
enum { LANES = 64, BLOCK = KMAP_BLOCK_IDS, SPOT_BYTES = 64 };
enum { BYTES_1, BYTES_2, BYTES_4, BYTES_8 };

ALWAYS const uint8_t *block_bytes(const kmap_packed_ids *p, size_t block) {
    return p->bytes + (size_t)(p->spots[block] >> 2) * SPOT_BYTES;
}

ALWAYS int block_width(const kmap_packed_ids *p, size_t block) { return (int)(p->spots[block] & 3); }

ALWAYS uint64_t offset_at(const uint8_t *bytes, int width, size_t k) {
    uint16_t two;
    uint32_t four;
    uint64_t eight;
    switch (width) {
    case BYTES_1: return bytes[k];
    case BYTES_2: memcpy(&two, bytes + 2 * k, 2); return two;
    case BYTES_4: memcpy(&four, bytes + 4 * k, 4); return four;
    default: memcpy(&eight, bytes + 8 * k, 8); return eight;
    }
}

// MARK: packing

int kmap_pack_ids(const int64_t *ids, uint8_t *out) {
    const uint64_t first = (uint64_t)ids[0], span = (uint64_t)ids[BLOCK - 1] - first;
    if (span <= UINT8_MAX) {
        for (size_t k = 0; k < BLOCK; k++) out[k] = (uint8_t)((uint64_t)ids[k] - first);
        return BYTES_1;
    }
    if (span <= UINT16_MAX) {
        uint16_t two[BLOCK];
        for (size_t k = 0; k < BLOCK; k++) two[k] = (uint16_t)((uint64_t)ids[k] - first);
        memcpy(out, two, sizeof two);
        return BYTES_2;
    }
    if (span <= UINT32_MAX) {
        uint32_t four[BLOCK];
        for (size_t k = 0; k < BLOCK; k++) four[k] = (uint32_t)((uint64_t)ids[k] - first);
        memcpy(out, four, sizeof four);
        return BYTES_4;
    }
    uint64_t eight[BLOCK];
    for (size_t k = 0; k < BLOCK; k++) eight[k] = (uint64_t)ids[k] - first;
    memcpy(out, eight, sizeof eight);
    return BYTES_8;
}

void kmap_unpack_ids(const kmap_packed_ids *packed, size_t block, int64_t *out) {
    const uint64_t first = (uint64_t)packed->firsts[block];
    const uint8_t *bytes = block_bytes(packed, block);
    switch (block_width(packed, block)) {
    case BYTES_1: for (size_t k = 0; k < BLOCK; k++) out[k] = (int64_t)(first + offset_at(bytes, BYTES_1, k)); break;
    case BYTES_2: for (size_t k = 0; k < BLOCK; k++) out[k] = (int64_t)(first + offset_at(bytes, BYTES_2, k)); break;
    case BYTES_4: for (size_t k = 0; k < BLOCK; k++) out[k] = (int64_t)(first + offset_at(bytes, BYTES_4, k)); break;
    default: for (size_t k = 0; k < BLOCK; k++) out[k] = (int64_t)(first + offset_at(bytes, BYTES_8, k)); break;
    }
}

ALWAYS int64_t id_at(const kmap_packed_ids *p, size_t at) {
    const size_t block = at / BLOCK;
    return (int64_t)((uint64_t)p->firsts[block] + offset_at(block_bytes(p, block), block_width(p, block), at % BLOCK));
}

int64_t kmap_packed_id(const kmap_packed_ids *packed, size_t at) { return id_at(packed, at); }

// MARK: inside a block

// Each `below` returns the number of the 64 offsets below `offset`, which is also the place of the
// first one not below. The offsets ascend, so the lanes below come first in a vector.

// For machines without vector code, and for offsets of 8 bytes.
ALWAYS size_t halve(const uint8_t *bytes, int width, size_t from, size_t count, uint64_t offset) {
    while (count > 1) {
        size_t half = count / 2;
        from += offset_at(bytes, width, from + half - 1) < offset ? half : 0;
        count -= half;
    }
    return from + (offset_at(bytes, width, from) < offset);
}

#if defined(KMAP_NEON)

// A lane below is all ones, which is -1: the sum of the lanes is minus their number.
ALWAYS size_t below_1(const uint8_t *bytes, uint8_t offset) {
    const uint8x16_t to = vdupq_n_u8(offset);
    uint8x16_t a = vcltq_u8(vld1q_u8(bytes), to), b = vcltq_u8(vld1q_u8(bytes + 16), to);
    uint8x16_t c = vcltq_u8(vld1q_u8(bytes + 32), to), d = vcltq_u8(vld1q_u8(bytes + 48), to);
    return (uint8_t)-vaddvq_u8(vaddq_u8(vaddq_u8(a, b), vaddq_u8(c, d)));
}

ALWAYS uint16x8_t lanes_2(const uint8_t *bytes) { return vreinterpretq_u16_u8(vld1q_u8(bytes)); }

ALWAYS size_t below_2(const uint8_t *bytes, uint16_t offset) {
    const uint16x8_t to = vdupq_n_u16(offset);
    uint16x8_t sum = vdupq_n_u16(0);
    for (size_t i = 0; i < 2 * BLOCK; i += 64) {
        uint16x8_t a = vcltq_u16(lanes_2(bytes + i), to), b = vcltq_u16(lanes_2(bytes + i + 16), to);
        uint16x8_t c = vcltq_u16(lanes_2(bytes + i + 32), to), d = vcltq_u16(lanes_2(bytes + i + 48), to);
        sum = vaddq_u16(sum, vaddq_u16(vaddq_u16(a, b), vaddq_u16(c, d)));
    }
    return (uint16_t)-vaddvq_u16(sum);
}

ALWAYS uint32x4_t lanes_4(const uint8_t *bytes) { return vreinterpretq_u32_u8(vld1q_u8(bytes)); }

// Down to 16 ids by halving, then all 16 at once.
ALWAYS size_t below_4(const uint8_t *bytes, uint32_t offset) {
    size_t from = offset_at(bytes, BYTES_4, 31) < offset ? 32 : 0;
    from += offset_at(bytes, BYTES_4, from + 15) < offset ? 16 : 0;
    const uint32x4_t to = vdupq_n_u32(offset);
    const uint8_t *at = bytes + 4 * from;
    uint32x4_t a = vcltq_u32(lanes_4(at), to), b = vcltq_u32(lanes_4(at + 16), to);
    uint32x4_t c = vcltq_u32(lanes_4(at + 32), to), d = vcltq_u32(lanes_4(at + 48), to);
    return from + (uint32_t)-vaddvq_u32(vaddq_u32(vaddq_u32(a, b), vaddq_u32(c, d)));
}

ALWAYS size_t below(const uint8_t *bytes, int width, uint64_t offset, int tier) {
    if (tier == KMAP_TIER_NONE || width == BYTES_8) return halve(bytes, width, 0, BLOCK, offset);
    if (width == BYTES_1) return below_1(bytes, (uint8_t)offset);
    return width == BYTES_2 ? below_2(bytes, (uint16_t)offset) : below_4(bytes, (uint32_t)offset);
}

#elif defined(KMAP_SSE)

ALWAYS __m128i load(const uint8_t *bytes) { return _mm_loadu_si128((const __m128i *)bytes); }

// The place of the first bit set, 64 for none.
ALWAYS size_t first_bit(uint64_t bits) { return bits ? (size_t)__builtin_ctzll(bits) : 64; }

// SSE2 and AVX2 have only signed compares. A lane is not below the offset where the maximum of
// the 2 is the lane.
ALWAYS size_t below_1(const uint8_t *bytes, uint8_t offset) {
    const __m128i to = _mm_set1_epi8((char)offset);
    uint64_t reached = 0;
    for (int i = 0; i < 4; i++) {
        __m128i x = load(bytes + 16 * i);
        reached |= (uint64_t)(uint32_t)_mm_movemask_epi8(_mm_cmpeq_epi8(_mm_max_epu8(x, to), x)) << (16 * i);
    }
    return first_bit(reached);
}

// SSE2 has no unsigned maximum of 16 bits. A lane is not below the offset where the saturated
// difference is 0.
ALWAYS __m128i reached_2(const uint8_t *bytes, __m128i to) {
    const __m128i zero = _mm_setzero_si128();
    return _mm_packs_epi16(_mm_cmpeq_epi16(_mm_subs_epu16(to, load(bytes)), zero),
                           _mm_cmpeq_epi16(_mm_subs_epu16(to, load(bytes + 16)), zero));
}

ALWAYS size_t below_2(const uint8_t *bytes, uint16_t offset) {
    const __m128i to = _mm_set1_epi16((short)offset);
    uint64_t reached = 0;
    for (int i = 0; i < 4; i++)
        reached |= (uint64_t)(uint32_t)_mm_movemask_epi8(reached_2(bytes + 32 * i, to)) << (16 * i);
    return first_bit(reached);
}

// Down to 16 ids by halving, then all 16 at once, with the top bits flipped for a signed compare.
ALWAYS size_t below_4(const uint8_t *bytes, uint32_t offset) {
    size_t from = offset_at(bytes, BYTES_4, 31) < offset ? 32 : 0;
    from += offset_at(bytes, BYTES_4, from + 15) < offset ? 16 : 0;
    const __m128i top = _mm_set1_epi32((int)0x80000000u), to = _mm_xor_si128(_mm_set1_epi32((int)offset), top);
    const uint8_t *at = bytes + 4 * from;
    __m128i a = _mm_cmpgt_epi32(to, _mm_xor_si128(load(at), top));
    __m128i b = _mm_cmpgt_epi32(to, _mm_xor_si128(load(at + 16), top));
    __m128i c = _mm_cmpgt_epi32(to, _mm_xor_si128(load(at + 32), top));
    __m128i d = _mm_cmpgt_epi32(to, _mm_xor_si128(load(at + 48), top));
    __m128i lanes = _mm_packs_epi16(_mm_packs_epi32(a, b), _mm_packs_epi32(c, d));
    return from + first_bit(~(uint64_t)(uint32_t)_mm_movemask_epi8(lanes));
}

KMAP_AVX2
static inline __m256i load_wide(const uint8_t *bytes) { return _mm256_loadu_si256((const __m256i *)bytes); }

KMAP_AVX2
static size_t below_1_avx2(const uint8_t *bytes, uint8_t offset) {
    const __m256i to = _mm256_set1_epi8((char)offset);
    __m256i x = load_wide(bytes), y = load_wide(bytes + 32);
    uint64_t low = (uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(_mm256_max_epu8(x, to), x));
    uint64_t high = (uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi8(_mm256_max_epu8(y, to), y));
    return first_bit(low | high << 32);
}

// 2 bits to an id, 32 ids to a mask.
KMAP_AVX2
static size_t below_2_avx2(const uint8_t *bytes, uint16_t offset) {
    const __m256i to = _mm256_set1_epi16((short)offset);
    for (size_t from = 0; from < BLOCK; from += 32) {
        __m256i x = load_wide(bytes + 2 * from), y = load_wide(bytes + 2 * from + 32);
        uint64_t low = (uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi16(_mm256_max_epu16(x, to), x));
        uint64_t high = (uint32_t)_mm256_movemask_epi8(_mm256_cmpeq_epi16(_mm256_max_epu16(y, to), y));
        uint64_t reached = low | high << 32;
        if (reached) return from + first_bit(reached) / 2;
    }
    return BLOCK;
}

ALWAYS size_t below(const uint8_t *bytes, int width, uint64_t offset, int tier) {
    if (tier == KMAP_TIER_NONE || width == BYTES_8) return halve(bytes, width, 0, BLOCK, offset);
    if (width == BYTES_4) return below_4(bytes, (uint32_t)offset);
    if (tier >= KMAP_TIER_AVX2)
        return width == BYTES_1 ? below_1_avx2(bytes, (uint8_t)offset) : below_2_avx2(bytes, (uint16_t)offset);
    return width == BYTES_1 ? below_1(bytes, (uint8_t)offset) : below_2(bytes, (uint16_t)offset);
}

#else

ALWAYS size_t below(const uint8_t *bytes, int width, uint64_t offset, int tier) {
    (void)tier;
    return halve(bytes, width, 0, BLOCK, offset);
}

#endif

static const uint64_t widest[] = {UINT8_MAX, UINT16_MAX, UINT32_MAX, UINT64_MAX};

// The place of the id, or -1. It is not below the first id of the block. An offset too wide for
// the block is not searched for.
ALWAYS int64_t index_in(const kmap_packed_ids *p, size_t block, int64_t id, int tier) {
    const uint64_t offset = (uint64_t)id - (uint64_t)p->firsts[block];
    const int width = block_width(p, block);
    const uint8_t *bytes = block_bytes(p, block);
    const size_t k = offset > widest[width] ? BLOCK : below(bytes, width, offset, tier);
    return k < BLOCK && offset_at(bytes, width, k) == offset ? (int64_t)(block * BLOCK + k) : -1;
}

// MARK: between blocks

// The number of ascending `numbers` not above the id.
ALWAYS size_t not_past(const int64_t *numbers, size_t count, int64_t id) {
    const int64_t *base = numbers;
    if (count == 0) return 0;
    while (count > 1) {
        size_t half = count / 2;
        base = base[half] <= id ? base + half : base;
        count -= half;
    }
    return (size_t)(base - numbers) + (base[0] <= id);
}

ALWAYS int holds(const kmap_packed_ids *p, size_t block, int64_t id) {
    return block < p->blocks && p->firsts[block] <= id && (block + 1 == p->blocks || id < p->firsts[block + 1]);
}

int64_t kmap_packed_block(const kmap_packed_ids *packed, int64_t id, size_t near) {
    if (holds(packed, near, id)) return (int64_t)near;
    if (near < packed->blocks && holds(packed, near + 1, id)) return (int64_t)near + 1;
    size_t fences = not_past(packed->fences, packed->count_fences, id);
    if (fences == 0) return -1;
    size_t start = (fences - 1) * BLOCK;
    size_t left = packed->blocks - start < BLOCK ? packed->blocks - start : BLOCK;
    return (int64_t)(start + not_past(packed->firsts + start, left, id)) - 1;
}

int64_t kmap_packed_index(const kmap_packed_ids *packed, int64_t id) {
    const int64_t block = kmap_packed_block(packed, id, 0);
    return block < 0 ? -1 : index_in(packed, (size_t)block, id, kmap_vector_tier());
}

// Each step halves all the searches, without a branch on the ids, and prefetches the places for the
// next step, so that the cache misses overlap.
static void group(const kmap_packed_ids *p, const int64_t *ids, size_t lanes, int tier, int64_t *out) {
    const int64_t *base[LANES];
    size_t block[LANES];
    for (size_t j = 0; j < lanes; j++) base[j] = p->fences;
    // No prefetch, as the fences stay in the cache.
    for (size_t length = p->count_fences; length > 1;) {
        const size_t half = length / 2;
        for (size_t j = 0; j < lanes; j++) base[j] = base[j][half] <= ids[j] ? base[j] + half : base[j];
        length -= half;
    }
    // All the searches have windows of 1 size. That of the last fence is moved back to end with
    // the last block. An id below all stays at the first block.
    const size_t window = p->blocks < BLOCK ? p->blocks : BLOCK, last = p->blocks - window;
    for (size_t j = 0; j < lanes; j++) {
        const size_t start = (size_t)(base[j] - p->fences) * BLOCK;
        base[j] = p->firsts + (start < last ? start : last);
        __builtin_prefetch(base[j] + window / 2);
    }
    for (size_t length = window; length > 1;) {
        const size_t half = length / 2;
        length -= half;
        for (size_t j = 0; j < lanes; j++) {
            base[j] = base[j][half] <= ids[j] ? base[j] + half : base[j];
            // The last 8 are in 1 or 2 lines, fetched already except at the start of the window.
            if (length > 8) __builtin_prefetch(base[j] + length / 2);
        }
    }
    for (size_t j = 0; j < lanes; j++) {
        block[j] = (size_t)(base[j] - p->firsts);
        __builtin_prefetch(p->spots + block[j]);
    }
    for (size_t j = 0; j < lanes; j++) {
        // The first and the last line of the block. With `bytes` aligned to a line of 64 bytes,
        // these are all the lines of a block with offsets of 1 or 2 bytes.
        const uint8_t *bytes = block_bytes(p, block[j]);
        __builtin_prefetch(bytes);
        __builtin_prefetch(bytes + ((size_t)SPOT_BYTES << block_width(p, block[j])) - 1);
    }
    for (size_t j = 0; j < lanes; j++) out[j] = base[j][0] <= ids[j] ? index_in(p, block[j], ids[j], tier) : -1;
}

// Whether ids[i] is 1 above the id before it. INT64_MAX + 1 would overflow.
static inline int follows(const int64_t *ids, size_t i) {
    return i > 0 && ids[i - 1] != INT64_MAX && ids[i] == ids[i - 1] + 1;
}

static inline int follows_to(const int64_t *ids, size_t i, size_t count) { return i < count && follows(ids, i); }

// In place of a result, while the id is not searched for yet.
enum { UNSETTLED = -2 };

// Searches for the ids in `heads` and writes the results to the places in `where`.
static void flush(const kmap_packed_ids *p, const int64_t *heads, const size_t *where, size_t *held, int tier,
                  int64_t *out) {
    if (*held == 0) return;
    int64_t found[LANES];
    group(p, heads, *held, tier, found);
    for (size_t j = 0; j < *held; j++) out[where[j]] = found[j];
    *held = 0;
}

void kmap_packed_find(const kmap_packed_ids *packed, const int64_t *ids, size_t count, int64_t *out) {
    if (packed->count == 0) {
        for (size_t i = 0; i < count; i++) out[i] = -1;
        return;
    }
    // The nodes of a way are often numbered in a row. Only the first id of a row is searched for,
    // as the next one is right after it or missing.
    const int tier = kmap_vector_tier();
    int64_t heads[LANES];
    size_t where[LANES], held = 0;
    for (size_t i = 0; i < count; i++) {
        if (follows(ids, i)) continue;
        heads[held] = ids[i];
        where[held] = i;
        if (++held == LANES) flush(packed, heads, where, &held, tier, out);
    }
    flush(packed, heads, where, &held, tier, out);
    size_t checked = 0;
    for (size_t i = 1; i < count; i++) {
        if (!follows(ids, i)) continue;
        const int64_t before = out[i - 1];
        if (before >= 0) {
            const size_t at = (size_t)before + 1;
            if (i >= checked) {
                // The ids ascend, so a row with its last id in place is all in place.
                for (checked = i + 1; follows_to(ids, checked, count);) checked++;
                const size_t last = at + (checked - 1 - i);
                if (last < packed->count && id_at(packed, last) == ids[checked - 1]) {
                    for (size_t k = i; k < checked; k++) out[k] = (int64_t)(at + (k - i));
                    i = checked - 1;
                    continue;
                }
            }
            out[i] = at < packed->count && id_at(packed, at) == ids[i] ? (int64_t)at : -1;
            continue;
        }
        // The id before it is missing or UNSETTLED, so this one is searched for too. A wait for the
        // result of the one before would take a pass per id in a missing row.
        out[i] = UNSETTLED;
        heads[held] = ids[i];
        where[held] = i;
        if (++held == LANES) flush(packed, heads, where, &held, tier, out);
    }
    flush(packed, heads, where, &held, tier, out);
}
