#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
O=/mnt/d/tmp/newlib-test
mkdir -p $O

echo "##### 1. how was it configured?  (build leftovers in newlib/warpos) #####"
ls -1 $D/newlib/warpos 2>/dev/null | head -20
for f in config.status Makefile config.log; do
  if [ -f "$D/newlib/warpos/$f" ]; then
    echo "--- found $f ---"
    grep -m5 -E "configure|--host|--target|CFLAGS|specs" "$D/newlib/warpos/$f" 2>/dev/null | head -8
  fi
done

echo
echo "##### 2. the CFLAGS used, if any Makefile records them #####"
find $D -maxdepth 3 -name "Makefile" -newer $D/README 2>/dev/null | head -3
grep -rhm2 -E "^CFLAGS|^CFLAGS_FOR_TARGET|specs=warpup" $D/newlib/warpos/Makefile 2>/dev/null | head -5

echo
echo "##### 3. COMPILE TEST: a libgloss glue file, -mrelocatable #####"
for src in $D/libgloss/warpos/mallocglue.c $D/libgloss/warpos/progname.c; do
  b=$(basename $src .c)
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
    -I/gg/ppc-warpos/newlib/include -I$D/libgloss/warpos \
    -c $src -o $O/$b.o 2>$O/$b.err
  rc=$?
  if [ $rc -eq 0 ]; then
    ha=$(ppc-morphos-readelf -r $O/$b.o 2>/dev/null | grep -c ADDR16_HA)
    lo=$(ppc-morphos-readelf -r $O/$b.o 2>/dev/null | grep -c ADDR16_LO)
    other=$(ppc-morphos-readelf -r $O/$b.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | tr '\n' ' ')
    printf "  %-14s OK   HA=%s LO=%s   types: %s\n" "$b" "$ha" "$lo" "$other"
  else
    printf "  %-14s FAILED (rc=%s): %s\n" "$b" "$rc" "$(head -2 $O/$b.err | tr '\n' ' ')"
  fi
done

echo
echo "##### 4. COMPILE TEST: a generic libc file, -mrelocatable #####"
for src in $D/newlib/libc/stdlib/exit.c $D/newlib/libc/string/strlen.c; do
  b=$(basename $src .c)
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
    -I/gg/ppc-warpos/newlib/include \
    -c $src -o $O/libc_$b.o 2>$O/libc_$b.err
  rc=$?
  if [ $rc -eq 0 ]; then
    ha=$(ppc-morphos-readelf -r $O/libc_$b.o 2>/dev/null | grep -c ADDR16_HA)
    lo=$(ppc-morphos-readelf -r $O/libc_$b.o 2>/dev/null | grep -c ADDR16_LO)
    other=$(ppc-morphos-readelf -r $O/libc_$b.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | tr '\n' ' ')
    printf "  %-14s OK   HA=%s LO=%s   types: %s\n" "$b" "$ha" "$lo" "$other"
  else
    printf "  %-14s FAILED (rc=%s): %s\n" "$b" "$rc" "$(head -3 $O/libc_$b.err | tr '\n' ' ')"
  fi
done

echo
echo "##### 5. how much assembler is in the warpos parts? #####"
printf "libgloss/warpos  .S/.s files : %s\n" "$(ls $D/libgloss/warpos/*.[Ss] 2>/dev/null | wc -l)"
printf "libgloss/warpos  .c files    : %s\n" "$(ls $D/libgloss/warpos/*.c 2>/dev/null | wc -l)"
printf "files with inline asm()      : %s\n" "$(grep -rl '__asm\|asm(' $D/libgloss/warpos 2>/dev/null | wc -l)"
