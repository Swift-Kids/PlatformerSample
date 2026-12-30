# PlatformerSample: a SpriteKit starter

A small iOS platformer that shows how to:

- **make a character walk and jump** with SpriteKit physics,
- **animate the character** with frames cut from a sprite sheet (texture map),
- **build a level with a SpriteKit tile map**: a tile set and a scene you
  edit in Xcode's tile map editor, with tile art packed into one texture map,
- **follow the player with a camera**,
- **chase the player with an enemy that plans its route with A\***
  (GameplayKit pathfinding over the tile map),
- **patrol a fixed route** with a second kind of enemy, driven by `SKAction`s, and
- **read input with Apple's GameController framework**: real controllers
  (Xbox, PlayStation, MFi) and an on-screen virtual controller.

![hero sprite sheet](PlatformerSample/Art/hero_sheet.png)

## Running it

1. Open `PlatformerSample.xcodeproj` in Xcode.
2. Next to the Run button, pick where to run it, then press **Run** (⌘R):
   - **An iPhone simulator**: play with the on-screen controls.
   - **My Mac**: play with a real game controller. Pair it first in
     *System Settings > Bluetooth*.
3. To run on a real device, choose your team under *Signing & Capabilities*,
   and change the bundle identifier if Xcode asks you to.

**Which one should I use?** Xcode 27 can't send a game controller to the iPhone
simulator ([Apple lists it as a known issue](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)),
so use the Mac version, or a real iPhone, to test one. The Mac version has no
on-screen controls and no keyboard controls, so it needs a controller.

It's the same app and the same code. The few parts that only make sense on a
touch screen are inside `#if os(iOS)` … `#endif`, so the Mac version skips them.

**Controls**

| Action | On-screen controller | Game controller |
| --- | --- | --- |
| Walk | Thumbstick, bottom left. A light push walks slower. | Left stick or d-pad |
| Jump | **A** button, bottom right. Hold it to jump higher. | A (Xbox) / ✕ (PlayStation) |

The on-screen controls hide as soon as you use a game controller. They come
back when you touch the screen or the game controller disconnects.
**Note:** the Simulator can report a "Gamepad" even when you don't have one,
which is why the game waits for a controller to be *used*, not just connected.

If you fall in a pit, you go back to the start.

## How the code is organised

| File | What it teaches |
| --- | --- |
| `SpriteSheet.swift` | Cutting one image into many `SKTexture`s with `SKTexture(rect:in:)`. Watch out: the origin of those coordinates is the **bottom-left**. |
| `PlatformCharacter.swift` | The base class for anything that runs and jumps: physics body, walking, jumping, coyote time, variable jump height, and switching animations with a simple state machine (idle, walk, jump, fall). |
| `Player.swift` | The character you control: a `PlatformCharacter` whose input comes from the game controller. |
| `EnemyChaser.swift` | The enemy that hunts you: a `PlatformCharacter` whose input comes from `ChaserAI`. It builds its own `Pathfinder` from its own run and jump speeds. |
| `GameScene.sks` | **The level.** A scene with a tile map node named `Ground` and an empty node named `Spawn` (where the player starts). Edit it in Xcode. |
| `Tiles.sks` | **The tile set**: the tiles you can paint with. Each tile has user data `isSolid`. The level refers to it by name, so changes here reach the level. |
| `Assets.xcassets/Tiles.spriteatlas` | The tile images. Xcode packs every image in a sprite atlas into one texture map when it builds the app. |
| `Level.swift` | Finds the tile map in the scene and builds physics from it, merging runs of solid tiles into single bodies. |
| `GameScene.swift` | Loaded from `GameScene.sks`. The game loop (`update`), respawning, and a camera that follows the player and stops at the level edges. |
| `ControllerInput.swift` | `GCController` for real controllers, `GCVirtualController` for on-screen ones, switching between the two, dead zones, and detecting when a button is first pressed. |
| `Pathfinder.swift` | **A\* pathfinding with GameplayKit.** Builds a `GKGraph` from the tile map: one node per cell you can stand in, linked by walk, fall and jump moves. `cost(to:)` and `estimatedCost(to:)` are A\*'s g and h. Which jumps are possible is worked out with a "dry run" of each jump. |
| `ChaserAI.swift` | `EnemyChaser`'s brain. Follows the path A\* found by producing the same `CharacterInput` a controller would, so the enemy obeys exactly the same physics as you. |
| `Patroller.swift` | The other kind of enemy: walks a fixed list of waypoints forever. The whole route becomes one `SKAction` sequence (`run`, `move(to:duration:)`, `wait`) wrapped in `repeatForever`. The routes are set in `GameScene.setUpPatrollers()`. |
| `PhysicsCategory.swift` | Bit masks that say which bodies collide. |
| `Info.plist` | Declares controller support (`GCSupportedGameControllers`, `GCSupportsControllerUserInteraction`). Xcode merges it with the settings it generates. |
| `Tools/generate_art.swift` | The script that drew the placeholder art. This file is not part of the app. |
| `Tools/build_level.swift` | The script that created the starting `Tiles.sks` and `GameScene.sks`. Running it again **overwrites** them. This file is not part of the app. |
| `Tools/link_tile_set.py` | Run by `build_level.swift`. It rewrites the scene so the tile map refers to `Tiles.sks` **by name**, the way Xcode saves it, instead of carrying its own copy of the tile set. |

