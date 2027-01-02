import XCTest
@testable import SiegeWarsCore

final class ProductionStatisticsTests: XCTestCase {
    func testStaffedWoodcutterProducesLogsAndPausedOrUnfinishedBuildingsAreExcluded() {
        var state = villageState()
        let woodcutterID = addWorkplace(&state, kind: .woodcutter, origin: GridPoint(20, 20), workers: 1)
        let pausedID = addWorkplace(&state, kind: .woodcutter, origin: GridPoint(24, 20), workers: 1, paused: true)
        _ = addWorkplace(&state, kind: .woodcutter, origin: GridPoint(28, 20), workers: 1, phase: .constructing)

        let report = ProductionStatistics.report(for: state)
        let logs = row(.logs, in: report)
        XCTAssertGreaterThan(logs.productionPerHour, 0)
        XCTAssertEqual(logs.consumptionPerHour, 0, accuracy: 0.001)
        XCTAssertEqual(report.workforce.activeWorkplaces, 1)
        XCTAssertEqual(report.workforce.pausedWorkplaces, 1)

        state.buildings[index(of: pausedID, in: state)].isPaused = false
        let resumed = ProductionStatistics.report(for: state)
        XCTAssertGreaterThan(row(.logs, in: resumed).productionPerHour, logs.productionPerHour)
        XCTAssertEqual(resumed.workforce.activeWorkplaces, 2)
        XCTAssertEqual(resumed.workforce.pausedWorkplaces, 0)

        state.buildings[index(of: woodcutterID, in: state)].isPaused = true
        state.buildings[index(of: pausedID, in: state)].isPaused = true
        XCTAssertEqual(row(.logs, in: ProductionStatistics.report(for: state)).productionPerHour, 0, accuracy: 0.001)
    }

    func testSawmillConsumesLogsAndProducesPlanksFromSelectedRecipe() {
        var state = villageState()
        _ = addWorkplace(&state, kind: .sawmill, origin: GridPoint(22, 22), workers: 2)
        let report = ProductionStatistics.report(for: state)
        let logs = row(.logs, in: report)
        let planks = row(.planks, in: report)
        XCTAssertGreaterThan(logs.consumptionPerHour, 0)
        XCTAssertEqual(planks.productionPerHour, logs.consumptionPerHour * 2, accuracy: 0.05)
        XCTAssertEqual(planks.netPerHour, planks.productionPerHour, accuracy: 0.05)
        XCTAssertLessThan(logs.netPerHour, 0)
    }

    func testWeaponsmithRecipeSwitchChangesOutputsAndInputs() {
        var state = villageState()
        let smithID = addWorkplace(&state, kind: .weaponsmith, origin: GridPoint(30, 30), workers: 2)
        let swords = ProductionStatistics.report(for: state)
        XCTAssertGreaterThan(row(.sword, in: swords).productionPerHour, 0)
        XCTAssertEqual(row(.spear, in: swords).productionPerHour, 0, accuracy: 0.001)
        XCTAssertGreaterThan(row(.iron, in: swords).consumptionPerHour, 0)
        XCTAssertEqual(row(.planks, in: swords).consumptionPerHour, 0, accuracy: 0.001)

        state.buildings[index(of: smithID, in: state)].recipeIndex = 1
        state.selectedRecipe[smithID] = 1
        let spears = ProductionStatistics.report(for: state)
        XCTAssertEqual(row(.sword, in: spears).productionPerHour, 0, accuracy: 0.001)
        XCTAssertGreaterThan(row(.spear, in: spears).productionPerHour, 0)
        XCTAssertGreaterThan(row(.planks, in: spears).consumptionPerHour, 0)
        XCTAssertGreaterThan(row(.iron, in: spears).consumptionPerHour, 0)
    }

