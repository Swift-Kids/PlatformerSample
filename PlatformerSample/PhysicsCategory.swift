//
//  PhysicsCategory.swift
//  PlatformerSample
//
//  SpriteKit physics uses bit masks to decide which bodies collide.
//  Each kind of thing in the game gets its own bit.
//

import Foundation

enum PhysicsCategory {
    static let none:   UInt32 = 0
    static let player: UInt32 = 1 << 0
    static let ground: UInt32 = 1 << 1   // floors and platforms you can stand on
    static let wall:   UInt32 = 1 << 2   // invisible walls at the level edges
}
