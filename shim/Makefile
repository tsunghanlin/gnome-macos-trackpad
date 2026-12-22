CC      ?= gcc
CFLAGS  ?= -Wall -Wextra -Werror -O2 -fPIC
LDFLAGS ?= -shared -Wl,--version-script=versions.map
LIBS    ?= -ldl -lpthread

PREFIX  ?= $(HOME)/.local
LIBDIR  ?= $(PREFIX)/lib
TARGET  := libenable-3fg-drag.so

.PHONY: all install uninstall clean

all: $(TARGET)

$(TARGET): enable_3fg_drag.c versions.map
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ enable_3fg_drag.c $(LIBS)

install: $(TARGET)
	install -Dm755 $(TARGET) $(LIBDIR)/$(TARGET)

uninstall:
	rm -f $(LIBDIR)/$(TARGET)

clean:
	rm -f $(TARGET)
