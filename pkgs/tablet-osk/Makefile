CC ?= cc
CFLAGS ?= -O2 -Wall -Wextra -std=c11 $(shell pkg-config --cflags libevdev)
LDLIBS ?= $(shell pkg-config --libs libevdev)

all: tablet-osk

tablet-osk: main.c
	$(CC) $(CFLAGS) -o $@ main.c $(LDLIBS)

clean:
	rm -f tablet-osk

.PHONY: all clean
