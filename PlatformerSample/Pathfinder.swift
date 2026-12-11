//
//  Pathfinder.swift
//  PlatformerSample
//
//  A* pathfinding for a platformer, using GameplayKit.
//
//  A* IN ONE PARAGRAPH
//  -------------------
//  A* finds the cheapest route between two nodes of a graph. For every node
//  it looks at, it tracks two numbers:
//
//      g = the real cost of getting from the start to this node
//      h = a *guess* (the "heuristic") of the cost from this node to the goal
//
//  It always expands the node with the lowest f = g + h next. The guess pulls
//  the search toward the goal instead of flooding outward in every direction.
//  As long as h never OVER-estimates, the path A* returns is a cheapest one.
//
//  WHY NOT A GKGridGraph?
//  ----------------------
//  In a top-down game every open cell is a node and you can step to any of
//  its 4 neighbours, so GKGridGraph does all the work. A platformer is
//  different: gravity means you can't stand in mid-air, and you can't just
//  step "up". So we build our own graph:
//
//      nodes  = cells you can STAND in (empty, with headroom, solid underneath)
//      links  = the moves a character can make between them:
//                 walk  – to the cell next door on the same row
//                 fall  – step off a ledge and drop to the cell you land on
//                 jump  – to a cell you can jump to. We find out which by
//                         flying each jump in pretend time (see canJump).
//
//  The links are ONE-WAY. You can always fall off a tall ledge, but you can
//  only get back up if it's low enough to jump.
//
//  HOW GAMEPLAYKIT MAPS ONTO THAT
//  ------------------------------
//      GKGraph                    the graph: holds every node
//      GKGraphNode                a node; we subclass it as PlatformNode
//      addConnections(to:...)     makes a link from one node to another
//      node.cost(to:)             the step cost that is added up into g
//      node.estimatedCost(to:)    the heuristic h
//      graph.findPath(from:to:)   runs A* and returns the nodes along the path
//
//  You never write the A* loop yourself. You describe the world as a graph
//  and GameplayKit does the search.
//

import GameplayKit
import SpriteKit

/// A cell in the tile map. (0, 0) is the bottom-left cell, like SpriteKit's
/// axes and the tile map's own rows. `Hashable` lets GridPoints be used as
/// dictionary keys and stored in sets.
struct GridPoint: Hashable {
    var x: Int
    var y: Int

    var above: GridPoint { GridPoint(x: x, y: y + 1) }
    var below: GridPoint { GridPoint(x: x, y: y - 1) }
}

/// The ways a character can get from one standing cell to another.
enum Move {
    case walk, fall, jump
}

/// One cell you can stand in. It remembers HOW to reach each neighbour,
/// and spells out A*'s two cost functions.
final class PlatformNode: GKGraphNode {
    let point: GridPoint

    /// For each neighbour this node links to: the move that gets you there.
    private(set) var moves: [GridPoint: Move] = [:]

    init(point: GridPoint) {
        self.point = point
        super.init()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func link(to other: PlatformNode, by move: Move) {
        moves[other.point] = move
        // bidirectional: false makes a one-way link. If the move works the
        // other way too, the other node adds its own link back to us.
        addConnections(to: [other], bidirectional: false)
    }

    /// g: the real cost of moving from this node to a neighbour.
    /// Measured roughly in "tiles of effort". Jumps cost extra so the chaser
    /// prefers walking when walking is just as quick, which looks natural.
    /// Change these numbers and watch the route change.
    ///
    /// Note: don't call `super` inside these overrides. Supply the full answer.
    override func cost(to node: GKGraphNode) -> Float {
        guard let other = node as? PlatformNode, let move = moves[other.point] else {
            // Not a neighbour. GameplayKit only asks about neighbours, so
            // this shouldn't happen; "infinitely expensive" is the safe answer.
            return .greatestFiniteMagnitude
        }
        let across = Float(abs(other.point.x - point.x))
        let rise = Float(other.point.y - point.y)
        switch move {
        case .walk:
            return 1
        case .fall:
            // One step sideways, plus a little for each row you drop.
            return 1 + 0.5 * -rise
        case .jump:
            return 2 + across + max(rise, 0)
        }
    }

    /// h: the estimated remaining cost from this node to the goal.
    ///
    /// The Aprime sample used the Manhattan distance (columns apart + rows
    /// apart). That would be WRONG here: falling 4 rows only costs 3, so
    /// counting every row would over-estimate, and A* could then return a
    /// path that isn't the cheapest. Every move costs at least 1 per column
    /// it crosses, so "columns apart" never over-estimates.
    override func estimatedCost(to node: GKGraphNode) -> Float {
        guard let goal = node as? PlatformNode else { return 0 }
        return Float(abs(goal.point.x - point.x))
    }
}

/// How a character moves, so the pathfinder can work out which jumps are
/// possible. EnemyChaser fills it in from its own tuning and the scene's
/// gravity, so if you change those, the chaser's plans change to match.
struct JumpPhysics {
    /// PlatformCharacter.runSpeed, in points per second.
    var runSpeed: CGFloat
    /// PlatformCharacter.jumpSpeed, in points per second.
    var jumpSpeed: CGFloat
    /// Downward acceleration in points per second². SpriteKit treats 150
    /// points as a metre, so gravity of 9.8 m/s² is 9.8 x 150 = 1470.
    var gravity: CGFloat
    /// The physics body's size. Its bottom edge is at the feet.
    var bodySize = CGSize(width: 14, height: 28)
}

final class Pathfinder {

