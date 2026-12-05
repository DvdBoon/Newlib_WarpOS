#!/bin/sh
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git
G=/gg/ppc-warpos
NL=$G/newlib/lib
NI=$G/newlib/include
K=/mnt/d/tmp/scandirfix
W=$K/install; rm -rf $W; mkdir -p $W/a_i $W/a_n
REF=116952                       # the binary that scored 1023/1023

echo "############ 1. backups ############"
for f in $NL/libglosswos.a $NI/dirent.h; do
  b=$f.pre-scandir
  if [ -f "$b" ]; then printf "  %-52s backup already exists\n" "$(basename $f)"
  else cp -p "$f" "$b"; printf "  %-52s -> %s\n" "$f" "$(basename $b)"; fi
done
printf "  before: libglosswos.a %s b / %s members   dirent.h %s b\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$($BU/ppc-warpos-ar t $NL/libglosswos.a | wc -l)" "$(stat -c%s $NI/dirent.h)"

echo
echo "############ 2. install the archive member ############"
cp $NL/libglosswos.a $W/new.a
( cd $K && ppc-morphos-ar r $W/new.a scandir.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $W/new.a
ppc-morphos-strip --strip-debug $W/new.a 2> $W/strip.err
ppc-morphos-ranlib $W/new.a
[ -s $W/strip.err ] && sed 's/^/    strip: /' $W/strip.err
cp $W/new.a $NL/libglosswos.a
printf "  after : libglosswos.a %s b / %s members  HA %s LO %s  debug bytes %s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$($BU/ppc-warpos-ar t $NL/libglosswos.a | wc -l)" \
  "$($BU/ppc-warpos-objdump -r $NL/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-warpos-objdump -r $NL/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$($BU/ppc-warpos-objdump -h $NL/libglosswos.a 2>/dev/null | grep -cE '\.(stab|debug)')"

echo
echo "############ 3. install the header ############"
cp $R/newlib/include/dirent.h $NI/dirent.h
printf "  dirent.h %s b   guard: %s\n" "$(stat -c%s $NI/dirent.h)" \
  "$(grep -m1 -o '__POSIX_VISIBLE >= 200809' $NI/dirent.h || echo 'NOT FOUND')"
printf "  identical to the repo copy: %s\n" \
  "$(cmp -s $R/newlib/include/dirent.h $NI/dirent.h && echo yes || echo NO)"

echo
echo "############ 4. globals: nothing lost, two gained ############"
ppc-morphos-nm $NL/libglosswos.a.pre-scandir 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $W/s_i
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $W/s_n
printf "  before %s   after %s\n" "$(wc -l < $W/s_i)" "$(wc -l < $W/s_n)"
printf "  lost  : %s\n" "$(comm -23 $W/s_i $W/s_n | tr '\n' ' ')"
printf "  gained: %s\n" "$(comm -13 $W/s_i $W/s_n | tr '\n' ' ')"

echo
echo "############ 5. strip proof A: every member, section by section ############"
( cd $W/a_i && ppc-morphos-ar x $K/patched.a )
( cd $W/a_n && ppc-morphos-ar x $NL/libglosswos.a )
diffn=0; secs=0; miss=0
for f in $W/a_i/*.o; do
  m=$(basename $f)
  [ -f "$W/a_n/$m" ] || { miss=$((miss+1)); echo "    MISSING $m"; continue; }
  for sec in .text .data .rodata .rodata.str1.4 .bss .sdata .sbss; do
    ppc-morphos-objcopy -O binary --only-section=$sec "$f" $W/i.bin 2>/dev/null
    ppc-morphos-objcopy -O binary --only-section=$sec "$W/a_n/$m" $W/n.bin 2>/dev/null
    if [ -s $W/i.bin ] || [ -s $W/n.bin ]; then
      secs=$((secs+1))
      cmp -s $W/i.bin $W/n.bin || { diffn=$((diffn+1)); echo "    differs: $m $sec"; }
    fi
  done
done
printf "  members %s   sections compared %s   mismatches %s   missing %s\n" \
  "$(ls -1 $W/a_i/*.o | wc -l)" "$secs" "$diffn" "$miss"

echo
echo "############ 6. strip proof B: relink from the INSTALLED archive ############"
cd $B || exit 1
INC_DEF=""                       # no -I at all: the default warpup path only
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra \
  -c /mnt/d/tmp/scantest.c -o $W/scantest.o > $W/t.log 2>&1
printf "  recompiled with NO -I override: %s  errors %s  warnings %s\n" \
  "$([ -f $W/scantest.o ] && stat -c'%s b' $W/scantest.o || echo FAILS)" \
  "$(grep -cE ' error:' $W/t.log)" "$(grep -c 'warning:' $W/t.log)"
grep -E ' error:|warning:' $W/t.log | head -6 | sed 's/^/      /'
[ -f $W/scantest.o ] || exit 1

$LD -s -o $W/scantest.exe /mnt/d/tmp/wosstart/wosstart68k.o $G/lib/startupwos.o \
   $W/scantest.o -L$NL -L$G/lib \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $G/lib/end.o \
   -y scandir -y alphasort > $W/l.log 2>&1
printf "  relinked from /gg: %s  undef %s  reloc-err %s\n" \
  "$([ -f $W/scantest.exe ] && stat -c'%s b' $W/scantest.exe || echo FAILS)" \
  "$(grep -c 'undefined reference' $W/l.log)" \
  "$(grep -c 'no equivalent for ELF reloc' $W/l.log)"
grep -E 'definition of (scandir|alphasort)' $W/l.log | sed 's/^/      /'
printf "  size vs the binary that scored 1023: %s vs %s -- %s\n" \
  "$(stat -c%s $W/scantest.exe 2>/dev/null)" "$REF" \
  "$(cmp -s $W/scantest.exe $K/scantest.exe && echo BYTE-IDENTICAL || echo DIFFERS)"
