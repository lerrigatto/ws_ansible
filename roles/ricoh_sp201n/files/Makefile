# Ricoh SP 201N DDST driver for CUPS on macOS and Linux.
PRINTER_URI ?= socket://192.168.1.99:9100
QUEUE       ?= Ricoh_SP_201N
CFLAGS      ?= -O2 -Wall -Wextra
UNAME       := $(shell uname -s)

ifeq ($(UNAME),Darwin)
JBIG_PREFIX ?= $(shell brew --prefix jbigkit)
JBIG_CFLAGS := -I$(JBIG_PREFIX)/include
# Static: the CUPS sandbox cannot load Homebrew libraries.
JBIG_LIBS   := $(JBIG_PREFIX)/lib/libjbig.a
FILTER_DIR  := /Library/Printers/Ricoh/filter
FILTER_REF  := $(FILTER_DIR)/rastertosp201n
ROOT_GROUP  := wheel
CFLAGS      += -Wno-deprecated-declarations
else
JBIG_LIBS   := -ljbig
FILTER_DIR  := $(shell cups-config --serverbin 2>/dev/null || echo /usr/lib/cups)/filter
FILTER_REF  := rastertosp201n
ROOT_GROUP  := root
endif

all: rastertosp201n ricoh-sp201n.ppd

rastertosp201n: rastertosp201n.c
	$(CC) $(CFLAGS) $(JBIG_CFLAGS) -o $@ $< $(JBIG_LIBS) -lcupsimage -lcups

ricoh-sp201n.ppd: ricoh-sp201n.ppd.in
	sed 's#@FILTER@#$(FILTER_REF)#' $< > $@

# Run "make" first, then "sudo make install".
install:
	install -d -o root -g $(ROOT_GROUP) -m 755 $(FILTER_DIR)
	install -o root -g $(ROOT_GROUP) -m 755 rastertosp201n $(FILTER_DIR)/rastertosp201n
	lpadmin -p $(QUEUE) -D "Ricoh SP 201N" -v $(PRINTER_URI) -P ricoh-sp201n.ppd -o printer-is-shared=false -E

uninstall:
	-lpadmin -x $(QUEUE)
	rm -f $(FILTER_DIR)/rastertosp201n

clean:
	rm -f rastertosp201n ricoh-sp201n.ppd

.PHONY: all install uninstall clean
