#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/libmad
M=$D/libmad-0.15.1b
H=$D/host
G=/mnt/d/tmp/gcctest
INC=/gg/ppc-warpos/include
K=$D/keep

echo "##### 1. the configuration block in each mad.h #####"
echo "  --- shipped (source tree) ---"
sed -n '20,40p' $M/mad.h | cat -n | sed 's/^/    /'
echo "  --- installed ---"
sed -n '20,40p' $INC/mad.h | cat -n | sed 's/^/    /'

echo
echo "##### 2. regenerate mad.h for this target #####"
cp $M/mad.h $M/mad.h.shipped
sed -i 's|^# define FPM_INTEL$|# define FPM_PPC|' $M/mad.h
# match the installed header's OPT_SPEED, which is what libSDL_mixer was built against
grep -q '^# define OPT_SPEED$' $M/mad.h || \
  sed -i 's|^# define FPM_PPC$|# define FPM_PPC\n\n# define OPT_SPEED|' $M/mad.h
printf "  now declares: %s\n" \
  "$(grep -E '^# define (FPM_|OPT_|SIZEOF_)' $M/mad.h | tr '\n' ' ')"
printf "  installed declares: %s\n" \
  "$(grep -E '^# define (FPM_|OPT_|SIZEOF_)' $INC/mad.h | tr '\n' ' ')"

echo
echo "##### 3. does it compile now, with no -D flags at all? #####"
printf '#include <mad.h>\nmad_fixed_t f(mad_fixed_t a, mad_fixed_t b){ return mad_f_mul(a,b); }\n' > /tmp/mz.c
ppc-morphos-gcc --specs=warpup -O2 -I$M -c /tmp/mz.c -o /tmp/mz.o 2>/tmp/mz.log
printf "  %s\n" "$([ -f /tmp/mz.o ] && echo compiles || echo FAILS)"
grep -m2 error /tmp/mz.log | sed 's/^/    /'
printf "  and it used PowerPC asm: mulhw/mullw count %s\n" \
  "$(ppc-morphos-objdump -d /tmp/mz.o 2>/dev/null | grep -cE 'mulhw|mullw')"

echo
echo "##### 4. rebuild the library with OPT_SPEED to match #####"
cd $M || exit 1
sed -i 's|^#define OPT_ACCURACY 1$|#undef OPT_ACCURACY|' config.h
sed -i 's|^#undef OPT_SPEED$|#define OPT_SPEED 1|' config.h
printf "  config.h now: %s\n" "$(grep -E '^#define OPT_|^#undef OPT_' config.h | tr '\n' ' ')"
printf '#include "config.h"\nchar a[OPT_SPEED == 1 ? 1 : -1];\n#ifdef OPT_ACCURACY\nchar b[-1];\n#endif\n' > /tmp/mo2.c
ppc-morphos-gcc --specs=warpup -I. -c /tmp/mo2.c -o /tmp/mo2.o 2>/tmp/mo2.log
printf "  OPT_SPEED=1 and OPT_ACCURACY undefined: %s\n" \
  "$([ -f /tmp/mo2.o ] && echo CONFIRMED || echo NO)"
rm -f *.o libmad.a
: > $K/build2.log
for c in *.c; do
  case "$c" in minimad.c) continue ;; esac
  ppc-morphos-gcc --specs=warpup -O2 -I. -DHAVE_CONFIG_H -DFPM_PPC \
    -c "$c" -o "${c%.c}.o" >> $K/build2.log 2>&1
done
printf "  objects %s, errors %s, warnings %s\n" "$(ls -1 *.o | wc -l)" \
  "$(grep -c 'error:' $K/build2.log)" "$(grep -c 'warning:' $K/build2.log)"
grep -E "error:|warning:" $K/build2.log | head -8 | sed 's/^/    /'
ppc-morphos-ar rcs libmad.a *.o 2>/dev/null
ppc-morphos-ranlib libmad.a 2>/dev/null
printf "  libmad.a %s bytes  HA=%s LO=%s  T=%s  (installed %s bytes)\n" \
  "$(stat -c%s libmad.a)" \
  "$(ppc-morphos-readelf -r libmad.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libmad.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-nm libmad.a 2>/dev/null | awk '$2=="T"' | wc -l)" \
  "$(stat -c%s /gg/ppc-warpos/newlib/lib/libmad.a)"

echo
echo "##### 5. regenerate the host reference with OPT_SPEED too #####"
sed -i 's|^#define OPT_ACCURACY 1$|#undef OPT_ACCURACY|' $H/config.h
sed -i 's|^#undef OPT_SPEED$|#define OPT_SPEED 1|' $H/config.h
rm -f $H/*.o $H/ref $H/mul
for c in $M/*.c; do
  b=$(basename $c .c); case "$b" in minimad) continue ;; esac
  gcc -O2 -I$H -I$M -DHAVE_CONFIG_H -DFPM_64BIT -c "$c" -o "$H/$b.o" 2>> $H/b2.log
done
gcc -O2 -I$H -I$M -DHAVE_CONFIG_H -DFPM_64BIT -o $H/ref /mnt/d/tmp/madref.c $H/*.o 2>> $H/b2.log
gcc -O2 -I$H -I$M -DHAVE_CONFIG_H -DFPM_64BIT -o $H/mul /mnt/d/tmp/madmul.c $H/*.o 2>> $H/b2.log
printf "  host rebuilt: ref %s  mul %s\n" \
  "$([ -x $H/ref ] && echo yes || echo NO)" "$([ -x $H/mul ] && echo yes || echo NO)"
echo "  --- decode reference with OPT_SPEED ---"
$H/ref $D/silent.mp3 2>&1 | sed 's/^/    /'
