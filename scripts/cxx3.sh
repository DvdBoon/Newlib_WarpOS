#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/cxxtest
O=/mnt/d/tmp/gthrfix

# variant (b) needs my patched header seen as bits/gthr-default.h
mkdir -p $D/patched-inc/bits
cp $O/gthr-morphos.h $D/patched-inc/bits/gthr-default.h

echo "##### (a) with the INSTALLED (unpatched) gthr header #####"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=c++11 \
  -c /mnt/d/tmp/cxxtest.cpp -o $D/a.o > $D/a.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $D/a.log)"
grep "error:" $D/a.log | head -5 | sed 's/^/    /'
if [ -f $D/a.o ]; then
  echo "  __gthread_* it references:"
  ppc-morphos-nm $D/a.o | grep ' U ' | grep -oE "__gthread_[a-z_0-9]+" | sort -u | sed 's/^/    /'
fi

echo
echo "##### (b) with the PATCHED gthr header first on the include path #####"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=c++11 \
  -I$D/patched-inc \
  -c /mnt/d/tmp/cxxtest.cpp -o $D/b.o > $D/b.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $D/b.log)"
grep "error:" $D/b.log | head -5 | sed 's/^/    /'
if [ -f $D/b.o ]; then
  echo "  __gthread_* it references:"
  ppc-morphos-nm $D/b.o | grep ' U ' | grep -oE "__gthread_[a-z_0-9]+" | sort -u | sed 's/^/    /'
fi

echo
echo "##### does std::timed_mutex even exist with the installed header? #####"
grep -n "timed_mutex\|_GLIBCXX_HAS_GTHREADS\|__GTHREAD_HAS_COND" $D/a.log | head -5 | sed 's/^/  /'
