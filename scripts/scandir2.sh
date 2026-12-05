#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git
NL=/gg/ppc-warpos/newlib/lib
G=/gg/ppc-warpos
K=/mnt/d/tmp/scandirfix; rm -rf $K; mkdir -p $K; cd $B || exit 1
INC="-I. -I$R/newlib/include -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "############ 1. are the declarations now VISIBLE after cpp? ############"
cat > sv.c <<'EOF'
#include <dirent.h>
int x;
EOF
printf "  scandir decl survives cpp : %s\n" \
  "$(ppc-morphos-gcc --specs=warpup $INC -E sv.c 2>/dev/null | grep -c 'scandir')"
printf "  alphasort decl survives   : %s\n" \
  "$(ppc-morphos-gcc --specs=warpup $INC -E sv.c 2>/dev/null | grep -c 'alphasort')"
printf "  the prototype             : %s\n" \
  "$(ppc-morphos-gcc --specs=warpup $INC -E sv.c 2>/dev/null | grep -m1 'alphasort')"

echo
echo "############ 2. compile the implementation against that visible decl ############"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
  -c $R/libgloss/scandir.c -o $K/scandir.o > $K/c.log 2>&1
printf "  scandir.o %s  errors %s  warnings %s\n" \
  "$([ -f $K/scandir.o ] && stat -c'%s b' $K/scandir.o || echo FAILS)" \
  "$(grep -cE ' error:' $K/c.log)" "$(grep -c 'warning:' $K/c.log)"
grep -E ' error:|warning:' $K/c.log | head -8 | sed 's/^/      /'
[ -f $K/scandir.o ] || exit 1
printf "  HA %s LO %s  defines: %s\n" \
  "$(ppc-morphos-readelf -r $K/scandir.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/scandir.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-nm --defined-only $K/scandir.o | awk '$2=="T"{printf "%s ", $3}')"

echo
echo "############ 3. a caller sees the right types -- compile a user program ############"
cat > $K/usr.c <<'EOF'
#include <dirent.h>
#include <stdio.h>
static int pick(const struct dirent *d) { return d->d_name[0] != '.'; }
int main(void)
{
    struct dirent **l = 0;
    int n = scandir("PROGDIR:", &l, pick, alphasort);
    printf("n=%d\n", n);
    return 0;
}
EOF
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
  -c $K/usr.c -o $K/usr.o > $K/u.log 2>&1
printf "  caller %s  errors %s  warnings %s  (0 warnings = the prototype matched)\n" \
  "$([ -f $K/usr.o ] && echo COMPILES || echo FAILS)" \
  "$(grep -cE ' error:' $K/u.log)" "$(grep -c 'warning:' $K/u.log)"
grep -E ' error:|warning:' $K/u.log | head -6 | sed 's/^/      /'

echo
echo "############ 4. patched archive, NOT installed ############"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a scandir.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
printf "  installed %s b / %s members -> patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $K/patched.a)" "$(ppc-morphos-ar t $K/patched.a | wc -l)"
printf "  scandir T: %s   alphasort T: %s\n" \
  "$(ppc-morphos-nm --defined-only $K/patched.a 2>/dev/null | awk '$2=="T" && $3=="scandir"' | wc -l)" \
  "$(ppc-morphos-nm --defined-only $K/patched.a 2>/dev/null | awk '$2=="T" && $3=="alphasort"' | wc -l)"
printf "  globals lost: %s\n" \
  "$(comm -23 <(ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u) <(ppc-morphos-nm $K/patched.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u) | tr '\n' ' ')"
