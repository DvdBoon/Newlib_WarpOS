#!/bin/sh
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
K=/mnt/d/tmp/glossfix2
P=$K/patchlib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
STAMP=$(date +%Y%m%d)
BAK=$NL/libglosswos.a.pre-fdguards-$STAMP

[ -f $P/libglosswos.a ] || { echo "no patched archive at $P"; exit 1; }

echo "##### 1. install, keeping a dated backup #####"
printf "  before: %s b  %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)"
[ -f "$BAK" ] || cp $NL/libglosswos.a "$BAK"
cp $P/libglosswos.a $NL/libglosswos.a
printf "  after : %s b  %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)"
printf "  installed copy identical to the tested one: %s\n" \
  "$(cmp -s $P/libglosswos.a $NL/libglosswos.a && echo yes || echo NO)"
printf "  HA=%s LO=%s  debug bytes=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libglosswos.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')"
echo "  --- every backup beside it ---"
ls -l $NL/libglosswos.a* | awk '{printf "    %-62s %s\n", $NF, $5}'

echo
echo "##### 2. a plain link still works, no -L override #####"
printf '#include <fcntl.h>\n#include <unistd.h>\n#include <sys/stat.h>\nint main(void){ char b[8]; mkdir("x",0755); symlink("a","b"); readlink("b",b,8); link("a","c"); rename("a","d"); return 0; }\n' > $K/sane2.c
ppc-morphos-gcc --specs=warpup -O2 -c $K/sane2.c -o $K/sane2.o 2>/dev/null
ppc-morphos-gcc --specs=warpup -o $K/sane2.exe $K/sane2.o > $K/s2.out 2> $K/s2.err
printf "  exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/sane2.exe 2>/dev/null || echo NONE)" \
  "$(grep -c 'undefined reference' $K/s2.err)"
grep -m3 'undefined reference' $K/s2.err | sed 's/^/    /'

echo
echo "##### 3. relink the probe from the INSTALLED archive and compare #####"
rm -f $K/gt_inst.exe
$LD -s -o $K/gt_inst.exe $V/wosstart68k.o $L/startupwos.o $K/glosstest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2> $K/gi.err
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/gt_inst.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/gi.err)"
printf "  byte-identical to the binary that passed 511/511 twice: %s\n" \
  "$(cmp -s $K/gt_inst.exe /mnt/d/Downloads/glosstest.exe && echo YES || echo no)"

echo
echo "##### 4. the five members, as installed #####"
for m in read.o dup.o fcntl.o isatty.o; do
  T=$(mktemp -d); ( cd $T && ppc-morphos-ar x $NL/libglosswos.a $m 2>/dev/null )
  printf "  %-12s %6s b in the installed archive, matches the built one: %s\n" "$m" \
    "$(stat -c%s $T/$m 2>/dev/null)" \
    "$(cmp -s $T/$m $K/a_n/$m 2>/dev/null && echo yes || echo n/a)"
  rm -rf $T
done
