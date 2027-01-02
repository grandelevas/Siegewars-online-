import XCTest
@testable import SiegeWarsCore

final class SleepBadgeTests: XCTestCase {
    func makeEngine() -> GameEngine {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine
    }

    func firstValidOrigin(engine: GameEngine, kind: BuildingKind, excluding: Set<GridPoint> = []) -> GridPoint {
        let mask = engine.state.carrierBlockedMask()
        let start = carrierStart(engine: engine, mask: mask)
        var best: GridPoint?
        var bestDistance = Int.max
        for y in 0..<90 {
            for x in 0..<90 {
                let origin = GridPoint(x, y)
                if excluding.contains(origin) { continue }
                guard Placement.validate(kind: kind, origin: origin, rotation: 0, state: engine.state) == nil else { continue }
                let size = Catalog.definition(for: kind).footprint
                let center = GridPoint(origin.x + size.width / 2, origin.y + size.height / 2)
                guard Pathfinding.findPath(from: start, to: center, map: engine.state.map, blockedMask: mask, allowGoalBlocked: true) != nil else { continue }
                let distance = start.manhattan(to: origin)
                if distance < bestDistance {
                    bestDistance = distance
                    best = origin
                }
            }
        }
        if let best { return best }
        XCTFail("No origin for \(kind)")
        return GridPoint(0, 0)
    }

