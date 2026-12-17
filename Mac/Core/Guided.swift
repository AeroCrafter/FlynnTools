import Foundation

/// A check the user performs by hand. Prompts name the real buttons of the connected model.
struct GuidedStep: Identifiable {
    let id: String, lab: Section, title: String, prompt: String, look: String
    var needs = "The iPhone in your hand"
    static func all(for spec: PhoneSpec?) -> [GuidedStep] {
        let b = spec?.buttons ?? []
        var s: [GuidedStep] = [
            .init(id: "DSP-M01", lab: .display, title: "Dead and stuck pixels", prompt: "Open a pure black, then white, red, green and blue picture full screen. Hold the phone at reading distance.", look: "Any dot that keeps the same colour on every background."),
            .init(id: "DSP-M02", lab: .display, title: "Uniform brightness", prompt: "Show a plain grey picture full screen in a dim room.", look: "Patches, bands or a tint that stay in place when you turn the phone."),
            .init(id: "DSP-M03", lab: .display, title: "Burn-in", prompt: "Show a plain mid-grey picture. Compare where the status bar and keyboard usually sit.", look: "Faint ghost shapes of icons or keys."),
            .init(id: "DSP-M04", lab: .display, title: "Automatic brightness", prompt: "Turn on Auto-Brightness. Cover the top of the screen with your hand, then uncover it under a lamp.", look: "Brightness should drop, then rise smoothly."),
            .init(id: "DSP-M05", lab: .display, title: "Display seating", prompt: "Look along each edge of the glass under a bright light. Do not press on it.", look: "Glass standing proud of the frame, uneven gaps, or light leaking. Stop using the phone if the screen is lifting."),
            .init(id: "TCH-M01", lab: .touch, title: "Full screen touch", prompt: "Hold an app icon until icons jiggle, then drag it slowly over every part of the screen.", look: "The icon dropping at the same place each time."),
            .init(id: "TCH-M02", lab: .touch, title: "Edges and corners", prompt: "Open Notes, start a drawing and draw along all four edges and into each corner.", look: "Gaps in the line at the same place twice."),
            .init(id: "TCH-M03", lab: .touch, title: "Two fingers", prompt: "Open a photo. Pinch to zoom in, rotate and move it with two fingers.", look: "Jumping or losing one finger."),
            .init(id: "TCH-M04", lab: .touch, title: "Ghost touch", prompt: "Wipe the screen dry. Leave the phone unlocked on a table, unplugged, for one minute.", look: "Anything opening or scrolling by itself. Repeat while charging to rule out the charger."),
            .init(id: "AUD-M01", lab: .audio, title: "Bottom microphone", prompt: "Record ten seconds in Voice Memos, speaking normally. Play it back.", look: "Muffled, crackling or very quiet speech."),
            .init(id: "AUD-M02", lab: .audio, title: "Front microphone", prompt: "Record a short selfie video while speaking, then play it back.", look: "Your voice should be as clear as in Voice Memos."),
            .init(id: "AUD-M03", lab: .audio, title: "Rear microphone", prompt: "Record a short video with the rear camera while speaking from behind the phone.", look: "Muffled sound compared with the front."),
            .init(id: "AUD-M04", lab: .audio, title: "Both speakers", prompt: "Play music at half volume, phone on its side. Cover the bottom speaker, then the top one.", look: "Sound should come from both ends without buzzing."),
            .init(id: "AUD-M05", lab: .audio, title: "Volume buttons", prompt: "With music playing, press Volume up twice, then Volume down twice.", look: "Four clean steps, with no missed or double presses."),
            .init(id: "HAP-M01", lab: .haptics, title: "Vibration", prompt: "Open Settings, Sounds & Haptics, Haptics, and preview three patterns.", look: "Crisp taps. Rattling suggests a loose part."),
            .init(id: "HAP-M02", lab: .haptics, title: "Side button", prompt: "Press the Side button once to sleep, once to wake, then double-press it.", look: "Each press should click and respond."),
            .init(id: "CAM-M01", lab: .camera, title: "Focus, near and far", prompt: "In Camera at 1×, tap something about 30 cm away, then something across the room.", look: "Sharp focus within about a second, with no hunting or clicking."),
            .init(id: "CAM-M02", lab: .camera, title: "Corner sharpness", prompt: "Photograph a page of text flat on a wall in bright light, with every rear lens. Zoom in on the corners.", look: "One corner much softer than the opposite one, on two photos."),
            .init(id: "CAM-M03", lab: .camera, title: "Dust and marks", prompt: "Photograph a plain white wall with each lens. Wipe the lens and repeat.", look: "A mark in the same place after cleaning."),
            .init(id: "CAM-M04", lab: .camera, title: "Stabilisation", prompt: "Record ten seconds of video at 1× while standing still.", look: "Shaking, wobbling or buzzing from the camera."),
            .init(id: "CAM-M05", lab: .camera, title: "Flash", prompt: "Take a flash photo of something a metre away in a dim room.", look: "The flash should fire and light the photo evenly."),
            .init(id: "CAM-M06", lab: .camera, title: "Front camera level", prompt: "Lean the phone upright against a wall. In a selfie photo, line up a horizontal edge such as a shelf. Repeat with the phone turned the other way up.", look: "The same tilt relative to the phone both times. One photo alone cannot show a misaligned camera."),
            .init(id: "TDP-M01", lab: .trueDepth, title: "Face ID", prompt: "Lock the phone, then unlock by looking at it. Do this five times, including once at arm's length.", look: "Four or more successes. After a screen repair, failures need attention."),
            .init(id: "TDP-M02", lab: .trueDepth, title: "Face ID message", prompt: "Open Settings, Face ID & Passcode.", look: "Any message saying Face ID is unavailable or that a problem was found with the TrueDepth camera."),
            .init(id: "TDP-M03", lab: .trueDepth, title: "Portrait selfie", prompt: "Take a Portrait selfie against a busy background.", look: "The edges of your hair and ears should separate cleanly."),
            .init(id: "SEN-M01", lab: .sensors, title: "Level", prompt: "Open Measure, Level. Lay the phone on a flat surface, note the angle, then turn it half a circle.", look: "The two readings should match. A difference points to the surface, case or camera bump first."),
            .init(id: "SEN-M02", lab: .sensors, title: "Rotation", prompt: "Turn off Orientation Lock. Open a photo and turn the phone to each side.", look: "The photo should follow within a second, both ways."),
            .init(id: "SEN-M03", lab: .sensors, title: "Proximity", prompt: "Make a call, hold the phone to your ear, then move it away.", look: "The screen should go dark at your ear and return."),
            .init(id: "LOC-M01", lab: .location, title: "Position accuracy", prompt: "Outdoors under open sky, open Maps and wait 30 seconds.", look: "The blue dot should sit where you are, with a small accuracy circle."),
            .init(id: "LOC-M02", lab: .location, title: "Compass", prompt: "Away from metal and magnetic cases, open Compass and turn a full circle.", look: "Smooth movement that returns to the same heading."),
            .init(id: "PRF-M01", lab: .performance, title: "Smooth use", prompt: "Open five apps you use often and switch between them quickly.", look: "Freezing, crashing or the phone restarting."),
            .init(id: "PRF-M02", lab: .performance, title: "Heat under load", prompt: "Play a demanding game or record video for ten minutes without the case. Keep FlynnTools connected over Wi-Fi to graph the temperature.", look: "A temperature warning, or heat in one small spot."),
        ]
        if b.contains("Action button") { s.append(.init(id: "HAP-M03", lab: .haptics, title: "Action button", prompt: "Press and hold the Action button, above Volume up.", look: "The action chosen in Settings, Action Button, should run every time.")) }
        else if b.contains("Ring/Silent switch") { s.append(.init(id: "HAP-M04", lab: .haptics, title: "Ring/Silent switch", prompt: "Flick the switch above Volume up both ways, twice.", look: "A message on screen each time, and a tap when switching to silent.")) }
        if b.contains("Camera Control") { s.append(.init(id: "HAP-M05", lab: .haptics, title: "Camera Control", prompt: "Click Camera Control, on the lower right edge, to open Camera. Click again to take a photo, then press it lightly.", look: "The camera should open and take the photo. A light press shows a small menu if it is turned on.")) }
        if spec?.touchID == true {
            s.removeAll { $0.lab == .trueDepth }
            s.append(.init(id: "TID-M01", lab: .trueDepth, title: "Touch ID", prompt: "Lock the phone, then unlock it with your fingerprint. Do this five times.", look: "Four or more successes with a clean, dry finger."))
            if b.contains("Home button") { s.append(.init(id: "HAP-M06", lab: .haptics, title: "Home button", prompt: "Press the Home button once from an app, then twice quickly.", look: "Each press should click, return home, then show your open apps.")) }
        }
        if spec?.rear.contains(where: { $0.contains("variable aperture") }) == true { s.append(.init(id: "CAM-M07", lab: .camera, title: "Aperture", prompt: "In Camera, photograph a nearby object with a distant background at each aperture the Main camera offers.", look: "Background blur should reduce step by step. No change between steps, or odd-shaped highlights, needs attention.")) }
        return s
    }
}
