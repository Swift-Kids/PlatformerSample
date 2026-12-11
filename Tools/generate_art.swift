#!/usr/bin/env swift
//
//  generate_art.swift
//
//  Draws the placeholder pixel art used by the sample:
//
//    Art/hero_sheet.png – a texture map (sprite sheet) of 32x32 character frames,
//                         8 columns x 3 rows
//                         row 0: idle (2 frames)
//                         row 1: walk (6 frames)
//                         row 2: jump (frame 0 = going up, frame 1 = falling)
//
//    Assets.xcassets/Tiles.spriteatlas – one 32x32 image per level tile
//                         (grass_left, grass_middle, grass_right, grass_single,
//                          dirt, stone_left, stone_middle, stone_right).
//                         Xcode packs these into a single texture map at build time.
//
//  You never need to run this to build the app (the images are already in the
//  project), but it's here so you can see how the art is laid out, tweak
//  colours, or regenerate it. Replace the images with your own art any time.
//
//  Run from the PlatformerSample folder:
//      swift Tools/generate_art.swift
//

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let cell = 32
let outputDir = "PlatformerSample/Art"

// MARK: - Drawing helpers

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
}

func makeCanvas(columns: Int, rows: Int) -> CGContext {
    let ctx = CGContext(data: nil,
                        width: columns * cell, height: rows * cell,
                        bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setShouldAntialias(false)
    ctx.interpolationQuality = .none
    return ctx
}

func save(_ ctx: CGContext, to path: String) {
    let url = URL(fileURLWithPath: path)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("Wrote \(url.path)")
}

/// CoreGraphics bitmap contexts have their origin at the BOTTOM-left,
/// so "row 0" (the top row you see in an image editor) starts at the highest y.
func cellOrigin(column: Int, row: Int, rows: Int) -> (x: Int, y: Int) {
    (column * cell, (rows - 1 - row) * cell)
}

/// Fill a rectangle of "pixels" inside a cell.
func px(_ ctx: CGContext, _ o: (x: Int, y: Int), _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: CGColor) {
    guard w > 0, h > 0 else { return }
    ctx.setFillColor(c)
    ctx.fill(CGRect(x: o.x + x, y: o.y + y, width: w, height: h))
}

/// Tiny deterministic random generator so the speckles look the same every run.
struct LCG {
    var state: UInt32
    mutating func next(_ upper: Int) -> Int {
        state = state &* 1_664_525 &+ 1_013_904_223
        return Int((state >> 16) % UInt32(upper))
    }
}

// MARK: - Hero

struct Pose {
    var bob = 0                       // whole upper body moves up/down
    var backLegX = 0, backLegLift = 0
    var frontLegX = 0, frontLegLift = 0
    var backArmX = 0, frontArmX = 0
    var armsRaise = 0                 // raise arms (for jumping)
}

let skin = rgb(0xF2C29B), hair = rgb(0x6B3E26), eye = rgb(0x1A1A1A)
let shirt = rgb(0x2F80ED), shirtDark = rgb(0x1F5FB8)
let pants = rgb(0x3B3B58), pantsDark = rgb(0x2A2A40), shoes = rgb(0x222222)

func drawHero(_ ctx: CGContext, at o: (x: Int, y: Int), _ p: Pose) {
    let b = p.bob

    // Back arm (behind the body, darker)
    px(ctx, o, 10 + p.backArmX, 11 + b + p.armsRaise, 3, 7, shirtDark)
    px(ctx, o, 10 + p.backArmX, 9 + b + p.armsRaise, 3, 2, skin)

    // Back leg
    px(ctx, o, 12 + p.backLegX, p.backLegLift, 5, 2, shoes)
    px(ctx, o, 12 + p.backLegX, p.backLegLift + 2, 4, 9 - p.backLegLift, pantsDark)

    // Torso + belt
    px(ctx, o, 10, 10 + b, 12, 9, shirt)
    px(ctx, o, 10, 10 + b, 12, 2, pants)

    // Front leg
    px(ctx, o, 17 + p.frontLegX, p.frontLegLift, 5, 2, shoes)
    px(ctx, o, 17 + p.frontLegX, p.frontLegLift + 2, 4, 9 - p.frontLegLift, pants)

    // Head, hair, eye (facing right)
    px(ctx, o, 11, 19 + b, 11, 9, skin)
    px(ctx, o, 10, 26 + b, 13, 4, hair)
    px(ctx, o, 10, 21 + b, 3, 6, hair)
    px(ctx, o, 18, 22 + b, 2, 3, eye)

    // Front arm
    px(ctx, o, 19 + p.frontArmX, 11 + b + p.armsRaise, 3, 7, shirt)
    px(ctx, o, 19 + p.frontArmX, 9 + b + p.armsRaise, 3, 2, skin)
}

func makeHeroSheet() {
    let rows = 3, columns = 8
    let ctx = makeCanvas(columns: columns, rows: rows)

    // Row 0: idle – a gentle "breathing" bob
    drawHero(ctx, at: cellOrigin(column: 0, row: 0, rows: rows), Pose())
    drawHero(ctx, at: cellOrigin(column: 1, row: 0, rows: rows), Pose(bob: -1))

    // Row 1: walk cycle – legs and arms swing opposite each other
    for i in 0..<6 {
        let phase = Double(i) / 6 * 2 * .pi
        let swing = Int((3 * sin(phase)).rounded())
        var pose = Pose()
        pose.bob = cos(2 * phase) > 0 ? 0 : 1
        pose.frontLegX = swing
        pose.backLegX = -swing
        pose.frontLegLift = sin(phase) < -0.3 ? 2 : 0
        pose.backLegLift = sin(phase) > 0.3 ? 2 : 0
        pose.frontArmX = -swing / 2 - 1
        pose.backArmX = swing / 2
        drawHero(ctx, at: cellOrigin(column: i, row: 1, rows: rows), pose)
    }

    // Row 2: jump (going up) and fall
    drawHero(ctx, at: cellOrigin(column: 0, row: 2, rows: rows),
             Pose(bob: 0, backLegX: -1, backLegLift: 4, frontLegX: 2, frontLegLift: 2, backArmX: -1, frontArmX: 1, armsRaise: 6))
    drawHero(ctx, at: cellOrigin(column: 1, row: 2, rows: rows),
             Pose(bob: 0, backLegX: -3, backLegLift: 1, frontLegX: 3, frontLegLift: 1, backArmX: -2, frontArmX: 2, armsRaise: 3))

    save(ctx, to: "\(outputDir)/hero_sheet.png")
}

// MARK: - Tiles

let dirt = rgb(0x8B5A2B), dirtDark = rgb(0x6E4520), dirtLight = rgb(0xA0703C)
let grass = rgb(0x4CAF50), grassLight = rgb(0x7BD66F), grassDark = rgb(0x2E7D32)
let stone = rgb(0x8E8E9E), stoneLight = rgb(0xB4B4C4), stoneDark = rgb(0x5E5E6E)

func drawDirt(_ ctx: CGContext, _ o: (x: Int, y: Int), seed: UInt32) {
    px(ctx, o, 0, 0, 32, 32, dirt)
    var rng = LCG(state: seed)
    for _ in 0..<14 {
        px(ctx, o, rng.next(30), rng.next(30), 2, 2, rng.next(3) == 0 ? dirtLight : dirtDark)
    }
}

func drawGrass(_ ctx: CGContext, _ o: (x: Int, y: Int), leftEdge: Bool, rightEdge: Bool, seed: UInt32) {
    drawDirt(ctx, o, seed: seed)
    // Grass band across the top with a jagged bottom edge
    px(ctx, o, 0, 24, 32, 8, grass)
    var rng = LCG(state: seed &+ 99)
    for x in stride(from: 0, to: 32, by: 2) { px(ctx, o, x, 22 - rng.next(3), 2, 3, grass) }
    px(ctx, o, 0, 30, 32, 2, grassLight)
    // Rounded-off ends hang down the side of the ledge
    if leftEdge {
        px(ctx, o, 0, 0, 2, 32, dirtDark)
        px(ctx, o, 0, 16, 3, 16, grass)
        px(ctx, o, 0, 30, 2, 2, grassDark)
    }
    if rightEdge {
        px(ctx, o, 30, 0, 2, 32, dirtDark)
        px(ctx, o, 29, 16, 3, 16, grass)
        px(ctx, o, 30, 30, 2, 2, grassDark)
    }
}

func drawStone(_ ctx: CGContext, _ o: (x: Int, y: Int), leftEdge: Bool, rightEdge: Bool) {
    px(ctx, o, 0, 0, 32, 32, stone)
    // Brick mortar lines
    px(ctx, o, 0, 15, 32, 2, stoneDark)
    px(ctx, o, 15, 17, 2, 15, stoneDark)
    px(ctx, o, 7, 0, 2, 15, stoneDark)
    px(ctx, o, 23, 0, 2, 15, stoneDark)
    // Lit top, shaded bottom
    px(ctx, o, 0, 29, 32, 3, stoneLight)
    px(ctx, o, 0, 0, 32, 2, stoneDark)
    if leftEdge { px(ctx, o, 0, 0, 2, 32, stoneDark); px(ctx, o, 2, 2, 2, 27, stoneLight) }
    if rightEdge { px(ctx, o, 30, 0, 2, 32, stoneDark) }
}

/// Each tile is saved as its own image inside Tiles.spriteatlas. When the app
/// is built, Xcode packs every image in a .spriteatlas into ONE texture map
/// automatically – you get the speed of a texture map without having to
/// arrange the grid yourself, and Xcode's tile set editor can use the tiles.
func makeTiles() {
    let atlasDir = "PlatformerSample/Assets.xcassets/Tiles.spriteatlas"
    let tiles: [(name: String, draw: (CGContext, (x: Int, y: Int)) -> Void)] = [
        ("grass_left",   { drawGrass($0, $1, leftEdge: true, rightEdge: false, seed: 1) }),
        ("grass_middle", { drawGrass($0, $1, leftEdge: false, rightEdge: false, seed: 2) }),
        ("grass_right",  { drawGrass($0, $1, leftEdge: false, rightEdge: true, seed: 3) }),
        ("grass_single", { drawGrass($0, $1, leftEdge: true, rightEdge: true, seed: 4) }),
        ("dirt",         { drawDirt($0, $1, seed: 5) }),
        ("stone_left",   { drawStone($0, $1, leftEdge: true, rightEdge: false) }),
        ("stone_middle", { drawStone($0, $1, leftEdge: false, rightEdge: false) }),
        ("stone_right",  { drawStone($0, $1, leftEdge: false, rightEdge: true) }),
    ]

    let fm = FileManager.default
    try? fm.createDirectory(atPath: atlasDir, withIntermediateDirectories: true)
    try? #"{ "info" : { "author" : "xcode", "version" : 1 } }"#
        .write(toFile: "PlatformerSample/Assets.xcassets/Contents.json", atomically: true, encoding: .utf8)
    try? #"{ "info" : { "author" : "xcode", "version" : 1 } }"#
        .write(toFile: "\(atlasDir)/Contents.json", atomically: true, encoding: .utf8)

    for tile in tiles {
        let ctx = makeCanvas(columns: 1, rows: 1)
        tile.draw(ctx, (0, 0))
        let imageSetDir = "\(atlasDir)/\(tile.name).imageset"
        try? fm.createDirectory(atPath: imageSetDir, withIntermediateDirectories: true)
        save(ctx, to: "\(imageSetDir)/\(tile.name).png")
        let contents = """
        {
          "images" : [
            { "filename" : "\(tile.name).png", "idiom" : "universal", "scale" : "1x" },
            { "idiom" : "universal", "scale" : "2x" },
            { "idiom" : "universal", "scale" : "3x" }
          ],
          "info" : { "author" : "xcode", "version" : 1 }
        }
        """
        try? contents.write(toFile: "\(imageSetDir)/Contents.json", atomically: true, encoding: .utf8)
    }
}

try? FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)
makeHeroSheet()
makeTiles()
