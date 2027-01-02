// Grid layout engine. Plain C with no Apple dependencies, so it can be tested anywhere.
#pragma once
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

#define CCE_UNPLACED (-1)
#define CCE_MAX_SIZES 4

typedef struct {
	int x, y, w, h; // y == CCE_UNPLACED: no position yet, goes to the first gap that fits
} CCERect;

bool cce_overlap(CCERect a, CCERect b);

// Resolves every overlap in place.
//   anchor:  index of the item that must stay exactly where it is, or -1
//   vacated: area the anchor left behind (displaced items may swap into it), or NULL
//   compact: drop rows that hold nothing
void cce_resolve(CCERect *items, int count, int columns, int anchor, const CCERect *vacated, bool compact);

int cce_row_count(const CCERect *items, int count);

// Sizes offered by the resize handle, natural size first. Returns how many were written.
int cce_allowed_sizes(int naturalW, int naturalH, int columns, int outW[CCE_MAX_SIZES], int outH[CCE_MAX_SIZES]);

// Index of the allowed size closest to a size measured in (fractional) cells.
int cce_nearest_size(double w, double h, const int *ws, const int *hs, int count);

#ifdef __cplusplus
}
#endif
