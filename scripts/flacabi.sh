#!/bin/sh
# Two questions, both measured:
#  1. are the nine "missing" FLAC_* names SDL_mixer's own?
#  2. does the layout libSDL_mixer.a was compiled against change under 1.5.0?
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/flac
W=$D/flac-1.5.0
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=$D/keep
mkdir -p $K

echo "##### 1. the nine FLAC_* names: who defines them? #####"
for s in FLAC_delete FLAC_init FLAC_jump_to_time FLAC_new_RW FLAC_play \
         FLAC_playAudio FLAC_playing FLAC_setvolume FLAC_stop; do
  printf "  %-20s defined in libSDL_mixer.a: %s\n" "$s" \
    "$(ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk -v n="$s" 'NF==3 && $2!="U" && $3==n {print $1" "$2}' | head -1)"
done
printf "  genuine libFLAC imports (FLAC__ with two underscores): %s\n" \
  "$(ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk '$1=="U" && $2 ~ /^FLAC__/{print $2}' | sort -u | wc -l)"

echo
echo "##### 2. layout probe: sizes and offsets as symbol sizes #####"
cat > $K/abi.c <<'EOF'
#include <FLAC/stream_decoder.h>
#include <FLAC/format.h>
#include <FLAC/metadata.h>
#include <stddef.h>
char s_frame      [sizeof(FLAC__Frame)];
char s_frameheader[sizeof(FLAC__FrameHeader)];
char s_metadata   [sizeof(FLAC__StreamMetadata)];
char s_streaminfo [sizeof(FLAC__StreamMetadata_StreamInfo)];
char o_fh_blocksize   [offsetof(FLAC__FrameHeader, blocksize)        + 1];
char o_fh_samplerate  [offsetof(FLAC__FrameHeader, sample_rate)      + 1];
char o_fh_channels    [offsetof(FLAC__FrameHeader, channels)         + 1];
char o_fh_bps         [offsetof(FLAC__FrameHeader, bits_per_sample)  + 1];
char o_frame_header   [offsetof(FLAC__Frame, header)                 + 1];
char o_frame_subframes[offsetof(FLAC__Frame, subframes)              + 1];
char o_md_data        [offsetof(FLAC__StreamMetadata, data)          + 1];
char o_si_channels    [offsetof(FLAC__StreamMetadata_StreamInfo, channels)        + 1];
char o_si_bps         [offsetof(FLAC__StreamMetadata_StreamInfo, bits_per_sample) + 1];
char o_si_total       [offsetof(FLAC__StreamMetadata_StreamInfo, total_samples)   + 1];
char e_eos    [FLAC__STREAM_DECODER_END_OF_STREAM        + 1];
char e_abort  [FLAC__STREAM_DECODER_ABORTED              + 1];
char e_uninit [FLAC__STREAM_DECODER_UNINITIALIZED        + 1];
char e_wcont  [FLAC__STREAM_DECODER_WRITE_STATUS_CONTINUE + 1];
char e_wabort [FLAC__STREAM_DECODER_WRITE_STATUS_ABORT    + 1];
EOF
for tag in installed new; do
  case $tag in
    installed) I=$INC ;;
    new)       I=$W/include ;;
  esac
  ppc-morphos-gcc --specs=warpup -I$I -c $K/abi.c -o $K/abi_$tag.o 2> $K/abi_$tag.log
  if [ -f $K/abi_$tag.o ]; then
    ppc-morphos-nm --print-size --radix=d $K/abi_$tag.o 2>/dev/null \
      | awk 'NF>=4 {print $4" "$2+0}' | sort > $K/abi_$tag.txt
    printf "  %-9s compiled OK, %s values\n" "$tag" "$(wc -l < $K/abi_$tag.txt)"
  else
    printf "  %-9s FAILED TO COMPILE:\n" "$tag"; grep -m3 error: $K/abi_$tag.log | sed 's/^/      /'
  fi
done

echo
if [ -s $K/abi_installed.txt ] && [ -s $K/abi_new.txt ]; then
  echo "  name                 installed  1.5.0   (offsets are the real value, sizes are exact)"
  join $K/abi_installed.txt $K/abi_new.txt | while read n a b; do
    case $n in o_*|e_*) a=$((a-1)); b=$((b-1)) ;; esac
    if [ "$a" = "$b" ]; then printf "  %-20s %9s %6s   same\n" "$n" "$a" "$b"
    else printf "  %-20s %9s %6s   *** CHANGED ***\n" "$n" "$a" "$b"; fi
  done
  printf "  differing values: %s of %s\n" \
    "$(join $K/abi_installed.txt $K/abi_new.txt | awk '$2!=$3' | wc -l)" \
    "$(join $K/abi_installed.txt $K/abi_new.txt | wc -l)"
fi
