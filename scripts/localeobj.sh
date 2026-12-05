#!/bin/sh
# Ask the SHIPPED object, not a re-derivation: if __HAVE_LOCALE_INFO__ was
# defined when locale.c was compiled, lib_a-locale.o must reference
# __numeric_load_locale.  A fresh compile with the wrong -I answers a
# different question -- that is how I got this wrong a moment ago.
set -u
BU=/home/dennis/bu-ppc-install/bin
A=/gg/ppc-warpos/newlib/lib/libcwos.a
W=/mnt/d/tmp/localeobj; rm -rf $W; mkdir -p $W; cd $W || exit 1
$BU/ppc-warpos-ar x "$A" lib_a-locale.o lib_a-lnumeric.o 2>/dev/null

echo "=== lib_a-locale.o: does it CALL the loaders? ==="
$BU/ppc-warpos-nm lib_a-locale.o 2>/dev/null | grep -iE 'load_locale|set_ctype' | sed 's/^/  /' || echo "  no *_load_locale reference at all"

echo
echo "=== lib_a-lnumeric.o: what does it define and need? ==="
$BU/ppc-warpos-nm lib_a-lnumeric.o 2>/dev/null | sed 's/^/  /'

echo
echo "=== and with the build's OWN include flags, is __HAVE_LOCALE_INFO__ set? ==="
export PATH=$PATH:/gg/bin
T=/mnt/d/tmp/newlib-rel-build/targ-include
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
cat > p.c <<'CEOF'
#include <newlib.h>
#include <sys/config.h>
#ifdef __HAVE_LOCALE_INFO__
#error LOCALE_INFO_DEFINED
#endif
#ifdef _MB_CAPABLE
#error MB_CAPABLE_DEFINED
#endif
CEOF
ppc-morphos-gcc --specs=warpup -I$T -I$S/newlib/libc/include -c p.c -o p.o 2>pe.txt
grep -oE 'LOCALE_INFO_DEFINED|MB_CAPABLE_DEFINED' pe.txt | sort -u | sed 's/^/  /'
[ -s pe.txt ] || echo "  neither is defined with the build's flags"

echo
echo "=== where setlocale.h decides __HAVE_LOCALE_INFO__ ==="
grep -n 'HAVE_LOCALE_INFO' "$S/newlib/libc/locale/setlocale.h" | sed 's/^/  /'
