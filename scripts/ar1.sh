#!/bin/sh
export PATH=/gg/bin:$PATH
O=/mnt/d/tmp/gthrfix
W=/gg/ppc-warpos/lib/libgccwos.a
N=$O/libgccwos.a
D=/mnt/d/tmp/cxxtest

echo "##### 1. what is the gthr member called inside the archive? #####"
ppc-morphos-ar t $W | grep -i gthr | sed 's/^/  /'
MEMBER=$(ppc-morphos-ar t $W | grep -i gthr | head -1)
if [ -z "$MEMBER" ]; then echo "  no gthr member found - stopping"; exit 1; fi
echo "  member = $MEMBER"

echo
echo "##### 2. make the copy and replace just that member #####"
cp $W $N
cp $O/after/gthr-morphos.o $O/$MEMBER
ppc-morphos-ar r $N $O/$MEMBER
echo "  ar exit: $?"
ppc-morphos-ranlib $N
echo "  ranlib exit: $?"

echo
echo "##### 3. the copy, measured against the original #####"
for a in $W $N; do
  printf "  %-44s %8s bytes  %3s members  HA=%-4s LO=%s\n" "$a" \
    "$(stat -c%s $a)" "$(ppc-morphos-ar t $a | wc -l)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done

echo
echo "##### 4. the three functions, before and after #####"
for s in __gthread_mutex_timedlock __gthread_recursive_mutex_timedlock __gthread_cond_wait_recursive; do
  printf "  %-38s original=%s  patched copy=%s\n" "$s" \
    "$(ppc-morphos-nm $W 2>/dev/null | grep -cE " T $s\$")" \
    "$(ppc-morphos-nm $N 2>/dev/null | grep -cE " T $s\$")"
done

echo
echo "##### 5. every gthr symbol the C++ test needs, against the patched copy #####"
ppc-morphos-nm $D/c.o | grep ' U ' | grep -oE "__gthread_[a-z_0-9]+" | sort -u > /tmp/need
ppc-morphos-nm $N | grep ' T ' | awk '{print $3}' | sort -u > /tmp/have
while read s; do printf "  %-38s %s\n" "$s" "$(grep -cx "$s" /tmp/have)"; done < /tmp/need
echo "  unresolved:"
comm -23 /tmp/need /tmp/have | sed 's/^/    /'
echo "  (nothing listed = the archive satisfies the test)"
