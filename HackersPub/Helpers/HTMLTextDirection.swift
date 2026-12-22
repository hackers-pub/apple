/// Finds the base direction of a paragraph from its first letter with a strong
/// direction, as the Unicode bidirectional algorithm does.
enum HTMLTextDirection {
    static func isRightToLeft(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            if isRightToLeftLetter(scalar) { return true }
            if scalar.properties.isAlphabetic { return false }
        }
        return false
    }

    private static func isRightToLeftLetter(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.value == 0x200F { return true } // right-to-left mark
        guard scalar.properties.isAlphabetic else { return false }
        return switch scalar.value {
        case 0x0590 ... 0x08FF, 0xFB1D ... 0xFDFF, 0xFE70 ... 0xFEFF, 0x10800 ... 0x10FFF, 0x1E800 ... 0x1EFFF:
            true
        default:
            false
        }
    }
}
