#!/bin/sh
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/newlib/include
S=/mnt/d/tmp/WarpOS_Ports/pthreads
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld

echo "##### 0. is there a strip for this target? #####"
printf "  ppc-morphos-strip:  %s\n" "$(command -v ppc-morphos-strip || echo MISSING)"
printf "  ppc-morphos-ranlib: %s\n" "$(command -v ppc-morphos-ranlib || echo MISSING)"

echo
echo "##### 1. what is in the installed libpthread.a right now #####"
printf "  size: %s bytes\n" "$(stat -c%s $NL/libpthread.a)"
echo "  --- sections present across all members ---"
ppc-morphos-objdump -h $NL/libpthread.a 2>/dev/null \
  | awk '$2 ~ /^\./ {print $2}' | sort | uniq -c | sort -rn | sed 's/^/    /'
echo "  --- of those, debug/stab/comment ---"
ppc-morphos-objdump -h $NL/libpthread.a 2>/dev/null \
  | awk '$2 ~ /^\.(debug|stab|comment|line)/ {print $2}' | sort | uniq -c | sed 's/^/    /'
ppc-morphos-nm $NL/libpthread.a > /tmp/sb.nm 2>/dev/null
printf "  symbol lines: %s\n" "$(wc -l < /tmp/sb.nm)"
printf "    global T: %s   global D/B/R: %s   local t/d/b/r/s: %s   other: %s\n" \
  "$(awk '$2=="T"' /tmp/sb.nm | wc -l)" \
  "$(awk '$2=="D"||$2=="B"||$2=="R"' /tmp/sb.nm | wc -l)" \
  "$(awk '$2 ~ /^[tdbrs]$/' /tmp/sb.nm | wc -l)" \
  "$(awk 'NF==3 && $2 !~ /^[TDBRtdbrs]$/ {print}' /tmp/sb.nm | wc -l)"
awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' /tmp/sb.nm | sort -u > /tmp/sb.glob
printf "  linkable globals: %s\n" "$(wc -l < /tmp/sb.glob)"

echo
echo "##### 2. try both strip levels on COPIES, nothing installed yet #####"
for mode in strip-debug strip-unneeded; do
  cp $NL/libpthread.a /tmp/pt_$mode.a
  ppc-morphos-strip --$mode /tmp/pt_$mode.a 2>/tmp/st_$mode.err
  rc=$?
  ppc-morphos-ranlib /tmp/pt_$mode.a 2>>/tmp/st_$mode.err
  ppc-morphos-nm /tmp/pt_$mode.a > /tmp/sa_$mode.nm 2>/dev/null
  awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' /tmp/sa_$mode.nm | sort -u > /tmp/sa_$mode.glob
  printf "  --%-15s rc=%s  size=%-7s symlines=%-5s globals=%-4s lost=%s gained=%s\n" \
    "$mode" "$rc" "$(stat -c%s /tmp/pt_$mode.a)" "$(wc -l < /tmp/sa_$mode.nm)" \
    "$(wc -l < /tmp/sa_$mode.glob)" \
    "$(comm -23 /tmp/sb.glob /tmp/sa_$mode.glob | wc -l)" \
    "$(comm -13 /tmp/sb.glob /tmp/sa_$mode.glob | wc -l)"
  if [ -s /tmp/st_$mode.err ]; then
    echo "    stderr:"; sed 's/^/      /' /tmp/st_$mode.err | head -5
  fi
  echo "    sections left:"
  ppc-morphos-objdump -h /tmp/pt_$mode.a 2>/dev/null \
    | awk '$2 ~ /^\./ {print $2}' | sort -u | tr '\n' ' ' | sed 's/^/      /'
  echo
  echo "    globals lost (should be none):"
  comm -23 /tmp/sb.glob /tmp/sa_$mode.glob | head -5 | sed 's/^/      /'
done

echo
echo "##### 3. install the strongest strip that loses no global #####"
CHOICE=
if [ "$(comm -23 /tmp/sb.glob /tmp/sa_strip-unneeded.glob | wc -l)" = "0" ]; then
  CHOICE=strip-unneeded
elif [ "$(comm -23 /tmp/sb.glob /tmp/sa_strip-debug.glob | wc -l)" = "0" ]; then
  CHOICE=strip-debug
fi
printf "  chosen: %s\n" "${CHOICE:-NONE - leaving the library alone}"
if [ -n "$CHOICE" ]; then
  cp /tmp/pt_$CHOICE.a $NL/libpthread.a
  printf "  installed: %s bytes  (was %s, shipped %s)\n" \
    "$(stat -c%s $NL/libpthread.a)" "$(stat -c%s /tmp/sb.nm > /dev/null; stat -c%s /tmp/pt_strip-debug.a)" \
    "$(stat -c%s $NL/libpthread.a.pre-fix)"
  printf "  HA=%s LO=%s\n" \
    "$(ppc-morphos-readelf -r $NL/libpthread.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $NL/libpthread.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
fi
ls -l $NL/libpthread.a* | awk '{printf "    %-58s %s\n", $9, $5}'

echo
echo "##### 4. does the shipped archive carry debug the stripped one does not? #####"
printf "  shipped .pre-fix sections: "
ppc-morphos-objdump -h $NL/libpthread.a.pre-fix 2>/dev/null \
  | awk '$2 ~ /^\./ {print $2}' | sort -u | tr '\n' ' '
echo

echo
echo "##### 5. relink the test: restored sched.h + installed stripped library #####"
printf "  sched.h in use: %s bytes   pthread.h: %s bytes\n" \
  "$(stat -c%s $INC/sched.h)" "$(stat -c%s $INC/pthread.h)"
ppc-morphos-gcc --specs=warpup -O2 -D_POSIX_THREADS -c $G/pthtest.c -o /tmp/pt_s.o 2>/tmp/pt_s.log
cc_rc=$?
printf "  compile exit: %s   errors: %s\n" "$cc_rc" "$(grep -c 'error:' /tmp/pt_s.log)"
grep "error:" /tmp/pt_s.log | head -3 | sed 's/^/    /'
$LD -s -o /tmp/pt_s.exe $V/wosstart68k.o $L/startupwos.o /tmp/pt_s.o \
   -L$NL -L$L -lpthread -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /tmp/pt_s.out 2> /tmp/pt_s.trace
ld_rc=$?
printf "  ld exit: %s   size: %s\n" "$ld_rc" "$(stat -c%s /tmp/pt_s.exe 2>/dev/null)"
printf "  undefined references: %s\n" "$(grep -c 'undefined reference' /tmp/pt_s.trace)"
grep 'undefined reference' /tmp/pt_s.trace | head -3 | sed 's/^/    /'
if cmp -s /tmp/pt_s.exe /mnt/d/Downloads/pthtest_warpos.exe; then
  echo "  RESULT: byte-identical to the binary that scored 127"
else
  printf "  RESULT: DIFFERS  (new %s / delivered %s bytes)\n" \
    "$(stat -c%s /tmp/pt_s.exe 2>/dev/null)" "$(stat -c%s /mnt/d/Downloads/pthtest_warpos.exe)"
  cmp -l /tmp/pt_s.exe /mnt/d/Downloads/pthtest_warpos.exe 2>/dev/null | wc -l | sed 's/^/    differing bytes: /'
fi