### Editing the level in Xcode

1. Open **GameScene.sks**. You'll see the whole level.
2. Click the **Ground** tile map, either in the scene or in the list on the left.
   The Attributes inspector shows its size in tiles and its tile set (**Tiles**).
3. **Double-click** the tile map to start painting. A palette of tiles from
   `Tiles.sks` appears. Pick a tile and click or drag to paint it. Use the
   eraser to remove tiles. Leave painting mode when you've finished, then save.
4. To move the start point, select **Spawn** and drag it.
5. To make the level wider, change **Map Size → Columns** in the inspector.
6. Run the game. The physics comes from the tiles you painted, so new
   platforms are solid straight away.

To add a new kind of tile, add its image to `Tiles.spriteatlas`, then open
`Tiles.sks` and use **+** to add a tile group with that image. In its User Data,
add `isSolid` (Boolean, YES) if the player should stand on it. Leave `isSolid`
out for decorations such as grass tufts or signs, so the player walks past them.

> **⚠️ Only add tile groups at the END of `Tiles.sks`. Never delete or reorder them.**
> The level stores each painted cell as a *position in the tile set's list*
> ("the 5th group"), not as a name. Xcode doesn't update levels when the list
> changes. Move Dirt above Grass Left, and every grass tile in the level turns
> into dirt. To retire a tile, stop painting with it, but leave it in the list.

### The texture maps

`hero_sheet.png` is a sprite sheet that you lay out yourself: 8 columns × 3 rows
of 32×32 frames. `SpriteSheet.swift` cuts it up.

```
row 0: idle  idle
row 1: walk  walk  walk  walk  walk  walk
row 2: jump  fall
```

The tiles are separate images in `Tiles.spriteatlas`, and Xcode builds their
texture map for you. You get the same speed as a hand-made sheet, and the tile
set editor can use each tile by name.

To use your own art, replace the images and keep the same names and sizes.
To redraw the placeholders, run `swift Tools/generate_art.swift` from this folder.

### Why physics bodies aren't one-per-tile

If every tile had its own box, the player's feet could catch on the tiny seams
between neighbouring boxes. `Level.buildPhysics()` merges each horizontal run of
solid tiles into **one** rectangle. To see the bodies, add `.showsPhysics` to
`debugOptions` in `PlatformerSampleApp.swift`.

### How controller input works

`GCVirtualController` draws its controls on screen, but to the game it looks
like any other `GCController`. So `ControllerInput.read()` simply loops over
`GCController.controllers()` and reads each one's `extendedGamepad`, the
standard layout with two sticks, a d-pad, A/B/X/Y, shoulder buttons and triggers.
The player never needs to know where the input came from.

### How the enemy finds its way (A\*)

The red character is an `EnemyChaser`. Like `Player`, it's a subclass of
`PlatformCharacter`, so all the running and jumping code is shared:

```
PlatformCharacter          physics, movement, animation: move(with: CharacterInput)
├── Player                 input from ControllerInput (the game controller)
└── EnemyChaser            input from ChaserAI, using a route from Pathfinder
```

Each frame, `GameScene` calls `player.update(controller:deltaTime:)` and
`chaser.update(chasing:deltaTime:)`. The only difference between them is who
is "pressing the buttons".

This builds on the earlier A\* sample (Aprime), which searched a top-down grid
with `GKGridGraph`. A platformer can't use a plain grid graph, because gravity
means you can't stand in mid-air or step straight up. So `Pathfinder` builds a
`GKGraph` of its own:

- **Nodes** are the cells you can **stand** in: empty, with solid ground below.
- **Links** are one-way moves: **walk** to the next cell, **fall** off a ledge,
  or **jump** to a cell in reach. You can always drop off a high ledge, but
  only climb back if it's low enough to jump.
