import Foundation
import InputDataUI
import LockdownMode
import LoomAppKit
import LoomCore
import LoomUI
import PlatformServices
import TelegramTheme

func presentLockdownActionConfirmation(for window: Window, title: String, information: String, action: String, completion: @escaping (Bool) -> Void) {
    let session = LockdownConfirmationSession(completion: completion)
    guard let environment = InputDataUIHooks.shared.loomEnvironment(theme),
          let controller = LoomScreens.modal("alerts.lockdown_confirm", environment: environment, state: ["title": .string(title), "information": .string(information), "action": .string(action)],
                                             native: ["session": session]) else {
        session.close()
        return
    }
    LoomScreens.present(controller, for: window, style: .alert)
}

final class LockdownConfirmationSession: LoomScreenLibrary {
    static let warningData = Bundle.module.url(forResource: "LockdownWarning", withExtension: "tgs").flatMap { try? Data(contentsOf: $0) }
    let slider = ConfirmationSlider()
    weak var screen: LoomScreenController?
    private var cancelDestruction: (() -> Void)?
    private let confirmation: LockdownConfirmation

    init(completion: @escaping (Bool) -> Void) {
        confirmation = LockdownConfirmation(completion)
        slider.hostView = { [weak self] in self?.screen?.loomView }
    }

    deinit {
        cancelDestruction?()
    }

    func focus() {
        guard let view = screen?.loomView else { return }
        if let window = view.window, window.firstResponder !== view { window.makeFirstResponder(view) }
        _ = view.handle("sliderRing", [.bool(Platform.current.input.currentEvent?.kind == .keyDown)])
    }

    func dissolve(_ done: @escaping () -> Void) {
        guard cancelDestruction == nil else { return }
        guard let start = LockdownDialogsHooks.startRadialDust, let view = screen?.loomView,
              let center = slider.releaseCenter, let panel = screen?.hostModal?.modal?.containerView else {
            done()
            return
        }
        cancelDestruction = start(panel, view, center, { [weak slider] in
            slider?.prepareDestructionSnapshot()
        }, { [weak self] in
            self?.cancelDestruction = nil
            done()
        })
    }

    func finish(_ result: Value) {
        let confirmed = result == .bool(true)
        if !confirmed { slider.stopParticles() }
        confirmation.finish(confirmed) {
            screen?.hostModal?.closeDirectly(animationType: confirmed ? .noneDelayed(duration: 0) : .common)
        }
    }

    func close() {
        slider.stopParticles()
        cancelDestruction?()
        cancelDestruction = nil
        confirmation.finish(false)
    }

    func bind(_ screen: inout LoomScreenConfiguration) {
        let warning = Self.warningData
        screen.state["hasWarning"] = .bool(warning != nil)
        screen.media = { element, _ in
            guard element.style.image == "lockdownConfirm:warning" else { return nil }
            return warning.flatMap { LoomNativeSlots.slot("lottie.once", ("LockdownWarning", $0, CGSize(width: 104, height: 104), Platform.current.accessibility.reduceMotion)) }
        }
        screen.layers = { [slider] in slider.layer(for: $0.style.image) }
    }

    func attach(_ screen: LoomScreenController) {
        self.screen = screen
        screen.hostModal?.onAppear = { [weak self] _ in self?.focus() }
    }
}

extension ConfirmationParticleRenderer: LoomMetalTrackRenderer {}

final class ConfirmationSlider {
    private var displayOptionsObservation: PlatformObservation?
    var hostView: () -> LoomView? = { nil }
    private let track = LoomMetalTrack(renderer: ConfirmationParticleRenderer.shared)
    private var lockFrames: [PlatformImage?] = []
    private var lockScale = 0
    private let simulation = ConfirmationParticles()
    private var particleVisibility: CGFloat = 0
    private var particleDrawing = false
    private var particleGeneration = 0
    private var particleLink: LoomFrameLink?
    private var particlesStopped = false
    private var lastParticleTime: TimeInterval?
    private var pendingParticleTime: TimeInterval = 0
    private var interacting = false
    private var displayedProgress: CGFloat = 0
    private var progressAnimator: LoomTween?
    private var finishSlide: (() -> Void)?
    private var tracksDrawn = false
    private var size = CGSize.zero
    private var captionScale: CGFloat = 0

