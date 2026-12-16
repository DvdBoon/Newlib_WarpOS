#!/bin/sh
# libmikmod 3.3.17 for WarpOS.  Upgrade from the installed 3.3.11.
#
# config.h is written from MEASURED probes (mmprobe.sh), not from assumptions:
# every HAVE_*_H below compiled standalone, every HAVE_<fn> compiled AND
# linked.  dlfcn.h is absent, so MIKMOD_DYNAMIC stays off -- which matches the
# SDL_LoadObject stubs in this port anyway.
#
# Drivers: exactly the five the installed 3.3.11 archive had -- ahi, raw,
# aiff, wav, nos.  mdreg.c registers by #ifdef DRV_*, so anything else would
# pull another platform's driver source.
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
A=/mnt/d/tmp/wos-libs/libmikmod/gz/libmikmod-3.3.17
G=/gg/ppc-warpos
L=$G/newlib/lib
B=/mnt/d/tmp/mmbuild; rm -rf $B; mkdir -p $B; cd $B || exit 1

echo "=== 0. does the INSTALLED archive use pthreads?  match it ==="
printf "  pthread imports in installed libmikmod.a: %s\n" \
  "$($BU/ppc-amigaos-nm $L/libmikmod.a 2>/dev/null | awk '$1=="U"{print $2}' | grep -c '^pthread_')"

cat > config.h <<'EOF'
/* config.h for libmikmod 3.3.17 on WarpOS -- hand-written because configure
   cannot run on this cross target.  Every knob here was MEASURED, not
   assumed: see mmprobe.sh.  */
#define PACKAGE         "libmikmod"
#define PACKAGE_NAME    "libmikmod"
#define PACKAGE_TARNAME "libmikmod"
#define PACKAGE_VERSION "3.3.17"
#define PACKAGE_STRING  "libmikmod 3.3.17"
#define VERSION         "3.3.17"
#define STDC_HEADERS 1

/* headers -- each compiled standalone */
#define HAVE_DEVICES_AHI_H 1
#define HAVE_FCNTL_H 1
#define HAVE_LIMITS_H 1
#define HAVE_MALLOC_H 1
#define HAVE_MEMORY_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_STDINT_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRINGS_H 1
#define HAVE_STRING_H 1
#define HAVE_SYS_IOCTL_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_SYS_WAIT_H 1
#define HAVE_UNISTD_H 1
/* dlfcn.h is ABSENT on this target -- so no HAVE_DLFCN_H, no MIKMOD_DYNAMIC */

/* functions -- each compiled AND linked */
#define HAVE_SNPRINTF 1
#define HAVE_SETENV 1
#define HAVE_SRANDOM 1
#define HAVE_POSIX_MEMALIGN 1

/* drivers: the five the installed 3.3.11 build had */
#define DRV_AHI 1
#define DRV_AIFF 1
#define DRV_RAW 1
#define DRV_WAV 1
EOF
printf "  config.h written: %s b, %s defines\n" "$(stat -c%s config.h)" "$(grep -c '^#define' config.h)"

CC="ppc-morphos-gcc --specs=warpup"
CFLAGS="-O2 -mrelocatable -DHAVE_CONFIG_H"
INC="-I. -I$A/include -I$G/include -I$G/os-includeppc"

echo
echo "=== 1. compile exactly the 47 the installed archive holds ==="
OK=0; FAIL=0
for m in $($BU/ppc-amigaos-ar t $L/libmikmod.a); do
  base=$(basename $m .o)
  src=$(find $A/playercode $A/loaders $A/drivers $A/depackers $A/mmio $A/posix \
        -name "$base.c" 2>/dev/null | head -1)
  if [ -z "$src" ]; then printf "    NO SOURCE %s\n" "$m"; FAIL=$((FAIL+1)); continue; fi
  if $CC $CFLAGS $INC -c "$src" -o "$base.o" 2> "$base.log"; then OK=$((OK+1))
  else FAIL=$((FAIL+1)); printf "    FAILED %s\n" "$base"
       grep -m4 -oE '(error|fatal error):.*' "$base.log" | sed 's/^/        /'; fi
done
printf "  compiled %s   failed %s   warnings %s\n" "$OK" "$FAIL" \
  "$(cat *.log 2>/dev/null | grep -c 'warning:')"
cat *.log 2>/dev/null | grep 'warning:' | sed 's/.*warning: //' | sort | uniq -c | sort -rn | head -6 | sed 's/^/      /'
[ "$FAIL" -gt 0 ] && exit 1

echo
echo "=== 2. THE THREE NUMBERS ==="
$BU/ppc-amigaos-ar rc libmikmod.a *.o && $BU/ppc-amigaos-ranlib libmikmod.a
printf "  libmikmod.a %s b, %s members (installed 393814 b, 47)\n" \
  "$(stat -c%s libmikmod.a)" "$($BU/ppc-amigaos-ar t libmikmod.a | wc -l)"
printf "  ADDR16_HA %s   ADDR16_LO %s   (installed 1019 / 1986)\n" \
  "$($BU/ppc-amigaos-objdump -r libmikmod.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-amigaos-objdump -r libmikmod.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "=== 3. step 4: exports, raw and with gcc serials stripped ==="
$BU/ppc-amigaos-nm $L/libmikmod.a 2>/dev/null | awk 'NF>=3 && $2!="U"{print $3}' | sort -u > old.sym
$BU/ppc-amigaos-nm libmikmod.a    2>/dev/null | awk 'NF>=3 && $2!="U"{print $3}' | sort -u > new.sym
printf "  installed %s defs, rebuilt %s   LOST %s   gained %s\n" \
  "$(wc -l < old.sym)" "$(wc -l < new.sym)" \
  "$(comm -23 old.sym new.sym | wc -l)" "$(comm -13 old.sym new.sym | wc -l)"
sed 's/\.[0-9][0-9]*$//' old.sym | sort -u > old.base
sed 's/\.[0-9][0-9]*$//' new.sym | sort -u > new.base
printf "  serials stripped: LOST %s   gained %s\n" \
  "$(comm -23 old.base new.base | wc -l)" "$(comm -13 old.base new.base | wc -l)"
comm -23 old.base new.base | head -12 | sed 's/^/      lost: /'

echo
echo "=== 4. the 23 names libSDL_mixer imports: all present? ==="
$BU/ppc-amigaos-nm $L/libSDL_mixer.a 2>/dev/null | awk '$1=="U"{print $2}' | sort -u \
  | grep -E '^MikMod_|^Player_|^Sample_|^MD_|^md_|^Voice_|^Unimod|^MUnit' > mix.want
MISS=0
while read -r s; do grep -qx "$s" new.sym || { printf "      MISSING %s\n" "$s"; MISS=$((MISS+1)); }; done < mix.want
printf "  of %s wanted by the mixer, missing: %s\n" "$(wc -l < mix.want)" "$MISS"

echo
echo "=== 5. unresolved against /gg ==="
$BU/ppc-amigaos-nm libmikmod.a 2>/dev/null | awk '$1=="U"{print $2}' | sort -u > need.sym
for a in $L/*.a $G/lib/*.a; do
  case "$a" in *.pre-*) continue ;; esac
  [ -f "$a" ] && $BU/ppc-amigaos-nm "$a" 2>/dev/null | awk 'NF>=3 && $2!="U"{print $3}'
done | sort -u > have.sym
printf "  imports %s   unresolved: %s\n" "$(wc -l < need.sym)" "$(comm -23 need.sym have.sym | wc -l)"
comm -23 need.sym have.sym | head -12 | sed 's/^/      /'
