cd ../..
swift build --build-tests 2>&1 | grep -E 'error:|Compiling|Build' | tail -5
tests=.build/debug/LoomPackageTests.xctest
caught=0
for k in $(seq 0 66); do
  if BREAK=$k timeout 120 "$tests" LoomUIPortableTests.EmitterPlanTests,LoomUIPortableTests.SurfacePlanTests,LoomUIPortableTests.MaterialPlanTests,LoomTests.ParticleOptionsTests > out.txt 2>&1; then
    echo "error: BREAK $k passes"
  else
    caught=$((caught + 1))
    echo "BREAK $k: $(grep -m1 -oE 'error: [A-Za-z.]+' out.txt)" >> "$OUT/breaks.txt"
  fi
  [ $k = 0 ] && grep Executed out.txt | tail -1
done
echo "error: BREAKS caught $caught of 66"