- To decide whether a jump is possible, `canJump` flies it in pretend time,
  1/60 s at a time, with the player's own `runSpeed`, `jumpSpeed` and the
  scene's gravity. Change the player's tuning and the enemy's plans change too.
- `graph.findPath(from:to:)` runs A\*. The heuristic is "columns apart", not
  the Manhattan distance used in Aprime: a fall costs less than the rows it
  drops, so counting rows would over-estimate.

`showNavigationGraph` in `GameScene.swift` draws the graph (white = walk,
orange = fall, blue = jump), and the yellow line is the current route. If the
enemy catches you, you both go back to the start.

### How the patrolling enemies work

The green enemies don't think at all. Each one gets a list of **waypoints**
(tiles to walk between) in `GameScene.setUpPatrollers()`, and `Patroller`
turns the whole route into one `SKAction`:

```swift
.repeatForever(.sequence([
    face right, play walk animation, .move(to: B, duration: …), play idle, .wait(…),
    face left,  play walk animation, .move(to: A, duration: …), play idle, .wait(…),
]))
```

After `start()`, SpriteKit moves it every frame with no more code from us.
`SKAction.move` takes a *duration*, not a speed, so each leg's duration is
worked out as `distance / walkSpeed`.

Routes can be `.pingPong` (A, B, C, B, A, …) or `.loop` (A, B, C, A, …).
Actions ignore physics and gravity, which is why the one over the last pit can
fly. The dashed purple lines show the routes.

| | Chaser (A\*) | Patroller |
| --- | --- | --- |
| Decides where to go | Every half second, with A\* | Never: the route is fixed |
| Moves with | Physics, like the player | `SKAction`s |
| Affected by gravity | Yes | No |
| Good for | An enemy that hunts you across the level | Guards, platforms, anything with a rhythm the player can learn |

Touching either kind of enemy sends you back to the start (`touching(_:)` in
`GameScene.swift`).

### How "on the ground" works

`PlatformCharacter.isOnGround` asks the physics body which ground bodies it is touching,
and only counts one whose **top edge** is at the player's feet. Because of that,
bumping into the side of a platform doesn't let you jump again in mid-air.

## Things to try

1. **Tweak the feel.** Change `runSpeed`, `jumpSpeed`, `jumpCutSpeed` and
   `coyoteTime` in `PlatformCharacter.swift`, or the gravity in `GameScene.didMove(to:)`.
2. **Design a level.** Paint new platforms and pits in `GameScene.sks`.
3. **Double jump.** Allow one extra jump in the air, and reset it when you land.
4. **Collectibles.** Add coin sprites to `GameScene.sks` with their own
   physics category. Use `SKPhysicsContactDelegate` to pick them up.
5. **One-way platforms.** Give the stone tiles user data `isOneWay`, and let
   the player jump up through them: only collide when the player is falling.
6. **Auto-tiling.** In `Tiles.sks`, make a tile group with *adjacency rules* so
   Xcode chooses the grass edges for you while you paint.
7. **Parallax background.** Add distant hills that move slower than the camera.
8. **Sound.** Play a sound when jumping with `SKAction.playSoundFileNamed`.
9. **More buttons.** Add `GCInputButtonB` to the virtual controller's
   `elements` and use it for a dash or attack.
10. **Rumble.** Use `GCController.haptics` to make a real controller vibrate when you land.
11. **Change the A\* costs.** In `PlatformNode.cost(to:)`, make jumps cost much
    more and watch the enemy prefer long walks. Return 0 from
    `estimatedCost(to:)` to turn A\* into Dijkstra's algorithm.
12. **A fairer enemy.** Make the chaser slower: give `PlatformCharacter` an
    adjustable `runSpeed`. `EnemyChaser` builds its `Pathfinder` from its own
    speeds, so the dry-run jumps adapt automatically.
13. **Several enemies.** Make more `EnemyChaser`s. Each one builds its own
    graph at the moment; if they all have the same speeds, change
    `EnemyChaser` so they can share one `Pathfinder` instead.
14. **Waypoints in the scene editor.** Instead of typing tile numbers in
    `setUpPatrollers()`, add empty nodes to `GameScene.sks` named `Patrol1`,
    `Patrol2`, … and build each route from their positions with
    `childNode(withName:)`. Then patrols are designed in Xcode like the level.
15. **Stomp them.** If the player lands on a patroller from above (falling,
    feet higher than its middle), remove it with a little `SKAction.fadeOut`
    and bounce the player up instead of respawning.
16. **Smooth flying.** Give the flier `SKAction.follow(_:asOffset:orientToPath:duration:)`
    with a curved `CGPath` instead of straight `move(to:)` legs.