    func carrierStart(engine: GameEngine, mask: [Bool]) -> GridPoint {
        let castle = engine.state.castle?.center ?? GridPoint(50, 50)
        if engine.state.map.inBounds(castle), !mask[engine.state.map.index(castle)] {
            return castle
        }
        for radius in 1...12 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    let point = GridPoint(castle.x + dx, castle.y + dy)
                    if engine.state.map.inBounds(point), !mask[engine.state.map.index(point)] {
                        return point
                    }
                }
            }
        }
        return castle
    }

    func finishImmediately(_ engine: GameEngine, buildingID: Int) {
        guard let index = engine.state.buildingIndex(id: buildingID) else {
            XCTFail("missing building \(buildingID)")
            return
        }
        engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
        engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        engine.state.buildings[index].phase = .active
        engine.state.buildings[index].progress = 1
        engine.state.buildings[index].neededPlanks = 0
        engine.state.buildings[index].neededStone = 0
    }

    func placeAndFinish(_ engine: GameEngine, kind: BuildingKind) -> Building {
        let occupied = Set(engine.state.buildings.flatMap(\.tiles))
        let origin = firstValidOrigin(engine: engine, kind: kind, excluding: occupied)
        XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
        let id = engine.state.buildings.last(where: { $0.kind == kind })!.id
        finishImmediately(engine, buildingID: id)
        engine.tick(realDelta: 1)
        return engine.state.building(id: id)!
    }

    func enterNight(_ engine: GameEngine) {
        engine.state.gameTime = DayNightCycle.daySeconds + 30
        XCTAssertTrue(VillageLife.civiliansAreSleeping(at: engine.state.gameTime))
    }

    func enterDay(_ engine: GameEngine) {
        engine.state.gameTime = 30
        XCTAssertFalse(VillageLife.civiliansAreSleeping(at: engine.state.gameTime))
    }

    func testFortificationsAndMilitaryNeverShowNightSleepBadge() {
        let engine = makeEngine()
        let wall = placeAndFinish(engine, kind: .wall)
        let gate = placeAndFinish(engine, kind: .gate)
        let tower = placeAndFinish(engine, kind: .defenseTower)
        let barracks = placeAndFinish(engine, kind: .barracks)
        enterNight(engine)

        for building in [wall, gate, tower, barracks] {
            let current = engine.state.building(id: building.id)!
            XCTAssertFalse(
                BuildingMapStatus.showsSleepBadge(for: current, in: engine.state),
                "\(current.kind.polishName) must never show a nighttime Zzz badge"
            )
        }
        XCTAssertTrue(BuildingKind.wall.isFortification)
        XCTAssertTrue(BuildingKind.gate.isFortification)
        XCTAssertTrue(BuildingKind.defenseTower.isFortification)
        XCTAssertTrue(BuildingKind.barracks.isMilitary)
        XCTAssertFalse(BuildingKind.weaponsmith.isMilitary)
        XCTAssertFalse(BuildingKind.armorer.isMilitary)
        XCTAssertFalse(BuildingKind.bowyer.isMilitary)
    }

    func testConstructingFortificationsNeverShowNightSleepBadge() {
        let engine = makeEngine()
        enterNight(engine)
        for kind in [BuildingKind.wall, .gate, .defenseTower, .barracks] {
            let occupied = Set(engine.state.buildings.flatMap(\.tiles))
            let origin = firstValidOrigin(engine: engine, kind: kind, excluding: occupied)
            XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
            let building = engine.state.buildings.last(where: { $0.kind == kind })!
            XCTAssertTrue(building.isQueuedConstruction)
            XCTAssertFalse(
                BuildingMapStatus.showsSleepBadge(for: building, in: engine.state),
                "constructing \(kind.polishName) must never show Zzz"
            )
        }
    }

    func testCivilianHousesAndStaffedWorkplacesShowNightSleepBadge() {
        let engine = makeEngine()
        let house = placeAndFinish(engine, kind: .smallHouse)
        let woodcutter = placeAndFinish(engine, kind: .woodcutter)
        let mill = placeAndFinish(engine, kind: .mill)
        enterNight(engine)

        let housed = engine.state.building(id: house.id)!
        XCTAssertGreaterThan(VillageLife.civilianResidents(in: housed, state: engine.state), 0)
        XCTAssertTrue(BuildingMapStatus.showsSleepBadge(for: housed, in: engine.state))

        let lodge = engine.state.building(id: woodcutter.id)!
        XCTAssertFalse(lodge.workerIDs.isEmpty)
        XCTAssertTrue(BuildingMapStatus.showsSleepBadge(for: lodge, in: engine.state))

        let millBuilding = engine.state.building(id: mill.id)!
        XCTAssertFalse(millBuilding.workerIDs.isEmpty)
        XCTAssertTrue(BuildingMapStatus.showsSleepBadge(for: millBuilding, in: engine.state))
    }

    func testCastleShowsNightSleepBadgeOnlyWhenCivilianResidentsAreInside() {
        let engine = makeEngine()
        enterNight(engine)
        let castle = engine.state.castle!
        XCTAssertGreaterThan(engine.state.people.count, 0)
        XCTAssertGreaterThan(VillageLife.civilianResidents(in: castle, state: engine.state), 0)
        XCTAssertTrue(BuildingMapStatus.showsSleepBadge(for: castle, in: engine.state))

        engine.state.people.removeAll()
        XCTAssertEqual(VillageLife.civilianResidents(in: castle, state: engine.state), 0)
        XCTAssertFalse(
            BuildingMapStatus.showsSleepBadge(for: castle, in: engine.state),
            "an empty castle with only a military garrison must not show Zzz"
        )
    }

    func testGranaryAndUnstaffedWorkplaceStayQuietAtNight() {
        let engine = makeEngine()
        let granary = placeAndFinish(engine, kind: .granary)
        let woodcutter = placeAndFinish(engine, kind: .woodcutter)
        if let index = engine.state.buildingIndex(id: woodcutter.id) {
            engine.state.buildings[index].workerIDs.removeAll()
        }
        enterNight(engine)

        XCTAssertFalse(BuildingMapStatus.showsSleepBadge(for: engine.state.building(id: granary.id)!, in: engine.state))
        XCTAssertFalse(BuildingMapStatus.showsSleepBadge(for: engine.state.building(id: woodcutter.id)!, in: engine.state))
    }

    func testDaytimeSleepBadgeOnlyForPausedCivilianWorkplace() {
        let engine = makeEngine()
        let house = placeAndFinish(engine, kind: .smallHouse)
        let mill = placeAndFinish(engine, kind: .mill)
        let wall = placeAndFinish(engine, kind: .wall)
        enterDay(engine)

        XCTAssertFalse(BuildingMapStatus.showsSleepBadge(for: engine.state.castle!, in: engine.state))
        XCTAssertFalse(BuildingMapStatus.showsSleepBadge(for: engine.state.building(id: house.id)!, in: engine.state))
        XCTAssertFalse(BuildingMapStatus.showsSleepBadge(for: engine.state.building(id: mill.id)!, in: engine.state))
        XCTAssertFalse(BuildingMapStatus.showsSleepBadge(for: engine.state.building(id: wall.id)!, in: engine.state))

        XCTAssertTrue(engine.pauseWorkplace(buildingID: mill.id))
        XCTAssertTrue(BuildingMapStatus.showsSleepBadge(for: engine.state.building(id: mill.id)!, in: engine.state))
        XCTAssertEqual(BuildingMapStatus.stall(for: engine.state.building(id: mill.id)!, in: engine.state), .paused)
    }

    func testEveryMilitaryAndDefenseKindIsExcludedFromNightSleep() {
        let engine = makeEngine()
        enterNight(engine)
        var dummyID = 900
        for kind in BuildingKind.allCases where kind.isMilitary || Catalog.definition(for: kind).isDefense {
            dummyID += 1
            var building = Building(
                id: dummyID,
                kind: kind,
                origin: GridPoint(10, 10),
                rotation: 0,
                neededPlanks: 0,
                neededStone: 0,
                buildOrder: 99
            )
            building.phase = .active
            XCTAssertFalse(
                BuildingMapStatus.showsSleepBadge(for: building, in: engine.state),
                "\(kind.rawValue) is military/defense and must not sleep"
            )
        }
    }
}
