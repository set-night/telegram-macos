import AppKit
import LoomCore
import LoomCoreAnimation

public enum LoomHostedKeyframes {
    public static let tracks: [String] = LoomHostedKeyframePlan.tracks
    public static let strokeMaskName = "loom.hostedStrokeMask"

    private static func objects(_ samples: LoomHostedKeyframePlan.Samples, color: ((Double) -> CGColor)?) -> [Any] {
        switch samples {
        case let .numbers(numbers): return numbers.map { NSNumber(value: $0) }
        case let .points(points): return points.map { NSValue(point: $0) }
        case let .sizes(sizes): return sizes.map { NSValue(rect: CGRect(origin: .zero, size: $0)) }
        case let .transforms(transforms): return transforms.map { NSValue(caTransform3D: CATransform3D($0)) }
        case let .colors(progress): return color.map { progress.map($0) } ?? []
        case let .stops(stops): return stops.map(locations)
        }
    }

    private static func locations(_ stops: [Double]) -> [NSNumber] { stops.map { NSNumber(value: $0) } }

    private static func strokeMask(_ stroke: LoomHostedKeyframePlan.Stroke, on layer: CALayer) -> CAShapeLayer? {
        guard layer.mask == nil || layer.mask?.name == strokeMaskName, layer.bounds.width > 0,
              let path = LoomPathData.path(stroke.path) else { return nil }
        let scale = stroke.scale(width: layer.bounds.width)
        let scaled = CGMutablePath()
        scaled.addPath(path, transform: CGAffineTransform(scaleX: scale, y: scale))
        let shape = CAShapeLayer()
        shape.name = strokeMaskName
        shape.frame = layer.bounds
        shape.path = scaled
        shape.fillColor = nil
        shape.strokeColor = CGColor(gray: 0, alpha: 1)
        shape.lineWidth = CGFloat(stroke.lineWidth) * scale
        shape.lineCap = .round
        shape.lineJoin = .round
        return shape
    }

    @discardableResult
    public static func run(_ value: Value, on layer: CALayer, key: String, timing: CAMediaTimingFunction? = nil, color: ((Double) -> CGColor)? = nil, completion: (() -> Void)? = nil) -> Bool {
        let gradient = layer as? CAGradientLayer
        let surface: LoomHostedSurface = gradient.map { LoomHostedSurface.gradient(stops: $0.colors?.count) } ?? (layer is CAShapeLayer ? .shape : .plain)
        guard let plan = LoomHostedKeyframePlan(value, on: surface, colored: color != nil) else { return false }
        if let gradient {
            if case let .points(points)? = plan.samples(of: "endPoint"), let point = points.last { gradient.endPoint = point }
            if case let .stops(stops)? = plan.samples(of: "gradientStops"), let last = stops.last { gradient.locations = locations(last) }
        }
        var mask: CAShapeLayer?
        if plan.samples(of: "strokeEnd") != nil {
            guard let shape = plan.stroke.flatMap({ strokeMask($0, on: layer) }) else { return false }
            mask = shape
        }
        let timeline = timing ?? plan.timeline.map(LoomCurve.timingFunction)
        let curves = LoomKeyframeTiming(plan.frames)
        let now = CACurrentMediaTime()
        let isolated = mask != nil || timeline != nil
        if isolated {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let timeline { CATransaction.setAnimationTimingFunction(timeline) }
        }
        defer { if isolated { CATransaction.commit() } }
        for (index, channel) in plan.channels.enumerated() {
            let host: CALayer = channel.track == "strokeEnd" ? (mask ?? layer) : layer
            let values = objects(channel.samples, color: color)
            let animation = CAKeyframeAnimation(keyPath: channel.keyPath)
            animation.values = values
            if let times = plan.times(for: values.count) { animation.keyTimes = locations(times) }
            animation.calculationMode = .linear
            animation.timingFunction = timeline
            if timeline == nil { animation.timingFunctions = curves.functions(for: channel.track, values: values.count) }
            animation.isAdditive = channel.additive
            animation.duration = plan.frames.duration
            if plan.startsLater { animation.beginTime = host.convertTime(plan.frames.since ?? now, from: nil) + plan.frames.delay }
            switch plan.fill {
            case .removed: break
            case .backwards: animation.fillMode = .backwards
            case .forwards: animation.fillMode = .forwards
            case .both: animation.fillMode = .both
            }
            if plan.keeps { animation.isRemovedOnCompletion = false }
            if index == plan.channels.count - 1, let completion { animation.delegate = LoomAnimationCompletion { _ in completion() } }
            host.add(animation, forKey: plan.name(of: channel, key: key))
        }
        if let mask {
            layer.mask = mask
            guard let lifetime = plan.strokeMaskLifetime else { return true }
            DispatchQueue.main.asyncAfter(deadline: .now() + lifetime) { [weak layer, weak mask] in
                guard let layer, let mask, layer.mask === mask else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.mask = nil
                CATransaction.commit()
            }
        }
        return true
    }
}

