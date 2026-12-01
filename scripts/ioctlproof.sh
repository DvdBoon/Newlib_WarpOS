#!/bin/sh
export PATH=/gg/bin:$PATH
NS=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NL=/gg/ppc-warpos/newlib/lib

echo "##### 1. every host_makefile_frag site in the newlib source tree #####"
grep -rn "host_makefile_frag" $NS --include=Makefile.in --include=configure.in --include=configure.host --include=*.mt --include=*.mh 2>/dev/null | head -20 | sed 's/^/  /'

echo
echo "##### 2. how is libglosswos.a actually built? every rule naming it #####"
grep -rn "libglosswos" $NS 2>/dev/null | grep -v "Binary" | head -20 | sed 's/^/  /'

echo
echo "##### 3. the directory that holds it, and its object list #####"
D=$NS/newlib/warpos/libglosswos
if [ -d "$D" ]; then
  ls "$D" | head -20 | sed 's/^/  /'
  for m in $D/Makefile $D/Makefile.in $D/Makefile.am; do
    [ -f "$m" ] || continue
    echo "  --- $(basename $m): does it name ioctl and pathconf? ---"
    grep -n "ioctl\|pathconf" "$m" | head -8 | sed 's/^/    /'
  done
fi

echo
echo "##### 4. which sys/ioctl.h does a warpup C++ compile actually resolve? #####"
cat > /tmp/inc.cpp <<'EOF'
#include <sys/ioctl.h>
#ifdef FIONREAD
#warning FIONREAD_IS_DEFINED
#endif
int probe (int fd) { int n = 0; return ioctl (fd, FIONREAD, &n); }
EOF
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -c /tmp/inc.cpp -o /tmp/inc.o 2>/tmp/inc.err
echo "  compile exit: $?"
grep -E "FIONREAD_IS_DEFINED|error:" /tmp/inc.err | head -4 | sed 's/^/    /'
echo "  --- which file it came from ---"
ppc-morphos-g++ --specs=warpup -E /tmp/inc.cpp 2>/dev/null | grep -m3 "sys/ioctl.h\|sys/filio.h" | sed 's/^/    /'
echo "  --- the symbol it emitted ---"
ppc-morphos-nm /tmp/inc.o 2>/dev/null | grep -i ioctl | sed 's/^/    /'

echo
echo "##### 5. with an extern \"C\" override on the include path #####"
mkdir -p /tmp/ovr/sys
cat > /tmp/ovr/sys/ioctl.h <<'EOF'
#ifndef _SYS_IOCTL_OVERRIDE_H_
#define _SYS_IOCTL_OVERRIDE_H_
#include <sys/filio.h>
#include <sys/sockio.h>
#ifdef __cplusplus
extern "C" {
#endif
int ioctl(int, unsigned long, ...);
#ifdef __cplusplus
}
#endif
#endif
EOF
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -I/tmp/ovr -c /tmp/inc.cpp -o /tmp/inc2.o 2>/tmp/inc2.err
echo "  compile exit: $?"
grep "error:" /tmp/inc2.err | head -3 | sed 's/^/    /'
echo "  --- the symbol now ---"
ppc-morphos-nm /tmp/inc2.o 2>/dev/null | grep -i ioctl | sed 's/^/    /'

echo
echo "##### 6. does the plain symbol resolve against libglosswos.a? #####"
printf "  libglosswos.a defines: %s\n" "$(ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | grep -w 'T ioctl' | wc -l)"
ppc-morphos-nm -A $NL/libglosswos.a 2>/dev/null | grep -w "T ioctl" | sed 's/^/    /'
