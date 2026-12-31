import SwiftUI
import SiegeWarsCore
import UIKit

enum MinimapMode {
    case village
    case scout
    case battle
}

struct MinimapView: View {
    @EnvironmentObject var session: GameSession
    var mode: MinimapMode
    var side: CGFloat = 118

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.45)) { _ in
            minimapBody
        }
    }

    @ViewBuilder
    private var minimapBody: some View {
        let snapshot = MinimapSnapshot.make(session: session, mode: mode)
        let terrainImage = MinimapTerrainCache.image(for: snapshot)
        Canvas { context, size in
            draw(snapshot: snapshot, terrainImage: terrainImage, context: &context, size: size)
        }
        .frame(width: side, height: side)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(MedievalTheme.gold.opacity(0.9), lineWidth: 1.6)
        )
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    jump(to: value.location, snapshot: snapshot)
                }
        )
        .accessibilityLabel("Minimapa")
        .accessibilityHint("Dotknij albo przeciągnij, aby przesunąć kamerę.")
    }

    private func jump(to location: CGPoint, snapshot: MinimapSnapshot) {
        let x = Int((location.x / max(side, 1)) * CGFloat(snapshot.mapSize))
        let y = Int((location.y / max(side, 1)) * CGFloat(snapshot.mapSize))
        let tile = GridPoint(
            min(max(x, 0), snapshot.mapSize - 1),
            min(max(y, 0), snapshot.mapSize - 1)
        )
        session.jumpCamera(to: tile)
    }

    private func draw(snapshot: MinimapSnapshot, terrainImage: UIImage, context: inout GraphicsContext, size: CGSize) {
        context.draw(Image(uiImage: terrainImage), in: CGRect(origin: .zero, size: size))
        let cell = size.width / CGFloat(max(snapshot.mapSize, 1))
        for building in snapshot.buildings {
            let rect = CGRect(
                x: CGFloat(building.origin.x) * cell,
                y: CGFloat(building.origin.y) * cell,
                width: max(cell * CGFloat(building.width), 1.6),
                height: max(cell * CGFloat(building.height), 1.6)
            )
            context.fill(Path(rect), with: .color(building.color))
        }
        for unit in snapshot.units {
            let point = CGPoint(x: CGFloat(unit.x) * cell, y: CGFloat(unit.y) * cell)
            let radius: CGFloat = unit.friendly ? 2.1 : 1.8
            let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect), with: .color(unit.friendly ? Color.cyan : Color.red))
        }
        if snapshot.viewport.count >= 3 {
            var path = Path()
            let points = snapshot.viewport.map { CGPoint(x: CGFloat($0.x) * cell, y: CGFloat($0.y) * cell) }
            path.move(to: points[0])
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
            path.closeSubpath()
            context.stroke(path, with: .color(Color.white.opacity(0.92)), lineWidth: 1.2)
        }
    }
}

private enum MinimapTerrainCache {
    private static var key = ""
    private static var image: UIImage?

    static func image(for snapshot: MinimapSnapshot) -> UIImage {
        let nextKey = snapshot.terrainCacheKey
        if key == nextKey, let image {
            return image
        }
        let rendered = render(snapshot)
        key = nextKey
        image = rendered
        return rendered
    }

