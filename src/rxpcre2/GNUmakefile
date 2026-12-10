# GNUmakefile -- rxpcre2, the native library of the ooRexx PCRE2 class
# (../pcre2.cls), for Windows (MinGW-w64 gcc, as in MSYS2) and Linux (gcc).
#
#   all       build the library: rxpcre2.dll (Windows; PCRE2 and the C++
#             runtime linked in, so it needs nothing but Windows itself) or
#             librxpcre2.so (Linux; PCRE2 is the system's libpcre2-8)
#   test      run the ooRexx and Python tests (test-pcre2.rex and
#             test_pcre2lib.py), the library found here
#   install   copy the library to LIBDIR; on Windows also libpcre2-8-0.dll,
#             which ../pcre2lib.py loads (PCRE2_LIBRARY, or the PATH)
#   clean     remove what all builds
#
# Variables, from the environment or the command line (make VAR=value):
#   OOREXX_HOME   the ooRexx installation.  Windows: the directory of
#                 rexx.exe, with api\ in it.  Default: that of the rexx on
#                 the PATH.  Linux: only used if oorexx-config is not on the
#                 PATH; then headers are in $(OOREXX_HOME)/include.
#                 Default: the parent of the directory of the rexx on PATH.
#   OOREXX_CFLAGS where oorexxapi.h is (-I...); default from the above
#   PCRE2_CFLAGS, PCRE2_LIBS
#                 how to compile with and link PCRE2.  Windows default: the
#                 static libpcre2-8.a of the compiler's own MinGW tree.
#                 Linux default: pkg-config libpcre2-8 (package libpcre2-dev
#                 on Debian and Ubuntu, pcre2-devel on Fedora).
#   LIBDIR        where install puts the library.  Windows default:
#                 OOREXX_HOME (rexx.exe looks in its own directory).  Linux
#                 default: /usr/local/lib (then run ldconfig as root).
#   PYTHON        the Python for test; default python3, else python
#   REXX          the ooRexx for test; default rexx
#   CXX           the C++ compiler; default g++
#
# Run it from a POSIX shell (Git Bash, MSYS2 or Linux).  On Windows put
# MinGW's bin first on the PATH (export PATH=/c/msys64/mingw64/bin:$PATH);
# MinGW gcc fails silently under PowerShell.
#
# Requires: GNU make, gcc/g++, ooRexx 5.0 or later (its api headers),
# PCRE2 10.34 or later.  Other systems than Windows and Linux are refused.
#
# Written by Claude (Opus 5.5), 9 Dec 2026, for Seymour J. Metz (Shmuel).

CXX      ?= g++
REXX     ?= rexx
PYTHON   ?= $(shell command -v python3 >/dev/null 2>&1 && echo python3 || echo python)
CXXFLAGS ?= -O2 -Wall -Wextra
CXXFLAGS += -fno-exceptions -fno-rtti
HERE     := $(shell pwd)# this directory as the shell writes it (/c/... in MSYS2)

ifeq ($(OS),Windows_NT)
  SYSTEM := Windows
else
  SYSTEM := $(shell uname -s)
endif

ifeq ($(SYSTEM),Windows)
  LIB          := rxpcre2.dll
  OOREXX_HOME  ?= $(shell dirname "$$(command -v rexx)" 2>/dev/null)
  OOREXX_CFLAGS ?= -I"$(OOREXX_HOME)/api"
  PCRE2_CFLAGS ?= -DPCRE2_STATIC
  PCRE2_LIBS   ?= -Wl,-Bstatic -lpcre2-8 -Wl,-Bdynamic
  LDFLAGS      += -shared -static-libgcc -static-libstdc++
  LIBDIR       ?= $(OOREXX_HOME)
  PCRE2_DLL    := $(shell dirname "$$(command -v $(CXX))" 2>/dev/null)/libpcre2-8-0.dll
  TESTENV      := PATH="$(HERE):$$PATH" PCRE2_LIBRARY="$(PCRE2_DLL)"
else ifeq ($(SYSTEM),Linux)
  LIB          := librxpcre2.so
  OOREXX_HOME  ?= $(shell dirname "$$(dirname "$$(command -v rexx)")" 2>/dev/null)
  OOREXX_CFLAGS ?= $(shell oorexx-config --cflags 2>/dev/null || echo -I$(OOREXX_HOME)/include)
  PCRE2_CFLAGS ?= $(shell pkg-config --cflags libpcre2-8 2>/dev/null)
  PCRE2_LIBS   ?= $(shell pkg-config --libs libpcre2-8 2>/dev/null || echo -lpcre2-8)
  CXXFLAGS     += -fPIC -fvisibility=hidden
  LDFLAGS      += -shared
  LIBDIR       ?= /usr/local/lib
  TESTENV      := LD_LIBRARY_PATH="$(HERE)$${LD_LIBRARY_PATH:+:$$LD_LIBRARY_PATH}"
else
  $(error rxpcre2 builds on Windows and Linux; this system is $(SYSTEM))
endif

.PHONY: all test install clean

all: $(LIB)

$(LIB): rxpcre2.cpp
	$(CXX) $(CXXFLAGS) $(OOREXX_CFLAGS) $(PCRE2_CFLAGS) -o $@ $< $(LDFLAGS) $(PCRE2_LIBS)

test: $(LIB)
	cd .. && $(TESTENV) $(REXX) rxpcre2/test-pcre2.rex
	cd .. && $(TESTENV) $(PYTHON) -I rxpcre2/test_pcre2lib.py

install: $(LIB)
	mkdir -p "$(LIBDIR)"
	cp $(LIB) "$(LIBDIR)/"
ifeq ($(SYSTEM),Windows)
	cp "$(PCRE2_DLL)" "$(LIBDIR)/"
endif
	@echo "installed $(LIB) in $(LIBDIR)"

clean:
	rm -f $(LIB)
