import Foundation
import RoyalVNCKit

public extension VNCConnection {
    /// Presses a shortcut on the mini, for example ⌘Space.
    func press(_ key: VNCKeyCode, with modifiers: [VNCKeyCode] = []) {
        modifiers.forEach(keyDown)
        keyDown(key)
        keyUp(key)
        modifiers.reversed().forEach(keyUp)
    }

    /// Types plain text on the mini. Returns false, typing nothing, if the text contains
    /// characters outside the basic Latin set (Korean, for instance).
    @discardableResult
    func type(_ text: String) -> Bool {
        var keys: [(key: VNCKeyCode, shift: Bool)] = []
        for character in text.replacingOccurrences(of: "\r\n", with: "\n") {
            if character == "\n" {
                keys.append((.return, false))
            } else if character == "\t" {
                keys.append((.tab, false))
            } else if let ascii = character.asciiValue, ascii >= 32, ascii < 127 {
                keys.append((VNCKeyCode(asciiCharacter: ascii), Self.needsShift(character)))
            } else {
                return false
            }
        }
        for item in keys { press(item.key, with: item.shift ? [.shift] : []) }
        return true
    }

    private static func needsShift(_ character: Character) -> Bool {
        character.isUppercase || "~!@#$%^&*()_+{}|:\"<>?".contains(character)
    }
}
