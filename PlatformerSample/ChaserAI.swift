//
//  ChaserAI.swift
//  PlatformerSample
//
//  The brain of EnemyChaser.
//
//  The chaser doesn't get any special movement code: every frame this class
//  decides which "buttons" to press and hands back a CharacterInput, exactly
//  like ControllerInput does for the player. So the chaser obeys the same
//  physics, speed and jump height as you do.
//
//  Each frame it:
//    1. works out which cell the player is in (or will land in),
//    2. asks the Pathfinder for a route there (not every frame: see below),
//    3. looks at the next step of the route and presses buttons to make it.
//

import SpriteKit

final class ChaserAI {

    private let pathfinder: Pathfinder

    /// The current route. path[0] is the cell the chaser is leaving, and
    /// path[1] is the cell it's heading for. Empty when there's no route.
    private(set) var path: [GridPoint] = []

    /// Called whenever the route changes, so the scene can draw it.
    var onPathChanged: (([GridPoint]) -> Void)?

    /// The cell we're trying to reach.
    private var goal: GridPoint?
    /// Counts down to the next re-plan.
    private var replanTimer: TimeInterval = 0
    /// How long we've spent on the current step, to notice being stuck.
    private var stepTimer: TimeInterval = 0
    /// Whether we've already pressed jump for the current step.
    private var hasJumped = false

    /// Planning is cheap, but not free. A few times a second is plenty.
    private let replanInterval: TimeInterval = 0.5
    /// A step taking longer than this means something went wrong.
    private let stuckTime: TimeInterval = 3

    init(pathfinder: Pathfinder) {
        self.pathfinder = pathfinder
    }

    func reset() {
        setPath([])
        goal = nil
        hasJumped = false
    }

    // MARK: Thinking

    func think(chaser: PlatformCharacter, target: PlatformCharacter,
               deltaTime: TimeInterval) -> CharacterInput {
        replanTimer -= deltaTime
        stepTimer += deltaTime

        // Both characters' feet are 16 points below their middle.
        let chaserFeet = CGPoint(x: chaser.position.x, y: chaser.position.y - 16)
        let targetFeet = CGPoint(x: target.position.x, y: target.position.y - 16)

        // Where are we? Only worth asking on the ground: in mid-air we're
        // between cells, part-way through a move.
        let onGround = chaser.isOnGround
        let here = onGround ? pathfinder.standingCell(atFeet: chaserFeet) : nil

        // 1. Where's the player? If they're jumping, aim for where they'll
        // land. If they're over a pit, keep the old goal.
        var goalChanged = false
        if let landing = pathfinder.landingCell(belowFeet: targetFeet), landing != goal {
            goal = landing
            goalChanged = true
        }

        // 2. Reached the next cell of the route? Move on to the step after.
        if let here, path.count >= 2, here == path[1] {
            path.removeFirst()
            setPath(path)
            hasJumped = false
            stepTimer = 0
        }

        // 3. Plan a new route when we're standing somewhere and
        //    - the player has moved to a different cell, or
        //    - it's been a while (the old route may be out of date), or
        //    - we've ended up somewhere the route doesn't expect (a missed
        //      jump, or knocked off course), or
        //    - we seem to be stuck.
        if let here, let goal {
            let offRoute = path.first != here
            if goalChanged || replanTimer <= 0 || offRoute || stepTimer > stuckTime {
                setPath(pathfinder.findPath(from: here, to: goal))
                replanTimer = replanInterval
                stepTimer = 0
                hasJumped = false
            }
        }

        // 4. Already in the player's cell? Then forget the route and close in
        //    on the player themselves.
        if let here, here == goal {
            var input = CharacterInput()
            input.direction = Pathfinder.stickDirection(from: chaser.position.x, to: target.position.x)
            return input
        }

        // 5. Press buttons to make the next step of the route happen.
        guard path.count >= 2 else { return CharacterInput() }   // no way there
        return steer(chaser: chaser, onGround: onGround,
                     from: path[0], to: path[1], isLastStep: path.count == 2)
    }

    // MARK: Steering

    private func steer(chaser: PlatformCharacter, onGround: Bool,
                       from: GridPoint, to: GridPoint, isLastStep: Bool) -> CharacterInput {
        var input = CharacterInput()
        let x = chaser.position.x
        let targetX = pathfinder.position(of: to).x

        switch pathfinder.move(from: from, to: to) ?? .walk {

        case .walk, .fall:
            // Head for the next cell. Run flat out while walking through
            // cells on the way; slow down to stop on the last one, and while
            // falling so we don't drift past the cell we're dropping into.
            if isLastStep || !onGround {
                input.direction = Pathfinder.stickDirection(from: x, to: targetX)
            } else {
                input.direction = targetX < x ? -1 : 1
            }

        case .jump:
            if !hasJumped {
                // Line up in the middle of our cell first. Pathfinder's dry
                // run of the jump took off from there.
                let takeOffX = pathfinder.position(of: from).x
                if abs(takeOffX - x) > 2 {
                    input.direction = Pathfinder.stickDirection(from: x, to: takeOffX)
                } else if onGround {
                    input.jumpPressed = true
                    input.jumpHeld = true
                    hasJumped = true
                }
            } else {
                // In the air: keep jump held for full height, and steer for
                // the landing cell, exactly as Pathfinder's dry run did.
                input.jumpHeld = true
                input.direction = Pathfinder.stickDirection(from: x, to: targetX)

                // Landed back where we started (the jump fell short)? Then
                // allow another try.
                if onGround && chaser.physicsBody?.velocity.dy ?? 0 <= 0 {
                    hasJumped = false
                }
            }
        }
        return input
    }

    private func setPath(_ newPath: [GridPoint]) {
        path = newPath
        onPathChanged?(newPath)
    }
}