    private let level: Level
    private var tileMap: SKTileMapNode { level.tileMap }
    private let physics: JumpPhysics
    private let graph = GKGraph()
    /// Every node, looked up by its cell.
    private var nodes: [GridPoint: PlatformNode] = [:]

    init(level: Level, physics: JumpPhysics) {
        self.level = level
        self.physics = physics

        // STEP 1: Make a node for every cell you can stand in.
        for column in 0..<level.tileMap.numberOfColumns {
            for row in 0..<level.tileMap.numberOfRows {
                let point = GridPoint(x: column, y: row)
                if isStandable(point) {
                    nodes[point] = PlatformNode(point: point)
                }
            }
        }
        graph.add(Array(nodes.values))

        // STEP 2: Link the nodes with the moves a character can make.
        for node in nodes.values {
            addWalkAndFallLinks(from: node)
            addJumpLinks(from: node)
        }
    }

    // MARK: Reading the tile map

    /// Solid ground, as painted in the tile map (Level reads the isSolid
    /// user data). Off the left or right edge counts as solid, because there
    /// are walls there. Above the top or below the bottom counts as empty.
    private func isSolid(_ point: GridPoint) -> Bool {
        guard (0..<tileMap.numberOfColumns).contains(point.x) else { return true }
        guard (0..<tileMap.numberOfRows).contains(point.y) else { return false }
        return level.isSolid(column: point.x, row: point.y)
    }

    /// You can stand in a cell if it's empty, solid underneath, and the cell
    /// above is empty too. (A character's body is 28 points tall, so one 32-point
    /// cell is enough room. The cell above gives it room to jump.)
    private func isStandable(_ point: GridPoint) -> Bool {
        !isSolid(point) && !isSolid(point.above) && isSolid(point.below)
    }

    // MARK: Building links

    private func addWalkAndFallLinks(from node: PlatformNode) {
        for step in [-1, 1] {
            let side = GridPoint(x: node.point.x + step, y: node.point.y)

            // Somewhere to stand next door? Then just walk there.
            if let neighbour = nodes[side] {
                node.link(to: neighbour, by: .walk)
                continue
            }

            // A wall in the way: no move this direction.
            guard !isSolid(side), !isSolid(side.above) else { continue }

            // Nothing underneath: step off the ledge and fall straight down
            // to the first cell we can stand in. If we reach the bottom of
            // the map first, it's a pit, and there's no link.
            var cell = side.below
            while cell.y >= 0 && !isSolid(cell) {
                if let landing = nodes[cell] {
                    node.link(to: landing, by: .fall)
                    break
                }
                cell = cell.below
            }
        }
    }

    private func addJumpLinks(from node: PlatformNode) {
        for target in nodes.values where target !== node {
            let across = abs(target.point.x - node.point.x)
            let rise = target.point.y - node.point.y

            // Don't bother trying cells that are obviously out of reach.
            guard across <= 8, (-6...6).contains(rise) else { continue }
            // If you can walk there along the same row, don't jump. (Walking
            // is cheaper anyway, but see the note in findPath about why
            // leaving these links out still matters.)
            if rise == 0 && canWalk(along: node.point.y, from: node.point.x, to: target.point.x) {
                continue
            }
            if canJump(from: node.point, to: target.point) {
                node.link(to: target, by: .jump)
            }
        }
    }

    private func canWalk(along row: Int, from startColumn: Int, to endColumn: Int) -> Bool {
        let columns = min(startColumn, endColumn)...max(startColumn, endColumn)
        return columns.allSatisfy { nodes[GridPoint(x: $0, y: row)] != nil }
    }

    // MARK: Jumps: a dry run