    func testUpgradeBonusScalesProductionRate() {
        var levelOne = villageState()
        _ = addWorkplace(&levelOne, kind: .quarry, origin: GridPoint(18, 18), workers: 1, level: 1)
        var levelTwo = villageState()
        _ = addWorkplace(&levelTwo, kind: .quarry, origin: GridPoint(18, 18), workers: 1, level: 2)

        let first = row(.stone, in: ProductionStatistics.report(for: levelOne)).productionPerHour
        let upgraded = row(.stone, in: ProductionStatistics.report(for: levelTwo)).productionPerHour
        XCTAssertGreaterThan(first, 0)
        XCTAssertEqual(upgraded / first, Catalog.productionMultiplier(level: 2), accuracy: 0.001)
    }

    func testFoodConsumptionAndWorkforceSummaryUseVillagePopulation() throws {
        var state = villageState()
        state.castleStorage.add(.bread, 40)
        let report = ProductionStatistics.report(for: state)
        let mealsPerHour = Double(state.people.count + state.soldiers.count) * (3600 / Catalog.foodIntervalSeconds)
        XCTAssertEqual(row(.bread, in: report).consumptionPerHour, mealsPerHour, accuracy: 0.001)
        XCTAssertEqual(row(.bread, in: report).netPerHour, -mealsPerHour, accuracy: 0.001)
        XCTAssertEqual(report.workforce.population, state.people.count)
        XCTAssertEqual(report.workforce.assignedWorkers, state.assignedWorkerCount)
        XCTAssertEqual(report.workforce.freeCarriers, state.freeCarrierCount)
        XCTAssertEqual(report.unitLabel, "/ godz.")
        XCTAssertEqual(ProductionStatistics.formatSignedRate(18), "+18")
        XCTAssertEqual(ProductionStatistics.formatSignedRate(-2.4), "-2.4")
        XCTAssertEqual(ProductionStatistics.formatRate(0), "0")

        let menus = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/UI/Menus.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(menus.contains("CastleStockTab"))
        XCTAssertTrue(menus.contains("castleTabStrip"))
        XCTAssertTrue(menus.contains("Wolni tragarze"))
        let stock = try String(
            contentsOf: repoRoot().appendingPathComponent("Packages/SiegeWarsCore/Sources/SiegeWarsCore/CastleStock.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(stock.contains("return \"Statystyki\""))
        let hud = try String(
            contentsOf: repoRoot().appendingPathComponent("SiegeWarsOnline/UI/RootView.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(hud.contains("session.openCastlePanel(statistics: true)"))
        XCTAssertTrue(hud.contains("Statystyki produkcji i zużycia"))
    }

    private func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func villageState() -> GameState {
        let engine = GameEngine(state: .newGame(seed: 42))
        XCTAssertNil(engine.placeCastle(at: GridPoint(47, 47)))
        return engine.state
    }

    @discardableResult
    private func addWorkplace(
        _ state: inout GameState,
        kind: BuildingKind,
        origin: GridPoint,
        workers: Int,
        level: Int = 1,
        paused: Bool = false,
        phase: BuildingPhase = .active
    ) -> Int {
        let id = state.allocateBuildingID()
        var building = Building(
            id: id,
            kind: kind,
            origin: origin,
            rotation: 0,
            level: level,
            phase: phase,
            progress: phase == .active ? 1 : 0.2,
            neededPlanks: 0,
            neededStone: 0,
            buildOrder: id,
            isPaused: paused
        )
        let profession = Catalog.definition(for: kind).profession
        for _ in 0..<workers {
            let personID = state.allocatePersonID()
            var person = Person(id: personID, x: Double(origin.x), y: Double(origin.y))
            person.profession = profession
            person.buildingID = id
            state.people.append(person)
            building.workerIDs.append(personID)
        }
        state.buildings.append(building)
        return id
    }

    private func row(_ good: Good, in report: ProductionStatistics.Report) -> ProductionStatistics.ResourceRow {
        report.rows.first { $0.good == good }!
    }

    private func index(of id: Int, in state: GameState) -> Int {
        state.buildings.firstIndex { $0.id == id }!
    }
}
