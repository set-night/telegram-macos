import Foundation
import LoomGeometry
import LoomCore

extension LoomView {
    public func setPresentationHosts(_ hosts: [(element: Element, host: LoomPresentationHost)]) {
        for (element, host) in hosts {
            host.owner = self
            host.element = element
        }
        let (routes, changed) = LoomPresentationPlan.routes(hosts, previous: renderer.presentations, shown: { ($0.element, $0.host) }, make: LoomHostedPresentation.init)
        renderer.presentations = routes
        guard !changed.isEmpty else { return }
        renderer.presentationRoutesChanged = true
        LoomLayer.geometryGeneration &+= 1
        for value in changed {
            if let element = value.element { LoomPresentationPlan.markForRender(element) }
        }
        updateForReorder(animation: 0, curve: nil)
    }

    func syncPresentationHostFrames(animation: Double, curve: LoomCurve?) {
        for presentation in renderer.presentations.values {
            guard let element = presentation.element, let host = presentation.host, host.followsElementFrame, host.superview === self else { continue }
            let frame = frameInRoot(element)
            switch LoomPresentationPlan.move(from: host.frame, to: frame, animation: host.layer == nil ? 0 : animation, curve: curve) {
            case .none: continue
            case .jump: host.frame = frame
            case let .animate(curve):
                guard let layer = host.layer else { continue }
                LoomCurve.update(layer, properties: [.position, .bounds], curve: curve) { host.frame = frame }
            }
        }
    }

    public func layoutFrame(of element: Element) -> CGRect {
        frameInRoot(element)
    }

    public func unprojectedFrame(of element: Element) -> CGRect? {
        renderer.presentations[ObjectIdentifier(element)]?.originalFrame(in: renderer.root)
    }
}
