#!/bin/sh
# Compile libgloss/sigprocmask.c and prove it unblocks the ndbm/hash database.
# This ADDS a member (105 -> 106), like sockstat.o did, so the object list in
# the build scripts changes too - that list is not in the repository.
# /gg is NOT touched here.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/sigmask
P=$K/patchlib
rm -rf $K; mkdir -p $K $P
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. compile, warnings must be ZERO (this is a new file, nothing pre-existing) #####"
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC \
    -c $R/sigprocmask.c -o $K/sigprocmask.o ) > $K/b.log 2>&1
rc=$?
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
    -c $R/sigprocmask.c -o $K/warn.o ) > $K/warn.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$rc" \
  "$([ -f $K/sigprocmask.o ] && stat -c%s $K/sigprocmask.o || echo NONE)" \
  "$(grep -c 'error:' $K/b.log)" "$(grep -c 'warning:' $K/warn.log)" \
  "$(ppc-morphos-readelf -r $K/sigprocmask.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/sigprocmask.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/b.log $K/warn.log | head -8 | sed 's/^/    /'
[ -f $K/sigprocmask.o ] || { echo "  no object, stopping"; exit 1; }

echo
echo "##### 2. it must define sigprocmask and call NO OS function #####"
printf "  defines:   %s\n" \
  "$(ppc-morphos-nm --defined-only $K/sigprocmask.o | awk '{print $2" "$3}' | tr '\n' ' ')"
printf "  needs:     %s\n" \
  "$(ppc-morphos-nm --undefined-only $K/sigprocmask.o | awk '{print $NF}' | sort | tr '\n' ' ')"
echo "  (an Amiga call would show up here as SignalPPC, AllocMem, etc.)"
echo "  --- the three cases and the unblockable mask, at -O0 where nothing folds ---"
( cd $B && ppc-morphos-gcc --specs=warpup -O0 $INC -c $R/sigprocmask.c -o $K/O0.o ) 2>/dev/null
printf "      immediates: %s\n" \
  "$(ppc-morphos-objdump -d $K/O0.o 2>/dev/null | grep -oE '(li|lis|cmpwi|cmplwi) +r[0-9]+,-?[0-9]+' \
     | grep -oE '\-?[0-9]+$' | sort -n | uniq -c | tr -s ' ' | paste -sd' ' -)"
echo "      SIG_SETMASK 0, SIG_BLOCK 1, SIG_UNBLOCK 2 and EINVAL 22 should all appear"

echo
echo "##### 3. patch a COPY of libglosswos.a - this ADDS a member #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a sigprocmask.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s members -> patched %s b / %s members   HA=%s LO=%s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err
printf "  T globals %s -> %s\n" \
  "$(ppc-morphos-nm --defined-only $NL/libglosswos.a 2>/dev/null | grep -c ' T ')" \
  "$(ppc-morphos-nm --defined-only $P/libglosswos.a 2>/dev/null | grep -c ' T ')"
echo "  --- existing members must be untouched: 0 of 105 may differ ---"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
d=0
for f in $K/a_i/*.o; do
  m=$(basename $f)
  [ -f "$K/a_n/$m" ] && { cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "      CHANGED $m"; }; } \
    || { echo "      MISSING $m"; d=$((d+1)); }
done
printf "  differing: %s of %s   added: %s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)" \
  "$(ls -1 $K/a_n/*.o | wc -l | awk -v n="$(ls -1 $K/a_i/*.o | wc -l)" '{print $1-n}')"

echo
echo "##### 4. the link tests: control must FAIL, patched must LINK #####"
# -u __get_page forces the member in regardless of the program.
echo 'int main(void){ return 0; }' > $K/empty.c
ppc-morphos-gcc --specs=warpup -O2 -c $K/empty.c -o $K/empty.o 2>/dev/null
# dbm_open is the user-callable route in: ndbm.o -> hash.o -> hash_buf.o ->
# hash_page.o.  Declared by hand so a missing ndbm.h cannot mask the result.
{ echo 'extern void *dbm_open(const char *, int, int);'
  echo 'volatile void *sink;'
  echo 'int main(void){ sink = dbm_open("t", 0, 0); return 0; }'; } > $K/dbm.c
ppc-morphos-gcc --specs=warpup -O0 -c $K/dbm.c -o $K/dbm.o 2>/dev/null
printf "  ndbm.h present under /gg: %s\n" \
  "$(ls /gg/ppc-warpos/include/ndbm.h >/dev/null 2>&1 && echo yes || echo no)"
try() {  # tag  firstL  object  extra
  tag=$1; firstL=$2; obj=$3; extra=$4
  $LD -s -o $K/$tag.exe $V/wosstart68k.o $L/startupwos.o $obj $extra \
     $firstL -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     > /dev/null 2> $K/$tag.ld
  if [ -f $K/$tag.exe ] && [ "$(grep -c 'undefined reference' $K/$tag.ld)" = 0 ]; then
    echo "LINKS $(stat -c%s $K/$tag.exe) b"
  else
    echo "FAILS: $(grep -o "undefined reference to \`[^']*'" $K/$tag.ld \
      | sed "s/undefined reference to .//;s/.$//" | sort -u | tr '\n' ' ')"
  fi
}
printf "  -u __get_page  control : %s\n" "$(try gp_c '' $K/empty.o '-u __get_page')"
printf "  -u __get_page  patched : %s\n" "$(try gp_p "-L$P" $K/empty.o '-u __get_page')"
printf "  dbm_open()     control : %s\n" "$(try db_c '' $K/dbm.o '')"
printf "  dbm_open()     patched : %s\n" "$(try db_p "-L$P" $K/dbm.o '')"
echo "  --- supplier of sigprocmask in the patched link ---"
$LD -s -o $K/y.exe $V/wosstart68k.o $L/startupwos.o $K/dbm.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y sigprocmask -y dbm_open 2>&1 | grep 'definition of' | sed 's/^/      /'

echo
printf "  /gg untouched: libglosswos.a still %s b\n" "$(stat -c%s $NL/libglosswos.a)"
