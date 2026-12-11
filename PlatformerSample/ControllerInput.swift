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
//  When a real controller connects we hide the on-screen one, and bring it
//  back when the real controller disconnects.
//

import GameController

final class ControllerInput {

    /// Stick movement smaller than this is ignored, so a resting stick
    /// that isn't perfectly centred doesn't make the player creep.
    private let deadZone: Float = 0.2

    private let virtualController: GCVirtualController
    private var isVirtualControllerShown = false
    private var jumpWasDown = false
    private var observers: [NSObjectProtocol] = []

    init() {
        // Choose which on-screen controls to show: a thumbstick on the left
        // and an A button (jump) on the right.
        let configuration = GCVirtualController.Configuration()
        configuration.elements = [GCInputLeftThumbstick, GCInputButtonA]
        virtualController = GCVirtualController(configuration: configuration)

        // Listen for controllers being connected or disconnected.
        let center = NotificationCenter.default
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.updateVirtualController()
            })
        }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        virtualController.disconnect()
    }

    /// Call once the game is on screen (the virtual controller needs a window).
    func start() {
        updateVirtualController()
    }

    // MARK: - Showing / hiding the on-screen controller

    /// Is there a controller connected that isn't our on-screen one?
    private var hasPhysicalController: Bool {
        GCController.controllers().contains { controller in
            controller !== virtualController.controller && controller.extendedGamepad != nil
        }
    }

    private func updateVirtualController() {
        if hasPhysicalController {
            if isVirtualControllerShown {
                virtualController.disconnect()
                isVirtualControllerShown = false
            }
        } else if !isVirtualControllerShown {
            virtualController.connect()
            isVirtualControllerShown = true
        }
    }

    // MARK: - Reading input

    /// Reads every connected controller and combines them into one CharacterInput.
    /// Call this once per frame.
    func read() -> CharacterInput {
        var x: Float = 0
        var jumpDown = false

        for controller in GCController.controllers() {
            // "Extended gamepad" is the standard layout: two sticks, a d-pad,
            // A/B/X/Y, shoulder buttons and triggers.
            guard let pad = controller.extendedGamepad else { continue }

            // Use whichever of the left stick or the d-pad is pushed further.
            for value in [pad.leftThumbstick.xAxis.value, pad.dpad.xAxis.value] where abs(value) > abs(x) {
                x = value
            }
            jumpDown = jumpDown || pad.buttonA.isPressed
        }

        var input = CharacterInput()
        input.direction = abs(x) < deadZone ? 0 : CGFloat(x)
        input.jumpHeld = jumpDown
        input.jumpPressed = jumpDown && !jumpWasDown   // only the frame it goes down
        jumpWasDown = jumpDown
        return input
    }
}
