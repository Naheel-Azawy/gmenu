PREFIX    = /usr/local
BINPREFIX = $(DESTDIR)$(PREFIX)/bin
ICONSDIR  = $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/actions

SRC = $(shell find ./src -name '*.vala') \
	./build/style.vala                   \
	./build/shell_lib.vala

# Release: optimise for size, drop the unwind tables (C has no exceptions),
# let the linker drop unused code, strip, and skip GLib's runtime type checks
# of casts. g_return_if_fail() checks stay: they report real bugs.
# `make DEBUG=1' builds unoptimised with debug symbols.
ifdef DEBUG
CFLAGS = -X -O0 -X -g
else
CFLAGS = -X -Os -X -fno-asynchronous-unwind-tables \
	-X -ffunction-sections -X -fdata-sections      \
	-X -Wl,--gc-sections -X -Wl,--as-needed -X -s  \
	-X -DG_DISABLE_CAST_CHECKS
endif

FLAGS =                 \
	$(CFLAGS)           \
	-X -w               \
	--pkg posix         \
	--pkg gtk4          \
	--pkg gtk4-x11      \
	--pkg x11           \
	--pkg gee-0.8       \
	--pkg json-glib-1.0

all: ./build/gmenu

./build/style.vala: ./src/style.css
	mkdir -p ./build
	printf 'const string CSS = """\n'        > ./build/style.vala
	cat ./src/style.css                     >> ./build/style.vala
	printf '""";\n'                         >> ./build/style.vala

./build/shell_lib.vala: ./src/shell/gmenu-lib.sh
	mkdir -p ./build
	printf 'const string SHELL_LIB = """\n'  > ./build/shell_lib.vala
	cat ./src/shell/gmenu-lib.sh            >> ./build/shell_lib.vala
	printf '""";\n'                         >> ./build/shell_lib.vala

./build/gmenu: $(SRC)
	valac $(FLAGS) $(SRC) -o ./build/gmenu

C: $(SRC)
	valac $(FLAGS) $(SRC) -C

install: ./build/gmenu
	mkdir -p $(BINPREFIX) $(ICONSDIR)
	cp -f ./build/gmenu   $(BINPREFIX)/
	cp -f ./icons/*.svg   $(ICONSDIR)/

uninstall:
	rm -f $(BINPREFIX)/gmenu
	cd ./icons && for f in *.svg; do rm -f $(ICONSDIR)/$$f; done

clean:
	find ./src -name '*.c' -exec rm '{}' \;
	rm -rf ./build

.PHONY: all install uninstall clean C
