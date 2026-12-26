import Carbon
import RoyalVNCKit

/// Turns a physical key into the key the mini should press.
///
/// Letters are read through the Latin keyboard layout even while the Korean (or any other)
/// input source is active on this Mac. The mini then receives the plain key and applies
/// its own input source, exactly as if its own keyboard had been used.
public enum KeyTranslator {
    /// Must be called on the main thread (a requirement of the system keyboard API).
    public static func key(forKeyCode keyCode: UInt16, shift: Bool, capsLock: Bool) -> VNCKeyCode? {
        if let special = VNCKeyCode.from(cgKeyCode: keyCode) { return special }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var modifiers: UInt32 = 0
        if shift { modifiers |= UInt32(shiftKey) }
        if capsLock { modifiers |= UInt32(alphaLock) }
        var deadKeys: UInt32 = 0
        var characters = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = data.withUnsafeBytes { bytes -> OSStatus in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDown), (modifiers >> 8) & 0xFF,
                                  UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
                                  &deadKeys, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0,
              let character = String(utf16CodeUnits: characters, count: length).first
        else { return nil }
        return VNCKeyCode.withCharacter(character).first
    }
}
