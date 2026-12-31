import XCTest
@testable import SiegeWarsCore

final class VillageLifeTests: XCTestCase {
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
        let origin = firstValidOrigin(engine: engine, kind: kind)
        XCTAssertNil(engine.placeBuilding(kind: kind, origin: origin, rotation: 0))
        let id = engine.state.buildings.first { $0.kind == kind }!.id
        finishImmediately(engine, buildingID: id)
        engine.tick(realDelta: 1)
        return engine.state.building(id: id)!
    }

    func testNightPausesCivilianProductionHaulingAndConstructionThenResumesAtDawn() {
        let engine = makeEngine()
        let woodcutter = placeAndFinish(engine, kind: .woodcutter)
        engine.tick(realDelta: 8)
        let dayProgress = engine.state.building(id: woodcutter.id)?.productionProgress ?? 0
        XCTAssertGreaterThan(dayProgress, 0)

        engine.state.gameTime = DayNightCycle.daySeconds + 30
        let nightProgress = engine.state.building(id: woodcutter.id)?.productionProgress ?? -1
        let logsBefore = (engine.state.building(id: woodcutter.id)?.outputBuffer.amount(of: .logs) ?? 0)
            + engine.state.castleStorage.amount(of: .logs)
        let houseOrigin = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: houseOrigin, rotation: 0))
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        if let index = engine.state.buildingIndex(id: houseID) {
            engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
            engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        }
        let constructionBefore = engine.state.building(id: houseID)?.progress ?? -1
        let carrierCountBefore = engine.state.carrierTasks.count

        engine.tick(realDelta: 20)

        XCTAssertEqual(engine.state.building(id: woodcutter.id)?.productionProgress ?? -2, nightProgress, accuracy: 0.0001)
        XCTAssertEqual(
            (engine.state.building(id: woodcutter.id)?.outputBuffer.amount(of: .logs) ?? 0) + engine.state.castleStorage.amount(of: .logs),
            logsBefore
        )
        XCTAssertEqual(engine.state.building(id: houseID)?.progress ?? -3, constructionBefore, accuracy: 0.0001)
        XCTAssertEqual(engine.state.carrierTasks.count, carrierCountBefore)
        XCTAssertTrue(VillageLife.civiliansAreSleeping(at: engine.state.gameTime))
        XCTAssertTrue(engine.visualAgents().allSatisfy { $0.kind == .soldier || $0.kind == .scout || $0.kind == .deer || $0.kind == .rabbit })

        engine.state.gameTime = DayNightCycle.cycleSeconds + 10
        engine.tick(realDelta: 12)
        XCTAssertFalse(VillageLife.civiliansAreSleeping(at: engine.state.gameTime))
        XCTAssertGreaterThan(engine.state.building(id: woodcutter.id)?.productionProgress ?? 0, nightProgress)
        XCTAssertGreaterThan(engine.state.building(id: houseID)?.progress ?? 0, constructionBefore)
    }

    func testFastForwardAndOfflineSkipCountOnlyDaylightForCivilianWork() {
        XCTAssertEqual(DayNightCycle.daylightSeconds(from: 0, duration: 24 * 3600), 12 * 3600, accuracy: 0.01)
        XCTAssertEqual(DayNightCycle.daylightSeconds(from: 5 * 3600, duration: 2 * 3600), 1 * 3600, accuracy: 0.01)
        XCTAssertEqual(DayNightCycle.daylightSeconds(from: 6 * 3600, duration: 6 * 3600), 0, accuracy: 0.01)
        XCTAssertEqual(DayNightCycle.daylightSeconds(from: 11 * 3600, duration: 2 * 3600), 1 * 3600, accuracy: 0.01)
        XCTAssertEqual(DayNightCycle.secondsUntilPhaseChange(at: 0), DayNightCycle.daySeconds, accuracy: 0.01)
        XCTAssertEqual(DayNightCycle.phase(at: DayNightCycle.daySeconds), .night)

        let engine = makeEngine()
        let woodcutter = placeAndFinish(engine, kind: .woodcutter)
        engine.state.gameTime = DayNightCycle.daySeconds - 30
        let progressBeforeNight = engine.state.building(id: woodcutter.id)?.productionProgress ?? 0
        engine.skipOffline(hours: 1)
        XCTAssertEqual(DayNightCycle.phase(at: engine.state.gameTime), .night)
        let progressAfterSkip = engine.state.building(id: woodcutter.id)?.productionProgress ?? 0
        XCTAssertGreaterThanOrEqual(progressAfterSkip, progressBeforeNight)

        let nightEngine = makeEngine()
        let nightLodge = placeAndFinish(nightEngine, kind: .woodcutter)
        nightEngine.state.gameTime = DayNightCycle.daySeconds + 10
        let frozen = nightEngine.state.building(id: nightLodge.id)?.productionProgress ?? -1
        nightEngine.skipOffline(hours: 1)
        XCTAssertEqual(nightEngine.state.building(id: nightLodge.id)?.productionProgress ?? -2, frozen, accuracy: 0.0001)
        XCTAssertEqual(DayNightCycle.phase(at: nightEngine.state.gameTime), .night)
    }

    func testMilitaryTrainingContinuesThroughTheNight() {
        let engine = makeEngine()
        let barracks = placeAndFinish(engine, kind: .barracks)
        engine.state.castleStorage.add(.sword, 1)
        engine.state.castleStorage.add(.shield, 1)
        engine.state.castleStorage.add(.armor, 1)
        engine.state.treasury = max(engine.state.treasury, 80)
        engine.state.gameTime = DayNightCycle.daySeconds + 20
        XCTAssertNil(engine.startTraining(barracksID: barracks.id, unit: .swordsman))
        engine.skipOffline(hours: 0.2)
        XCTAssertEqual(engine.state.soldiers.count, 1)
        XCTAssertTrue(VillageLife.civiliansAreSleeping(at: engine.state.gameTime) || engine.state.soldiers.count == 1)
    }

    func testWoodcutterWalksThenChopsOnlyWhenStationary() {
        let engine = makeEngine()
        let woodcutter = placeAndFinish(engine, kind: .woodcutter)
        guard let workerID = engine.state.building(id: woodcutter.id)?.workerIDs.first,
              let person = engine.state.people.first(where: { $0.id == workerID }) else {
            return XCTFail("woodcutter worker missing")
        }

        if let index = engine.state.buildingIndex(id: woodcutter.id) {
            engine.state.buildings[index].productionProgress = 0.18
        }
        engine.tick(realDelta: 0.2)
        let walking = VillageLife.workerOuting(
            person: engine.state.people.first { $0.id == workerID } ?? person,
            building: engine.state.building(id: woodcutter.id)!,
            map: engine.state.map
        )
        XCTAssertTrue(walking.moving)
        XCTAssertEqual(walking.action, .walk)
        XCTAssertEqual(VillageLife.clipName(for: walking.action, moving: walking.moving, cargo: nil), "Walk")

        if let index = engine.state.buildingIndex(id: woodcutter.id) {
            engine.state.buildings[index].productionProgress = 0.50
        }
        let chopping = VillageLife.workerOuting(
            person: engine.state.people.first { $0.id == workerID } ?? person,
            building: engine.state.building(id: woodcutter.id)!,
            map: engine.state.map
        )
        XCTAssertFalse(chopping.moving)
        XCTAssertEqual(chopping.action, .chop)
        XCTAssertEqual(VillageLife.clipName(for: chopping.action, moving: chopping.moving, cargo: nil), "Chop")

        let agents = engine.visualAgents()
        let visual = agents.first { $0.id == workerID }
        XCTAssertEqual(visual?.action, .chop)
        XCTAssertEqual(visual?.moving, false)
    }

    func testFisherFarmerAndMinersExposeWorkActionsAtTheirSources() {
        let engine = makeEngine()
        let fisher = placeAndFinish(engine, kind: .fisher)
        let farm = placeAndFinish(engine, kind: .wheatFarm)
        let quarry = placeAndFinish(engine, kind: .quarry)
        if let index = engine.state.buildingIndex(id: fisher.id) {
            engine.state.buildings[index].productionProgress = 0.5
        }
        if let index = engine.state.buildingIndex(id: farm.id) {
            engine.state.buildings[index].productionProgress = 0.5
        }
        if let index = engine.state.buildingIndex(id: quarry.id) {
            engine.state.buildings[index].productionProgress = 0.5
        }

        let fisherWorker = engine.state.people.first { $0.buildingID == fisher.id }!
        let farmWorker = engine.state.people.first { $0.buildingID == farm.id }!
        let quarryWorker = engine.state.people.first { $0.buildingID == quarry.id }!
        XCTAssertEqual(VillageLife.workerOuting(person: fisherWorker, building: engine.state.building(id: fisher.id)!, map: engine.state.map).action, .fish)
        XCTAssertEqual(VillageLife.workerOuting(person: farmWorker, building: engine.state.building(id: farm.id)!, map: engine.state.map).action, .harvest)
        XCTAssertEqual(VillageLife.workerOuting(person: quarryWorker, building: engine.state.building(id: quarry.id)!, map: engine.state.map).action, .mine)
        XCTAssertNotNil(VillageLife.shorelineTile(near: fisher.center, map: engine.state.map))
        XCTAssertEqual(VillageLife.clipName(for: .fish, moving: false, cargo: nil), "Harvest")
        XCTAssertEqual(VillageLife.clipName(for: .water, moving: false, cargo: nil), "Water")
        XCTAssertEqual(VillageLife.clipName(for: .build, moving: false, cargo: nil), "Build")
    }

    func testBuildersAppearWhenConstructionMaterialsAreReady() {
        let engine = makeEngine()
        let origin = firstValidOrigin(engine: engine, kind: .smallHouse)
        XCTAssertNil(engine.placeBuilding(kind: .smallHouse, origin: origin, rotation: 0))
        let houseID = engine.state.buildings.first { $0.kind == .smallHouse }!.id
        XCTAssertTrue(VillageLife.builderAssignments(in: engine.state).isEmpty)

        if let index = engine.state.buildingIndex(id: houseID) {
            engine.state.buildings[index].deliveredPlanks = engine.state.buildings[index].neededPlanks
            engine.state.buildings[index].deliveredStone = engine.state.buildings[index].neededStone
        }
        engine.tick(realDelta: 1)
        let assignments = VillageLife.builderAssignments(in: engine.state)
        XCTAssertFalse(assignments.isEmpty)
        XCTAssertLessThanOrEqual(assignments.count, VillageLife.buildersPerSite)
        XCTAssertTrue(assignments.allSatisfy { $0.buildingID == houseID })
        let agents = engine.visualAgents()
        XCTAssertTrue(assignments.allSatisfy { assignment in
            agents.contains { $0.id == assignment.personID && ($0.action == .build || $0.action == .walk) }
        })

        engine.state.gameTime = DayNightCycle.daySeconds + 5
        XCTAssertTrue(VillageLife.builderAssignments(in: engine.state).isEmpty)
    }

    func testPausedWorkplaceStopsVisibleWorkerActivity() {
        let engine = makeEngine()
        let fisher = placeAndFinish(engine, kind: .fisher)
        XCTAssertTrue(engine.pauseWorkplace(buildingID: fisher.id))
        engine.tick(realDelta: 1)
        XCTAssertTrue(engine.state.building(id: fisher.id)?.workerIDs.isEmpty == true)
        XCTAssertFalse(engine.visualAgents().contains { agent in
            engine.state.people.contains { $0.id == agent.id && $0.buildingID == fisher.id }
        })
    }

    func testCarriedGoodsAreTrackedUntilDelivery() {
        XCTAssertEqual(Set(Good.allCases.map { CarriedGoodVisual.propKey(for: $0) }).count, Good.allCases.count)
        for good in Good.warehouseGoods {
            XCTAssertFalse(CarriedGoodVisual.propKey(for: good).isEmpty)
        }

        var task = CarrierTask(
            personID: 1,
            requestID: 1,
            good: .planks,
            amount: 1,
            path: [GridPoint(1, 1), GridPoint(2, 1)],
            pathIndex: 0,
            phase: .toPickup,
            fromBuildingID: 1,
            toBuildingID: 2,
            purpose: .construction,
            hasDonkey: true,
            moveProgress: 0.2
        )
        XCTAssertNil(VillageLife.carriedGood(for: task))
        task.phase = .toDropoff
        XCTAssertEqual(VillageLife.carriedGood(for: task), .planks)
        task.good = .ironOre
        XCTAssertEqual(VillageLife.carriedGood(for: task), .ironOre)
        task.phase = .idle
        XCTAssertNil(VillageLife.carriedGood(for: task))

        let engine = makeEngine()
        _ = placeAndFinish(engine, kind: .woodcutter)
        engine.tick(realDelta: 90)
        if let haul = engine.state.carrierTasks.first(where: { $0.phase == .toDropoff }) {
            let agent = engine.visualAgents().first { $0.id == haul.personID }
            XCTAssertEqual(agent?.cargo, haul.good)
            XCTAssertEqual(agent?.hasDonkey, haul.hasDonkey)
        }
    }

    func testWildlifeSpawnsInNewlyPlantedMatureForestClusters() {
        let engine = makeEngine()
        var planted: [GridPoint] = []
        outer: for y in 8..<40 {
            for x in 8..<40 {
                let origin = GridPoint(x, y)
                let tiles = [
                    origin,
                    GridPoint(x + 1, y),
                    GridPoint(x, y + 1),
                    GridPoint(x + 1, y + 1),
                    GridPoint(x + 2, y),
                    GridPoint(x + 2, y + 1)
                ]
                if tiles.allSatisfy({ engine.state.map.inBounds($0) && engine.state.map.terrain(at: $0) == .plains && engine.state.building(at: $0) == nil }) {
                    planted = tiles
                    break outer
                }
            }
        }
        XCTAssertEqual(planted.count, 6)
        for (offset, tile) in planted.enumerated() {
            XCTAssertNotNil(ForestEcology.plantSapling(&engine.state.map, at: tile, planted: true))
            if let index = engine.state.map.treeEntities.lastIndex(where: { $0.tile == tile && $0.planted }) {
                engine.state.map.treeEntities[index].stage = .mature
                engine.state.map.treeEntities[index].growth = 1
            }
            _ = offset
        }
        engine.state.map.syncTreeFlags()
        XCTAssertTrue(planted.allSatisfy { engine.state.map.terrain(at: $0) == .forest })

        engine.state.wildlife.removeAll()
        let clusters = VillageLife.forestClusters(on: engine.state.map)
        guard let clusterIndex = clusters.firstIndex(where: { cluster in planted.contains(where: { cluster.contains($0) }) }) else {
            return XCTFail("planted forest cluster missing")
        }
        XCTAssertTrue(
            VillageLife.shouldSpawnWildlife(
                cluster: clusters[clusterIndex],
                wildlife: engine.state.wildlife,
                clusters: clusters,
                clusterIndex: clusterIndex
            )
        )

        engine.tick(realDelta: 1)
        for _ in 0..<7 {
            engine.tick(realDelta: 1)
        }
        let spawned = engine.state.wildlife.filter { animal in
            let home = GridPoint(Int(animal.homeX.rounded()), Int(animal.homeY.rounded()))
            let tile = GridPoint(Int(animal.x.rounded()), Int(animal.y.rounded()))
            return planted.contains { $0.manhattan(to: home) <= 3 || $0.manhattan(to: tile) <= 3 }
        }
        XCTAssertFalse(spawned.isEmpty, "deer or rabbits should spawn in the newly planted forest")
        XCTAssertLessThanOrEqual(spawned.count, Catalog.wildlifePerForestCluster + 1)
        XCTAssertLessThanOrEqual(engine.state.wildlife.count, VillageLife.wildlifeCap)
        XCTAssertTrue(spawned.contains { $0.kind == .deer } || spawned.contains { $0.kind == .rabbit })
    }

    func testAnimationLODCapsFullSkeletonsAndFreezesOffscreenUnits() {
        XCTAssertEqual(VillageLife.animationLOD(distanceMeters: 12, inFrustum: true, rankAmongVisible: 0), .full)
        XCTAssertEqual(VillageLife.animationLOD(distanceMeters: 12, inFrustum: true, rankAmongVisible: VillageLife.maxFullSkeletonUnits), .throttled)
        XCTAssertEqual(VillageLife.animationLOD(distanceMeters: 90, inFrustum: true, rankAmongVisible: 0), .frozen)
        XCTAssertEqual(VillageLife.animationLOD(distanceMeters: 10, inFrustum: false, rankAmongVisible: 0), .frozen)
        XCTAssertEqual(VillageLife.donkeyYawOffset, 0, accuracy: 0.0001)
    }

    func testForesterDoesNotNeedRoadTilesForPlantingTargets() {
        let engine = makeEngine()
        let lodge = placeAndFinish(engine, kind: .forester)
        DesirePaths.ensureStorage(&engine.state)
        var roads = Set<GridPoint>()
        for y in 8..<40 where roads.count < 4 {
            for x in 8..<40 where roads.count < 4 {
                let point = GridPoint(x, y)
                if engine.state.map.terrain(at: point) == .plains
                    && engine.state.building(at: point) == nil
                    && DesirePaths.canHoldPath(on: engine.state.map, at: point) {
                    for _ in 0..<Int(Catalog.pathEstablishedWear) {
                        DesirePaths.recordStep(&engine.state, at: point)
                    }
                    roads.insert(point)
                }
            }
        }
        XCTAssertFalse(roads.isEmpty)
        if let index = engine.state.buildingIndex(id: lodge.id) {
            engine.state.buildings[index].productionProgress = 0.99
        }
        engine.tick(realDelta: 2)
        let plantedOnRoad = engine.state.map.treeEntities.contains { $0.planted && roads.contains($0.tile) }
        XCTAssertFalse(plantedOnRoad)
    }
}
