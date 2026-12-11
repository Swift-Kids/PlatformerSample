//
//  PlatformCharacter.swift
//  PlatformerSample
//
//  Everything a character needs to run and jump around the level: physics
//  body, movement, jumping and animation.
//
//  Two classes are built on it (they are SUBCLASSES of it):
//
//      Player       – gets its input from a game controller
//      EnemyChaser  – gets its input from an AI (ChaserAI.swift)
//
//  Because they share this code, the enemy runs and jumps with exactly the
//  same physics as you. The only difference is who is "pressing the buttons".
//

import SpriteKit

/// What a character is being asked to do this frame: the "buttons" being
/// pressed. A controller fills this in for the player; ChaserAI fills it in
/// for the enemy.
struct CharacterInput {
    /// -1 = full left, 0 = stand still, +1 = full right.
    /// A thumbstick gives values in between, so a light push walks slower.
    var direction: CGFloat = 0
    /// true only on the ONE frame the jump button goes down
    var jumpPressed = false
    /// true for as long as the jump button is held
    var jumpHeld = false
}

/// Not `final`, because other classes are built on it.
class PlatformCharacter: SKNode {

    // MARK: Tuning – try changing these numbers!

    /// Horizontal speed in points per second.
    let runSpeed: CGFloat = 200
    /// Upward speed applied the moment you jump.
    let jumpSpeed: CGFloat = 640
    /// If jump is released early, upward speed is cut to this – gives "short hops".
    let jumpCutSpeed: CGFloat = 220
    /// You can still jump this long after walking off a ledge ("coyote time").
    let coyoteTime: TimeInterval = 0.1

    // MARK: Animation states

    enum State {
        case idle, walk, jump, fall
    }

    private(set) var state: State = .idle

    /// The visible picture. It's a CHILD of the character node so we can flip it
    /// left/right (xScale = -1) without flipping the physics body as well.
    private let sprite: SKSpriteNode
    private let animations: [State: SKAction]
    private var coyoteTimer: TimeInterval = 0

    /// - Parameter tint: colours the sprite, so another character made from
    ///   the same art (like the chaser) looks different. nil = normal colours.
    init(tint: SKColor? = nil) {
        // Cut the hero texture map into frames.
        // hero_sheet.png is 8 columns x 3 rows of 32x32 frames.
        let sheet = SpriteSheet(imageNamed: "hero_sheet", rows: 3, columns: 8)
        let idleFrames = sheet.textures(row: 0, columns: 0..<2)
        let walkFrames = sheet.textures(row: 1, columns: 0..<6)
        let jumpFrame  = sheet.texture(row: 2, column: 0)
        let fallFrame  = sheet.texture(row: 2, column: 1)

        animations = [
            .idle: .repeatForever(.animate(with: idleFrames, timePerFrame: 0.5)),
            .walk: .repeatForever(.animate(with: walkFrames, timePerFrame: 0.08)),
            .jump: .setTexture(jumpFrame),
            .fall: .setTexture(fallFrame),
        ]

        sprite = SKSpriteNode(texture: idleFrames[0])
        super.init()
        addChild(sprite)

        if let tint {
            sprite.color = tint
            sprite.colorBlendFactor = 0.6   // 0 = original art, 1 = solid colour
        }

        // The physics body is a bit narrower than the 32x32 frame so the
        // character doesn't snag on edges. Its bottom lines up with the feet.
        let body = SKPhysicsBody(rectangleOf: CGSize(width: 14, height: 28),
                                 center: CGPoint(x: 0, y: -2))
        body.allowsRotation = false      // don't tip over!
        body.friction = 0                // we control horizontal speed ourselves
        body.restitution = 0             // no bouncing
        body.linearDamping = 0
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = PhysicsCategory.player
        body.collisionBitMask = PhysicsCategory.ground | PhysicsCategory.wall
        body.contactTestBitMask = PhysicsCategory.ground
        physicsBody = body

        sprite.run(animations[.idle]!, withKey: "anim")
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Per-frame update

    /// Moves the character according to this frame's input. The subclasses
    /// call this once per frame, each with input from its own source.
    func move(with input: CharacterInput, deltaTime: TimeInterval) {
        guard let body = physicsBody else { return }
        let onGround = isOnGround

        // 1. Walk: set the horizontal velocity directly for snappy controls.
        body.velocity.dx = input.direction * runSpeed

        // Face the way we're moving.
        if input.direction != 0 {
            sprite.xScale = input.direction < 0 ? -1 : 1
        }

        // 2. Jump.
        if onGround {
            coyoteTimer = coyoteTime
        } else {
            coyoteTimer -= deltaTime
        }

        if input.jumpPressed && coyoteTimer > 0 {
            body.velocity.dy = jumpSpeed
            coyoteTimer = 0
        }

        // Variable jump height: let go early and you don't go as high.
        if !input.jumpHeld && body.velocity.dy > jumpCutSpeed {
            body.velocity.dy = jumpCutSpeed
        }

        // 3. Pick the animation that matches what we're doing.
        let newState: State
        if !onGround {
            newState = body.velocity.dy > 0 ? .jump : .fall
        } else {
            newState = input.direction != 0 ? .walk : .idle
        }
        play(newState)
    }

    func respawn(at point: CGPoint) {
        position = point
        physicsBody?.velocity = .zero
    }

    // MARK: Helpers

    /// We're on the ground if we're touching a ground body whose TOP is at
    /// (or just below) our feet, and we aren't moving upward.
    /// Checking the top edge means touching a wall doesn't count as ground.
    var isOnGround: Bool {
        guard let body = physicsBody, body.velocity.dy <= 10, let parent else { return false }
        let feetY = position.y - 16
        return body.allContactedBodies().contains { other in
            guard other.categoryBitMask & PhysicsCategory.ground != 0,
                  let node = other.node, let nodeParent = node.parent else { return false }
            // The ground blocks live inside the tile map, so convert their
            // top edge into the same coordinates as our feet.
            let top = nodeParent.convert(CGPoint(x: node.position.x, y: node.frame.maxY), to: parent)
            return top.y <= feetY + 4
        }
    }

    /// Switch animation only when the state actually changes, otherwise
    /// we'd restart the animation from frame 0 every single frame.
    private func play(_ newState: State) {
        guard newState != state else { return }
        state = newState
        if let action = animations[newState] {
            sprite.run(action, withKey: "anim")
        }
    }
}