    init() {
        displayOptionsObservation = Platform.current.accessibility.observeDisplayOptions { [weak self] in self?.displayOptionsDidChange() }
    }

    func layer(for name: String) -> LoomHostedLayer? {
        switch name {
        case "lockdownConfirm:particles":
            return track.trackSlot { [weak self] size in
                self?.size = CGSize(width: size.width, height: max(0, size.height - ConfirmationParticles.overflow * 2))
                self?.renderProgress(self?.displayedProgress ?? 0)
            }
        case "lockdownConfirm:ash":
            return track.overlaySlot { [weak self] _ in self?.renderProgress(self?.displayedProgress ?? 0) }
        case "lockdownConfirm:lock":
            return track.iconSlot { [weak self] _ in self?.renderProgress(self?.displayedProgress ?? 0) }
        default:
            return nil
        }
    }

    private var window: PlatformWindow? { hostView()?.hostWindow }

    private func displayOptionsDidChange() {
        if Platform.current.accessibility.reduceMotion, let animator = progressAnimator {
            animator.invalidate()
            finishSlide?()
        }
        renderProgress(displayedProgress)
    }

    func stopParticles() {
        particlesStopped = true
        track.setVisible(false, fade: Platform.current.accessibility.reduceMotion ? 0 : 0.16)
        ensureParticleLink()
    }

    func setInteracting(_ active: Bool) {
        interacting = active
        if active { particlesStopped = false }
        ensureParticleLink()
    }

    private func setTracksDrawn(_ drawn: Bool) {
        guard tracksDrawn != drawn else { return }
        tracksDrawn = drawn
        _ = hostView()?.handle("sliderDrawing", [.bool(drawn)])
    }

    private func ensureParticleLink() {
        guard window != nil, !particlesStopped, interacting || displayedProgress != 0 || particleVisibility != 0 else {
            particleGeneration += 1
            particleLink?.invalidate()
            particleLink = nil
            lastParticleTime = nil
            pendingParticleTime = 0
            particleVisibility = 0
            if !particlesStopped { track.setVisible(false) }
            setTracksDrawn(false)
            return
        }
        guard particleLink == nil else { return }
        particleLink = LoomScreenFrames.shared.link(maxFps: 0) { [weak self] _ in self?.particleTick() }
    }

    private func particleTick() {
        guard window != nil, !particlesStopped else { return }
        let now = LoomScreenFrames.shared.frameTime
        let elapsed = max(0, now - (lastParticleTime ?? now - 1 / 60))
        lastParticleTime = now
        let active = interacting || displayedProgress > 0
        let change = CGFloat(min(elapsed, 1 / 15)) / (active ? 0.16 : 1.6)
        particleVisibility = active ? min(1, particleVisibility + change) : max(0, particleVisibility - change)
        track.setVisible(true)
        if !active, particleVisibility == 0 {
            ensureParticleLink()
            return
        }
        pendingParticleTime = min(pendingParticleTime + elapsed, 1 / 15)
        guard !particleDrawing else { return }
        let delta = pendingParticleTime
        pendingParticleTime = 0
        drawParticles(delta: delta)
    }

