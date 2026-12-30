//
//  ControllerInput.swift
//  PlatformerSample
//
//  All player input comes through Apple's GameController framework:
//
//  • Real controllers (Xbox, PlayStation, MFi…) show up as GCController
//    objects as soon as they're paired with the device.
//  • GCVirtualController draws an on-screen thumbstick and button that ALSO
//    show up as a GCController – so the game reads both the same way.
//
//  The on-screen controls hide when you start USING a real controller, and
//  come back when you touch the screen or the real controller disconnects.
//
//  Why not hide them as soon as a real controller is CONNECTED? Because
//  connected doesn't mean someone is holding it. The iOS Simulator, for
//  example, can report a "Gamepad" when you don't have one at all, and then
//  there would be no way to play.
//
//  The Mac version has no on-screen controls (GCVirtualController is for
//  touch screens), so it always needs a real controller. Code between
//  `#if os(iOS)` and `#endif` is only compiled for iPhone and iPad.
//

import GameController

final class ControllerInput {

    /// Stick movement smaller than this is ignored, so a resting stick
    /// that isn't perfectly centred doesn't make the player creep.
    private let deadZone: Float = 0.2

    private var jumpWasDown = false

    #if os(iOS)
    private let virtualController: GCVirtualController
    private var isVirtualControllerShown = false
    private var observers: [NSObjectProtocol] = []

    init() {
        // Choose which on-screen controls to show: a thumbstick on the left
        // and an A button (jump) on the right.
        let configuration = GCVirtualController.Configuration()
        configuration.elements = [GCInputLeftThumbstick, GCInputButtonA]
        virtualController = GCVirtualController(configuration: configuration)

        // If the real controller goes away, bring the on-screen one back.
        // (Nothing to do when one connects: read() notices when it's used.)
        observers.append(NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
                guard let self, !self.hasPhysicalController else { return }
                self.showVirtualController()
        })
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        virtualController.disconnect()
    }

    /// Call once the game is on screen (the virtual controller needs a window).
    func start() {
        showVirtualController()
    }

    // MARK: - Showing / hiding the on-screen controller

    /// Is there a controller connected that isn't our on-screen one?
    private var hasPhysicalController: Bool {
        GCController.controllers().contains { controller in
            controller !== virtualController.controller && controller.extendedGamepad != nil
        }
    }

    /// GameScene also calls this when the screen is touched.
    func showVirtualController() {
        guard !isVirtualControllerShown else { return }
        isVirtualControllerShown = true
        virtualController.connect()
    }

    private func hideVirtualController() {
        guard isVirtualControllerShown else { return }
        isVirtualControllerShown = false
        virtualController.disconnect()
    }

    #endif

    // MARK: - Reading input

    /// Reads every connected controller and combines them into one CharacterInput.
    /// Call this once per frame.
    func read() -> CharacterInput {
        var x: Float = 0
        var jumpDown = false
        #if os(iOS)
        var physicalControllerUsed = false
        #endif

        for controller in GCController.controllers() {
            // "Extended gamepad" is the standard layout: two sticks, a d-pad,
            // A/B/X/Y, shoulder buttons and triggers.
            guard let pad = controller.extendedGamepad else { continue }

            // Use whichever of the left stick or the d-pad is pushed further.
            let stick = pad.leftThumbstick.xAxis.value
            let dpad = pad.dpad.xAxis.value
            let padX = abs(stick) > abs(dpad) ? stick : dpad
            if abs(padX) > abs(x) {
                x = padX
            }
            jumpDown = jumpDown || pad.buttonA.isPressed

            #if os(iOS)
            // Is someone playing with a controller that isn't our on-screen one?
            if controller !== virtualController.controller,
               abs(padX) >= deadZone || pad.buttonA.isPressed {
                physicalControllerUsed = true
            }
            #endif
        }

        #if os(iOS)
        if physicalControllerUsed {
            hideVirtualController()
        }
        #endif

        var input = CharacterInput()
        input.direction = abs(x) < deadZone ? 0 : CGFloat(x)
        input.jumpHeld = jumpDown
        input.jumpPressed = jumpDown && !jumpWasDown   // only the frame it goes down
        jumpWasDown = jumpDown
        return input
    }
}