    /// Can a character jump from one cell and land in another?
    ///
    /// Instead of guessing with rules like "jumps reach 4 columns", we fly
    /// the jump in pretend time, a sixtieth of a second at a time, the way
    /// SpriteKit's physics will: the same speeds, the same gravity, and
    /// steering the same way ChaserAI does. If the body would land somewhere
    /// else, or fall past the target, the jump fails.
    ///
    /// This is a simplified copy of the physics, not the real thing, so the
    /// landing has to be clear by a few points to count.
    private func canJump(from start: GridPoint, to target: GridPoint) -> Bool {
        let tile = tileMap.tileSize
        let startCenter = tileMap.centerOfTile(atColumn: start.x, row: start.y)
        let targetCenter = tileMap.centerOfTile(atColumn: target.x, row: target.y)

        // Take off from the middle of the start cell, standing on its floor.
        var x = startCenter.x
        var feet = startCenter.y - tile.height / 2
        var velocityY = physics.jumpSpeed
        let step: CGFloat = 1.0 / 60

        for _ in 0..<(3 * 60) {   // give up after 3 seconds
            // Across: steer for the landing cell. A wall stops us moving
            // sideways but not up or down, as it does in the real game
            // (the body has no friction, so it slides along walls).
            let velocityX = Pathfinder.stickDirection(from: x, to: targetCenter.x) * physics.runSpeed
            let newX = x + velocityX * step
            if !bodyHitsSolid(x: newX, feet: feet) {
                x = newX
            }

            // Up and down: gravity slows the rise, then pulls us down.
            velocityY -= physics.gravity * step
            let newFeet = feet + velocityY * step
            if bodyHitsSolid(x: x, feet: newFeet) {
                if velocityY > 0 {
                    // Bumped our head on a ceiling: the rise stops dead and
                    // we start falling, as the physics body would.
                    velocityY = 0
                    continue
                }
                // Landed on something. Is it the right place?
                let landedRow = row(at: feet + 1)
                let reachedTarget = abs(x - targetCenter.x) <= tile.width / 2
                return landedRow == target.y && reachedTarget
            }
            feet = newFeet

            if feet < targetCenter.y - tile.height * 2 && velocityY < 0 {
                return false   // fallen well past the target
            }
        }
        return false
    }

    /// Would the physics body overlap a solid cell, with its feet at this
    /// position (in the tile map's coordinates)?
    private func bodyHitsSolid(x: CGFloat, feet: CGFloat) -> Bool {
        let halfWidth = physics.bodySize.width / 2
        // Shrink the box very slightly, so standing exactly on top of a tile,
        // or exactly beside one, doesn't count as overlapping it.
        let left = column(at: x - halfWidth + 0.5), right = column(at: x + halfWidth - 0.5)
        let bottom = row(at: feet + 0.5), top = row(at: feet + physics.bodySize.height - 0.5)
        for column in left...right {
            for row in bottom...top where isSolid(GridPoint(x: column, y: row)) {
                return true
            }
        }
        return false
    }

    /// The column or row that contains a coordinate in the tile map's space.
    /// Unlike tileColumnIndex(fromPosition:), these keep counting past the
    /// edges of the map, which isSolid understands.
    private func column(at x: CGFloat) -> Int {
        let left = tileMap.centerOfTile(atColumn: 0, row: 0).x - tileMap.tileSize.width / 2
        return Int(((x - left) / tileMap.tileSize.width).rounded(.down))
    }

    private func row(at y: CGFloat) -> Int {
        let bottom = tileMap.centerOfTile(atColumn: 0, row: 0).y - tileMap.tileSize.height / 2
        return Int(((y - bottom) / tileMap.tileSize.height).rounded(.down))
    }

    /// Which way to push the stick to get from `x` to `targetX`, from -1 to 1.
    /// It eases off when close, so the character stops on the spot instead of
    /// overshooting. ChaserAI steers with this, and the jump dry run uses it
    /// too, so the plan and the real jump match.
    static func stickDirection(from x: CGFloat, to targetX: CGFloat) -> CGFloat {
        max(-1, min(1, (targetX - x) / 12))
    }

    // MARK: Asking for a path

    /// The cells to move through, from start to goal (both included).
    /// Empty if either cell isn't somewhere you can stand, or if the goal
    /// can't be reached.
    func findPath(from start: GridPoint, to goal: GridPoint) -> [GridPoint] {
        guard let startNode = nodes[start], let goalNode = nodes[goal] else { return [] }
        if start == goal { return [start] }

        // This is the A* search.
        //
        // A note on GameplayKit: when findPath discovers a cheaper way to a
        // cell it has already queued, it doesn't always move that cell up
        // the queue. So when some moves cost more than others, it can
        // return a route that works but isn't quite the cheapest. In a grid
        // where every step costs 1 (like the Aprime sample) you'll never
        // notice. Here, it's why addJumpLinks leaves out jumps along flat
        // ground: with them in, the chaser sometimes hopped where it
        // could have walked.
        let found = graph.findPath(from: startNode, to: goalNode)

        // findPath returns [GKGraphNode], the general node type. `as?` turns
        // each one back into our PlatformNode (nil if it somehow isn't one),
        // `?.point` reads its cell, and compactMap collects the cells while
        // leaving out any nils. The long way of writing the same thing:
        //
        //     var path: [GridPoint] = []
        //     for node in found {
        //         if let platformNode = node as? PlatformNode {
        //             path.append(platformNode.point)
        //         }
        //     }
        return found.compactMap { ($0 as? PlatformNode)?.point }
    }