public extension LoomHostedKeyframes {
    static func clip(_ layer: CALayer, size: CGSize, style: LoomRecord) {
        guard let value = style["corners"], let corners = LoomCornerRadii(value, fallback: 0) else { return }
        let mask = layer.mask as? LoomPathMask ?? LoomPathMask()
        let box = CGRect(origin: .zero, size: size)
        let path = corners.path(box)
        let (duration, curve) = LoomCurve.parse(style["animation"] ?? .null)
        if path == mask.path && duration > 0 { return }
        let from = mask.presentation()?.path ?? mask.path
        mask.removeAnimation(forKey: "path")
        mask.path = path
        if layer.mask !== mask { layer.mask = mask }
        if let from, from != path, duration > 0, let curve {
            mask.add(curve.animation(keyPath: "path", from: from, to: path), forKey: "path")
        }
    }

    static func transition(_ spec: LoomRecord, on layer: CALayer, key: String) {
        guard let fade = LoomHostedFade(spec) else { return }
        let transition = CATransition()
        transition.type = .fade
        transition.duration = fade.duration
        transition.timingFunction = fade.timing.map(LoomCurve.timingFunction)
        layer.add(transition, forKey: key)
    }

    static func sequence(_ spec: LoomRecord, frames: [CGImage], on layer: CALayer, key: String) {
        layer.removeAnimation(forKey: key)
        guard let pictures = LoomHostedPictures(spec, count: frames.count) else { layer.contents = nil; return }
        layer.contents = frames[pictures.shown]
        guard let playback = pictures.playback else { return }
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = frames
        animation.calculationMode = .discrete
        animation.duration = playback.duration
        if playback.repeats {
            animation.repeatCount = .infinity
            animation.isRemovedOnCompletion = false
        }
        if let since = playback.since {
            animation.beginTime = layer.convertTime(since, from: nil)
        }
        if let offset = playback.offset { animation.timeOffset = offset }
        layer.add(animation, forKey: key)
    }
}

public extension LoomModifierFlags {
    init(_ flags: NSEvent.ModifierFlags) { self.init(rawValue: flags.rawValue) }
}

public extension LoomEventPhase {
    init(_ phase: NSEvent.Phase) { self.init(rawValue: phase.rawValue) }
}

public extension LoomEventKind {
    private var policyCode: Int {
        switch self {
        case .primaryDown: return 0
        case .primaryDragged: return 1
        case .primaryUp: return 2
        case .secondaryDown: return 3
        case .secondaryDragged: return 4
        case .secondaryUp: return 5
        case .otherDown: return 6
        case .otherDragged: return 7
        case .otherUp: return 8
        case .moved: return 9
        case .entered: return 10
        case .exited: return 11
        case .scroll: return 12
        case .magnify: return 13
        case .smartMagnify: return 14
        case .rotate: return 15
        case .swipe: return 16
        case .keyDown: return 17
        case .keyUp: return 18
        case .modifiersChanged: return 19
        case .other: return 20
        }
    }

    init(_ type: NSEvent.EventType) {
        switch LoomInputEventsPolicy.kindCode(rawValue: Int(type.rawValue)) {
        case 0: self = .primaryDown
        case 1: self = .primaryDragged
        case 2: self = .primaryUp
        case 3: self = .secondaryDown
        case 4: self = .secondaryDragged
        case 5: self = .secondaryUp
        case 6: self = .otherDown
        case 7: self = .otherDragged
        case 8: self = .otherUp
        case 9: self = .moved
        case 10: self = .entered
        case 11: self = .exited
        case 12: self = .scroll
        case 13: self = .magnify
        case 14: self = .smartMagnify
        case 15: self = .rotate
        case 16: self = .swipe
        case 17: self = .keyDown
        case 18: self = .keyUp
        case 19: self = .modifiersChanged
        default: self = .other
        }
    }

