struct PastStates<State> {
    private static var most: Int { 3600 }
    private var kept: [(time: Double, state: State, moves: Bool)] = []
    private var longest = 0.0

    mutating func shown(_ state: State, moves: Bool, late lag: Double, at now: Double) -> (state: State, time: Double, moves: Bool) {
        longest = max(longest, lag)
        guard longest > 0 else { return (state, now, moves) }
        if let last = kept.last, last.time == now || !moves && !last.moves {
            kept[kept.count - 1] = (last.time, state, moves)
        } else {
            kept.append((now, state, moves))
        }
        let settled = kept.lastIndex { $0.time <= now - longest } ?? 0
        kept.removeFirst(max(settled, kept.count - Self.most))
        let then = now - lag, index = kept.lastIndex { $0.time <= then } ?? 0, step = kept[index]
        return (step.state, max(then, step.time), step.moves || index < kept.count - 1)
    }
}
