#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/Newlib_WarpOS-git
O=/mnt/d/tmp/hellotest
GT=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
SPEC="-L$NL -L$L"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"

echo "##### 1. patch #####"
python3 -I /mnt/d/tmp/weaken_ehb.py || exit 1
grep -n -B2 -A2 "__EH_FRAME_BEGIN__\[\] __attribute__\|__register_frame_info && __EH_FRAME_BEGIN__" \
  $G/startup/startupwos.c | sed 's/^/  /'

echo
echo "##### 2. rebuild the startup #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -c $G/startup/startupwos.c -o $O/startupwos.o 2>$O/su_w.err
echo "  compile exit: $?"
grep -vE "^$|noreturn|^ |\^|\|" $O/su_w.err | head -5 | sed 's/^/    /'
printf "  startupwos.o: %s bytes  HA=%s LO=%s\n" "$(stat -c%s $O/startupwos.o)" \
  "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "  --- both symbols should now be weak (w), not undefined (U) ---"
ppc-morphos-nm $O/startupwos.o 2>/dev/null | grep -iE "EH_FRAME|register_frame" | sed 's/^/    /'

echo
echo "##### 3. the link that failed before: installed ld + new startup #####"
cat > /tmp/tiny.c <<'EOF'
int main (void) { return 0; }
EOF
ppc-morphos-gcc --specs=warpup -O2 -c /tmp/tiny.c -o /tmp/tiny.o 2>/dev/null
ILD=$(ppc-morphos-gcc --specs=warpup -print-prog-name=ld)
$ILD -o /tmp/t_w.exe $O/startupwos.o /tmp/tiny.o \
   -L$NL -L$L -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /tmp/tw.out 2> /tmp/tw.trace
echo "  installed ld exit: $?"
printf "  EH_FRAME_BEGIN errors: %s\n" "$(grep -ci 'EH_FRAME_BEGIN' /tmp/tw.trace)"
grep -iE "EH_FRAME_BEGIN|undefined reference" /tmp/tw.trace | sort -u | head -3 | sed 's/^/    /'
echo "  (0 above = the undefined reference is gone)"

echo
echo "##### 4. the hunk ld must still work: throwtest #####"
rm -f /tmp/thr_w.exe
$LD -s -o /tmp/thr_w.exe $V/wosstart68k.o $O/startupwos.o $GT/throwtest.o \
   $SPEC $CXXLIBS $L/end.o > /tmp/thw.out 2> /tmp/thw.trace
echo "  hunk ld exit: $?   size: $(stat -c%s /tmp/thr_w.exe 2>/dev/null)"
printf "  hard errors: %s\n" \
  "$(grep -cE 'undefined reference|final link failed|out of range|no equivalent' /tmp/thw.trace)"
if cmp -s /tmp/thr_w.exe $GT/throwtest.exe; then
  echo "  byte-identical to the binary that passed all five stages"
else
  echo "  DIFFERS from the five-stage binary - needs a re-run"
  printf "    sizes: new=%s old=%s\n" "$(stat -c%s /tmp/thr_w.exe 2>/dev/null)" "$(stat -c%s $GT/throwtest.exe)"
fi
echo "  --- is __EH_FRAME_BEGIN__ still resolved to the table here? ---"
$LD -Map /tmp/thr_w.map -o /tmp/thr_w2.exe $V/wosstart68k.o $O/startupwos.o $GT/throwtest.o \
   $SPEC $CXXLIBS $L/end.o > /dev/null 2>&1
grep -n "EH_FRAME_BEGIN__ = \.\|\*(\.eh_frame)" /tmp/thr_w.map | head -3 | sed 's/^/    /'