    private static func render(_ snapshot: MinimapSnapshot) -> UIImage {
        let side = max(snapshot.mapSize, 1)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { ctx in
            for y in 0..<snapshot.mapSize {
                for x in 0..<snapshot.mapSize {
                    snapshot.uiTerrainColor(x: x, y: y).setFill()
                    ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }
}

private struct MinimapSnapshot {
    var mapSize: Int
    var mapSeed: UInt64
    var terrain: [Terrain]
    var fog: FogOfWar?
    var buildings: [MinimapBuilding]
    var units: [MinimapUnit]
    var viewport: [(x: Double, y: Double)]

    var terrainCacheKey: String {
        var hasher = Hasher()
        hasher.combine(mapSeed)
        hasher.combine(mapSize)
        hasher.combine(terrain.count)
        for tile in terrain {
            hasher.combine(tile)
        }
        if let fog {
            hasher.combine(fog.visibleCount)
            hasher.combine(fog.exploredCount)
            hasher.combine(fog.cells.count)
            for cell in fog.cells {
                hasher.combine(cell)
            }
        }
        return "\(mapSeed):\(mapSize):\(hasher.finalize())"
    }

    func uiTerrainColor(x: Int, y: Int) -> UIColor {
        if let fog {
            switch fog.visibility(x: x, y: y) {
            case .unexplored:
                return UIColor(white: 0, alpha: 0.92)
            case .explored:
                return baseTerrain(x: x, y: y).withAlphaComponent(0.45)
            case .visible:
                return baseTerrain(x: x, y: y)
            }
        }
        return baseTerrain(x: x, y: y)
    }

    private func baseTerrain(x: Int, y: Int) -> UIColor {
        let index = y * mapSize + x
        guard terrain.indices.contains(index) else { return .gray }
        switch terrain[index] {
        case .water: return UIColor(red: 0.18, green: 0.42, blue: 0.72, alpha: 1)
        case .forest: return UIColor(red: 0.16, green: 0.42, blue: 0.20, alpha: 1)
        case .mountains: return UIColor(red: 0.42, green: 0.40, blue: 0.38, alpha: 1)
        case .mountainTrail: return UIColor(red: 0.55, green: 0.48, blue: 0.32, alpha: 1)
        case .stone, .coal, .iron, .gold: return UIColor(red: 0.50, green: 0.46, blue: 0.34, alpha: 1)
        case .plains: return UIColor(red: 0.46, green: 0.68, blue: 0.32, alpha: 1)
        }
    }

    @MainActor
    static func make(session: GameSession, mode: MinimapMode) -> MinimapSnapshot {
        switch mode {
        case .village:
            return village(session)
        case .scout:
            return scout(session)
        case .battle:
            return battle(session)
        }
    }

    @MainActor
    private static func village(_ session: GameSession) -> MinimapSnapshot {
        let state = session.state
        let buildings = state.buildings.map { building in
            MinimapBuilding(
                origin: building.origin,
                width: building.footprint.width,
                height: building.footprint.height,
                color: building.kind == .castle ? Color.yellow : Color(red: 0.72, green: 0.52, blue: 0.28)
            )
        }
        var units: [MinimapUnit] = state.people.map { MinimapUnit(x: $0.x, y: $0.y, friendly: true) }
        units.append(contentsOf: state.fieldUnits.map { MinimapUnit(x: $0.x, y: $0.y, friendly: true) })
        units.append(contentsOf: state.wildlife.map { MinimapUnit(x: $0.x, y: $0.y, friendly: true) })
        return MinimapSnapshot(
            mapSize: state.map.size,
            mapSeed: state.map.seed,
            terrain: state.map.terrain,
            fog: nil,
            buildings: buildings,
            units: units,
            viewport: viewportTiles(session: session, mapSize: state.map.size)
        )
    }

    @MainActor
    private static func scout(_ session: GameSession) -> MinimapSnapshot {
        guard let scout = session.engine.scout else {
            return village(session)
        }
        let buildings = scout.opponent.buildings.compactMap { building -> MinimapBuilding? in
            guard scout.fog.isExplored(x: Double(building.center.x) + 0.5, y: Double(building.center.y) + 0.5) else { return nil }
            return MinimapBuilding(
                origin: building.origin,
                width: building.footprint.width,
                height: building.footprint.height,
                color: Color(red: 0.78, green: 0.58, blue: 0.30)
            )
        }
        var units = [MinimapUnit(x: scout.x, y: scout.y, friendly: true)]
        for patrol in ScoutEngine.patrols(state: scout) where scout.fog.isVisible(x: patrol.x, y: patrol.y) {
            units.append(MinimapUnit(x: patrol.x, y: patrol.y, friendly: false))
        }
        return MinimapSnapshot(
            mapSize: scout.opponent.map.size,
            mapSeed: scout.opponent.map.seed,
            terrain: scout.opponent.map.terrain,
            fog: scout.fog,
            buildings: buildings,
            units: units,
            viewport: viewportTiles(session: session, mapSize: scout.opponent.map.size)
        )
    }

    @MainActor
    private static func battle(_ session: GameSession) -> MinimapSnapshot {
        guard let battle = session.engine.battle else {
            return village(session)
        }
        let buildings = battle.buildings.compactMap { building -> MinimapBuilding? in
            guard building.hp > 0 else { return nil }
            let cx = Double(building.origin.x) + 0.5
            let cy = Double(building.origin.y) + 0.5
            guard battle.fog.isExplored(x: cx, y: cy) || battle.scoutReveal.contains(building.id) else { return nil }
            return MinimapBuilding(
                origin: building.origin,
                width: max(1, (building.tiles.map(\.x).max() ?? building.origin.x) - building.origin.x + 1),
                height: max(1, (building.tiles.map(\.y).max() ?? building.origin.y) - building.origin.y + 1),
                color: Color(red: 0.78, green: 0.42, blue: 0.28)
            )
        }
        let units = battle.units.compactMap { unit -> MinimapUnit? in
            guard unit.hp > 0 else { return nil }
            if unit.isAttacker {
                return MinimapUnit(x: unit.x, y: unit.y, friendly: true)
            }
            guard battle.fog.isVisible(x: unit.x, y: unit.y) else { return nil }
            return MinimapUnit(x: unit.x, y: unit.y, friendly: false)
        }
        return MinimapSnapshot(
            mapSize: battle.map.size,
            mapSeed: battle.map.seed,
            terrain: battle.map.terrain,
            fog: battle.fog,
            buildings: buildings,
            units: units,
            viewport: viewportTiles(session: session, mapSize: battle.map.size)
        )
    }

    @MainActor
    private static func viewportTiles(session: GameSession, mapSize: Int) -> [(x: Double, y: Double)] {
        let corners = Camera3DMath.viewportGroundCorners(
            pose: session.cameraPose,
            viewWidth: Double(max(session.cameraViewSize.width, 1)),
            viewHeight: Double(max(session.cameraViewSize.height, 1)),
            groundY: 1.2
        )
        return corners.map { corner in
            (
                x: Heightfield3D.gridX(worldX: corner.x),
                y: Heightfield3D.gridY(worldZ: corner.z)
            )
        }
    }
}

private struct MinimapBuilding {
    var origin: GridPoint
    var width: Int
    var height: Int
    var color: Color
}

private struct MinimapUnit {
    var x: Double
    var y: Double
    var friendly: Bool
}
