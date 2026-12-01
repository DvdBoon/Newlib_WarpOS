#!/bin/sh
export PATH=/gg/bin:$PATH

echo "##### 1. patch the header #####"
python3 -I /mnt/d/tmp/fix_ioctl_h.py || exit 1

echo
echo "##### 2. the header now reads #####"
cat -n /gg/ppc-warpos/netinclude/sys/ioctl.h | sed 's/^/  /'

echo
echo "##### 3. does a C++ caller now emit the plain symbol? #####"
cat > /tmp/inc.cpp <<'EOF'
#include <sys/ioctl.h>
int probe (int fd) { int n = 0; return ioctl (fd, FIONREAD, &n); }
EOF
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -c /tmp/inc.cpp -o /tmp/inc3.o 2>/tmp/inc3.err
echo "  C++ compile exit: $?"
grep "error:" /tmp/inc3.err | head -3 | sed 's/^/    /'
ppc-morphos-nm /tmp/inc3.o 2>/dev/null | grep -i ioctl | sed 's/^/    /'

echo
echo "##### 4. and a C caller is unaffected? #####"
cat > /tmp/inc.c <<'EOF'
#include <sys/ioctl.h>
int probe (int fd) { int n = 0; return ioctl (fd, FIONREAD, &n); }
EOF
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c /tmp/inc.c -o /tmp/incc.o 2>/tmp/incc.err
echo "  C compile exit: $?"
grep "error:" /tmp/incc.err | head -3 | sed 's/^/    /'
ppc-morphos-nm /tmp/incc.o 2>/dev/null | grep -i ioctl | sed 's/^/    /'

echo
echo "##### 5. does anything else in the SDK include this header? (would it break?) #####"
grep -rln "sys/ioctl.h" /gg/ppc-warpos/netinclude/ /gg/ppc-warpos/newlib/include/ 2>/dev/null | sed 's/^/  /'
