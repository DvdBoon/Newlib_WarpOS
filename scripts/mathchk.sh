#!/bin/sh
export PATH=/gg/bin:$PATH
G9=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
A=$G9/libstdc++-v3/acinclude.m4
E=/mnt/d/tmp/libstdcxx-externc-build
W=/mnt/d/tmp/mathchk
mkdir -p $W

echo "##### 1. is the INSTALLED libstdc++.a the externc build's, stripped? #####"
cp $E/src/.libs/libstdc++.a $W/cand.a
ppc-morphos-strip --strip-debug $W/cand.a && ppc-morphos-ranlib $W/cand.a
printf "  installed: %s bytes   stripped externc build: %s bytes\n" \
  "$(stat -c%s /gg/ppc-warpos/lib/libstdc++.a)" "$(stat -c%s $W/cand.a)"
if cmp -s /gg/ppc-warpos/lib/libstdc++.a $W/cand.a; then
  echo "  byte-identical - the installed library IS that build's output"
else
  echo "  not byte-identical; differing bytes: $(cmp -l /gg/ppc-warpos/lib/libstdc++.a $W/cand.a 2>/dev/null | wc -l)"
fi

echo
echo "##### 2. every GLIBCXX_CHECK_MATH_SUPPORT site #####"
grep -rn "GLIBCXX_CHECK_MATH_SUPPORT" $G9/libstdc++-v3/ 2>/dev/null | grep -v ChangeLog | sed 's/^/  /'

echo
echo "##### 3. how it tests: the macro body #####"
grep -n -A24 "AC_DEFUN(\[GLIBCXX_CHECK_MATH_SUPPORT\]" $A | sed 's/^/  /'

echo
echo "##### 4. does the underlying check link or compile? #####"
grep -n -A18 "AC_DEFUN(\[GLIBCXX_CHECK_MATH_DECL_AND_LINKAGE_1\]" $A | head -24 | sed 's/^/  /'

echo
echo "##### 5. the actual result for one lost macro, in both logs #####"
for B in $E /mnt/d/tmp/libstdcxx-fsts-build; do
  printf "  --- %s ---\n" "$(basename $B)"
  grep -nE "glibcxx_cv_func_(isnan|acosl|strtold)_(use|link)=" $B/config.log 2>/dev/null | head -8 | sed 's/^/    /'
done
