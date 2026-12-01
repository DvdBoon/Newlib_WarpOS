#!/bin/sh
# access.c + rename.c, on glossfix2build.sh's recipe exactly.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/glossfix3
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

cd $B || { echo "no build dir $B"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
CHANGED="access rename"

echo "##### 1. compile, with warnings on so nothing new slips in #####"
for b in $CHANGED; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$R/$b.c" -o "$K/$b.o" \
    > "$K/$b.log" 2>&1
  rc=$?
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC -c "$R/$b.c" \
    -o "$K/$b.warn.o" > "$K/$b.warn.log" 2>&1
  printf "  %-8s exit %s  %6s b  errors %s  warnings(-Wall -Wextra) %s  HA=%s LO=%s\n" \
    "$b" "$rc" "$([ -f $K/$b.o ] && stat -c%s $K/$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.warn.log)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' "$K/$b.warn.log" | head -5 | sed 's/^/      /'
done
for b in $CHANGED; do [ -f $K/$b.o ] || { echo "  missing object, stopping"; exit 1; }; done

echo
echo "##### 2. what the new objects need, and whether the archive has it #####"
for b in $CHANGED; do
  echo "  $b.o imports:"
  ppc-morphos-nm --undefined-only "$K/$b.o" | awk '{print "      "$NF}' | sort
done
echo "  prot.o in the installed archive (defines __prot2mode):"
ppc-morphos-ar t $NL/libglosswos.a | grep -c '^prot\.o$' | sed 's/^/      members named prot.o: /'
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | grep -E ' T _?__prot2mode$' | sed 's/^/      /'

echo
echo "##### 3. patched archive from the installed one #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a $(for b in $CHANGED; do printf "%s.o " "$b"; done) ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b -> patched %s b   members %s -> %s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(stat -c%s $P/libglosswos.a)" \
  "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err
printf "  patched HA=%s LO=%s\n" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"

echo
echo "##### 4. exactly which members differ #####"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
diffn=0; : > $K/which.txt
for f in $K/a_i/*.o; do
  m=$(basename $f)
  if [ -f "$K/a_n/$m" ]; then
    cmp -s "$f" "$K/a_n/$m" || { diffn=$((diffn+1)); echo "$m" >> $K/which.txt; }
  else echo "MISSING $m" >> $K/which.txt; diffn=$((diffn+1)); fi
done
printf "  differing: %s of %s\n" "$diffn" "$(ls -1 $K/a_i/*.o | wc -l)"
sort $K/which.txt | sed 's/^/      /'

echo
echo "##### 5. nothing lost: globals in the installed vs patched archive #####"
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/sym_i.txt
ppc-morphos-nm $P/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/sym_n.txt
printf "  installed %s   patched %s\n" "$(wc -l < $K/sym_i.txt)" "$(wc -l < $K/sym_n.txt)"
echo "  lost:"; comm -23 $K/sym_i.txt $K/sym_n.txt | sed 's/^/      /' | head
echo "  gained:"; comm -13 $K/sym_i.txt $K/sym_n.txt | sed 's/^/      /' | head

echo
echo "##### 6. does a program calling both still link? #####"
cat > $K/lk.c <<'XEOF'
#include <stdio.h>
#include <unistd.h>
int main(void)
{
  int a = access("PROGDIR:", R_OK | W_OK);
  int r = rename("PROGDIR:gt_nope", "PROGDIR:gt_nope2");
  printf("%d %d\n", a, r);
  return 0;
}
XEOF
ppc-morphos-gcc --specs=warpup -O2 $K/lk.c -o $K/lk.exe -L$P > $K/lk.log 2>&1
printf "  link exit %s   undefined %s   binary %s b\n" "$?" \
  "$(grep -c 'undefined reference' $K/lk.log)" \
  "$([ -f $K/lk.exe ] && stat -c%s $K/lk.exe || echo NONE)"
grep -E 'undefined reference|error' $K/lk.log | head -5 | sed 's/^/      /'
echo DONE
