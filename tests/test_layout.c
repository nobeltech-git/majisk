#include "CCELayout.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures;
#define CHECK(c) do { if (!(c)) { printf("FAIL %s:%d  %s\n", __func__, __LINE__, #c); failures++; } } while (0)
static bool at(CCERect r, int x, int y) { return r.x == x && r.y == y; }

static bool valid(const CCERect *r, int n, int cols) {
	for (int i = 0; i < n; i++) {
		if (r[i].x < 0 || r[i].y < 0 || r[i].x + r[i].w > cols) return false;
		for (int j = i + 1; j < n; j++) if (cce_overlap(r[i], r[j])) return false;
	}
	return true;
}

// Stock layout: connectivity, now playing, lock, mirror, brightness, volume, focus, 4 buttons
static const CCERect stock[] = {{0,0,2,2},{2,0,2,2},{0,2,1,1},{1,2,1,1},{2,2,1,2},{3,2,1,2},{0,3,2,1},{0,4,1,1},{1,4,1,1},{2,4,1,1},{3,4,1,1}};
enum { N = sizeof(stock) / sizeof(stock[0]) };

static void stable(void) {
	CCERect r[N]; memcpy(r, stock, sizeof r);
	cce_resolve(r, N, 4, -1, NULL, true);
	CHECK(!memcmp(r, stock, sizeof r));
}
static void swaps_far(void) {
	CCERect r[N]; memcpy(r, stock, sizeof r);
	CCERect old = r[2]; r[2].x = 3; r[2].y = 4; // orientation lock onto the last button
	cce_resolve(r, N, 4, 2, &old, true);
	CHECK(valid(r, N, 4)); CHECK(at(r[2], 3, 4)); CHECK(at(r[10], 0, 2));
}
static void swaps_big(void) {
	CCERect r[N]; memcpy(r, stock, sizeof r);
	CCERect old = r[0]; r[0].x = 2;
	cce_resolve(r, N, 4, 0, &old, true);
	CHECK(valid(r, N, 4)); CHECK(at(r[0], 2, 0)); CHECK(at(r[1], 0, 0));
}
static void resize_pushes_down(void) {
	CCERect r[N]; memcpy(r, stock, sizeof r);
	r[7].w = 2; r[7].h = 2;
	cce_resolve(r, N, 4, 7, NULL, true);
	CHECK(valid(r, N, 4)); CHECK(at(r[7], 0, 4)); CHECK(at(r[0], 0, 0)); CHECK(cce_row_count(r, N) == 7 || cce_row_count(r, N) == 6);
}
static void unplaced_fills_gap(void) {
	CCERect r[] = {{0,0,1,1},{2,0,2,1},{0,-1,1,1},{0,-1,2,1}};
	cce_resolve(r, 4, 4, -1, NULL, true);
	CHECK(at(r[2], 1, 0)); CHECK(at(r[3], 0, 1));
}
static void compacts(void) {
	CCERect r[] = {{0,0,1,1},{3,5,1,2}};
	cce_resolve(r, 2, 4, 1, NULL, false); CHECK(at(r[1], 3, 5));
	cce_resolve(r, 2, 4, -1, NULL, true); CHECK(at(r[1], 3, 1));
}
static void clamps(void) {
	CCERect r[] = {{3,0,2,1},{9,0,9,0}};
	cce_resolve(r, 2, 4, -1, NULL, true);
	CHECK(valid(r, 2, 4)); CHECK(r[0].x == 2); CHECK(r[1].w == 4);
	cce_resolve(r, 0, 4, -1, NULL, true);
}
static void sizes(void) {
	int w[CCE_MAX_SIZES], h[CCE_MAX_SIZES];
	CHECK(cce_allowed_sizes(1, 1, 4, w, h) == 3); CHECK(w[0] == 1 && h[0] == 1);
	CHECK(cce_nearest_size(1.8, 1.2, w, h, 3) == 1); CHECK(cce_nearest_size(1.9, 1.9, w, h, 3) == 2);
	CHECK(cce_allowed_sizes(4, 3, 4, w, h) == 1); CHECK(w[0] == 4 && h[0] == 3);
	CHECK(cce_allowed_sizes(2, 2, 3, w, h) == 1);
}
static void fuzz(void) {
	srand(7);
	for (int t = 0; t < 200000; t++) {
		int cols = 2 + rand() % 7, n = 1 + rand() % 20, a = rand() % (n + 1) - 1;
		CCERect r[20], old = {rand() % cols, rand() % 9, 1 + rand() % 2, 1 + rand() % 2};
		for (int i = 0; i < n; i++) r[i] = (CCERect){rand() % cols, rand() % 10 - 1, 1 + rand() % 4, 1 + rand() % 3};
		CCERect want = a >= 0 ? r[a] : old;
		cce_resolve(r, n, cols, a, rand() % 2 ? &old : NULL, false);
		if (!valid(r, n, cols)) { CHECK(!"overlap"); return; }
		if (a >= 0 && want.y >= 0 && r[a].y != want.y) { CHECK(!"anchor moved"); return; }
		cce_resolve(r, n, cols, -1, NULL, true);
		CCERect again[20]; memcpy(again, r, sizeof r);
		cce_resolve(again, n, cols, -1, NULL, true);
		if (!valid(r, n, cols) || memcmp(again, r, (size_t)n * sizeof *r)) { CHECK(!"not idempotent"); return; }
	}
}
int main(void) {
	stable(); swaps_far(); swaps_big(); resize_pushes_down(); unplaced_fills_gap(); compacts(); clamps(); sizes(); fuzz();
	if (failures) printf("%d failed\n", failures); else puts("all layout tests passed");
	return failures != 0;
}
