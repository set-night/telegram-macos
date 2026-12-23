products=$(dirname "$(command -v LoomDesktop)")
mkdir -p "$OUT/program"
cp "$products/LoomDesktop" "$LOOM_HOST_LIBRARY/libloom_gpui.so" "$OUT/program/"
cp -R "$products"/*.resources "$OUT/program/"
cp "$(swift -print-target-info | jq -r '.paths.runtimeLibraryPaths[0]')"/*.so "$OUT/program/"
