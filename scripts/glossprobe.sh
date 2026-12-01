#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
K=/mnt/d/tmp/glosswarn
cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. are struct timeval's members unsigned? #####"
cat > $K/tv.c <<'EOF'
#include <sys/time.h>
SIGNEDNESS_SEC  ((struct timeval *)0)->tv_sec
SIGNEDNESS_USEC ((struct timeval *)0)->tv_usec
EOF
ppc-morphos-gcc --specs=warpup $INC -E $K/tv.c 2>/dev/null | grep "^SIGNEDNESS" | sed 's/^/  /'
printf '#include <sys/time.h>\nchar s[(((struct timeval *)0)->tv_sec  < 0) ? 1 : 2];\nchar u[(((struct timeval *)0)->tv_usec < 0) ? 1 : 2];\n' > $K/tv2.c
ppc-morphos-gcc --specs=warpup $INC -w -c $K/tv2.c -o $K/tv2.o 2>/dev/null
ppc-morphos-nm --print-size --radix=d $K/tv2.o 2>/dev/null | awk '
  / s$/ {print "  tv_sec  can be < 0 : " ($2==1 ? "yes (signed)" : "NO (unsigned)")}
  / u$/ {print "  tv_usec can be < 0 : " ($2==1 ? "yes (signed)" : "NO (unsigned)")}'
grep -rn "tv_sec\|tv_usec" /gg/ppc-warpos/newlib/include/sys/_timeval.h 2>/dev/null | sed 's/^/  /'

echo
echo "##### 2. what does __amigapath actually do? #####"
grep -n -A28 "char \*__amigapath" $R/__stdiowin.c | head -34 | sed 's/^/  /'

echo
echo "##### 3. is isspace a table-indexing macro here? #####"
printf '#include <ctype.h>\nISSPACE_IS isspace(c)\n' > $K/is.c
ppc-morphos-gcc --specs=warpup $INC -E $K/is.c 2>/dev/null | grep "^ISSPACE_IS" | sed 's/^/  /'
printf "  _ctype_ declared in: %s\n" \
  "$(grep -rln "_ctype_" /gg/ppc-warpos/newlib/include/ctype.h 2>/dev/null)"
