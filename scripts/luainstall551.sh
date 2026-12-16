#!/bin/sh
# Remove the 5.4.0/5.3.5 Lua in /gg and install 5.5.1: archive, four headers,
# and the two hunk binaries in /gg/bin.  Every replaced file is backed up.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-amigaos-ld
G=/gg/ppc-warpos
S=/mnt/d/tmp/wos-libs/lua/lua-5.5.1/src
B=/mnt/d/tmp/wos-libs/lua/build
ST=$(date +%Y%m%d-%H%M%S)

echo "=== 1. archive-index check on the 5.5.1 archive ==="
W=/mnt/d/tmp/lua551-idx; rm -rf $W; mkdir -p $W
( cd $W && $BU/ppc-amigaos-ar x $B/liblua.a )
bad=0; for f in $W/*; do $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || { bad=$((bad+1)); echo "  NON-ELF $(basename $f)"; }; done
printf "  members %s, non-ELF %s\n" "$($BU/ppc-amigaos-ar t $B/liblua.a | wc -l)" "$bad"
printf "  nm 'T lua_newstate' : %s   'T luaL_newstate' : %s\n" \
  "$($BU/ppc-amigaos-nm --defined-only $B/liblua.a 2>/dev/null | grep -cw 'T lua_newstate')" \
  "$($BU/ppc-amigaos-nm --defined-only $B/liblua.a 2>/dev/null | grep -cw 'T luaL_newstate')"
[ "$bad" = 0 ] || { echo "  STOP"; exit 1; }

echo
echo "=== 2. back up then replace ==="
for f in $G/newlib/lib/liblua.a $G/include/lua.h $G/include/luaconf.h \
         $G/include/lualib.h $G/include/lauxlib.h /gg/bin/lua /gg/bin/luac; do
  [ -e "$f" ] && { cp -p "$f" "$f.pre-551-$ST"; printf "  backed up %-40s %8s b\n" "$(basename $f)" "$(stat -c%s $f)"; }
done
cp $B/liblua.a  $G/newlib/lib/liblua.a  || exit 1
for h in lua.h luaconf.h lualib.h lauxlib.h; do cp $S/$h $G/include/$h || exit 1; done
cp $B/lua551.exe  /gg/bin/lua  || exit 1
cp $B/luac551.exe /gg/bin/luac || exit 1

echo
echo "=== 3. verify every installed file against its source ==="
printf "  liblua.a   %8s b  %s\n" "$(stat -c%s $G/newlib/lib/liblua.a)" "$(cmp -s $B/liblua.a $G/newlib/lib/liblua.a && echo identical || echo DIFFERS)"
for h in lua.h luaconf.h lualib.h lauxlib.h; do
  printf "  %-10s %8s b  %s\n" "$h" "$(stat -c%s $G/include/$h)" "$(cmp -s $S/$h $G/include/$h && echo identical || echo DIFFERS)"
done
printf "  bin/lua    %8s b  %s\n" "$(stat -c%s /gg/bin/lua)"  "$(cmp -s $B/lua551.exe /gg/bin/lua && echo identical || echo DIFFERS)"
printf "  bin/luac   %8s b  %s\n" "$(stat -c%s /gg/bin/luac)" "$(cmp -s $B/luac551.exe /gg/bin/luac && echo identical || echo DIFFERS)"

echo
echo "=== 4. do the installed header and archive now AGREE on 5.5.1? ==="
grep -nE 'define LUA_VERSION_(MAJOR|MINOR|RELEASE)_N' $G/include/lua.h | sed 's/^/      /'
printf "  archive version string : %s\n" "$(strings $G/newlib/lib/liblua.a | grep -m1 -E 'Lua 5\.[0-9]+')"
printf "  lua_newuserdatauv in archive (5.4+ spelling) : %s\n" "$($BU/ppc-amigaos-nm --defined-only $G/newlib/lib/liblua.a | grep -cw 'T lua_newuserdatauv')"
printf "  lua_newuserdatauv declared in header         : %s\n" "$(grep -c 'lua_newuserdatauv' $G/include/lua.h)"

echo
# STEP 5 ONLY HOLDS WHILE libc AND libgloss ARE THE ONES OF THAT DAY.
# lua551.exe was linked 5 Dec 2026 19:51:20 against libglosswos.a 235596 b and
# libcwos.a 1260832 b.  Both have moved since, and on 6 Dec the relink came out
# 585024 b against the delivered 584956 b.  Measured, bisected one library at a
# time: old libgloss alone 584900 (-124), old libc alone 585080 (+56), both
# period-correct 584956 and BYTE-IDENTICAL.  -124 + 56 = -68.
# So a "differs" here is NOT evidence of a bad install -- it means a library
# changed.  To make it conclusive, relink against the dated backups
# libglosswos.a.pre-renamefix-20261205-210639 and
# libcwos.a.pre-locale-20261205-225105, which reproduces the delivered binary
# exactly.  Lua does link libgloss members (read.o, open.o, rename.o), so this
# will drift again; it does NOT link usleep.o.
echo "=== 5. relink from the INSTALLED pair and compare to the delivered binary ==="
cd $B || exit 1
$LD -s -o lua_from_installed.exe /mnt/d/tmp/wosstart/wosstart68k.o \
   /gg/ppc-warpos/lib/startupwos.o lua_main.o \
   -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib \
   -llua -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o 2>fi.err \
 && printf "  relink %s b, undefined %s, vs delivered: %s\n" \
      "$(stat -c%s lua_from_installed.exe)" "$(grep -ci undefined fi.err)" \
      "$(cmp -s lua_from_installed.exe /mnt/d/Downloads/lua551.exe && echo IDENTICAL || echo differs)" \
 || { echo "  RELINK FAILED:"; head -10 fi.err | sed 's/^/      /'; }
