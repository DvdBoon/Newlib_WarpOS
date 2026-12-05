#!/bin/sh
# stacktest needs the NETWORK include tree as well as the normal one.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
NET=/gg/ppc-warpos/netinclude
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/stacktest
T=/mnt/d/tmp/gcctest
rm -rf $K; mkdir -p $K

cd $B || exit 1
# netinclude FIRST, so its sys/socket.h is the one that supplies the
# __Psocket wrappers rather than any same-named header from the normal tree.
INC="-I$NET -I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### compile #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
  -c $T/stacktest.c -o $K/stacktest.o > $K/c.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s\n" "$?" \
  "$([ -f $K/stacktest.o ] && stat -c%s $K/stacktest.o || echo NONE)" \
  "$(grep -c 'error:' $K/c.log)" "$(grep -c 'warning:' $K/c.log)"
grep -E 'error:|warning:' $K/c.log | head -12 | sed 's/^/    /'
[ -f $K/stacktest.o ] || { echo "  no object -- see $K/c.log"; exit 1; }

echo
echo "##### which wrappers did it actually pick up? #####"
echo "  undefined symbols that matter:"
ppc-morphos-nm --undefined-only $K/stacktest.o | awk '{print $NF}' \
  | grep -E "^(__Psocket|__Pgethostname|__Pgethostbyname|__Precv|ioctl|socket|recv|gethostname|gethostbyname)$" \
  | sed 's/^/    /'
echo "  (the __P* names mean netinclude's sys/socket.h wrappers are in use)"

echo
echo "##### link against the INSTALLED archive #####"
# No -L override here: the three fixes under test (7b4e20a's ENETDOWN among
# them) are already installed, and 20e42dd is the current tip.
$LD -s -o $K/stacktest.exe $V/wosstart68k.o $L/startupwos.o $K/stacktest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y __Psocket -y __init_bsdsocket > $K/l.out 2> $K/l.err
printf "  ld exit %s   %s b\n" "$?" \
  "$([ -f $K/stacktest.exe ] && stat -c%s $K/stacktest.exe || echo NONE)"
grep -E "definition of (__Psocket|__init_bsdsocket)" $K/l.err $K/l.out 2>/dev/null \
  | sed 's|.*/ppc-warpos-ld: ||' | sed 's/^/    /'
[ -f $K/stacktest.exe ] || { head -20 $K/l.err | sed 's/^/    /'; exit 1; }

echo
echo "##### the installed bsdsocket.o really carries ENETDOWN (115) #####"
ppc-morphos-ar p $NL/libglosswos.a bsdsocket.o > $K/bsd.o 2>/dev/null
printf "    li rN,115 (ENETDOWN) = %s   li rN,13 (old EACCES) = %s\n" \
  "$(ppc-morphos-objdump -d $K/bsd.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,115\b')" \
  "$(ppc-morphos-objdump -d $K/bsd.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,13\b')"

printf "  elf2exe mentions in all logs: %s\n" \
  "$(grep -ci elf2exe $K/*.log $K/l.out $K/l.err 2>/dev/null | awk -F: '{s+=$2} END{print s+0}')"

cp $K/stacktest.exe /mnt/d/Downloads/stacktest.exe && \
  printf "\nDELIVERED  D:\\\\Downloads\\\\stacktest.exe  (%s b)\n" \
    "$(stat -c%s /mnt/d/Downloads/stacktest.exe)"
echo DONE
