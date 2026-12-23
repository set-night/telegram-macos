set -o pipefail
swift --version
cd ../../packages; failed=0
python3 - PlatformServices/Sources/PlatformLinux/LinuxThumbnailName.swift <<'PY'
import sys
p = sys.argv[1]
t = open(p).read()
def r(a, b):
    global t
    assert t.count(a) == 1, a
    t = t.replace(a, b)
r('''(0..<64).map { UInt32(abs(sin(Double($0 + 1))) * 4_294_967_296) }''', '''(0..<64).map { (index: Int) -> UInt32 in
        let wave: Double = abs(sin(Double(index + 1)))
        return UInt32(wave * 4_294_967_296)
    }''')
r('''let words = (0..<16).map { word in
                (0..<4).reduce(UInt32(0)) { $0 | UInt32(message[start + word * 4 + $1]) << UInt32($1 * 8) }
            }''', '''let words: [UInt32] = (0..<16).map { (word: Int) -> UInt32 in
                let first: Int = start + word * 4
                var value: UInt32 = 0
                for byte in 0..<4 { value |= UInt32(message[first + byte]) << UInt32(byte * 8) }
                return value
            }''')
r('''        return state.flatMap { value in (0..<4).map { UInt8(truncatingIfNeeded: value >> UInt32($0 * 8)) } }
            .map { String(format: "%02x", $0) }.joined()''', '''        var text = ""
        for value in state {
            for byte in 0..<4 {
                let part: UInt8 = UInt8(truncatingIfNeeded: value >> UInt32(byte * 8))
                text += String(format: "%02x", part)
            }
        }
        return text''')
open(p, 'w').write(t)
PY
flags=""
case "$(swiftc -frontend -help-hidden 2>/dev/null)" in *"-solver-scope-threshold="*) flags="-Xswiftc -Xfrontend -Xswiftc -solver-scope-threshold=20000000";; esac
echo "##### InstantPageStateTests"; swift test --package-path InstantPageUI 2>&1 | tee "$OUT/state.txt" | grep -E "Test Case.*(passed|failed)|error:|Executed" || failed=1
echo "##### PlatformServicesTests"; swift test --package-path PlatformServices --filter PlatformServicesTests $flags 2>&1 | tee "$OUT/services.txt" | grep -E "error:|failed|Executed|WebHost|Embed" || failed=1
exit $failed
