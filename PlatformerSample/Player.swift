//
//  Player.swift
//  PlatformerSample
//
//  The character you control.
//
//  All the running, jumping and animation is inherited from
//  PlatformCharacter. The only thing the player adds is WHERE ITS INPUT
//  COMES FROM: the game controller.
//

import SpriteKit

final class Player: PlatformCharacter {

    init() {
        super.init(tint: nil)   // nil = the art's normal colours
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Call once per frame: read the controller and move.
    func update(controller: ControllerInput, deltaTime: TimeInterval) {
        move(with: controller.read(), deltaTime: deltaTime)
    }
}
