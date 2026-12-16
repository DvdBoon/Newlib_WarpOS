#!/bin/sh
set -u
BU=/home/dennis/bu-ppc-install/bin
A=/mnt/d/tmp/enotty-lib/libglosswos.a
echo "=== what symbols isatty.o actually defines ==="
$BU/ppc-amigaos-nm "$A" 2>/dev/null | grep -iA4 'isatty\.o:' | head -12
echo
echo "=== any isatty symbol in the archive index ==="
$BU/ppc-amigaos-nm --defined-only "$A" 2>/dev/null | grep -i isatty
echo
echo "=== do probe 2 and probe 3 differ at all? ==="
P2=/mnt/d/tmp/einvalprobe-build/einvalprobe2.exe
P3=/mnt/d/tmp/enotty-build/einvalprobe3.exe
printf "  probe2 %s b, probe3 %s b\n" "$(stat -c%s $P2)" "$(stat -c%s $P3)"
printf "  differing bytes: %s\n" "$(cmp -l $P2 $P3 2>&1 | wc -l)"
cmp -l "$P2" "$P3" 2>&1 | head -8 | sed 's/^/      /'
