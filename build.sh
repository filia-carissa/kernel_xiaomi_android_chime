#!/bin/bash
set -e

if [[ -f .env ]]; then
  set -a
  source .env
  set +a
fi

: "${BOT_TOKEN:?BOT_TOKEN belum di-set}"
: "${CHAT_ID:?CHAT_ID belum di-set}"

START_TIME=$(date +%s)

upload_telegram() {
  local exit_code=$?
  local end_time duration minutes seconds zip caption response msg_id

  if [[ $exit_code -ne 0 ]]; then
    echo -e "\n[!] Build gagal (exit $exit_code). Skip notifikasi Telegram."
    return 0
  fi

  end_time=$(date +%s)
  duration=$((end_time - START_TIME))
  minutes=$((duration / 60))
  seconds=$((duration % 60))

  caption=$(printf 'Devices=chime | SUCCESS ✅\nBuild Time: %sm %ss\ntag=@Cos_Takane' "$minutes" "$seconds")

  zip=$(ls -t out/ExtremeChime-Kern*.zip 2>/dev/null | head -n 1 || true)

  if [[ -n "$zip" && -f "$zip" ]]; then
    response=$(curl --fail --silent --show-error --max-time 300 \
      -X POST "https://telegram.org{BOT_TOKEN}/sendDocument" \
      -F chat_id="${CHAT_ID}" \
      -F document=@"$zip" \
      -F caption="$caption" || true)

    msg_id=$(echo "$response" | grep -oE '"message_id":[0-9]+' | head -n 1 | cut -d':' -f2)

    if [[ -n "$msg_id" ]]; then
      curl --fail --silent --show-error --max-time 30 \
        -X POST "https://telegram.org{BOT_TOKEN}/pinChatMessage" \
        -d chat_id="${CHAT_ID}" \
        -d message_id="${msg_id}" \
        -d disable_notification=true >/dev/null || true
    fi
  fi
}

trap upload_telegram EXIT

DEFCONFIG="vendor/chime_merged_defconfig"
CLANG_DIR="$HOME/greenforce-clang"
export PATH="$CLANG_DIR/bin:$PATH"
export KBUILD_BUILD_USER="ɴ֟፝͠emesis⦮ ⦯"
export KBUILD_BUILD_HOST="RIVER STONES"
export ARCH=arm64
export SUBARCH=arm64
export USE_CCACHE=1
export CCACHE_EXEC=$(which ccache)
export CCACHE_DIR="$HOME/.ccache"

ZIP_NAME="ExtremeChime-Kern-$(date +%Y-%m-%d-%H-%M).zip"
AK3_DIR="$(pwd)/../AnyKernel3"

export KCFLAGS="-Wno-error -Wno-unused-variable -Wno-unused-function -Wno-pointer-sign -Wno-address-of-packed-member"

mkdir -p out
echo -e "\nGenerating defconfig: $DEFCONFIG"

make O=out \
     ARCH=arm64 \
     SUBARCH=arm64 \
     CC="ccache clang" \
     LLVM=1 \
     LLVM_IAS=1 \
     LD=ld.lld \
     $DEFCONFIG

#./scripts/config --file out/.config \
#    -d LTO_NONE \
#    -e LTO_CLANG \
#    -e THINLTO \
#    -e LTO_CLANG_THIN \
#    -e RELR \
#    -d SHADOW_CALL_STACK \
#    -e BUILD_ARM64_APPENDED_DTB_IMAGE

make O=out \
     ARCH=arm64 \
     SUBARCH=arm64 \
     CC="ccache clang" \
     LLVM=1 \
     LLVM_IAS=1 \
     LD=ld.lld \
     olddefconfig

CORES=$(nproc --all)
COMPILER_CC="ccache clang"

make -j$CORES O=out \
     ARCH=arm64 \
     SUBARCH=arm64 \
     quiet=quiet_ \
     LLVM=1 \
     LLVM_IAS=1 \
     LD=ld.lld \
     AR=llvm-ar \
     NM=llvm-nm \
     OBJCOPY=llvm-objcopy \
     OBJDUMP=llvm-objdump \
     STRIP=llvm-strip \
     CC="$COMPILER_CC" \
     HOSTCC="ccache clang" \
     HOSTCXX="ccache clang++" \
     HOSTLD="ld.lld" \
     CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-gnu- \
     CROSS_COMPILE_COMPAT=arm-linux-gnueabi- \
     Image.gz-dtb

ccache -s

kernel="out/arch/arm64/boot/Image.gz-dtb"
if [[ -f "$kernel" ]]; then
  echo -e "\n====================================="
  echo -e "COMPILE SUCCESSFUL"
  echo -e "-------------------------------------"

  rm -f "$AK3_DIR/Image.gz" "$AK3_DIR/Image.gz-dtb"
  cp "$kernel" "$AK3_DIR/Image.gz-dtb"
  (
    cd "$AK3_DIR"
    zip -r9 "$ZIP_NAME" . -x '.git/*' 'README.md' '*placeholder'
  )
  mv "$AK3_DIR/$ZIP_NAME" out/
fi
