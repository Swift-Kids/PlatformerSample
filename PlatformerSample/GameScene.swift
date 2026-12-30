//
//  GameScene.swift
//  PlatformerSample
//
//  The scene ties everything together. Its contents – the tile map and the
//  spawn point – come from GameScene.sks, which you can edit in Xcode.
//  This code adds the player and two kinds of enemy, reads the controller
//  every frame and moves the camera.
//
//    EnemyChaser – plans its route with A* pathfinding (EnemyChaser.swift)
//    Patroller   – walks a fixed route you program here (Patroller.swift)
//

import SpriteKit

final class GameScene: SKScene {

    /// How many points of the world are visible vertically. The camera zooms
    /// so this stays the same on every device; wider screens just see further.
    private let visibleWorldHeight: CGFloat = 352   // 11 tiles

    private var level: Level!
    private let player = Player()
    private let cameraNode = SKCameraNode()
    private let controllerInput = ControllerInput()

    // The enemy that hunts you. Created in setUpChaser(), once the level
    // has been loaded, because it needs the level to find its way around.
    private var chaser: EnemyChaser!
    private var chaserSpawnPoint = CGPoint.zero
    /// Draws the route the chaser is following.
    private let pathLine = SKShapeNode()

    /// Enemies that walk fixed routes. See setUpPatrollers().
    private var patrollers: [Patroller] = []

    /// Shows the pathfinding graph: a dot for every cell you can stand in,
    /// and a line for every move between them (white = walk, orange = fall,
    /// blue = jump). Set this to false to hide it.
    private let showNavigationGraph = true

    private var lastUpdateTime: TimeInterval = 0
    private var isSetUp = false

    // MARK: - Setup

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true

        backgroundColor = SKColor(red: 0.53, green: 0.81, blue: 0.98, alpha: 1)  // sky blue

        // Gravity is in metres/second²; SpriteKit treats 150 points as 1 metre.
        physicsWorld.gravity = CGVector(dx: 0, dy: -9.8)

        // Find the tile map and spawn point loaded from GameScene.sks.
        level = Level(scene: self)

        player.position = level.spawnPoint
        player.zPosition = 10
        addChild(player)

        setUpChaser()
        setUpPatrollers()

        addChild(cameraNode)
        camera = cameraNode

        updateCameraZoom()
        cameraNode.position = cameraTarget()

