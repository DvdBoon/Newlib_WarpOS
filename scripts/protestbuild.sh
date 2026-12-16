#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld

echo "##### 1. compile #####"
rm -f $G/protest.o $G/protest.exe
ppc-morphos-gcc --specs=warpup -O2 -Wall -c $G/protest.c -o $G/protest.o 2> $G/protest.log
printf "  object: %s   errors %s   warnings %s\n" \
  "$([ -f $G/protest.o ] && stat -c%s $G/protest.o || echo NONE)" \
  "$(grep -c 'error:' $G/protest.log)" "$(grep -c 'warning:' $G/protest.log)"
grep -E "error:|warning:" $G/protest.log | head -10 | sed 's/^/    /'
[ -f $G/protest.o ] || exit 1

echo
echo "##### 2. which libgloss functions it pulls in #####"
ppc-morphos-nm $G/protest.o | awk '$1=="U"{printf "  %s\n", $2}' | sort \
  | grep -E "chmod|stat|open|access|fopen|remove|close|write|flush" | sed 's/^/  /'

echo
echo "##### 3. link #####"
$LD -s -o $G/protest.exe $V/wosstart68k.o $L/startupwos.o $G/protest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2> $G/protest.trace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $G/protest.exe 2>/dev/null)" \
  "$(grep -c 'undefined reference' $G/protest.trace)"
grep -m5 'undefined reference' $G/protest.trace | sed 's/^/    /'

echo
echo "##### 4. confirm it resolved against the INSTALLED libgloss #####"
printf "  libglosswos.a in use: %s (%s bytes)\n" \
  "$NL/libglosswos.a" "$(stat -c%s $NL/libglosswos.a 2>/dev/null)"
printf "  chmod defined there: %s\n" \
  "$(ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T" && $3=="chmod"{print "yes"}' | head -1)"

echo
echo "##### 5. deliver #####"
if [ -s $G/protest.exe ]; then
  cp $G/protest.exe /mnt/d/Downloads/protest_warpos.exe
  printf "  delivered %s bytes, copy matches: %s\n" \
    "$(stat -c%s /mnt/d/Downloads/protest_warpos.exe)" \
    "$(cmp -s $G/protest.exe /mnt/d/Downloads/protest_warpos.exe && echo yes || echo NO)"
else
  echo "  nothing to deliver"
fi
