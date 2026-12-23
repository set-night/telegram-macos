import LoomCore
import LoomGeometry
@testable import LoomUI
import XCTest

final class SurfacePlanTests: XCTestCase {
    func testUntrustedDocumentsGetSmallLimits() {
        XCTAssertEqual(LoomLimits.of(.untrusted), LoomLimits(particles: 300, replicas: 64, blur: 30, duration: 10, repeats: 100))
        for trust in [LoomTrust.user, .app] {
            XCTAssertEqual(LoomLimits.of(trust), LoomLimits(particles: 5000, replicas: 1000, blur: 200, duration: 600, repeats: .infinity))
        }
    }

    func testTheFirstKnownNameWins() {
        let value = Value.record(["b": .int(2), "c": .string("x"), "a": .string("wide")])
        XCTAssertEqual(LoomSurfaceValues.field(value, "missing", "b", "c"), .int(2))
        XCTAssertNil(LoomSurfaceValues.field(.int(1), "b"))
        XCTAssertEqual(LoomSurfaceValues.number(value, "a", "b", default: 7), 2)
        XCTAssertEqual(LoomSurfaceValues.number(value, "a", default: 7), 7)
        XCTAssertEqual(LoomSurfaceValues.number(.int(1), "a", default: 7), 7)
    }

    func testDashesAreNeverNegative() {
        XCTAssertEqual(LoomSurfaceValues.dashPattern(.list([.int(4), .int(-2), .string("x")])), [4, 0, 0])
        XCTAssertEqual(LoomSurfaceValues.dashPattern(.record(["pattern": .list([.int(3)])])), [3])
        XCTAssertEqual(LoomSurfaceValues.dashPattern(.record(["value": .list([.int(5)])])), [5])
        XCTAssertNil(LoomSurfaceValues.dashPattern(.list([])))
        XCTAssertNil(LoomSurfaceValues.dashPattern(.record([:])))
        XCTAssertNil(LoomSurfaceValues.dashPattern(.int(3)))
    }

    func testWhichFilterBlends() {
        XCTAssertEqual(LoomBlend("plusL"), .layer("plusL"))
        XCTAssertEqual(LoomBlend("plusD"), .layer("plusD"))
        XCTAssertEqual(LoomBlend("multiplyBlendMode"), .layer("multiplyBlendMode"))
        XCTAssertEqual(LoomBlend("colorDodge"), .image("CIColorDodgeBlendMode"))
        XCTAssertEqual(LoomBlend("sourceOut"), .image("CISourceOutCompositing"))
        for unknown in ["", "normal", "sourceOutBlendMode", "Multiply"] { XCTAssertNil(LoomBlend(unknown), unknown) }
        XCTAssertEqual(LoomBlend.modes.count, 23)
        XCTAssertEqual(LoomBlend.layerModes.count, 21)
    }

    func testABackdropFiltersOnlyWithoutAMaterial() {
        XCTAssertNil(LoomBackdropFilters(.null, limit: 200))
        XCTAssertNil(LoomBackdropFilters(.record(["material": .string("light"), "blur": .int(3)]), limit: 200))
        XCTAssertEqual(LoomBackdropFilters(.record([:]), limit: 200)?.blur, 20)
        XCTAssertEqual(LoomBackdropFilters(.int(8), limit: 200)?.blur, 8)
        XCTAssertEqual(LoomBackdropFilters(.record(["value": .int(9)]), limit: 200)?.blur, 9)
        XCTAssertEqual(LoomBackdropFilters(.record(["blur": .int(90)]), limit: 30)?.blur, 30)
        XCTAssertNil(LoomBackdropFilters(.record(["blur": .int(0)]), limit: 30)?.blur)
    }

    func testColorsAreFilteredOnlyWhenTheyChange() throws {
        XCTAssertNil(try XCTUnwrap(LoomBackdropFilters(.record(["saturation": .int(1), "brightness": .int(0)]), limit: 200)).colors)
        XCTAssertEqual(LoomBackdropFilters(.record(["saturation": .int(2)]), limit: 200)?.colors, .init(saturation: 2, brightness: 0))
        XCTAssertEqual(LoomBackdropFilters(.record(["brightness": .double(0.5)]), limit: 200)?.colors, .init(saturation: 1, brightness: 0.5))
    }

