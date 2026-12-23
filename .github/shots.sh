set -u
P=$RUNNER_TEMP/confetti
mkdir -p $P/Sources/LoomGame $P/Tests/LoomTests
cp Sources/LoomGame/Confetti.swift $P/Sources/LoomGame/
cp Tests/LoomTests/ConfettiTests.swift $P/Tests/LoomTests/
cp .github/OldParticles.swift $P/Tests/LoomTests/
cat > $P/Package.swift <<'E'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Confetti", targets: [.target(name: "LoomGame"), .testTarget(name: "LoomTests", dependencies: ["LoomGame"])])
E
cat > $P/Tests/LoomTests/CompareTests.swift <<'E'
import LoomGame
import XCTest

final class CompareTests: XCTestCase {
    struct Dice {
        var state: UInt64
        mutating func roll() -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Float(state >> 40) / Float(1 << 24)
        }
    }

    static func oldSurface(_ size: CGSize, _ scale: CGFloat) -> (CGFloat, CGSize)? {
        guard (1...16_384).contains(size.width), (1...16_384).contains(size.height) else { return nil }
        var s = scale.isFinite ? min(max(1, scale), 8) : 1
        let perScale = Double(size.width * size.height) * 4 * Double(3)
        if perScale * Double(s * s) > Double(24 << 20) {
            s = max(0.5, CGFloat((Double(24 << 20) / perScale).squareRoot()))
        }
        return (s, CGSize(width: min(16_384, max(1, floor(size.width * s))), height: min(16_384, max(1, floor(size.height * s)))))
    }

    func testOldAndNewPiecesAreIdentical() {
        var compared = 0
        for seed in 1...400 as ClosedRange<UInt64> {
            var control = Dice(state: seed), a = Dice(state: seed &* 7919), b = a
            let limit = Int(control.roll() * 200) + 1
            let old = P2Particles(limit: limit), new = LoomConfetti(limit: limit)
            for _ in 0..<120 {
                let r = control.roll()
                if r < 0.2 {
                    let n = Int(control.roll() * 60) - 2, colors = (0..<Int(control.roll() * 4)).map { _ in UInt32(control.roll() * 16_777_215) }
                    let place = SIMD4(control.roll(), control.roll(), control.roll(), control.roll()) * 400 - 100
                    old.spawn(n, colors: colors, random: { a.roll() }) { k in (place.x + Float(k), place.y, place.z, place.w * Float(k)) }
                    new.spawn(n, colors: colors, random: { b.roll() }) { k in (place.x + Float(k), place.y, place.z, place.w * Float(k)) }
                } else if r < 0.22 {
                    old.clear()
                    new.clear()
                } else {
                    let dt = control.roll() * 0.25, gravity = SIMD2(control.roll(), control.roll()) * 2000 - 500, floor: Float? = control.roll() < 0.6 ? control.roll() * 500 : nil
                    old.step(dt, gravity: gravity, floor: floor)
                    new.step(dt, gravity: gravity, floor: floor)
                }
                XCTAssertEqual(a.state, b.state)
                XCTAssertEqual(old.count, new.count)
                guard old.count == new.count else { return }
                let instances = new.instances
                for i in 0..<old.count {
                    let x = old.instance(i), y = instances[i], tile = LoomConfettiTile(y)
                    let same = x.px.bitPattern == y.px.bitPattern && x.py.bitPattern == y.py.bitPattern && x.axx.bitPattern == y.axx.bitPattern && x.axy.bitPattern == y.axy.bitPattern
                        && x.ayx.bitPattern == y.ayx.bitPattern && x.ayy.bitPattern == y.ayy.bitPattern && x.color == y.color && x.shape == y.shape
                    let hw = CGFloat(hypot(x.axx, x.axy)), hh = CGFloat(hypot(x.ayx, x.ayy))
                    let alpha = CGFloat(x.color >> 24) / 255, scale: CGFloat = alpha > 0 ? 1 / (alpha * 255) : 0
                    let color = LoomConfettiTile.components(y.color)
                    let tiles = tile.size == SIMD2(Double(hw * 2), Double(max(hh * 2, 0.5))) && tile.center == SIMD2(Double(x.px), Double(x.py)) && tile.angle == Double(atan2(x.axy, x.axx))
                        && tile.cornerRadius == (old.shape[i] == 1 ? Double(hw) : 0) && color == (Double(CGFloat(x.color & 0xFF) * scale), Double(CGFloat(x.color >> 8 & 0xFF) * scale), Double(CGFloat(x.color >> 16 & 0xFF) * scale), Double(alpha))
                    if !same || !tiles { return XCTFail("seed \(seed) piece \(i)") }
                    compared += 1
                }
            }
        }
        print("COMPARED \(compared) pieces")
        XCTAssertGreaterThan(compared, 100_000)
    }

    func testOldAndNewSurfacesAreIdentical() {
        var dice = Dice(state: 5)
        for _ in 0..<200_000 {
            let size = CGSize(width: CGFloat(exp(dice.roll() * 12) - 1), height: CGFloat(exp(dice.roll() * 12) - 1)), scale = CGFloat(dice.roll() * 12 - 1)
            let old = Self.oldSurface(size, scale), new = LoomConfettiSurface(width: Double(size.width), height: Double(size.height), scale: Double(scale))
            if old.map({ Double($0.0) }) != new?.scale || old.map({ SIMD2(Double($0.1.width), Double($0.1.height)) }) != new?.drawable { return XCTFail("\(size) \(scale)") }
        }
    }

    func testSpeed() {
        func time(_ body: () -> Void) -> Double { let t = DispatchTime.now().uptimeNanoseconds; body(); return Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6 }
        var a = Dice(state: 3), b = a
        let old = P2Particles(limit: 6000), new = LoomConfetti(limit: 6000)
        old.spawn(6000, colors: [], random: { a.roll() }) { k in (Float(k), 0, 1, 2) }
        new.spawn(6000, colors: [], random: { b.roll() }) { k in (Float(k), 0, 1, 2) }
        var sum: Float = 0
        let before = time { for _ in 0..<100 { old.step(0.001, gravity: SIMD2(0, 900), floor: 500); for i in 0..<old.count { sum += old.instance(i).px } } } / 100
        let after = time { for _ in 0..<100 { new.step(0.001, gravity: SIMD2(0, 900), floor: 500); for x in new.instances { sum += x.px } } } / 100
        print("SPEED 6000 pieces, one step and all instances: old \(before) ms, new \(after) ms, \(sum.isFinite)")
    }
}
E
cd $P
swift --version; echo "== debug"; swift test > $RUNNER_TEMP/debug.txt 2>&1; tail -c 6000 $RUNNER_TEMP/debug.txt; cat $RUNNER_TEMP/debug.txt | grep -E "error|COMPARED|Executed|failed" | sort -u | head -40
echo "== release"; swift test -c release -Xswiftc -enable-testing 2>&1 | grep -E "error|SPEED|COMPARED|Executed" | sort -u | head
rm Tests/LoomTests/CompareTests.swift Tests/LoomTests/OldParticles.swift
cp Sources/LoomGame/Confetti.swift $RUNNER_TEMP/good.swift
python3 - <<'E'
import os,subprocess,re
p="Sources/LoomGame/Confetti.swift"; good=open(os.environ["RUNNER_TEMP"]+"/good.swift").read()
M=[("(random() - 0.5) * 16","(random() - 0.5) * 15"),("6 + random() * 10","6 + random() * 9"),("2.4 + random() * 1.6","2.4 + random() * 1.5"),("UInt32(random() * 3) % 3","UInt32(random() * 3) % 2"),
("isRound = kind == 2","isRound = kind == 1"),("size * 0.35","size * 0.4"),("size * 0.6,","size * 0.7,"),("size * 0.5 : size)","size * 0.6 : size)"),("4 + random() * 4","4 + random() * 5"),
("(rgb >> 16 & 0xFF) | (rgb & 0xFF00)","(rgb & 0xFF) | (rgb & 0xFF00)"),("% palette.count]","% 1]"),("piece.life / 0.6","piece.life / 0.5"),("ayx = -s","ayx = s"),("channel(8) | channel(16)","channel(8) | channel(8)"),
("piece.isRound ? 1 : 0","piece.isRound ? 0 : 1"),("max(height * 2, 0.5)","height * 2"),("SIMD2(width * 2,","SIMD2(width,"),("atan2(instance.axy, instance.axx)","atan2(instance.axx, instance.axy)"),("shape == 1 ? width : 0","shape == 1 ? 0 : width"),
("1 / (alpha * 255) : 0","1 / 255 : 0"),("min(max(1, scale), 8)","min(max(1, scale), 9)"),("scale.isFinite ? min(max(1, scale), 8) : 1","min(max(1, scale), 8)"),("max(0.5, (Double","max(0.1, (Double"),("(1...16_384).contains(height)","height > 0"),("* 4 * Double(Self.framesInFlight)","* 4 * 2"),
("floor(width * fitted)","width * fitted"),("min(count, limit - pieces.count)","count"),("colors.isEmpty ? Self.palette : colors","colors.isEmpty ? [0] : colors"),("1 / (1 + 2.6 * dt)","1 / (1 + 2.5 * dt)"),("life <= 0 {","life < -9 {"),
("live.swapAt(i, live.count - 1)\n                live.removeLast()","live.remove(at: i)"),("piece.flipSpeed * dt","piece.flipSpeed * dt * 2"),("* 0.5) * 120","* 0.5) * 100"),("+ gravity.x * dt)",")"),("+ gravity.y * dt)",")"),("piece.velocity.x * dt\n","piece.velocity.x\n"),
("piece.angle += piece.spin * dt","piece.angle += piece.spin"),("floor - piece.halfSize.y else","floor else"),("position.y = floor - piece.halfSize.y","position.y = floor"),("* 0.15","* 0.25"),("velocity.x *= 0.5","velocity.x *= 0.6"),("spin *= 0.5","spin *= 0.6"),("flipSpeed *= 0.6","flipSpeed *= 0.7"),("removeAll(keepingCapacity: true)","reserveCapacity(1)"),("room * 2, 64)","room, 64)"),("room * 2, 64)","room * 2, 60)"),("pieces[i].life = 0 }","_ = i }")]
missed=0
for a,b in M:
    assert good.count(a)>=1,a
    open(p,"w").write(good.replace(a,b,1))
    r=subprocess.run(["swift","test"],capture_output=True,text=True); out=r.stdout+r.stderr
    built="Executed" in out
    if not built and missed==0: print(out[-3000:])
    if r.returncode==0 or not built: missed+=1; print("MISSED" if built else "DID NOT BUILD",repr(a),"->",repr(b))
print(f"MUTATIONS {len(M)-missed} of {len(M)} found")
E
