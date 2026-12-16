#!/bin/sh
export PATH=/gg/bin:$PATH
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
G=/mnt/d/tmp/gcctest
H=/mnt/d/tmp/hellotest
V=/mnt/d/tmp/wosstart
D=/mnt/d/Downloads
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
W=/mnt/d/tmp/rebuild3
rm -rf $W; mkdir -p $W

LIBS="-lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"

echo "##### 0. what we are linking against #####"
ls -l --time-style=+%H:%M $NL/libcwos.a $NL/libglosswos.a | awk '{printf "  %-46s %-9s %s\n", $7, $5, $6}'
echo "  newlib.h:95 -> $(grep -n _RETARGETABLE_LOCKING /gg/ppc-warpos/newlib/include/newlib.h | head -1)"

echo
echo "##### 1. locate the hello source #####"
HC=""
for c in /home/dennis/mos2wos/hello.c /mnt/d/tmp/plttest/hello.c /mnt/d/tmp/reloclink/hello.c; do
  [ -f "$c" ] && { HC=$c; break; }
done
echo "  using $HC"
[ -n "$HC" ] || exit 1
which ppc-morphos-g++ > /dev/null && echo "  ppc-morphos-g++ present" || echo "  NO ppc-morphos-g++"

echo
echo "##### 2. recompile all three from source #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $HC -o $W/hello.o 2> $W/hello.clog
printf "  %-10s exit %s  %6s b  errors %s  warnings %s\n" hello "$?" \
  "$([ -f $W/hello.o ] && stat -c%s $W/hello.o || echo NONE)" \
  "$(grep -c 'error:' $W/hello.clog)" "$(grep -c 'warning:' $W/hello.clog)"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $G/needgcc.c -o $W/needgcc.o 2> $W/needgcc.clog
printf "  %-10s exit %s  %6s b  errors %s  warnings %s\n" needgcc "$?" \
  "$([ -f $W/needgcc.o ] && stat -c%s $W/needgcc.o || echo NONE)" \
  "$(grep -c 'error:' $W/needgcc.clog)" "$(grep -c 'warning:' $W/needgcc.clog)"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=gnu++17 -c $G/throwtest.cpp -o $W/throwtest.o 2> $W/throwtest.clog
printf "  %-10s exit %s  %6s b  errors %s  warnings %s\n" throwtest "$?" \
  "$([ -f $W/throwtest.o ] && stat -c%s $W/throwtest.o || echo NONE)" \
  "$(grep -c 'error:' $W/throwtest.clog)" "$(grep -c 'warning:' $W/throwtest.clog)"
for f in hello needgcc throwtest; do
  grep -E 'error:|warning:' $W/$f.clog | head -4 | sed "s/^/      $f: /"
done

echo
echo "##### 3. same object as 29 Nov? #####"
for p in "hello:$H/hello.o" "needgcc:$G/needgcc.o" "throwtest:$G/throwtest.o"; do
  n=${p%%:*}; old=${p##*:}
  if [ -f "$old" ] && [ -f "$W/$n.o" ]; then
    printf "  %-10s old %6s b  new %6s b  identical: %s\n" "$n" \
      "$(stat -c%s $old)" "$(stat -c%s $W/$n.o)" \
      "$(cmp -s $old $W/$n.o && echo YES || echo no)"
  fi
done

echo
echo "##### 4. link against the installed libs #####"
for t in "hello:$LIBS:hello_warpos.exe" \
         "needgcc:$LIBS:needgcc_warpos.exe" \
         "throwtest:$CXXLIBS:throwtest_warpos.exe"; do
  n=$(echo "$t" | cut -d: -f1); lib=$(echo "$t" | cut -d: -f2); dst=$(echo "$t" | cut -d: -f3)
  [ -f "$W/$n.o" ] || { printf "  %-10s object missing\n" "$n"; continue; }
  $LD -s -o $W/$n.exe $V/wosstart68k.o $L/startupwos.o $W/$n.o \
     -L$NL -L$L $lib $L/end.o > $W/$n.out 2> $W/$n.trace
  rc=$?
  hard=$(grep -cE 'undefined reference|final link failed|out of range|no equivalent' $W/$n.trace)
  same="n/a"
  [ -f "$D/$dst" ] && { cmp -s $W/$n.exe $D/$dst && same="identical to the one in Downloads" || same="DIFFERS from the one in Downloads"; }
  printf "  %-10s ld=%s  %7s b  hard=%s  %s\n" "$n" "$rc" "$(stat -c%s $W/$n.exe 2>/dev/null)" "$hard" "$same"
  grep -m3 -E 'undefined reference|final link failed' $W/$n.trace | sed 's/^/      /'
done

echo
echo "##### 5. deliver #####"
for t in "hello:hello_warpos.exe" "needgcc:needgcc_warpos.exe" "throwtest:throwtest_warpos.exe"; do
  n=${t%%:*}; dst=${t##*:}
  if [ -s "$W/$n.exe" ]; then
    old=$([ -f "$D/$dst" ] && stat -c%s "$D/$dst" || echo none)
    cp $W/$n.exe $D/$dst
    printf "  %-22s %7s b  (was %s)\n" "$dst" "$(stat -c%s $D/$dst)" "$old"
  fi
done
echo "DONE"
