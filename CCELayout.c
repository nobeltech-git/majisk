#include "CCELayout.h"
#include <stdlib.h>

// Displaced items first look for a gap at most this far away (squared distance, in cells).
#define NEARBY_DISTANCE 2

bool cce_overlap(CCERect a, CCERect b) {
	return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

int cce_row_count(const CCERect *items, int count) {
	int rows = 0;
	for (int i = 0; i < count; i++) {
		if (items[i].y != CCE_UNPLACED && items[i].y + items[i].h > rows) rows = items[i].y + items[i].h;
	}
	return rows;
}

static int clampi(int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); }

// Is `r` clear of every other placed item? With lockedOnly, items that may still move are ignored.
static bool is_free(CCERect r, const CCERect *items, const bool *locked, int count, int self, bool lockedOnly) {
	for (int i = 0; i < count; i++) {
		if (i == self || items[i].y == CCE_UNPLACED || (lockedOnly && !locked[i])) continue;
		if (cce_overlap(r, items[i])) return false;
	}
	return true;
}

static bool find_nearby(CCERect *r, const CCERect *items, const bool *locked, int count, int self, int columns, int rows) {
	CCERect best = *r;
	int bestDistance = NEARBY_DISTANCE + 1;
	for (int y = r->y > 2 ? r->y - 2 : 0; y <= r->y + 2 && y + r->h <= rows; y++) { // never opens a new row
		for (int x = 0; x + r->w <= columns; x++) {
			int dx = x - r->x, dy = y - r->y, distance = dx * dx + dy * dy;
			if (distance >= bestDistance) continue;
			CCERect candidate = {x, y, r->w, r->h};
			if (!is_free(candidate, items, locked, count, self, false)) continue;
			best = candidate;
			bestDistance = distance;
		}
	}
	*r = best;
	return bestDistance <= NEARBY_DISTANCE;
}

static void compact_rows(CCERect *items, int count) {
	for (int y = cce_row_count(items, count) - 1; y >= 0; y--) {
		bool used = false;
		for (int i = 0; i < count && !used; i++) used = y >= items[i].y && y < items[i].y + items[i].h;
		if (used) continue;
		for (int i = 0; i < count; i++) if (items[i].y > y) items[i].y--;
	}
}

void cce_resolve(CCERect *items, int count, int columns, int anchor, const CCERect *vacated, bool compact) {
	if (count <= 0 || columns <= 0) return;
	bool *locked = calloc((size_t)count, sizeof(bool));
	int *order = malloc((size_t)count * sizeof(int));
	if (!locked || !order) { free(locked); free(order); return; }

	int placed = 0;
	for (int i = 0; i < count; i++) {
		items[i].w = clampi(items[i].w, 1, columns);
		if (items[i].h < 1) items[i].h = 1;
		items[i].x = clampi(items[i].x, 0, columns - items[i].w);
		if (items[i].y < 0) { items[i].y = CCE_UNPLACED; continue; }
		// Insertion sort into reading order.
		int j = placed++;
		for (; j > 0; j--) {
			CCERect p = items[order[j - 1]];
			if (p.y < items[i].y || (p.y == items[i].y && p.x <= items[i].x)) break;
			order[j] = order[j - 1];
		}
		order[j] = i;
	}

	int rows = cce_row_count(items, count);
	if (anchor >= 0 && anchor < count && items[anchor].y != CCE_UNPLACED) locked[anchor] = true;

	for (int k = 0; k < placed; k++) {
		int i = order[k];
		if (locked[i]) continue;
		CCERect r = items[i];
		if (!is_free(r, items, locked, count, i, true) && !find_nearby(&r, items, locked, count, i, columns, rows)) {
			CCERect swap = vacated ? (CCERect){vacated->x, vacated->y, r.w, r.h} : r;
			if (vacated && vacated->x + r.w <= columns && r.w <= vacated->w && r.h <= vacated->h && is_free(swap, items, locked, count, i, false)) {
				r = swap;
			} else {
				// Push straight down; anything in the way is pushed in turn.
				do r.y++; while (!is_free(r, items, locked, count, i, true));
			}
		}
		items[i] = r;
		locked[i] = true;
	}

	for (int i = 0; i < count; i++) {
		if (items[i].y != CCE_UNPLACED) continue;
		for (int y = 0; items[i].y == CCE_UNPLACED; y++) {
			for (int x = 0; x + items[i].w <= columns; x++) {
				CCERect r = {x, y, items[i].w, items[i].h};
				if (is_free(r, items, locked, count, i, false)) { items[i] = r; break; }
			}
		}
	}

	if (compact) compact_rows(items, count);
	free(locked);
	free(order);
}

int cce_allowed_sizes(int nw, int nh, int columns, int outW[CCE_MAX_SIZES], int outH[CCE_MAX_SIZES]) {
	static const int table[][1 + CCE_MAX_SIZES][2] = {
		{{1, 1}, {1, 1}, {2, 1}, {2, 2}},         // toggles and buttons
		{{1, 2}, {1, 2}, {1, 3}, {2, 2}},         // sliders
		{{2, 1}, {2, 1}, {4, 1}},                 // Focus
		{{2, 2}, {2, 2}, {4, 2}},                 // Now Playing
	};
	int n = 0;
	for (unsigned t = 0; t < sizeof(table) / sizeof(table[0]); t++) {
		if (table[t][0][0] != nw || table[t][0][1] != nh) continue;
		for (int i = 1; i <= CCE_MAX_SIZES && table[t][i][0]; i++) {
			if (table[t][i][0] > columns) continue;
			outW[n] = table[t][i][0];
			outH[n++] = table[t][i][1];
		}
	}
	if (!n) { outW[0] = nw; outH[0] = nh; n = 1; }
	return n;
}

int cce_nearest_size(double w, double h, const int *ws, const int *hs, int count) {
	int best = 0;
	double bestDistance = 1e9;
	for (int i = 0; i < count; i++) {
		double dw = w - ws[i], dh = h - hs[i], d = dw * dw + dh * dh;
		if (d < bestDistance) { bestDistance = d; best = i; }
	}
	return best;
}
