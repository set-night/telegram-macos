import Foundation

enum AnimationMode: String {
    case apple, loom, verify
}

private struct BenchmarkError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

private func usage() throws -> (cpu: Double, peak: Int) {
    var sample = rusage()
    guard getrusage(RUSAGE_SELF, &sample) == 0 else { throw BenchmarkError("getrusage failed") }
    let seconds = sample.ru_utime.tv_sec + sample.ru_stime.tv_sec
    let micros = sample.ru_utime.tv_usec + sample.ru_stime.tv_usec
    return (Double(seconds) * 1_000_000 + Double(micros), Int(sample.ru_maxrss))
}

private func microseconds(since start: UInt64) -> Double {
    Double(DispatchTime.now().uptimeNanoseconds - start) / 1000
}

@available(macOS 10.15, *)
private func run(_ mode: AnimationMode, layers: Int, fps: Int) throws -> [String: Any] {
    let surface = try AnimationSurface(width: 512, height: 512)
    var result: [String: Any] = ["mode": mode.rawValue, "layers": layers, "fps": fps, "device": surface.deviceID]
    if mode == .verify {
        let apple = AnimationScene(.apple, layers: layers, surface: surface)
        let loom = try AnimationScene(.loom, layers: layers, surface: AnimationSurface(width: 512, height: 512))
        guard apple.surface.deviceID == loom.surface.deviceID else {
            throw BenchmarkError("Metal device changed during verification")
        }
        var parity = ParityCheck()
        for frame in 0...fps {
            try autoreleasepool {
                let time = Double(frame) / Double(fps)
                try apple.draw(time)
                try loom.draw(time)
                try parity.compare(apple.surface.pixels(), loom.surface.pixels(), frame: frame, fps: fps, layers: layers)
            }
        }
        result["frames"] = fps + 1
        result["max_delta"] = parity.maxDelta
        result["differing_pixels"] = parity.differingPixels
        return result
    }

    try autoreleasepool {
        let warmup = AnimationScene(mode, layers: layers, surface: surface)
        for frame in 0...fps {
            try autoreleasepool { try warmup.draw(Double(frame) / Double(fps)) }
        }
        surface.clear()
    }
    let setup = DispatchTime.now().uptimeNanoseconds
    let scene = AnimationScene(mode, layers: layers, surface: surface)
    result["setup_us"] = microseconds(since: setup)
    let first = DispatchTime.now().uptimeNanoseconds
    try autoreleasepool { try scene.draw(0) }
    result["first_frame_us"] = microseconds(since: first)
    var samples: [Double] = []
    samples.reserveCapacity(fps)
    let before = try usage()
    let start = DispatchTime.now().uptimeNanoseconds
    for frame in 1...fps {
        let tick = DispatchTime.now().uptimeNanoseconds
        try autoreleasepool { try scene.draw(Double(frame) / Double(fps)) }
        samples.append(microseconds(since: tick))
    }
    let elapsed = microseconds(since: start)
    let after = try usage()
    samples.sort()
    result["frames"] = fps
    result["median_us"] = (samples[fps / 2 - 1] + samples[fps / 2]) / 2
    result["p95_us"] = samples[(fps * 95 + 99) / 100 - 1]
    result["wall_us_per_frame"] = elapsed / Double(fps)
    result["cpu_us_per_frame"] = (after.cpu - before.cpu) / Double(fps)
    result["peak_rss_bytes"] = after.peak
    return result
}

func animationBench(_ args: [String]) throws {
    guard #available(macOS 10.15, *) else { throw BenchmarkError("Requires macOS 10.15 or newer") }
    guard args.count == 3, let mode = AnimationMode(rawValue: args[0]),
          let layers = Int(args[1]), [1, 64].contains(layers),
          let fps = Int(args[2]), [60, 120].contains(fps) else {
        throw BenchmarkError("Usage: loombench animation verify|apple|loom 1|64 60|120")
    }
    let result = try run(mode, layers: layers, fps: fps)
    print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
}
