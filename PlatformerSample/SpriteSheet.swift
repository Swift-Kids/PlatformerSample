//
//  SpriteSheet.swift
//  PlatformerSample
//
//  A "texture map" (also called a sprite sheet) is ONE image that contains
//  many smaller images laid out in a grid. Loading one big texture is faster
//  for the GPU than loading lots of little ones, and it keeps all the frames
//  of an animation together in a single file.
//
//  This helper cuts a sheet into individual SKTextures.
//

import SpriteKit

struct SpriteSheet {
    let texture: SKTexture
    let rows: Int
    let columns: Int

    init(imageNamed name: String, rows: Int, columns: Int) {
        self.texture = SKTexture(imageNamed: name)
        // Pixel art looks blurry with the default (.linear) filtering.
        // .nearest keeps every pixel crisp when the art is scaled up.
        self.texture.filteringMode = .nearest
        self.rows = rows
        self.columns = columns
    }

    /// Returns the frame at the given grid position.
    ///
    /// `row` 0 is the TOP row of the image, just like you see it in an image editor.
    ///
    /// SKTexture(rect:in:) uses *unit* coordinates (0...1) with the origin at
    /// the BOTTOM-left, so we have to flip the row number.
    func texture(row: Int, column: Int) -> SKTexture {
        let cellWidth = 1.0 / CGFloat(columns)
        let cellHeight = 1.0 / CGFloat(rows)
        let rect = CGRect(x: CGFloat(column) * cellWidth,
                          y: CGFloat(rows - 1 - row) * cellHeight,
                          width: cellWidth,
                          height: cellHeight)
        let frame = SKTexture(rect: rect, in: texture)
        frame.filteringMode = .nearest
        return frame
    }

    /// Returns several frames from one row – handy for building animations.
    func textures(row: Int, columns range: Range<Int>) -> [SKTexture] {
        range.map { texture(row: row, column: $0) }
    }
}
