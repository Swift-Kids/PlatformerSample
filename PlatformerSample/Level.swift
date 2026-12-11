//
//  Level.swift
//  PlatformerSample
//
//  The level is designed in Xcode, not in code:
//
//    Tiles.sks      – the tile set. Each tile's picture comes from
//                     Assets.xcassets/Tiles.spriteatlas, which Xcode packs
//                     into one texture map when the app is built.
//    GameScene.sks  – the scene. It holds an SKTileMapNode named "Ground"
//                     painted with those tiles, and a node named "Spawn".
//
//  This class finds those nodes and adds the physics the tile map doesn't
//  have on its own.
//

import SpriteKit

final class Level {

    let tileMap: SKTileMapNode
    let spawnPoint: CGPoint

    /// Size of the whole level in points.
    var levelSize: CGSize { tileMap.mapSize }

    init(scene: SKScene) {
        guard let tileMap = scene.childNode(withName: "Ground") as? SKTileMapNode else {
            fatalError("GameScene.sks needs a Tile Map Node named \"Ground\"")
        }
        self.tileMap = tileMap

        if let spawn = scene.childNode(withName: "Spawn") {
            spawnPoint = spawn.position
        } else {
            // No spawn node? Start just above the bottom-left of the map.
            spawnPoint = CGPoint(x: tileMap.tileSize.width * 1.5,
                                 y: tileMap.mapSize.height / 2)
        }

        makeTilesPixelPerfect()
        buildPhysics()
    }

    /// The middle of a tile, in the SCENE's coordinates (the tile map's own
    /// coordinates may differ if the map has been moved).
    func position(ofColumn column: Int, row: Int) -> CGPoint {
        let center = tileMap.centerOfTile(atColumn: column, row: row)
        guard let parent = tileMap.parent else { return center }
        return tileMap.convert(center, to: parent)
    }

    // MARK: - Tiles

    /// Pixel art looks blurry with the default (.linear) filtering.
    /// .nearest keeps every pixel crisp when the art is scaled up.
    private func makeTilesPixelPerfect() {
        for group in tileMap.tileSet.tileGroups {
            for rule in group.rules {
                for definition in rule.tileDefinitions {
                    definition.textures.forEach { $0.filteringMode = .nearest }
                }
            }
        }
    }

    /// Tiles get physics if their tile definition has user data isSolid = YES.
    /// (In Xcode: open Tiles.sks, select a tile, and look at User Data in
    /// the inspector.)
    /// The pathfinder reads this too, so the enemy knows where it can stand.
    func isSolid(column: Int, row: Int) -> Bool {
        guard let definition = tileMap.tileDefinition(atColumn: column, row: row) else { return false }
        return definition.userData?["isSolid"] as? Bool ?? false
    }

    // MARK: - Physics

    private func buildPhysics() {
        let tileSize = tileMap.tileSize

        // Instead of one physics body per tile, join each horizontal run of
        // solid tiles into ONE long rectangle. Lots of tiny boxes side by side
        // leave seams that the player's feet can catch on.
        //
        // Note: tile map rows count from the BOTTOM (row 0 is the lowest row).
        for row in 0..<tileMap.numberOfRows {
            var column = 0
            while column < tileMap.numberOfColumns {
                guard isSolid(column: column, row: row) else { column += 1; continue }

                let start = column
                while column < tileMap.numberOfColumns && isSolid(column: column, row: row) {
                    column += 1
                }
                let length = column - start

                let size = CGSize(width: CGFloat(length) * tileSize.width, height: tileSize.height)
                let first = tileMap.centerOfTile(atColumn: start, row: row)

                // A clear sprite: invisible, but it has a proper `frame`,
                // which PlatformCharacter.isOnGround uses to find the top edge.
                let block = SKSpriteNode(color: .clear, size: size)
                block.position = CGPoint(x: first.x - tileSize.width / 2 + size.width / 2, y: first.y)
                block.physicsBody = Level.staticBody(SKPhysicsBody(rectangleOf: size),
                                                     category: PhysicsCategory.ground)
                // Children of the tile map use the tile map's coordinates,
                // so the blocks line up with the tiles wherever the map is placed.
                tileMap.addChild(block)
            }
        }

        // Invisible walls at the left and right ends of the level.
        let mapSize = tileMap.mapSize
        let bottomLeft = tileMap.centerOfTile(atColumn: 0, row: 0)
        let left = bottomLeft.x - tileSize.width / 2
        let bottom = bottomLeft.y - tileSize.height / 2
        for x in [left, left + mapSize.width] {
            let wall = SKNode()
            wall.physicsBody = Level.staticBody(
                SKPhysicsBody(edgeFrom: CGPoint(x: x, y: bottom - mapSize.height),
                              to: CGPoint(x: x, y: bottom + mapSize.height * 3)),
                // Walls get their own category so touching one doesn't count as "on the ground".
                category: PhysicsCategory.wall)
            tileMap.addChild(wall)
        }
    }

    private static func staticBody(_ body: SKPhysicsBody, category: UInt32) -> SKPhysicsBody {
        body.isDynamic = false
        body.friction = 0
        body.restitution = 0
        body.categoryBitMask = category
        body.collisionBitMask = PhysicsCategory.player
        return body
    }
}
