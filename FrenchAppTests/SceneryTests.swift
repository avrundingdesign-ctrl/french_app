import XCTest
@testable import FrenchApp

/// Kulisse der Straße: Wahrzeichen kommen genau einmal vor, Läden stehen nie
/// direkt nebeneinander, und alles mit Schild hat einen Namen in der Lernsprache.
final class SceneryTests: XCTestCase {
    private func road(_ direction: CourseDirection) throws -> RoadMap {
        let content = try ContentStore(bundle: Bundle(for: ContentStore.self), direction: direction)
        return RoadMap(
            content: content,
            snapshot: ProgressSnapshot(progress: [], content: content),
            earnedLevels: [],
            lessonScores: [:],
            challengeScores: [:]
        )
    }

    private func farSpots(_ map: RoadMap, direction: CourseDirection) -> [SceneryLayout.Spot] {
        let landmarkSlots = SceneryLayout.landmarks(gates: map.gates, finishSlot: map.finishSlot, direction: direction)
            .map(\.slot)
        let theme: (Double) -> SceneryTheme = { slot in
            SceneryTheme.theme(for: map.level(atSlot: slot), direction: direction)
        }
        var spots: [SceneryLayout.Spot] = []
        for k in -1...Int(map.finishSlot) + 2 {
            for half in 0..<2 {
                if let spot = SceneryLayout.farSpot(
                    k: k, half: half, finishSlot: map.finishSlot, landmarkSlots: landmarkSlots, theme: theme
                ) {
                    spots.append(spot)
                }
            }
        }
        return spots
    }

    func testEveryLandmarkAppearsExactlyOnce() throws {
        for direction in CourseDirection.allCases {
            let map = try road(direction)
            let landmarks = SceneryLayout.landmarks(gates: map.gates, finishSlot: map.finishSlot, direction: direction)
            XCTAssertGreaterThanOrEqual(landmarks.count, map.gates.count, "\(direction): jedes Niveau braucht ein Wahrzeichen")
            XCTAssertEqual(Set(landmarks.map(\.prop)).count, landmarks.count, "\(direction): Wahrzeichen doppelt")
            for landmark in landmarks {
                XCTAssertTrue(landmark.prop.isLandmark)
                XCTAssertEqual(map.level(atSlot: landmark.slot), landmark.level, "\(landmark.prop) steht im falschen Niveau")
            }
            let slots = landmarks.map(\.slot)
            XCTAssertEqual(slots, slots.sorted(), "Wahrzeichen in Fahrtrichtung sortiert")
        }
    }

    func testRegularHorizonPropsAreNeitherLandmarksNorShops() {
        for direction in CourseDirection.allCases {
            for level in CEFRLevel.allCases {
                let theme = SceneryTheme.theme(for: level, direction: direction)
                for prop in theme.farProps + theme.midProps + theme.nearProps {
                    XCTAssertFalse(prop.isLandmark, "\(direction) \(level): \(prop) ist ein Wahrzeichen")
                    XCTAssertFalse(prop.isShop, "\(direction) \(level): \(prop) ist ein Laden")
                }
                XCTAssertTrue(theme.landmarks.allSatisfy(\.isLandmark))
                XCTAssertTrue(theme.shops.allSatisfy(\.isShop))
            }
        }
    }

    func testShopsAreRareAndNeverNextToEachOther() throws {
        for direction in CourseDirection.allCases {
            let map = try road(direction)
            let spots = farSpots(map, direction: direction)
            let shops = spots.filter(\.prop.isShop)
            XCTAssertFalse(shops.isEmpty, "\(direction): kein einziger Laden auf der Strecke")
            let houses = spots.filter { $0.prop.isHouse || $0.prop.isShop }
            XCTAssertLessThan(Double(shops.count), Double(houses.count) * 0.25, "\(direction): Läden sollen die Ausnahme sein")
            for (previous, next) in zip(spots, spots.dropFirst()) {
                XCTAssertFalse(previous.prop.isShop && next.prop.isShop, "\(direction): zwei Läden nebeneinander bei \(previous.slot)")
            }
        }
    }

    func testHorizonKeepsClearOfLandmarks() throws {
        for direction in CourseDirection.allCases {
            let map = try road(direction)
            let landmarks = SceneryLayout.landmarks(gates: map.gates, finishSlot: map.finishSlot, direction: direction)
            for spot in farSpots(map, direction: direction) {
                for landmark in landmarks {
                    XCTAssertGreaterThanOrEqual(abs(spot.slot - landmark.slot), SceneryLayout.landmarkClearance)
                }
            }
        }
    }

    func testSignsHaveNamesInTheTargetLanguage() {
        for prop in SceneryProp.allCases where prop.isLandmark || prop.isShop {
            for direction in CourseDirection.allCases {
                let label = prop.label(direction)
                XCTAssertNotNil(label, "\(prop) ohne Schild")
                XCTAssertFalse(label?.isEmpty ?? true)
            }
        }
        XCTAssertEqual(SceneryProp.bakery.label(.french), "Boulangerie")
        XCTAssertEqual(SceneryProp.bakery.label(.german), "Bäckerei")
        XCTAssertNil(SceneryProp.townhouse.label(.french))
    }
}
