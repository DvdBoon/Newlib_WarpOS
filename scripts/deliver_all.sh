#!/bin/sh
export PATH=/gg/bin:$PATH
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
H=/mnt/d/tmp/hellotest
G=/mnt/d/tmp/gcctest
C=/mnt/d/tmp/cxxtest
V=/mnt/d/tmp/wosstart
D=/mnt/d/Downloads
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
W=/mnt/d/tmp/deliver
SPEC="-L$NL -L$L"
LIBS="-lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
mkdir -p $W

echo "##### relink everything against the installed startup, then deliver #####"
for t in "hello:$H/hello.o:$LIBS:hello_warpos.exe" \
         "needgcc:$G/needgcc.o:$LIBS:needgcc_warpos.exe" \
         "tmoc:$G/tmoc.o:$LIBS:tmo_warpos.exe" \
         "cxxtest:$C/c.o:$CXXLIBS:cxxtest_warpos.exe" \
         "throwtest:$G/throwtest.o:$CXXLIBS:throwtest_warpos.exe" \
         "fbtest2:$G/fbtest2.o:$CXXLIBS:fbtest2_warpos.exe" \
         "fstest:$G/fstest.o:$CXXLIBS:fstest_warpos.exe"; do
  n=$(echo "$t" | cut -d: -f1); obj=$(echo "$t" | cut -d: -f2)
  lib=$(echo "$t" | cut -d: -f3); dst=$(echo "$t" | cut -d: -f4)
  [ -f "$obj" ] || { printf "  %-10s object missing\n" "$n"; continue; }
  rm -f $W/$n.exe
  $LD -s -o $W/$n.exe $V/wosstart68k.o $L/startupwos.o $obj $SPEC $lib $L/end.o \
     > $W/$n.out 2> $W/$n.trace
  rc=$?
  hard=$(grep -cE 'undefined reference|final link failed|out of range|no equivalent' $W/$n.trace)
  if [ -f "$D/$dst" ] && cmp -s $W/$n.exe $D/$dst; then
    state="unchanged, already current"
  else
    cp $W/$n.exe $D/$dst
    state="NEW -> delivered, needs a run"
  fi
  printf "  %-10s ld=%s size=%-9s hard=%s  %s\n" "$n" "$rc" \
    "$(stat -c%s $W/$n.exe 2>/dev/null)" "$hard" "$state"
done

echo
echo "##### Downloads now #####"
ls -l --time-style=+%H:%M $D/hello_warpos.exe $D/needgcc_warpos.exe $D/tmo_warpos.exe \
      $D/cxxtest_warpos.exe $D/throwtest_warpos.exe $D/fbtest2_warpos.exe \
      $D/fstest_warpos.exe 2>/dev/null | awk '{printf "  %-40s %-9s %s\n", $7, $5, $6}'
