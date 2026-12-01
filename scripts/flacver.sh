#!/bin/sh
export PATH=/gg/bin:$PATH
INC=/gg/ppc-warpos/include
NL=/gg/ppc-warpos/newlib/lib
W=/mnt/d/tmp/wos-libs/flac/flac-1.5.0

echo "== FLAC_API_VERSION_* in the INSTALLED FLAC/export.h =="
grep -nE "define FLAC_API_VERSION_(CURRENT|REVISION|AGE)" $INC/FLAC/export.h | sed 's/^/  /'
echo "== the same in the 1.5.0 source header =="
grep -nE "define FLAC_API_VERSION_(CURRENT|REVISION|AGE)" $W/include/FLAC/export.h | sed 's/^/  /'

echo
echo "== version strings inside the INSTALLED libFLAC.a =="
strings $NL/libFLAC.a 2>/dev/null | grep -niE "libFLAC [0-9]|^1\.[0-9]+\.[0-9]+$" | sort -u | head -5 | sed 's/^/  /'
echo "== version strings inside the NEW libFLAC.a =="
strings $W/libFLAC.a 2>/dev/null | grep -niE "libFLAC [0-9]|^1\.[0-9]+\.[0-9]+$" | sort -u | head -5 | sed 's/^/  /'

echo
echo "== what FLAC__VERSION_STRING is set from, in the new tree =="
grep -rn "FLAC__VERSION_STRING" $W/src/libFLAC/format.c $W/config.h 2>/dev/null | sed 's/^/  /'
