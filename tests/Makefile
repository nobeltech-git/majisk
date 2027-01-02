test: test_layout
	./test_layout

test_layout: test_layout.c ../CCELayout.c ../CCELayout.h
	$(CC) -std=c11 -g -Wall -Wextra -Werror -fsanitize=address,undefined -I.. -o $@ test_layout.c ../CCELayout.c

.PHONY: test
