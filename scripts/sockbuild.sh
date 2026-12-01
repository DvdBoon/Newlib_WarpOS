#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/sockfix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P
cd $B || { echo "no build dir"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
NEW="socket accept"

echo "##### 1. compile #####"
for b in $NEW; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$R/$b.c" -o "$K/$b.o" \
    > "$K/$b.log" 2>&1
  rc=$?
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC -c "$R/$b.c" \
    -o "$K/$b.warn.o" > "$K/$b.warn.log" 2>&1
  printf "  %-8s exit %s  %6s b  errors %s  warnings %s  HA=%s LO=%s\n" \
    "$b" "$rc" "$([ -f $K/$b.o ] && stat -c%s $K/$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.warn.log)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' "$K/$b.warn.log" | head -5 | sed 's/^/      /'
done
for b in $NEW; do [ -f $K/$b.o ] || { echo "  missing object"; exit 1; }; done

echo
echo "##### 2. the new objects must now reference CloseSocket #####"
for b in $NEW; do
  T=$(mktemp -d); ( cd $T && ppc-morphos-ar x $NL/libglosswos.a $b.o )
  printf "  %-10s old %s b -> new %s b\n" "$b.o" \
    "$(stat -c%s $T/$b.o)" "$(stat -c%s $K/$b.o)"
  printf "    old imports: %s\n" \
    "$(ppc-morphos-nm --undefined-only $T/$b.o 2>/dev/null | awk '{printf "%s ", $NF}')"
  printf "    new imports: %s\n" \
    "$(ppc-morphos-nm --undefined-only $K/$b.o 2>/dev/null | awk '{printf "%s ", $NF}')"
  rm -rf $T
done

echo
echo "##### 3. patched archive #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a socket.o accept.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2>/dev/null
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s -> patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
d=0
for f in $K/a_i/*.o; do
  m=$(basename $f); cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "    differs: $m"; }
done
printf "  differing: %s of %s   HA=%s LO=%s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_i
ppc-morphos-nm $P/libglosswos.a  2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_n
printf "  globals %s -> %s, lost: %s\n" "$(wc -l < $K/s_i)" "$(wc -l < $K/s_n)" \
  "$(comm -23 $K/s_i $K/s_n | tr '\n' ' ')"

echo
echo "##### 4. a plain link of a program calling socket() and accept() #####"
cat > $K/lk.c <<'XEOF'
#include <stdio.h>
#include <sys/socket.h>
int main(void)
{
  int s = socket(AF_INET, SOCK_STREAM, 0);
  printf("%d\n", s);
  return 0;
}
XEOF
ppc-morphos-gcc --specs=warpup -O2 $INC -c $K/lk.c -o $K/lk.o > $K/lk.log 2>&1
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/lk.log)" "$(grep -c 'warning:' $K/lk.log)"
grep -E 'error:|warning:' $K/lk.log | head -4 | sed 's/^/      /'
echo DONE
