#!/bin/sh
R=/mnt/d/tmp/ppc-warpos-gcc
cd $R || exit 1

echo "##### 1. what changed #####"
git diff --stat | sed 's/^/  /'
echo "  --- the flag is gone from the recipes? ---"
grep -n "CFLAGS=\|CXXFLAGS=" README.md | sed 's/^/    /'

echo
echo "##### 2. commit #####"
git add -A
cat > /tmp/mq.txt <<'EOF'
README: put -mrelocatable in the spec, not in CFLAGS

The warpup spec ships an empty *self_spec: section at line 133.  Filled
with %{!mrelocatable:%{!mno-relocatable:-mrelocatable}} it makes every
compile through --specs=warpup relocatable by default, and unlike a
flag in CFLAGS it cannot be discarded by a configure script, because
*self_spec: is applied to the driver's own command line
(gcc/gcc.c:1609, :5077, :5084).  The %{mrelocatable} already in the
*asm: spec fires too - checked with -###, the as line carries it with
the spec filled and not without.

Verified byte-identical with no flag on the command line: needgcc.c,
tmoc.c, throwtest.cpp, fsthrow.cpp, fbtest2.cpp and startupwos.c, all
at HA=0 LO=0 with a .got2 section; -mno-relocatable still opts out.
The three recipes no longer pass the flag.

Also records an open problem: these recipes generate a c++config.h
with 135 _GLIBCXX_* defines where the stock installed header has 171,
missing _GLIBCXX_HAS_GTHREADS and every long-double math macro, while
33 of those 34 functions are in fact present in the archives.  What is
established is that GCC_NO_EXECUTABLES makes every probe a compile
test, not a link test; what is not established is why the morphos case
supplies no hardcoded answers.  Moving the flag to the spec does not
change that header at all.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>
EOF
git commit -F /tmp/mq.txt -q
git log --oneline -3 | sed 's/^/  /'
echo "  --- clean? ---"
git status --porcelain | sed 's/^/    /'
echo "  (no lines above = clean)"
