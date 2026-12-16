#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/libstdcxx-externc-build
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
G=/mnt/d/tmp/gcctest
C=/mnt/d/tmp/cxxtest
V=/mnt/d/tmp/wosstart
H=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
SPEC="-L$NL -L$L"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"

echo "##### 1. sizes: installed (stripped?) vs the fresh build #####"
printf "  installed libstdc++.a: %s   fresh: %s\n" \
  "$(stat -c%s $L/libstdc++.a 2>/dev/null)" "$(stat -c%s $B/src/.libs/libstdc++.a)"
printf "  installed libsupc++.a: %s   fresh: %s\n" \
  "$(stat -c%s $L/libsupc++.a 2>/dev/null)" "$(stat -c%s $B/libsupc++/.libs/libsupc++.a)"

echo
echo "##### 2. back up and install, then strip as the README prescribes #####"
cp $L/libstdc++.a $L/libstdc++.a.pre-externc
cp $L/libsupc++.a $L/libsupc++.a.pre-externc
cp $B/src/.libs/libstdc++.a $L/libstdc++.a
cp $B/libsupc++/.libs/libsupc++.a $L/libsupc++.a
for a in $L/libstdc++.a $L/libsupc++.a; do
  ppc-morphos-strip --strip-debug $a && ppc-morphos-ranlib $a
  printf "  %-24s %s bytes after strip+ranlib\n" "$(basename $a)" "$(stat -c%s $a)"
done
echo "  --- the symbol survived the strip? ---"
ppc-morphos-nm -A $L/libstdc++.a 2>/dev/null | grep -wE "U ioctl|U _?Z5ioctlimz" | sed 's/^/    /'

echo
echo "##### 3. the filebuf program that could not link before #####"
cat > /tmp/fb.cpp <<'EOF'
#include <fstream>
#include <cstdio>
int main ()
{
  std::ifstream f ("PROGDIR:fbtest.exe");
  std::printf ("in_avail=%d\n", (int) f.rdbuf ()->in_avail ());
  f.close ();
  return 0;
}
EOF
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -c /tmp/fb.cpp -o /tmp/fb.o 2>/tmp/fb.err
echo "  compile exit: $?   errors: $(grep -c 'error:' /tmp/fb.err)"
rm -f /tmp/fbtest.exe
$LD -s -o /tmp/fbtest.exe $V/wosstart68k.o $H/startupwos.o /tmp/fb.o \
   $SPEC $CXXLIBS $L/end.o > /tmp/fb.out 2> /tmp/fb.trace
echo "  ld exit: $?   size: $(stat -c%s /tmp/fbtest.exe 2>/dev/null)"
printf "  ioctl complaints: %s   hard errors: %s\n" \
  "$(grep -ci ioctl /tmp/fb.trace)" \
  "$(grep -cE 'undefined reference|final link failed|out of range|no equivalent' /tmp/fb.trace)"
grep -iE "ioctl|undefined reference|final link failed" /tmp/fb.trace | sort -u | head -4 | sed 's/^/    /'

echo
echo "##### 4. no regression: relink the C++ programs against the new libstdc++ #####"
for t in "throwtest:$G/throwtest.o" "cxxtest:$C/c.o" "fstest:$G/fstest.o"; do
  n=$(echo "$t" | cut -d: -f1); obj=$(echo "$t" | cut -d: -f2)
  out=/tmp/ec_$n.exe; rm -f $out
  $LD -s -o $out $V/wosstart68k.o $H/startupwos.o $obj $SPEC $CXXLIBS $L/end.o \
     > /tmp/e.out 2> /tmp/e.trace
  printf "  %-10s ld=%s size=%-9s hard_errors=%s zeroed=%s\n" "$n" "$?" \
    "$(stat -c%s $out 2>/dev/null)" \
    "$(grep -cE 'undefined reference|final link failed|out of range|no equivalent' /tmp/e.trace)" \
    "$(grep -c 'zeroing .* reloc against discarded' /tmp/e.trace)"
done

echo
echo "##### 5. deliver #####"
cp /tmp/fbtest.exe /mnt/d/Downloads/fbtest_warpos.exe 2>/dev/null
cp /tmp/ec_throwtest.exe /mnt/d/Downloads/throwtest_warpos.exe 2>/dev/null
cp /tmp/ec_cxxtest.exe /mnt/d/Downloads/cxxtest_warpos.exe 2>/dev/null
ls -l /mnt/d/Downloads/fbtest_warpos.exe /mnt/d/Downloads/throwtest_warpos.exe \
      /mnt/d/Downloads/cxxtest_warpos.exe 2>/dev/null | awk '{printf "  %-40s %s bytes\n", $9, $5}'
