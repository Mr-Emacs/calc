CC      := odin
LDFLAGS := -extra-linker-flags:"-lreadline -lgmp"
PREFIX  ?= /usr/local
BINDIR  ?= $(PREFIX)/bin
MANDIR  ?= $(PREFIX)/share/man/man1

all: calc

calc: main.odin
	$(CC) build main.odin -file -out:calc $(LDFLAGS)

install: calc
	install -Dm755 calc $(BINDIR)/calc
	install -Dm644 calc.1 $(MANDIR)/calc.1
	gzip -f $(MANDIR)/calc.1

uninstall:
	rm -f $(BINDIR)/calc
	rm -f $(MANDIR)/calc.1.gz

clean:
	rm -f calc

.PHONY: all install uninstall clean
