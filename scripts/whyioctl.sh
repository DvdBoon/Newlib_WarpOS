#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
H=/mnt/d/tmp/hellotest
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### 1. does the PRE-flag libstdc++ reference ioctl? #####"
for a in $L/libstdc++.a.pre-noioctl $L/libstdc++.a; do
  [ -f "$a" ] || continue
  printf "  %-34s references ioctl=%s\n" "$(basename $a)" \
    "$(ppc-morphos-nm $a 2>/dev/null | grep -cw 'U ioctl')"
  ppc-morphos-nm -A "$a" 2>/dev/null | grep -w "U ioctl" | sed 's/^/      /'
done

echo
echo "##### 2. where ioctl is defined, and in which member #####"
ppc-morphos-nm -A $NL/libglosswos.a 2>/dev/null | grep -w "T ioctl" | sed 's/^/  /'

echo
echo "##### 3. is FIONREAD reachable? #####"
ls -l /gg/ppc-warpos/netinclude/sys/ioctl.h 2>&1 | sed 's/^/  /'
grep -rn "FIONREAD" /gg/ppc-warpos/netinclude/ 2>/dev/null | head -5 | sed 's/^/  /'
echo "  --- anywhere else in the warpos includes? ---"
grep -rln "FIONREAD" /gg/ppc-warpos/newlib/include/ /gg/ppc-warpos/os-include* 2>/dev/null | head -5 | sed 's/^/  /'

echo
echo "##### 4. link a filebuf program against the PRE-flag libstdc++ #####"
cat > /tmp/fb.cpp <<'EOF'
#include <fstream>
#include <cstdio>
int main ()
{
  std::ifstream f ("PROGDIR:fb.cpp");
  std::printf ("avail=%d\n", (int) f.rdbuf ()->in_avail ());
  return 0;
}
EOF
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -c /tmp/fb.cpp -o /tmp/fb.o 2>/tmp/fb.err
echo "  compile exit: $?   errors: $(grep -c 'error:' /tmp/fb.err)"
grep "error:" /tmp/fb.err | head -3 | sed 's/^/    /'

for which in pre-noioctl current; do
  if [ "$which" = "pre-noioctl" ]; then
    SL=/tmp/stdcxx_pre; mkdir -p $SL; cp $L/libstdc++.a.pre-noioctl $SL/libstdc++.a
    cp $L/libsupc++.a.pre-noioctl $SL/libsupc++.a 2>/dev/null || cp $L/libsupc++.a $SL/libsupc++.a
    SPEC="-L$SL -L$NL -L$L"
  else
    SPEC="-L$NL -L$L"
  fi
  rm -f /tmp/fb_$which.exe
  $LD -s -o /tmp/fb_$which.exe $V/wosstart68k.o $H/startupwos.o /tmp/fb.o \
     $SPEC -lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos \
     $L/end.o > /tmp/fb_$which.out 2> /tmp/fb_$which.trace
  rc=$?
  printf "  %-12s ld=%s size=%-8s ioctl errors=%s\n" "$which" "$rc" \
    "$(stat -c%s /tmp/fb_$which.exe 2>/dev/null)" \
    "$(grep -ci 'ioctl' /tmp/fb_$which.trace)"
  grep -i "ioctl" /tmp/fb_$which.trace | sort -u | head -3 | sed 's/^/      /'
  grep -E "undefined reference|final link failed" /tmp/fb_$which.trace | sort -u | head -3 | sed 's/^/      /'
done
