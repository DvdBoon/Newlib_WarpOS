#!/bin/sh
# Build sigmasktest against a PATCHED libglosswos.a (sigprocmask.o added) and
# deliver it.  /gg untouched until it passes.
#
# ndbm.h is NOT installed under /gg, so a COPY of newlib's own header goes into
# a directory of its own and only that directory is added to the include path.
# Pointing -I at newlib's whole include tree would shadow installed headers,
# which is the trap the stdio-interaction pass already caught once.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
G=/mnt/d/tmp/gcctest
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/sigmaskprobe
P=$K/patchlib
H=$K/hdr
rm -rf $K; mkdir -p $K $P $H
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. the library object #####"
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC \
    -c $R/sigprocmask.c -o $K/sigprocmask.o ) > $K/lib.log 2>&1
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
    -c $R/sigprocmask.c -o $K/lib.warn.o ) > $K/lib.warn.log 2>&1
printf "  sigprocmask.o %s b  errors %s  warnings %s  HA=%s LO=%s  needs: %s\n" \
  "$([ -f $K/sigprocmask.o ] && stat -c%s $K/sigprocmask.o || echo NONE)" \
  "$(grep -c 'error:' $K/lib.log)" "$(grep -c 'warning:' $K/lib.warn.log)" \
  "$(ppc-morphos-readelf -r $K/sigprocmask.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/sigprocmask.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-nm --undefined-only $K/sigprocmask.o | awk '{print $NF}' | tr '\n' ' ')"
[ -f $K/sigprocmask.o ] || { echo "  no object, stopping"; exit 1; }

echo
echo "##### 2. patch a COPY - this ADDS a member #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a sigprocmask.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s members -> patched %s b / %s members  HA=%s LO=%s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err

echo
echo "##### 3. the header: a COPY, in a directory of its own #####"
cp $S/newlib/libc/include/ndbm.h $H/ndbm.h
printf "  %s b, identical to newlib: %s\n" "$(stat -c%s $H/ndbm.h)" \
  "$(cmp -s $H/ndbm.h $S/newlib/libc/include/ndbm.h && echo yes || echo NO)"
printf "  only this one header is in that dir: %s file(s)\n" "$(ls -1 $H | wc -l)"

echo
echo "##### 4. compile the probe, warnings must be zero #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra -I$H -c $G/sigmasktest.c \
  -o $K/sigmasktest.o > $K/p.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$?" \
  "$([ -f $K/sigmasktest.o ] && stat -c%s $K/sigmasktest.o || echo NONE)" \
  "$(grep -c 'error:' $K/p.log)" "$(grep -c 'warning:' $K/p.log)" \
  "$(ppc-morphos-readelf -r $K/sigmasktest.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/sigmasktest.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/p.log | head -10 | sed 's/^/    /'
[ -f $K/sigmasktest.o ] || exit 1

echo "  --- the calls must survive -O2 ---"
U=$(ppc-morphos-nm --undefined-only $K/sigmasktest.o | awk '{print $NF}' | sort -u)
bad=0
for s in sigprocmask dbm_open dbm_store dbm_fetch dbm_delete dbm_close remove; do
  if printf '%s\n' "$U" | grep -qx "$s"; then v=present; else v=GONE; bad=1; fi
  printf "      %-12s %s\n" "$s" "$v"
done
[ $bad = 0 ] || { echo "  a call was optimised away - NOT delivering"; exit 1; }

echo
echo "##### 5. link: control must FAIL, patched must LINK #####"
for mode in control patched; do
  [ $mode = patched ] && first="-L$P" || first=""
  $LD -s -o $K/$mode.exe $V/wosstart68k.o $L/startupwos.o $K/sigmasktest.o \
     $first -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     -y sigprocmask -y dbm_open > $K/$mode.out 2> $K/$mode.err
  if [ -f $K/$mode.exe ] && [ "$(grep -c 'undefined reference' $K/$mode.err)" = 0 ]; then
    printf "  %-8s LINKS %s b\n" "$mode" "$(stat -c%s $K/$mode.exe)"
  else
    printf "  %-8s FAILS: %s\n" "$mode" \
      "$(grep -o "undefined reference to \`[^']*'" $K/$mode.err \
         | sed "s/undefined reference to .//;s/.$//" | sort -u | tr '\n' ' ')"
  fi
done
echo "  --- suppliers in the patched link ---"
cat $K/patched.out $K/patched.err 2>/dev/null | grep 'definition of' | sed 's/^/      /'
[ -f $K/patched.exe ] || { echo "  patched link failed, stopping"; exit 1; }
if [ -f $K/control.exe ] && [ "$(grep -c 'undefined reference' $K/control.err)" = 0 ]; then
  echo "  CONTROL LINKED TOO - sigprocmask is already somewhere, investigate"
  exit 1
fi

echo
echo "##### 6. deliver #####"
cp $K/patched.exe /mnt/d/Downloads/sigmasktest.exe
printf "  delivered %s b, copy matches: %s\n" \
  "$(stat -c%s /mnt/d/Downloads/sigmasktest.exe)" \
  "$(cmp -s $K/patched.exe /mnt/d/Downloads/sigmasktest.exe && echo yes || echo NO)"
printf "  /gg untouched: libglosswos.a still %s b\n" "$(stat -c%s $NL/libglosswos.a)"
file $K/patched.exe
