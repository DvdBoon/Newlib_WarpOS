#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git
NL=/gg/ppc-warpos/newlib/lib
G=/gg/ppc-warpos
K=/mnt/d/tmp/scandirfix; rm -rf $K; mkdir -p $K/patchlib; cd $B || exit 1

echo "############ 0. which dirent.h would each include path give? ############"
for d in "$R/newlib/include" "$S/newlib/libc/include" "$G/include"; do
  f=$d/dirent.h
  printf "  %-46s %s  alphasort decl: %s\n" "$d" \
    "$([ -f $f ] && stat -c'%5s b' $f || echo 'NONE ')" \
    "$([ -f $f ] && grep -m1 -o 'alphasort(const [a-z ]*\*\*\?' $f || echo '-')"
done

echo
echo "############ 1. are qsort/strcoll/realloc available? ############"
for s in qsort strcoll realloc malloc free opendir readdir closedir; do
  printf "  %-9s %s\n" "$s" \
    "$(ppc-morphos-nm --defined-only $NL/libcwos.a $NL/libglosswos.a 2>/dev/null | awk -v n=$s '$2=="T" && $3==n{print "defined"; exit}' || echo '?')"
done

echo
echo "############ 2. compile with the REPO header (new decl) ############"
INC_NEW="-I. -I$R/newlib/include -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC_NEW \
  -c $R/libgloss/scandir.c -o $K/scandir.o > $K/new.log 2>&1
printf "  scandir.o %s  errors %s  warnings %s\n" \
  "$([ -f $K/scandir.o ] && stat -c'%s b' $K/scandir.o || echo FAILS)" \
  "$(grep -cE ' error:' $K/new.log)" "$(grep -c 'warning:' $K/new.log)"
grep -E ' error:|warning:' $K/new.log | head -8 | sed 's/^/      /'
[ -f $K/scandir.o ] || exit 1
printf "  HA %s LO %s   defines: %s\n" \
  "$(ppc-morphos-readelf -r $K/scandir.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/scandir.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-nm --defined-only $K/scandir.o | awk '$2=="T"{printf "%s ", $3}')"
printf "  needs: %s\n" "$(ppc-morphos-nm --undefined-only $K/scandir.o | awk '{printf "%s ", $NF}')"

echo
echo "############ 3. compile with the INSTALLED header (old decl) -- expect a clash ############"
INC_OLD="-I. -I$S/libgloss -I$NB/targ-include -I$G/include -I$S/newlib/libc/include"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC_OLD \
  -c $R/libgloss/scandir.c -o $K/scandir_old.o > $K/old.log 2>&1
printf "  result: %s  errors %s\n" \
  "$([ -f $K/scandir_old.o ] && echo COMPILED || echo FAILED)" \
  "$(grep -cE ' error:' $K/old.log)"
grep -E ' error:|warning:' $K/old.log | head -6 | sed 's/^/      /'

echo
echo "############ 4. patched archive (NOT installed) ############"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a scandir.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
printf "  installed %s b / %s members -> patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $K/patched.a)" "$(ppc-morphos-ar t $K/patched.a | wc -l)"
printf "  scandir defined in patched archive: %s   alphasort: %s\n" \
  "$(ppc-morphos-nm --defined-only $K/patched.a 2>/dev/null | awk '$2=="T" && $3=="scandir"' | wc -l)" \
  "$(ppc-morphos-nm --defined-only $K/patched.a 2>/dev/null | awk '$2=="T" && $3=="alphasort"' | wc -l)"
printf "  globals lost: %s\n" \
  "$(comm -23 <(ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u) <(ppc-morphos-nm $K/patched.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u) | tr '\n' ' ')"