    private func drawParticles(delta: Double) {
        particleDrawing = true
        let size = self.size
        let scale = window?.backingScaleFactor ?? 2
        let progress = displayedProgress
        let reduced = Platform.current.accessibility.reduceMotion
        let background = theme.colors.grayBackground
        let emitting = interacting
        let generation = particleGeneration
        let simulation = self.simulation
        if captionScale != scale, let view = hostView(), let slider = view.element(id: "slider"), let caption = view.element(id: "caption") {
            track.prepareCaption(caption, relativeTo: view.rect(of: slider), in: view, scale: scale)
            captionScale = scale
        }
        ConfirmationParticles.particleQueue.async { [weak self] in
            let frame = simulation.advance(size: size, progress: progress, steps: 1, delta: delta, reduced: reduced, emitting: emitting)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.particleDrawing = false
                guard self.particleGeneration == generation, self.window != nil, !self.particlesStopped, self.size == size, self.window?.backingScaleFactor == scale else { return }
                withoutLayerActions {
                    if self.track.draw(frame, size: size, scale: scale, background: background, overflow: ConfirmationParticles.overflow) {
                        self.setTracksDrawn(true)
                    }
                }
            }
        }
    }

    var releaseCenter: CGPoint? {
        guard let view = hostView(), let element = view.element(id: "slider") else { return nil }
        let slider = view.rect(of: element)
        let thumb = slider.height - 8
        return CGPoint(x: slider.minX + 4 + (slider.width - thumb - 8) * displayedProgress + thumb / 2, y: slider.midY)
    }

    func prepareDestructionSnapshot() {
        stopParticles()
        if track.freeze(scale: window?.backingScaleFactor ?? 2) { setTracksDrawn(true) }
    }

    func slide(to value: CGFloat, duration: TimeInterval, completion: @escaping () -> Void) {
        progressAnimator?.invalidate()
        progressAnimator = nil
        finishSlide = nil
        let target = min(max(value, 0), 1)
        let start = displayedProgress
        guard duration > 0 else {
            renderProgress(target)
            completion()
            return
        }
        let finish: () -> Void = { [weak self] in
            guard let self else { return }
            self.progressAnimator = nil
            self.finishSlide = nil
            self.renderProgress(target, reports: true)
            completion()
        }
        guard start != target, window != nil, !Platform.current.accessibility.reduceMotion else {
            finish()
            return
        }
        let delta: CGFloat = target - start
        let update: (CGFloat) -> Void = { [weak self] fraction in
            let response: CGFloat = Self.springResponse(fraction)
            self?.renderProgress(start + delta * response, reports: true)
        }
        finishSlide = finish
        progressAnimator = LoomTween(duration: duration, from: 0, to: 1, curve: .timing("linear"), update: update, completion: finish)
    }

    private static func springResponse(_ fraction: CGFloat) -> CGFloat {
        let time: Double = Double(fraction) * 7
        let decay: Double = exp(-time)
        let numerator: Double = 1 - (1 + time) * decay
        let denominator: Double = 1 - 8 * exp(-7.0)
        return CGFloat(numerator / denominator)
    }

    private func renderProgress(_ value: CGFloat, reports: Bool = false) {
        displayedProgress = min(max(value, 0), 1)
        let scale = Int(window?.backingScaleFactor ?? 2)
        withoutLayerActions {
            track.update(icon: lockImage(scale: scale), scale: CGFloat(scale))
            ensureParticleLink()
        }
        if reports { _ = hostView()?.handle("sliderShown", [.double(Double(displayedProgress))]) }
    }

    private func lockImage(scale: Int) -> PlatformImage? {
        if lockScale != scale {
            lockScale = scale
            let render = LockdownDialogsHooks.renderLockFrames
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let frames = render(scale)
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.lockScale == scale else { return }
                    self.lockFrames = frames
                    self.renderProgress(self.displayedProgress)
                }
            }
        }
        let fraction = min(max((displayedProgress - 0.02) / 0.78, 0), 1)
        let eased = Platform.current.accessibility.reduceMotion ? (displayedProgress >= 0.96 ? CGFloat(1) : 0) : pow(fraction, 0.45)
        let frame = Int((eased * 10).rounded())
        return lockFrames.indices.contains(frame) ? lockFrames[frame] : nil
    }

    deinit {
        particleLink?.invalidate()
        progressAnimator?.invalidate()
        displayOptionsObservation?.cancel()
    }
}
