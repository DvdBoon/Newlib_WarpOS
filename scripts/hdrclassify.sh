#!/bin/sh
# Classify the 31 failures.  A count is useless if most of them are headers
# whose author wrote "#error do not include this directly" on purpose.
# Four groups, decided by what the compiler actually said plus a read of the
# file -- not by my impression of the name.
export PATH=/gg/bin:$PATH
I=/gg/ppc-warpos/newlib/include
W=/mnt/d/tmp/hdrsweep

echo "##### A. DELIBERATE: the header itself says do not include it directly #####"
n=0
while IFS="$(printf '\t')" read h c e; do
  case "$e" in
    '#error'*) printf "  %-24s %s\n" "$h" "$(echo "$e" | cut -c1-54)"; n=$((n+1)) ;;
  esac
done < $W/fail.txt
printf "  -> %s headers, by their own instruction.  NOT defects.\n" "$n"

echo
echo "##### B. WRONG LANGUAGE OR WRONG CPU - gcc's own, for other targets #####"
for h in objc/NXConstStr.h objc/Protocol.h objc/Object.h si2vmx.h spe.h mm_malloc.h; do
  grep -q "^$h	" $W/fail.txt && printf "  %-24s %s\n" "$h" \
    "$(grep "^$h	" $W/fail.txt | cut -f3 | cut -c1-48)"
done
echo "  objc/* need an Objective-C compiler; si2vmx is Cell SPU, spe.h is SPE,"
echo "  mm_malloc.h wants __vector.  All shipped by gcc, none the port's."

echo
echo "##### C. REFERENCES A FILE THAT IS NOT THERE - real installation gaps #####"
for h in regdef.h termios.h threads.h utmp.h; do
  grep -q "^$h	" $W/fail.txt || continue
  miss=$(grep "^$h	" $W/fail.txt | cut -f3 | sed 's/: No such.*//')
  found=$(find /gg -name "$(basename $miss)" 2>/dev/null | head -3 | tr '\n' ' ')
  printf "  %-14s wants %-22s found under /gg: %s\n" "$h" "$miss" \
    "${found:-NOWHERE}"
done
echo "  (a program that includes one of these gets a file-not-found, not a"
echo "   type error -- so these cannot be fixed by adding an #include)"

echo
echo "##### D. NEEDS A TYPE FROM ANOTHER HEADER - the ndbm.h / regex.h class #####"
for h in utime.h sys/utime.h sys/dirent.h stdatomic.h ssp/stdio.h machine/setjmp.h; do
  grep -q "^$h	" $W/fail.txt || continue
  printf "  %-18s %2s errors  %s\n" "$h" \
    "$(grep "^$h	" $W/fail.txt | cut -f2)" \
    "$(grep "^$h	" $W/fail.txt | cut -f3 | cut -c1-44)"
  printf "        includes: %s\n" \
    "$(grep -E '^#[[:space:]]*include' $I/$h 2>/dev/null | tr -s ' \t' ' ' | tr '\n' ' ')"
done

echo
echo "##### utime.h in full - the clearest case, and a standard POSIX header #####"
cat -n $I/utime.h 2>/dev/null | sed 's/^/  /'

echo
echo "##### does one include fix it?  tested on a COPY, nothing installed #####"
mkdir -p $W/fix
for pair in "utime.h:sys/types.h" "sys/dirent.h:sys/types.h"; do
  h=${pair%%:*}; add=${pair##*:}
  mkdir -p "$W/fix/$(dirname $h)"
  n=$(grep -n '^#' $I/$h | head -2 | tail -1 | cut -d: -f1)
  awk -v L="$n" -v A="$add" 'NR==L { print; printf "#include <%s>\n", A; next } { print }' \
    $I/$h > $W/fix/$h
  printf '#include <%s>\nint main(void){ return 0; }\n' "$h" > $W/t.c
  ppc-morphos-gcc --specs=warpup -O2 -I$W/fix -c $W/t.c -o $W/t.o > $W/t.log 2>&1
  printf "  %-16s + <%-12s> -> errors %s  %s\n" "$h" "$add>" \
    "$(grep -c 'error:' $W/t.log)" \
    "$(grep -m1 'error:' $W/t.log | sed 's|.*error: ||' | cut -c1-40)"
done
