#!/bin/sh
# Three failures in the Amiga trees look like single-cause bugs rather than
# include-order convention.  Name the exact files.
export PATH=/gg/bin:$PATH
W=/mnt/d/tmp/hdrsweep2

echo "##### 1. 'exex/types.h' - a typo for exec/types.h?  which files #####"
grep -rn 'exex/' /gg/ppc-warpos/include /gg/ppc-warpos/os-includeppc \
  /gg/ppc-warpos/netinclude /gg/ppc-warpos/newlib/include 2>/dev/null | sed 's/^/  /'
printf "  does exec/types.h exist: %s\n" \
  "$(ls /gg/ppc-warpos/os-includeppc/exec/types.h >/dev/null 2>&1 && echo yes || echo no)"
printf "  does exex/ exist anywhere: %s\n" \
  "$(find /gg -type d -name 'exex' 2>/dev/null | wc -l)"

echo
echo "##### 2. 'include:rtgmaster/...' - AmigaOS assign syntax inside #include #####"
grep -rn '#include[[:space:]]*[<"]include:' /gg/ppc-warpos/include \
  /gg/ppc-warpos/os-includeppc /gg/ppc-warpos/netinclude 2>/dev/null | sed 's/^/  /'
printf "  does rtgmaster/rtgsublibs.h exist: %s\n" \
  "$(find /gg -path '*rtgmaster/rtgsublibs.h' 2>/dev/null | head -1 || echo no)"

echo
echo "##### 3. sys/utmp.h - ONE missing file, how many headers does it break? #####"
printf "  headers whose FIRST error is the missing sys/utmp.h:\n"
for f in $W/fail_*.txt /mnt/d/tmp/hdrsweep/fail.txt; do
  [ -f "$f" ] || continue
  grep 'sys/utmp.h: No such' "$f" | cut -f1 | sed "s|^|    $(basename $f | sed 's/fail_//;s/\.txt//'): |"
done
printf "  total: %s\n" \
  "$(cat $W/fail_*.txt /mnt/d/tmp/hdrsweep/fail.txt 2>/dev/null | grep -c 'sys/utmp.h: No such')"
printf "  utmp.h copies that DO exist: %s\n" \
  "$(find /gg -name 'utmp.h' 2>/dev/null | tr '\n' ' ')"
printf "  any sys/utmp.h anywhere: %s\n" \
  "$(find /gg -path '*sys/utmp.h' 2>/dev/null | wc -l)"

echo
echo "##### 4. the same question for the other three missing files #####"
for m in machine/_threads.h machine/regdef.h sys/termios.h; do
  printf "  %-22s exists under /gg: %s   near-misses: %s\n" "$m" \
    "$(find /gg -path "*$m" 2>/dev/null | wc -l)" \
    "$(find /gg -name "$(basename $m)" 2>/dev/null | tr '\n' ' ')"
done

echo
echo "##### 5. the totals across all four trees #####"
printf "  %-22s %6s %6s %6s\n" tree headers clean failing
printf "  %-22s %6s %6s %6s\n" "newlib/include" 173 142 31
for d in os-includeppc include netinclude; do
  f=$(wc -l < $W/fail_$d.txt 2>/dev/null || echo 0)
  case $d in
    os-includeppc) t=839 ;; include) t=270 ;; netinclude) t=112 ;;
  esac
  printf "  %-22s %6s %6s %6s\n" "$d" "$t" "$((t-f))" "$f"
done
printf "  %-22s %6s %6s %6s\n" TOTAL 1394 1210 184
