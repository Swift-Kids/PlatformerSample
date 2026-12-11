//
//  Patroller.swift
//  PlatformerSample
//
//  An enemy that walks a route you program in advance, over and over.
//
//  Compare it with the chaser (ChaserAI.swift):
//
//                   Chaser                        Patroller
//    thinks?        yes: A* re-plans its route    no: the route never changes
//    moves with     physics, like the player      SKActions
//    gravity?       yes                           no, it goes exactly where told
//
//  Most enemies in most platformers are patrollers. They're simple, cheap,
//  and the player can learn their timing, which is part of the fun.
//
//  HOW IT WORKS
//  ------------
//  The route is a list of WAYPOINTS: points to walk between, in order.
//  makePatrolAction() turns the whole route into ONE SKAction:
//
//      face right, walk to B, stand still, face left, walk to A, stand still
//
//  and the node runs that action forever. After that, the code never has to
//  touch the patroller again. SpriteKit moves it every frame for us.
//

import SpriteKit

final class Patroller: SKNode {

    /// What to do after the last waypoint.
    enum Mode {
        /// Turn round and walk the route backwards: A, B, C, B, A, B, ...
        case pingPong
        /// Walk from the last waypoint straight back to the first: A, B, C, A, B, ...
        case loop
    }

    let waypoints: [CGPoint]
    let mode: Mode
    /// Points per second. (Not called `speed`: SKNode already has a `speed`,
    /// which makes all of a node's actions run faster or slower.)
    let walkSpeed: CGFloat
    /// How long to stand still at each waypoint, in seconds.
    let pauseAtWaypoints: TimeInterval

    private let sprite: SKSpriteNode
    private let walkAnimation: SKAction
    private let idleAnimation: SKAction

    /// - Parameters:
    ///   - waypoints: where to walk, in the scene's coordinates. Needs at least two.
    ///   - tint: colours the sprite so it doesn't look like the player.
    init(waypoints: [CGPoint],
         mode: Mode = .pingPong,
         walkSpeed: CGFloat = 60,
         pauseAtWaypoints: TimeInterval = 0.6,
         tint: SKColor = .green) {
        precondition(waypoints.count >= 2, "A patrol route needs at least two waypoints")
        self.waypoints = waypoints
        self.mode = mode
        self.walkSpeed = walkSpeed
        self.pauseAtWaypoints = pauseAtWaypoints

        // Same art as the player, tinted. Swap in your own sprite sheet for a
        // proper monster!
        let sheet = SpriteSheet(imageNamed: "hero_sheet", rows: 3, columns: 8)
        walkAnimation = .repeatForever(.animate(with: sheet.textures(row: 1, columns: 0..<6),
                                                timePerFrame: 0.12))
        idleAnimation = .repeatForever(.animate(with: sheet.textures(row: 0, columns: 0..<2),
                                                timePerFrame: 0.5))
        sprite = SKSpriteNode(texture: sheet.texture(row: 0, column: 0))
        sprite.color = tint
        sprite.colorBlendFactor = 0.6

        super.init()
        addChild(sprite)
        position = waypoints[0]
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Start walking the route from the first waypoint.
    func start() {
        position = waypoints[0]
        run(.repeatForever(makePatrolAction()), withKey: "patrol")
    }

    // MARK: Building the route

    private func makePatrolAction() -> SKAction {
        // 1. The full list of stops for one trip round the route.
        var stops = waypoints
        switch mode {
        case .pingPong:
            // [A, B, C] becomes [A, B, C, B, A]: there and back again.
            // dropLast() leaves out C so we don't stop at it twice.
            stops += waypoints.dropLast().reversed()
        case .loop:
            // [A, B, C] becomes [A, B, C, A].
            stops.append(waypoints[0])
        }

        // 2. One "leg" of actions for each pair of stops next to each other.
        //    zip pairs up the list with itself shifted by one:
        //    (A, B), (B, C), (C, B), (B, A)
        var steps: [SKAction] = []
        for (from, to) in zip(stops, stops.dropFirst()) {
            let distance = hypot(to.x - from.x, to.y - from.y)
            // SKAction.move takes a DURATION, not a speed, so work out how
            // long this leg takes at walkSpeed: time = distance / speed.
            let duration = TimeInterval(distance / walkSpeed)

            steps.append(.run { [weak self] in
                // [weak self]: the action belongs to this node, so a strong
                // reference back to the node would mean neither is ever freed.
                self?.face(towardX: to.x - from.x)
                self?.play(self?.walkAnimation)
            })
            steps.append(.move(to: to, duration: duration))

            if pauseAtWaypoints > 0 {
                steps.append(.run { [weak self] in self?.play(self?.idleAnimation) })
                steps.append(.wait(forDuration: pauseAtWaypoints))
            }
        }

        // 3. Run the legs one after another.
        return .sequence(steps)
    }

    private func face(towardX dx: CGFloat) {
        if dx != 0 {
            sprite.xScale = dx < 0 ? -1 : 1
        }
    }

    private func play(_ animation: SKAction?) {
        guard let animation else { return }
        sprite.run(animation, withKey: "anim")
    }

    // MARK: Drawing the route (for learning)

    /// A dashed line through the waypoints, in the scene's coordinates.
    func makeRouteLine() -> SKShapeNode {
        let line = CGMutablePath()
        line.addLines(between: mode == .loop ? waypoints + [waypoints[0]] : waypoints)
        let shape = SKShapeNode(path: line.copy(dashingWithPhase: 0, lengths: [6, 4]))
        shape.strokeColor = SKColor(red: 0.8, green: 0.5, blue: 1, alpha: 0.8)
        shape.lineWidth = 2
        return shape
    }
}
