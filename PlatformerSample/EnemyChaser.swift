//
//  EnemyChaser.swift
//  PlatformerSample
//
//  An enemy that hunts the player across the level.
//
//  Like Player, it's a PlatformCharacter, so it runs and jumps with exactly
//  the same physics as you. The difference is where its input comes from:
//
//      Player       – ControllerInput reads the game controller
//      EnemyChaser  – ChaserAI plans a route with A* and decides which
//                     "buttons" to press to follow it
//

import SpriteKit

final class EnemyChaser: PlatformCharacter {

    /// The A* graph of the level, worked out for how far THIS character can
    /// run and jump.
    ///
    /// `lazy` means it's built the first time it's used. It has to be lazy
    /// because it reads runSpeed and jumpSpeed, which belong to the
    /// character, and a property can't use the character's other properties
    /// until init has finished.
    private(set) lazy var pathfinder = Pathfinder(
        level: level,
        physics: JumpPhysics(runSpeed: runSpeed, jumpSpeed: jumpSpeed, gravity: gravity))

    /// The enemy's brain: turns the route into button presses.
    private lazy var brain = ChaserAI(pathfinder: pathfinder)

    private let level: Level
    private let gravity: CGFloat

    /// Called whenever the planned route changes, so the scene can draw it.
    var onPathChanged: (([GridPoint]) -> Void)? {
        get { brain.onPathChanged }
        set { brain.onPathChanged = newValue }
    }

    /// - Parameters:
    ///   - level: the level to find its way around.
    ///   - gravity: the scene's gravity in points per second², so it knows
    ///     how its jumps will fly.
    init(level: Level, gravity: CGFloat) {
        self.level = level
        self.gravity = gravity
        super.init(tint: .red)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Call once per frame: think, then move.
    func update(chasing target: PlatformCharacter, deltaTime: TimeInterval) {
        let input = brain.think(chaser: self, target: target, deltaTime: deltaTime)
        move(with: input, deltaTime: deltaTime)
    }

    /// Respawning also throws away the old plan.
    override func respawn(at point: CGPoint) {
        super.respawn(at: point)
        brain.reset()
    }
}