        #if os(iOS)
        // Show the on-screen controller. It hides once a real one is used.
        controllerInput.start()
        #endif
    }

    private func setUpChaser() {
        // Gravity in points per second²: SpriteKit treats 150 points as 1 metre.
        chaser = EnemyChaser(level: level, gravity: -physicsWorld.gravity.dy * 150)
        let pathfinder = chaser.pathfinder

        // Start the chaser near the far right end of the level.
        let column = level.tileMap.numberOfColumns - 3
        if let cell = pathfinder.highestStandingCell(inColumn: column) {
            chaserSpawnPoint = pathfinder.position(of: cell)
        } else {
            chaserSpawnPoint = CGPoint(x: level.levelSize.width - 96, y: level.levelSize.height)
        }
        chaser.position = chaserSpawnPoint
        chaser.zPosition = 9
        addChild(chaser)

        // The overlay and path line are children of the tile map, so they
        // use the tile map's coordinates, like Pathfinder's cells.
        if showNavigationGraph {
            let overlay = pathfinder.makeGraphOverlay()
            overlay.zPosition = 5
            level.tileMap.addChild(overlay)
        }

        pathLine.strokeColor = SKColor(red: 1, green: 0.85, blue: 0.2, alpha: 0.9)
        pathLine.lineWidth = 3
        pathLine.zPosition = 6
        level.tileMap.addChild(pathLine)

        chaser.onPathChanged = { [weak self] path in
            self?.drawPath(path)
        }
    }

    /// The patrol routes. Each waypoint is a tile: (column, row), counted
    /// from the BOTTOM-LEFT of the tile map, so row 3 is the cells just above
    /// the main ground. A patroller stands in the middle of each tile.
    ///
    /// To add a patroller, add a route here. To see where tiles are, open
    /// GameScene.sks and hover over the tile map: Xcode shows the column and
    /// row (counting from 0 at the bottom-left).
    private func setUpPatrollers() {
        let routes: [(tiles: [(column: Int, row: Int)], mode: Patroller.Mode, speed: CGFloat)] = [
            // Paces up and down near the start, so you meet one straight away.
            (tiles: [(5, 3), (10, 3)], mode: .pingPong, speed: 50),
            // Guards the long stretch of ground in the middle.
            (tiles: [(21, 3), (29, 3)], mode: .pingPong, speed: 70),
            // Guards the high stone platform.
            (tiles: [(26, 8), (29, 8)], mode: .pingPong, speed: 40),
            // Flies a loop over the pit near the end. SKActions ignore
            // gravity, so it goes exactly where it's told, even in mid-air.
            (tiles: [(45, 5), (49, 5), (49, 8), (45, 8)], mode: .loop, speed: 60),
        ]

        for route in routes {
            let waypoints = route.tiles.map { level.position(ofColumn: $0.column, row: $0.row) }
            let patroller = Patroller(waypoints: waypoints, mode: route.mode, walkSpeed: route.speed)
            patroller.zPosition = 8
            addChild(patroller)
            patroller.start()
            patrollers.append(patroller)

            if showNavigationGraph {
                let routeLine = patroller.makeRouteLine()
                routeLine.zPosition = 7
                addChild(routeLine)
            }
        }
    }

    private func drawPath(_ path: [GridPoint]) {
        guard path.count >= 2 else { pathLine.path = nil; return }
        let tileMap = level.tileMap
        let line = CGMutablePath()
        line.addLines(between: path.map { tileMap.centerOfTile(atColumn: $0.x, row: $0.y) })
        pathLine.path = line
    }

    /// Called when the view changes size (e.g. on first layout or rotation).
    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        updateCameraZoom()
    }

    private func updateCameraZoom() {
        guard size.height > 0 else { return }
        cameraNode.setScale(visibleWorldHeight / size.height)
    }

    // MARK: - Game loop

    override func update(_ currentTime: TimeInterval) {
        // Time since the last frame, capped so a hiccup doesn't cause a huge jump.
        let deltaTime = lastUpdateTime == 0 ? 0 : min(currentTime - lastUpdateTime, 1.0 / 30)
        lastUpdateTime = currentTime

        // Each character gets its input from its own source: the player
        // from the controller, the chaser from its AI.
        player.update(controller: controllerInput, deltaTime: deltaTime)
        chaser.update(chasing: player, deltaTime: deltaTime)

        // Fell down a hole? Back to the start.
        if player.position.y < -100 {
            player.respawn(at: level.spawnPoint)
        }
        if chaser.position.y < -100 {
            chaser.respawn(at: chaserSpawnPoint)
        }

        // Touched a patroller? Back to the start.
        for patroller in patrollers where touching(patroller) {
            player.respawn(at: level.spawnPoint)
        }

        // Caught! Both go back to where they started.
        if touching(chaser) {
            player.respawn(at: level.spawnPoint)
            chaser.respawn(at: chaserSpawnPoint)
        }
    }

    /// Are the player and an enemy close enough to count as touching?
    /// The physics body is 14 x 28 points, so two of them overlap when
    /// they're less than 14 apart sideways and 28 apart up and down.
    private func touching(_ enemy: SKNode) -> Bool {
        abs(enemy.position.x - player.position.x) < 14
            && abs(enemy.position.y - player.position.y) < 28
    }

    #if os(iOS)
    /// Touching the screen brings back the on-screen controls, if they were
    /// hidden because a real controller was being used.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        controllerInput.showVirtualController()
    }
    #endif

    /// Runs after physics has moved everything – the best time to move the camera.
    override func didSimulatePhysics() {
        let target = cameraTarget()
        // Move 15% of the way each frame for a smooth follow.
        cameraNode.position.x += (target.x - cameraNode.position.x) * 0.15
        cameraNode.position.y += (target.y - cameraNode.position.y) * 0.15
    }

    /// Where the camera wants to be: on the player, but never showing past
    /// the edges of the level.
    private func cameraTarget() -> CGPoint {
        let halfWidth = size.width * cameraNode.xScale / 2
        let halfHeight = size.height * cameraNode.yScale / 2
        let levelSize = level.levelSize

        func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            low > high ? (low + high) / 2 : min(max(value, low), high)
        }
        return CGPoint(x: clamp(player.position.x, halfWidth, levelSize.width - halfWidth),
                       y: clamp(player.position.y, halfHeight, levelSize.height - halfHeight))
    }
}
