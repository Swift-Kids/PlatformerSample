//
//  PlatformerSampleApp.swift
//  PlatformerSample
//
//  App entry point. SwiftUI's SpriteView hosts the SpriteKit scene.
//

import SwiftUI
import SpriteKit

@main
struct PlatformerSampleApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        // The size of the window when the Mac version opens. (An iPhone game
        // always fills the screen, so this does nothing there.)
        .defaultSize(width: 1100, height: 520)
    }
}

struct ContentView: View {
    // Create the scene once and keep it for the life of the view.
    // @State makes SwiftUI hold on to it, so rebuilding the view doesn't
    // create a new scene and restart the game.
    @State private var scene: GameScene = makeScene()

    /// Loads the level and sets it up.
    ///
    /// `static` means it belongs to the ContentView type, not to one
    /// particular ContentView. That's what lets a property's starting value
    /// call it: the view itself doesn't exist yet at that point.
    private static func makeScene() -> GameScene {
        // Load the level designed in GameScene.sks. Using GameScene(fileNamed:)
        // makes SpriteKit create our GameScene class instead of a plain SKScene.
        guard let scene = GameScene(fileNamed: "GameScene") else {
            fatalError("Couldn't load GameScene.sks")
        }
        // .resizeFill makes the scene exactly the size of the screen;
        // GameScene zooms its camera so the world looks the same on every device.
        scene.scaleMode = .resizeFill
        return scene
    }

    var body: some View {
        // Tip: add .showsPhysics to debugOptions to see the physics bodies.
        SpriteView(scene: scene, debugOptions: [.showsFPS, .showsNodeCount])
            .ignoresSafeArea()
            #if os(iOS)
            .persistentSystemOverlays(.hidden)
            .statusBarHidden()
            #endif
    }
}
