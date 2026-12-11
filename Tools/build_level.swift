#!/usr/bin/env swift
//
//  build_level.swift
//
//  Creates the two SpriteKit files the game loads:
//
//    PlatformerSample/Tiles.sks      – the TILE SET: every tile you can paint
//                                      with, and its user data (isSolid).
//    PlatformerSample/GameScene.sks  – the SCENE: a tile map node called
//                                      "Ground" painted with those tiles, and an
//                                      empty node called "Spawn" for the start.
//
//  You only need this to start over. Normally you edit the level in Xcode:
//  open GameScene.sks, select the Ground tile map, and paint with the tiles
//  from Tiles.sks (see README.md).
//
//  ⚠️ Running this REPLACES both files and loses any changes made in Xcode.
//
//  It also runs Tools/link_tile_set.py, which makes the scene refer to
//  Tiles.sks by name (the way Xcode saves scenes) instead of embedding a copy.
//
//  Run from the PlatformerSample folder:
//      swift Tools/build_level.swift
//

import SpriteKit

let tileSize = CGSize(width: 32, height: 32)

// The starting layout. G = ground, P = stone platform, S = spawn point.
let map = [
    "............................................................",
    "............................................................",
    "............................................................",
    "..............................................PPP...........",
    "..........................PPPP..............................",
    "..................PPP.......................................",
    ".........PPP..........................PPP...................",
    "...............................GG...........................",
    ".S...........PPP...............GG..............P............",
    "GGGGGGGGGGGG........GGGGGGGGGGGGGGG....GGGGGG.....GGGGGGGGGG",
    "GGGGGGGGGGGG........GGGGGGGGGGGGGGG....GGGGGG.....GGGGGGGGGG",
    "GGGGGGGGGGGG........GGGGGGGGGGGGGGG....GGGGGG.....GGGGGGGGGG",
].map(Array.init)

// MARK: - Tile set

/// (group name shown in Xcode, image name in Tiles.spriteatlas)
let tileKinds: [(group: String, image: String)] = [
    ("Grass Left", "grass_left"),
    ("Grass Middle", "grass_middle"),
    ("Grass Right", "grass_right"),
    ("Grass Single", "grass_single"),
    ("Dirt", "dirt"),
    ("Stone Left", "stone_left"),
    ("Stone Middle", "stone_middle"),
    ("Stone Right", "stone_right"),
]

var groups: [String: SKTileGroup] = [:]
for kind in tileKinds {
    // The texture is stored by NAME, and loaded from the asset catalog when the
    // game runs. (The "Error loading image resource" warnings printed while this
    // script runs are expected – the images only exist inside the app.)
    let texture = SKTexture(imageNamed: kind.image)
    texture.filteringMode = .nearest
    let definition = SKTileDefinition(texture: texture, size: tileSize)
    definition.name = kind.image
    // User data travels with the tile. The game reads "isSolid" to decide
    // which tiles get physics. Add a decorative tile with isSolid = false
    // and the player will walk right through it.
    definition.userData = ["isSolid": true]
    let group = SKTileGroup(tileDefinition: definition)
    group.name = kind.group
    groups[kind.image] = group
}

let tileSet = SKTileSet(tileGroups: tileKinds.map { groups[$0.image]! }, tileSetType: .grid)
tileSet.name = "Tiles"
tileSet.defaultTileSize = tileSize

// MARK: - Choosing tiles from the map ("auto-tiling")

func tile(_ column: Int, _ row: Int) -> Character {
    guard row >= 0, row < map.count, column >= 0, column < map[row].count else { return "." }
    return map[row][column]
}

func imageName(column: Int, row: Int) -> String? {
    let c = tile(column, row)
    let left = tile(column - 1, row) == c
    let right = tile(column + 1, row) == c
    switch c {
    case "G":
        if tile(column, row - 1) == "G" { return "dirt" }
        switch (left, right) {
        case (false, false): return "grass_single"
        case (false, true):  return "grass_left"
        case (true, false):  return "grass_right"
        case (true, true):   return "grass_middle"
        }
    case "P":
        switch (left, right) {
        case (false, true): return "stone_left"
        case (true, false): return "stone_right"
        default:            return "stone_middle"
        }
    default:
        return nil
    }
}

// MARK: - Scene

let rows = map.count
let columns = map[0].count

let tileMap = SKTileMapNode(tileSet: tileSet, columns: columns, rows: rows, tileSize: tileSize)
tileMap.name = "Ground"
tileMap.anchorPoint = .zero      // bottom-left corner of the map at (0, 0)
tileMap.position = .zero
tileMap.enableAutomapping = false

let spawn = SKNode()
spawn.name = "Spawn"

for row in 0..<rows {
    for column in 0..<columns {
        // Text rows count down from the top; tile map rows count up from the bottom.
        let mapRow = rows - 1 - row
        if tile(column, row) == "S" {
            spawn.position = tileMap.centerOfTile(atColumn: column, row: mapRow)
        }
        if let name = imageName(column: column, row: row) {
            tileMap.setTileGroup(groups[name], forColumn: column, row: mapRow)
        }
    }
}

let scene = SKScene(size: tileMap.mapSize)
scene.anchorPoint = .zero
scene.addChild(tileMap)
scene.addChild(spawn)

// MARK: - Save

/// .sks files are keyed archives. SpriteKit only needs the "root" object,
/// but Xcode's editors also expect "document.type" and an "_info" dictionary
/// (Xcode crashes opening a tile set without them), so we write those too –
/// matching what Xcode's own file templates contain.
func save(_ object: Any, documentType: String, info: [String: Any], to path: String) throws {
    let archiver = NSKeyedArchiver(requiringSecureCoding: false)
    archiver.encode(object, forKey: "root")
    archiver.encode(documentType, forKey: "document.type")
    archiver.encode(info as NSDictionary, forKey: "_info")
    archiver.finishEncoding()
    try archiver.encodedData.write(to: URL(fileURLWithPath: path))
    print("Wrote \(path)")
}

// A tile set file can hold several tile sets, so its root is an ARRAY of them.
// (SpriteKit looks through that array when a scene asks for "Tiles" by name.)
try save(NSMutableArray(object: tileSet),
         documentType: "com.apple.spritekit.tileset",
         info: ["_spriteKitVersion": "18098000",
                "_tileSetEditorVersion": 1001000,
                "_fileContents": [tileSet.name!]],   // names of the tile sets in this file
         to: "PlatformerSample/Tiles.sks")
try save(scene,
         documentType: "com.apple.spritekit.scene",
         info: ["_spriteKitVersion": "18098000",
                "_sceneEditorVersion": 2003000],
         to: "PlatformerSample/GameScene.sks")

// SpriteKit just embedded a private copy of the tile set inside the scene.
// Xcode doesn't do that: it saves only the tile set's NAME, and the game loads
// Tiles.sks by that name. Rewrite the scene that way, so edits made to
// Tiles.sks in Xcode always reach the level.
let link = Process()
link.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
link.arguments = ["Tools/link_tile_set.py", "PlatformerSample/GameScene.sks"]
try link.run()
link.waitUntilExit()
guard link.terminationStatus == 0 else { fatalError("link_tile_set.py failed") }
