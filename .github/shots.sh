cd ../..
D=$RUNNER_TEMP/check; mkdir -p $D
unpack() { base64 -d | gzip -d > "$1"; }
unpack $D/breaks.py <<'B64'
H4sICC6KK2sCA2JyZWFrcy5weQB9k8FuozAQhu88xYRDhSVKtjlSuTlEOay0h9VWVbdCHBwwwRLYyDaNqijvvmMMhG2qckCeme//PSPbou2UtmA+TPBK8Z8wfXzPHvJgR8Nn1euCm/UvpdqXn+vfCLJDw9c71tle8+da8KZMzElUNgz2NAuiXRyuOq0sLywvwzgL5wDu
7qBijeFhTuIBZNayouZlRBzoayhfpCey47IU8rgEp5LpmOafHKbcvNE7E41r3HNW91d9LUpuXqQVzR/Oyo8UVko+F5pz6eGb+rJ8W/3P29TqJJOWddFB9bI0SS+FkgS2W/AJt8G08vSiNrmM2lbIv3APlWYtHwIn/oG6awbLC/gLg7elwZs3mKii15pLC5RSMLypYAu8
4a1LpSBF4+gxEV7pFXW1G3YyPYnS1unU1RDFUHNxrO2c9aGzH2nf4ffw987eYWTnAZW02OF4FjEIOYJkOOivyn5N/E3Kg/2GZlEVs/hAoFIa3LJBEPZDeHDLJg+MLui5ShXe2qgKz6+X9bm6hCTReEWiUelQbIpcggMracZmv8FkvwFRAQOprAvRMKvyPGDGcHyqLouq
2P0C5BrcZ3q45GmTBoAf5ufHvMkpxfl6PLkUOi1wSqfZbwgZWI7vxqvcJ6kDFmIyl4YG6X6TyfwRPs2HR4IznrSwPPIN48BdwwoeoSh+IORx3Bs18pLCmSXGatFFZKUvcP8E58MiEZLgH/D5i0qaBAAA
B64
unpack $D/MaskParityTests.swift <<'B64'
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
B64
swift build --build-tests > $D/build.txt 2>&1 || { echo "error: BUILD"; grep error: $D/build.txt | head -20; exit 1; }
bin=$(swift build --show-bin-path)
P=Sources/LoomUI/Portable
sub="CaptureShield"
flags="-swift-version 5 -Onone -package-name loom -I $bin/Modules -I Sources/LoomZlib"
find "$bin" -path '*.build/*.swift.o' | grep -E '/(LoomCore|LoomCompiler|LoomGeometry|LoomCoreAnimation|LoomSIMD|LoomPortableSIMD|LoomGame|LoomWireBytes|LoomTiledImport)\.build/' > $D/core.rsp
{ cat $D/core.rsp; find "$bin" -path '*.build/*.swift.o' | grep -E '/(LoomUI|LoomLayoutPlans|LoomNavigation)\.build/'; } > $D/all.rsp
wc -l $D/core.rsp $D/all.rsp
list() {
  python3 - "$@" <<'P'
import re,sys
print("import XCTest")
cases=[]
for path in sys.argv[1:]:
    f=path.split("/")[-1][:-6]
    cases.append("testCase(["+", ".join(f'("{t}", {f}.{t})' for t in re.findall(r"func (test\w+)\(",open(path).read()))+"])")
print("XCTMain(["+", ".join(cases)+"])")
P
}
touch $D/problems
agree() {
  name=$1; pages=$2; mkdir -p $D/$name; list $D/$name.swift > $D/$name/main.swift
  if swiftc $flags -module-name Agree $D/$name.swift $D/$name/main.swift @$D/all.rsp -lz -lXCTest -o $D/$name/run > $D/$name/log 2>&1; then
    for seed in 1 2 3 4; do ( SEED=$seed PAGES=$pages timeout 900 $D/$name/run > $D/$name/$seed.txt 2>&1 || { echo "error: $name seed $seed exit $?" >> $D/problems; grep -v '^Test' $D/$name/$seed.txt | cut -c1-900 | tail -90 >> $D/problems; }; grep PARITY $D/$name/$seed.txt ) & done; wait
    [ "$(cat $D/$name/?.txt | grep -c PARITY)" = 4 ] || echo "error: $name did not finish four times" >> $D/problems
  else echo "error: $name does not build" >> $D/problems; grep -E '\.swift:.*error:|undefined' $D/$name/log | sort -u | cut -c1-300 | head -20 >> $D/problems; fi
}
agree MaskParityTests 1000
list Tests/LoomUIPortableTests/CaptureShieldTests.swift > $D/main.swift
one() {
  k=$1; w=$D/w$k; mkdir -p $w/$P $w/m; for f in $sub; do cp $P/$f.swift $w/$P/; done
  what=baseline; [ $k = base ] || what=$(python3 $D/breaks.py $w $k) || { echo "error: BREAK $k not applied"; return; }
  swiftc $flags -DLOOM_PORTABLE -enable-testing -wmo -parse-as-library -emit-module -emit-object -module-name LoomUI -emit-module-path $w/m/LoomUI.swiftmodule $w/$P/*.swift -o $w/ui.o > $w/log 2>&1 &&
  swiftc -I $w/m $flags -module-name Checks Tests/LoomUIPortableTests/CaptureShieldTests.swift $D/main.swift $w/ui.o @$D/core.rsp -lz -lXCTest -o $w/run > $w/log2 2>&1 || { echo "error: BREAK $k does not build: $what $(cat $w/log $w/log2 2>/dev/null | grep -m2 -E 'error:|undefined' | cut -c1-250)"; rm -rf $w; return; }
  if timeout 120 $w/run > $w/out 2>&1; then
    if [ $k = base ]; then echo "BASE passes: $(grep Executed $w/out | tail -1)"; else echo "error: BREAK $what passes"; fi
  elif [ $k = base ]; then echo "error: BASE fails"; grep -m5 error: $w/out
  else echo "CAUGHT $k $(grep -m1 -oE 'error: [A-Za-z.]+' $w/out)"; fi
  rm -rf $w
}
export -f one; export D P sub flags
one base | tee -a $D/breaks.txt
total=$(python3 $D/breaks.py . count)
seq 0 $((total - 1)) | xargs -P 4 -I{} bash -c 'one {}' >> $D/breaks.txt 2>&1
grep '^error:' $D/breaks.txt >> $D/problems
echo "BREAKS caught $(grep -c '^CAUGHT' $D/breaks.txt) of $total"
cat $D/*ParityTests/?.txt | grep PARITY > $D/parity.txt; cp $D/breaks.txt $D/parity.txt $D/problems "$OUT/"
cat $D/problems; [ ! -s $D/problems ]
