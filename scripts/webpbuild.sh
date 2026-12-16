#!/bin/sh
# libwebp 1.6.0 for WarpOS.  An ADDITION, so there is no installed archive to
# compare against -- the link test and the hardware run are the whole proof.
#
# -DWORDS_BIGENDIAN=1 IS LOAD-BEARING: libwebp tests ONLY that macro, which
# normally comes from autoconf's config.h.  Without it this big-endian target
# is treated as little-endian.  Same shape as FLAC's CPU_IS_BIG_ENDIAN.
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
A=/mnt/d/tmp/wos-libs/libwebp/dl/libwebp-1.6.0
B=/mnt/d/tmp/webpbuild; rm -rf $B; mkdir -p $B; cd $B || exit 1

echo "=== 0. is WORDS_BIGENDIAN really the ONLY endianness switch? (whole tree) ==="
printf "  WORDS_BIGENDIAN sites: %s\n" "$(grep -rl 'WORDS_BIGENDIAN' $A/src $A/sharpyuv 2>/dev/null | wc -l)"
grep -rn 'WORDS_BIGENDIAN' $A/src $A/sharpyuv 2>/dev/null | sed "s|$A/||" | sed 's/^/    /'
printf "  files consulting __BYTE_ORDER__ or __BIG_ENDIAN__ instead: %s\n" \
  "$(grep -rl '__BYTE_ORDER__\|__BIG_ENDIAN__' $A/src $A/sharpyuv 2>/dev/null | wc -l)"
grep -rln '__BYTE_ORDER__\|__BIG_ENDIAN__' $A/src $A/sharpyuv 2>/dev/null | sed "s|$A/||" | sed 's/^/    /'

CC="ppc-morphos-gcc --specs=warpup"
CFLAGS="-O2 -mrelocatable -DWORDS_BIGENDIAN=1 -I$A -I$A/src"

DEC="alpha_dec buffer_dec frame_dec idec_dec io_dec quant_dec tree_dec vp8_dec vp8l_dec webp_dec"
ENC="alpha_enc analysis_enc backward_references_cost_enc backward_references_enc config_enc cost_enc filter_enc frame_enc histogram_enc iterator_enc near_lossless_enc picture_csp_enc picture_enc picture_psnr_enc picture_rescale_enc picture_tools_enc predictor_enc quant_enc syntax_enc token_enc tree_enc vp8l_enc webp_enc"
DSP="alpha_processing cost cpu dec dec_clip_tables enc filters lossless lossless_enc rescaler ssim upsampling yuv"
UTL="bit_reader_utils bit_writer_utils color_cache_utils filters_utils huffman_encode_utils huffman_utils palette quant_levels_dec_utils quant_levels_utils random_utils rescaler_utils thread_utils utils"
SYU="sharpyuv sharpyuv_cpu sharpyuv_csp sharpyuv_dsp sharpyuv_gamma"

echo
echo "=== 1. compile ==="
OK=0; FAIL=0
build() {  # $1 = subdir, $2 = list, $3 = object prefix
  for u in $2; do
    if $CC $CFLAGS -c "$A/$1/$u.c" -o "$3$u.o" 2> "$3$u.log"; then OK=$((OK+1))
    else FAIL=$((FAIL+1)); printf "    FAILED %s/%s\n" "$1" "$u"
         grep -m3 -o 'error:.*' "$3$u.log" | sed 's/^/        /'; fi
  done
}
build src/dec   "$DEC" ""
build src/enc   "$ENC" ""
build src/dsp   "$DSP" "dsp_"
build src/utils "$UTL" ""
build sharpyuv  "$SYU" ""
printf "  compiled %s   failed %s   warnings %s\n" "$OK" "$FAIL" \
  "$(cat *.log 2>/dev/null | grep -c 'warning:')"
cat *.log 2>/dev/null | grep 'warning:' | sed 's/.*warning: //' | sort | uniq -c | sort -rn | head -5 | sed 's/^/      /'
[ "$FAIL" -gt 0 ] && exit 1

echo
echo "=== 2. archive ==="
$BU/ppc-amigaos-ar rc libwebp.a *.o && $BU/ppc-amigaos-ranlib libwebp.a
printf "  libwebp.a %s b, %s members\n" "$(stat -c%s libwebp.a)" "$($BU/ppc-amigaos-ar t libwebp.a | wc -l)"
printf "  ADDR16_HA %s   ADDR16_LO %s\n" \
  "$($BU/ppc-amigaos-objdump -r libwebp.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-amigaos-objdump -r libwebp.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "=== 3. the six entry points SDL_image needs ==="
for s in WebPGetInfo WebPGetFeatures WebPGetFeaturesInternal WebPDecodeRGBInto WebPDecodeRGBAInto WebPFree; do
  printf "  %-26s %s\n" "$s" \
    "$($BU/ppc-amigaos-nm libwebp.a 2>/dev/null | awk -v S="$s" 'NF>=3 && $2=="T" && $3==S{print "T"}' | head -1 || echo MISSING)"
done

echo
echo "=== 4. unresolved against /gg ==="
L=/gg/ppc-warpos/newlib/lib
$BU/ppc-amigaos-nm libwebp.a 2>/dev/null | awk '$1=="U"{print $2}' | sort -u > need.sym
$BU/ppc-amigaos-nm libwebp.a 2>/dev/null | awk 'NF>=3 && $2!="U"{print $3}' | sort -u > self.sym
for a in libcwos.a libglosswos.a libmwos.a libgccwos.a; do
  [ -f $L/$a ] && $BU/ppc-amigaos-nm $L/$a 2>/dev/null | awk 'NF>=3 && $2!="U"{print $3}'
done | sort -u > have.sym
cat self.sym have.sym | sort -u > all.have
printf "  imports %s   unresolved: %s\n" "$(wc -l < need.sym)" "$(comm -23 need.sym all.have | wc -l)"
comm -23 need.sym all.have | head -12 | sed 's/^/      /'
