import Foundation

enum LoomCodeBrackets {
    static let reach = 4096
    private static let closers: [unichar: unichar] = [40: 41, 91: 93, 123: 125]
    private static let openers: [unichar: unichar] = [41: 40, 93: 91, 125: 123]

    static func match(in text: NSString, caret: Int, ignores: (Int) -> Bool) -> (Int, Int)? {
        guard text.length > 1 else { return nil }
        for index in [caret - 1, caret] where index >= 0 && index < text.length {
            let bracket = text.character(at: index), closer = closers[bracket]
            guard let partner = closer ?? openers[bracket], !ignores(index) else { continue }
            let step = closer == nil ? -1 : 1, end = max(0, min(text.length - 1, index + step * reach))
            var depth = 1
            for other in stride(from: index + step, through: end, by: step) {
                let unit = text.character(at: other)
                guard unit == bracket || unit == partner, !ignores(other) else { continue }
                depth += unit == bracket ? 1 : -1
                if depth == 0 { return (min(index, other), max(index, other)) }
            }
        }
        return nil
    }
}