    static func mask(_ wanted: Set<LoomEventKind>) -> NSEvent.EventTypeMask {
        let codes = Set(wanted.map(\.policyCode))
        return LoomInputEventsPolicy.eventTypes(for: codes).reduce(into: NSEvent.EventTypeMask()) {
            if let type = NSEvent.EventType(rawValue: UInt($1)) { $0.insert(NSEvent.EventTypeMask(type: type)) }
        }
    }
}

extension NSEvent: LoomInputEvent {
    public var eventKind: LoomEventKind { LoomEventKind(type) }
    public var eventWindow: LoomHostWindow? { window }
    public var eventPhase: LoomEventPhase { LoomEventPhase(phase) }
    public var eventMomentum: LoomEventPhase { LoomEventPhase(momentumPhase) }
    public var eventModifiers: LoomModifierFlags { LoomModifierFlags(modifierFlags) }

    public var rawScrollDelta: (x: Double, y: Double, count: Int) {
        guard let source = cgEvent else { return (Double(scrollingDeltaX), Double(scrollingDeltaY), 0) }
        return LoomInputEventsPolicy.rawScrollDelta(axis2: source.getIntegerValueField(.scrollWheelEventPointDeltaAxis2), axis1: source.getIntegerValueField(.scrollWheelEventPointDeltaAxis1), count: source.getIntegerValueField(.scrollWheelEventScrollCount), fallbackX: Double(scrollingDeltaX), fallbackY: Double(scrollingDeltaY))
    }
}

private final class EventMonitor: LoomEventMonitor {
    private var token: Any?

    init(_ token: Any?) { self.token = token }

    func cancel() {
        guard let token else { return }
        self.token = nil
        NSEvent.removeMonitor(token)
    }

    deinit { cancel() }
}

private final class NotificationMonitor: LoomEventMonitor {
    private let center: NotificationCenter
    private var tokens: [NSObjectProtocol] = []
    private var restore: (() -> Void)?

    init(_ center: NotificationCenter = .default, restore: (() -> Void)? = nil) { (self.center, self.restore) = (center, restore) }

    func observe(_ names: [Notification.Name], of object: AnyObject? = nil, on queue: OperationQueue? = nil, _ action: @escaping (Notification) -> Void) {
        tokens += names.map { center.addObserver(forName: $0, object: object, queue: queue, using: action) }
    }

    func cancel() {
        tokens.forEach(center.removeObserver)
        tokens = []
        restore?()
        restore = nil
    }

    deinit { cancel() }
}

public extension LoomPointerCapture {
    static let system = LoomPointerCapture(lock: {
        NSCursor.hide()
        _ = CGAssociateMouseAndMouseCursorPosition(0)
    }, unlock: {
        _ = CGAssociateMouseAndMouseCursorPosition(1)
        NSCursor.unhide()
    })
}

public enum LoomHostCursor {
    public static func named(_ name: String) -> NSCursor? {
        switch name {
        case "arrow": return .arrow
        case "pointingHand", "pointer": return .pointingHand
        case "iBeam", "text": return .iBeam
        case "iBeamVertical": return .iBeamCursorForVerticalLayout
        case "crosshair": return .crosshair
        case "openHand": return .openHand
        case "closedHand": return .closedHand
        case "resizeLeftRight": return .resizeLeftRight
        case "resizeUpDown": return .resizeUpDown
        case "resizeLeft": return .resizeLeft
        case "resizeRight": return .resizeRight
        case "resizeUp": return .resizeUp
        case "resizeDown": return .resizeDown
        case "operationNotAllowed": return .operationNotAllowed
        case "dragCopy": return .dragCopy
        case "dragLink": return .dragLink
        case "contextualMenu": return .contextualMenu
        case "disappearingItem": return .disappearingItem
        case "resizeNorthWestSouthEast": return system("_windowResizeNorthWestSouthEastCursor")
        case "resizeNorthEastSouthWest": return system("_windowResizeNorthEastSouthWestCursor")
        default: return nil
        }
    }