    func testAScrubStopsTheClock() {
        func clock(_ scrub: CGFloat?, _ duration: Double?, speed: CGFloat = 2) -> [Double] {
            let clock = LoomLayerClock(scrub: scrub, duration: duration, speed: speed, offset: 0.75)
            return [Double(clock.speed), clock.offset]
        }
        XCTAssertEqual(clock(0.5, 4), [0, 2])
        XCTAssertEqual(clock(3, 4), [0, 4])
        XCTAssertEqual(clock(-1, 4), [0, 0])
        XCTAssertEqual(clock(0.5, nil), [2, 0.75])
        XCTAssertEqual(clock(nil, 4), [2, 0.75])
        XCTAssertEqual(clock(nil, 4, speed: -3), [0, 0.75])
        XCTAssertEqual(clock(nil, 4, speed: 500), [100, 0.75])
    }

    func testALateStartIsCapped() {
        XCTAssertEqual(LoomLayerClock.start(0, now: 50, limit: 10), 0)
        XCTAssertEqual(LoomLayerClock.start(-1, now: 50, limit: 10), 0)
        XCTAssertEqual(LoomLayerClock.start(2, now: 50, limit: 10), 52)
        XCTAssertEqual(LoomLayerClock.start(99, now: 50, limit: 10), 60)
    }

    func testAScenePerspectiveCanBeTurnedOff() {
        var expected = LoomTransform3D.identity
        expected.m34 = -1.0 / 800
        XCTAssertEqual(LoomSceneProjection.transform(.null), expected)
        expected.m34 = -1.0 / 250
        XCTAssertEqual(LoomSceneProjection.transform(.record(["perspective": .int(250)])), expected)
        XCTAssertEqual(LoomSceneProjection.transform(.record(["perspective": .int(0)])), .identity)
        XCTAssertEqual(LoomSceneProjection.transform(.record(["perspective": .int(-5)])), .identity)
    }

    func testASnapshotClipsLikeTheLayer() {
        XCTAssertEqual(LoomLayerSnapshotPlan.clip(masksToBounds: false, cornerRadius: 8), .none)
        XCTAssertEqual(LoomLayerSnapshotPlan.clip(masksToBounds: true, cornerRadius: 0), .bounds)
        XCTAssertEqual(LoomLayerSnapshotPlan.clip(masksToBounds: true, cornerRadius: 8), .rounded(8))
    }

    func testASnapshotDrawsAShadowOnlyWhereTheLayerHasNoPath() {
        func shadow(document: Bool = true, path: Bool = false, opacity: Float = 0.5) -> LoomLayerSnapshotPlan.Shadow? {
            LoomLayerSnapshotPlan.shadow(inDocument: document, hasPath: path, opacity: opacity, offset: CGSize(width: 3, height: 4), radius: 5, scale: 2)
        }
        XCTAssertEqual(shadow(), .init(offset: CGSize(width: 6, height: -8), blur: 20))
        XCTAssertNil(shadow(document: false))
        XCTAssertNil(shadow(path: true))
        XCTAssertNil(shadow(opacity: 0))
    }

    func testWhenASnapshotGroupsALayer() {
        func groups(_ opacity: Float = 1, cutsOut: Bool = false, shadow: Bool = false, paragraph: Bool = false) -> Bool {
            LoomLayerSnapshotPlan.groups(opacity: opacity, cutsOut: cutsOut, castsShadow: shadow, drawsParagraph: paragraph)
        }
        XCTAssertFalse(groups())
        XCTAssertTrue(groups(0.5))
        XCTAssertTrue(groups(cutsOut: true))
        XCTAssertTrue(groups(shadow: true))
        XCTAssertFalse(groups(shadow: true, paragraph: true))
        XCTAssertTrue(groups(0.5, shadow: true, paragraph: true))
    }

    func testASnapshotStartsAtTheCornerOfTheLayer() {
        XCTAssertEqual(LoomLayerSnapshotPlan.origin(of: CGRect(x: 5, y: 7, width: 100, height: 40), anchor: CGPoint(x: 0.5, y: 0.25)), CGPoint(x: -55, y: -17))
        XCTAssertTrue(LoomLayerSnapshotPlan.fits(size: CGSize(width: 4096, height: 4096), scale: 2))
        XCTAssertFalse(LoomLayerSnapshotPlan.fits(size: CGSize(width: 4097, height: 1), scale: 2))
        XCTAssertFalse(LoomLayerSnapshotPlan.fits(size: CGSize(width: 1, height: 4097), scale: 2))
    }
}