    /// How to get from one cell of a path to the next.
    func move(from: GridPoint, to: GridPoint) -> Move? {
        nodes[from]?.moves[to]
    }

    // MARK: Cells <-> positions
    //
    // Positions here are in the SCENE's coordinates, the same ones the
    // characters use. The tile map converts between the two.

    /// The middle of a cell.
    func position(of cell: GridPoint) -> CGPoint {
        let center = tileMap.centerOfTile(atColumn: cell.x, row: cell.y)
        guard let parent = tileMap.parent else { return center }
        return tileMap.convert(center, to: parent)
    }

    /// The cell a character's feet are in.
    private func cell(atFeet feet: CGPoint) -> GridPoint {
        // Look a few points above the feet so a character standing exactly
        // on a cell's bottom edge counts as being IN that cell.
        var point = CGPoint(x: feet.x, y: feet.y + 4)
        if let parent = tileMap.parent {
            point = tileMap.convert(point, from: parent)
        }
        return GridPoint(x: tileMap.tileColumnIndex(fromPosition: point),
                         y: tileMap.tileRowIndex(fromPosition: point))
    }

    /// The cell a character standing at `feet` is standing in, or nil if
    /// that's not a node.
    func standingCell(atFeet feet: CGPoint) -> GridPoint? {
        let cell = cell(atFeet: feet)
        if nodes[cell] != nil { return cell }
        // Right on the edge of a ledge, the middle of the body can be over
        // the empty cell next door while the feet are still on the ledge.
        let left = GridPoint(x: cell.x - 1, y: cell.y)
        let right = GridPoint(x: cell.x + 1, y: cell.y)
        return [left, right].first { nodes[$0] != nil }
    }

    /// Where a character at `feet` will land: the first standing cell at or
    /// below it. Nil if it's over a pit.
    func landingCell(belowFeet feet: CGPoint) -> GridPoint? {
        var cell = cell(atFeet: feet)
        while cell.y >= 0 {
            if nodes[cell] != nil { return cell }
            if isSolid(cell) { return nil }   // inside the ground somehow
            cell = cell.below
        }
        return nil
    }

    /// The highest cell you can stand in, in a column. Handy for spawning.
    func highestStandingCell(inColumn column: Int) -> GridPoint? {
        (0..<tileMap.numberOfRows).reversed()
            .map { GridPoint(x: column, y: $0) }
            .first { nodes[$0] != nil }
    }

    // MARK: Drawing the graph (for learning)

    /// A node showing every standing cell and every link, drawn in the tile
    /// map's coordinates. Add it as a child of the tile map.
    func makeGraphOverlay() -> SKNode {
        let overlay = SKNode()
        let colors: [Move: SKColor] = [
            .walk: SKColor(white: 1, alpha: 0.35),
            .fall: SKColor(red: 1, green: 0.6, blue: 0.2, alpha: 0.5),
            .jump: SKColor(red: 0.3, green: 0.9, blue: 1, alpha: 0.18),
        ]

        for node in nodes.values {
            let start = tileMap.centerOfTile(atColumn: node.point.x, row: node.point.y)

            let dot = SKShapeNode(circleOfRadius: 2.5)
            dot.fillColor = .white
            dot.strokeColor = .clear
            dot.position = start
            overlay.addChild(dot)

            for (point, move) in node.moves {
                let end = tileMap.centerOfTile(atColumn: point.x, row: point.y)
                let line = CGMutablePath()
                line.move(to: start)
                switch move {
                case .walk:
                    line.addLine(to: end)
                case .fall:
                    // Across to the next column, then straight down.
                    line.addLine(to: CGPoint(x: end.x, y: start.y))
                    line.addLine(to: end)
                case .jump:
                    // A curve that bulges upward, like the jump.
                    let control = CGPoint(x: (start.x + end.x) / 2,
                                          y: max(start.y, end.y) + tileMap.tileSize.height * 1.5)
                    line.addQuadCurve(to: end, control: control)
                }
                let shape = SKShapeNode(path: line)
                shape.strokeColor = colors[move] ?? .white
                shape.lineWidth = 1
                overlay.addChild(shape)
            }
        }
        return overlay
    }
}
