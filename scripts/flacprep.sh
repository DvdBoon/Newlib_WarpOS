#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/flac
W=$D/flac-1.5.0
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=$D/keep

echo "##### 1. what the source tree offers as public headers #####"
for d in FLAC FLAC++; do
  printf "  %s/ in the source (include/%s):\n" "$d" "$d"
  ls -1 $W/include/$d/*.h 2>/dev/null | sed "s#.*/#      #"
done

echo
echo "##### 2. what is installed now #####"
for d in FLAC FLAC++; do
  printf "  %s installed:\n" "$d"
  ls -1 $INC/$d/*.h 2>/dev/null | sed "s#.*/#      #" || echo "      (directory absent)"
done
printf "  stray copies at the include root: %s\n" \
  "$(ls -1 $INC/*.h 2>/dev/null | grep -icE '/(all|assert|callback|export|format|metadata|ordinals|stream_decoder|stream_encoder)\.h$')"

echo
echo "##### 3. header-by-header diff, installed vs new #####"
for d in FLAC FLAC++; do
  for n in $W/include/$d/*.h; do
    [ -f "$n" ] || continue
    h=$(basename $n); i=$INC/$d/$h
    if [ ! -f "$i" ]; then printf "  %-24s NEW (%s b)\n" "$d/$h" "$(stat -c%s $n)"
    elif cmp -s "$i" "$n"; then printf "  %-24s identical (%s b)\n" "$d/$h" "$(stat -c%s $i)"
    else printf "  %-24s %s -> %s bytes\n" "$d/$h" "$(stat -c%s $i)" "$(stat -c%s $n)"; fi
  done
done

echo
echo "##### 4. the archives as built, and as installed #####"
for a in libFLAC libFLAC++; do
  printf "  %-12s built %8s b / %2s members   installed %8s b / %2s members\n" "$a" \
    "$(stat -c%s $W/$a.a 2>/dev/null)" "$(ppc-morphos-ar t $W/$a.a 2>/dev/null | wc -l)" \
    "$(stat -c%s $NL/$a.a 2>/dev/null)" "$(ppc-morphos-ar t $NL/$a.a 2>/dev/null | wc -l)"
done

echo
echo "##### 5. who under /gg references FLAC, and which symbols #####"
for p in $NL/*.a; do
  n=$(ppc-morphos-nm "$p" 2>/dev/null | awk '$1=="U" && $2 ~ /^FLAC/{print $2}' | sort -u | wc -l)
  [ "$n" = "0" ] || printf "  %-24s %s undefined FLAC symbols\n" "$(basename $p)" "$n"
done
echo "  the symbols libSDL_mixer wants:"
ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk '$1=="U" && $2 ~ /^FLAC/{print $2}' | sort -u | sed 's/^/      /'

echo
echo "##### 6. does the newly built libFLAC.a define all of them? #####"
ppc-morphos-nm $W/libFLAC.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/new.names
n=0; miss=0
for s in $(ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk '$1=="U" && $2 ~ /^FLAC/{print $2}' | sort -u); do
  n=$((n+1)); grep -qx "$s" $K/new.names || { printf "      MISSING %s\n" "$s"; miss=$((miss+1)); }
done
printf "  needs %s, absent from the new build %s\n" "$n" "$miss"
