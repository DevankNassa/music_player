#!/usr/bin/env bash
# Builds ios/Frameworks/audiotags.xcframework from the vendored rust/ source.
#
# Patched in: upstream's podspec downloads its prebuilt v1.4.5 library, which
# deletes every detail it doesn't know when tags are saved (see write() in
# rust/src/api/api.rs), so the app has to be built with ours.
#
# Needs a Mac with Xcode and rustup. The iOS workflows run it before the app
# is built. For the simulator too: SIMULATOR=1 ./build-ios.sh
set -euo pipefail
cd "$(dirname "$0")"

TARGETS=(aarch64-apple-ios)
if [ -n "${SIMULATOR:-}" ]; then TARGETS+=(aarch64-apple-ios-sim); fi
export IPHONEOS_DEPLOYMENT_TARGET=15.0

libraries=()
for target in "${TARGETS[@]}"; do
  rustup target add "$target"
  # Only the static library: the dynamic one isn't used on iOS.
  cargo rustc --release --lib --crate-type staticlib --locked \
    --target "$target" --manifest-path rust/Cargo.toml
  libraries+=(-library "rust/target/$target/release/libaudiotags.a")
done

rm -rf ios/Frameworks/audiotags.xcframework
mkdir -p ios/Frameworks
xcodebuild -create-xcframework "${libraries[@]}" -output ios/Frameworks/audiotags.xcframework
