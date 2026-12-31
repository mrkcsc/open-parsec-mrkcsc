import Foundation

/// The host has a keyboard cursor, while iOS can revise an entire dictated phrase.
/// Track only the text represented by the keystrokes we have sent at this cursor.
struct StreamTextBuffer {
	private var sent = ""

	mutating func update(_ text: String, marked: Bool) -> [String] {
		guard !marked else { return [] }
		let next = Self.keyboardText(text)
		let prefix = zip(sent, next).prefix { $0 == $1 }.count
		var keys = Array(repeating: "BACKSPACE", count: sent.count - prefix)
		keys.append(contentsOf: next.dropFirst(prefix).map(String.init))
		sent = next
		return keys
	}

	private static func keyboardText(_ text: String) -> String {
		var result = ""
		for character in text.folding(options: .widthInsensitive, locale: nil) {
			switch character {
			case "‘", "’": result.append("'")
			case "“", "”": result.append("\"")
			case "–", "—", "‑": result.append("-")
			case "…": result.append("...")
			case _ where character.isWhitespace: result.append(" ")
			case "ñ", "Ñ": result.append(character)
			default:
				if let code = character.asciiValue, (32...126).contains(code) {
					result.append(character)
				}
			}
		}
		return result
	}
}
