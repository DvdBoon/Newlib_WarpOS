#!/bin/sh
export PATH=/gg/bin:$PATH
S=/gg/lib/gcc-lib/ppc-morphos/9.2.0/warpup
B=/home/dennis/bu-ppc

echo "##### 1. every morphos_baserel site in the spec and the binutils tree #####"
grep -n "morphos_baserel" $S | sed 's/^/  spec: /'
grep -rn "morphos_baserel" $B/ld/configure.tgt $B/ld/emulparams/ $B/ld/Makefile.am 2>/dev/null | sed 's/^/  ld:   /'

echo
echo "##### 2. the installed ld's emulation list, every line #####"
ILD=$(ppc-morphos-gcc --specs=warpup -print-prog-name=ld)
$ILD --help 2>/dev/null | grep -A3 -i "supported emulations" | sed 's/^/  /'
echo "  --- and its supported targets ---"
$ILD --help 2>/dev/null | grep -A3 -i "supported targets" | sed 's/^/  /'
echo "  --- is 'amiga' among them? ---"
printf "    amiga in emulations: %s\n" "$($ILD --help 2>/dev/null | grep -i 'supported emulations' | grep -c amiga)"
printf "    amiga in targets:    %s\n" "$($ILD --help 2>/dev/null | grep -i 'supported targets' | grep -c amiga)"
echo "  --- our ld, for contrast ---"
/home/dennis/bu-ppc-install/bin/ppc-warpos-ld --help 2>/dev/null | grep -i "supported emulations" | sed 's/^/    /'

echo
echo "##### 3. does a SPEC-DRIVEN C++ compile pick up the patched header? #####"
cat > /tmp/sp.cpp <<'EOF'
#include <sys/ioctl.h>
int probe (int fd) { int n = 0; return ioctl (fd, FIONREAD, &n); }
EOF
echo "  --- which sys/ioctl.h the spec-driven preprocessor resolves ---"
ppc-morphos-g++ --specs=warpup -E /tmp/sp.cpp 2>/dev/null | grep -m2 "sys/ioctl.h" | sed 's/^/    /'
echo "  --- is the extern \"C\" guard in effect? (symbol it emits) ---"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -c /tmp/sp.cpp -o /tmp/sp.o 2>/tmp/sp.err
echo "    compile exit: $?"
grep "error:" /tmp/sp.err | head -2 | sed 's/^/      /'
ppc-morphos-nm /tmp/sp.o 2>/dev/null | grep -i ioctl | sed 's/^/      /'
echo "  --- and the include path the spec actually passes ---"
ppc-morphos-g++ --specs=warpup -E -v /tmp/sp.cpp 2>&1 | sed -n '/#include <...> search starts here/,/End of search list/p' | sed 's/^/    /'