    private static func system(_ selector: String) -> NSCursor? {
        let sel = NSSelectorFromString(selector)
        guard NSCursor.responds(to: sel) else { return nil }
        return NSCursor.perform(sel)?.takeUnretainedValue() as? NSCursor
    }
}

public enum LoomHostPasteboard {
    public static func copy(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.declareTypes([.string], owner: nil)
        board.setString(text, forType: .string)
    }
}

public struct LoomAppKitInput: LoomInputHost {
    public init() {}

    public var modifiers: LoomModifierFlags { LoomModifierFlags(NSEvent.modifierFlags) }

    public var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    public var reducesTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }

    public func onAccessibilityChange(_ action: @escaping () -> Void) -> LoomEventMonitor {
        let monitor = NotificationMonitor(NSWorkspace.shared.notificationCenter)
        monitor.observe([NSWorkspace.accessibilityDisplayOptionsDidChangeNotification], on: .main) { _ in action() }
        return monitor
    }

    public var isActive: Bool { NSApp?.isActive == true }
    public var eventTime: TimeInterval { NSApp?.currentEvent?.timestamp ?? LoomHostClock.now }

    public func hasModal(over window: LoomHostWindow) -> Bool {
        (window as? NSWindow)?.attachedSheet != nil || NSApp?.modalWindow != nil
    }

    public func capturePointer(in window: LoomHostWindow, lost: @escaping () -> Void) -> LoomEventMonitor {
        let window = window as? NSWindow, enablesMoves = window?.acceptsMouseMovedEvents == false
        if enablesMoves { window?.acceptsMouseMovedEvents = true }
        let monitor = NotificationMonitor { [weak window] in if LoomInputEventsPolicy.restoresMouseMovedEvents(wasDisabled: enablesMoves) { window?.acceptsMouseMovedEvents = false } }
        monitor.observe([NSWindow.didResignKeyNotification, NSWindow.willBeginSheetNotification, NSWindow.willCloseNotification, NSWindow.didMiniaturizeNotification],
                        of: window, on: .main) { notification in
            if LoomInputEventsPolicy.losesCapture(windowResignedKey: notification.name == NSWindow.didResignKeyNotification,
                                                  sheetWillBegin: notification.name == NSWindow.willBeginSheetNotification,
                                                  windowWillClose: notification.name == NSWindow.willCloseNotification,
                                                  windowMiniaturized: notification.name == NSWindow.didMiniaturizeNotification,
                                                  windowVisible: true, applicationResigned: false, applicationWillTerminate: false) { lost() }
        }
        monitor.observe([NSWindow.didChangeOcclusionStateNotification], of: window, on: .main) { [weak window] _ in
            if LoomInputEventsPolicy.losesCapture(windowResignedKey: false, sheetWillBegin: false, windowWillClose: false,
                                                  windowMiniaturized: false, windowVisible: window?.occlusionState.contains(.visible) == true,
                                                  applicationResigned: false, applicationWillTerminate: false) { lost() }
        }
        monitor.observe([NSApplication.willResignActiveNotification, NSApplication.didResignActiveNotification, NSApplication.willTerminateNotification], on: .main) { notification in
            if LoomInputEventsPolicy.losesCapture(windowResignedKey: false, sheetWillBegin: false, windowWillClose: false, windowMiniaturized: false,
                                                  windowVisible: true, applicationResigned: notification.name == NSApplication.willResignActiveNotification || notification.name == NSApplication.didResignActiveNotification,
                                                  applicationWillTerminate: notification.name == NSApplication.willTerminateNotification) { lost() }
        }
        return monitor
    }

    public func onDeactivation(_ action: @escaping () -> Void) -> LoomEventMonitor {
        let monitor = NotificationMonitor()
        monitor.observe([NSApplication.didResignActiveNotification]) { _ in action() }
        return monitor
    }

    public func onKeyLoss(of window: LoomHostWindow, _ action: @escaping () -> Void) -> LoomEventMonitor {
        let monitor = NotificationMonitor()
        monitor.observe([NSWindow.didResignKeyNotification], of: window, on: .main) { _ in action() }
        return monitor
    }

    public func monitor(_ kinds: Set<LoomEventKind>, _ consumes: @escaping (LoomInputEvent) -> Bool) -> LoomEventMonitor {
        EventMonitor(NSEvent.addLocalMonitorForEvents(matching: LoomEventKind.mask(kinds)) { consumes($0) ? nil : $0 })
    }
}
