#!/bin/sh
E=/mnt/d/tmp/libstdcxx-externc-build
G9=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0

echo "##### 1. does config.log mention acosl at all? #####"
printf "  acosl mentions: %s\n" "$(grep -c acosl $E/config.log 2>/dev/null)"
grep -n "acosl" $E/config.log 2>/dev/null | head -8 | sed 's/^/  /'

echo
echo "##### 2. and isnan / sinl / strtold #####"
for f in isnan sinl strtold sincos; do
  printf "  %-10s mentions: %s\n" "$f" "$(grep -c "$f" $E/config.log 2>/dev/null)"
done

echo
echo "##### 3. what CXXFLAGS the math macro installs (linkage.m4:356-360) #####"
sed -n '356,362p' $G9/libstdc++-v3/linkage.m4 | cat -n | sed 's/^/  /'

echo
echo "##### 4. the -mrelocatable mismatch error, in the config.log? #####"
printf "  'compiled normally and linked with modules' : %s\n" \
  "$(grep -c 'compiled normally and linked with modules' $E/config.log 2>/dev/null)"
printf "  'failed to merge target specific data'      : %s\n" \
  "$(grep -c 'failed to merge target specific data' $E/config.log 2>/dev/null)"
grep -n "failed to merge target specific data" $E/config.log 2>/dev/null | head -3 | sed 's/^/    /'

echo
echo "##### 5. is GLIBCXX_CHECK_MATH_SUPPORT even reached for our case? #####"
printf "  'checking for libm' / AC_CHECK_LIB(m,sin) trace: %s\n" \
  "$(grep -c 'checking for sin in -lm' $E/config.log 2>/dev/null)"
grep -n "checking for sin in -lm" -A3 $E/config.log 2>/dev/null | head -8 | sed 's/^/    /'
