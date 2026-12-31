import XCTest
@testable import OpenParsecKeyboard

final class StreamTextBufferTests: XCTestCase {
	func testWholePhraseUsesLiteralKeysIncludingRepeatsAndCase() {
		var buffer = StreamTextBuffer()
		let phrase = "Hello, Duo! 100%."
		XCTAssertEqual(buffer.update(phrase, marked: false), phrase.map(String.init))
		XCTAssertEqual(buffer.update(phrase, marked: false), [])
		XCTAssertEqual(buffer.update(phrase + " OK", marked: false), [" ", "O", "K"])
	}

	func testCommandNamesAreNotSpecialKeys() {
		for word in ["BACKSPACE", "ENTER", "LGUI", "TAB", "F1"] {
			var buffer = StreamTextBuffer()
			XCTAssertEqual(buffer.update(word, marked: false), word.map(String.init))
		}
	}

	func testComposingAndCancellingDoesNotForwardProvisionalWords() {
		var buffer = StreamTextBuffer()
		XCTAssertEqual(buffer.update("I ", marked: false), ["I", " "])
		XCTAssertEqual(buffer.update("I sea", marked: true), [])
		XCTAssertEqual(buffer.update("I see", marked: true), [])
		XCTAssertEqual(buffer.update("I see", marked: false), ["s", "e", "e"])
		XCTAssertEqual(buffer.update("I see more", marked: true), [])
		XCTAssertEqual(buffer.update("I see", marked: false), [])
	}

	func testDictationRevisionsOnlyReplaceTheChangedSuffix() {
		var buffer = StreamTextBuffer()
		_ = buffer.update("Meet at ten", marked: false)
		XCTAssertEqual(buffer.update("Meet at two.", marked: false),
			["BACKSPACE", "BACKSPACE", "w", "o", "."])
		XCTAssertEqual(buffer.update("Meet at two", marked: false), ["BACKSPACE"])
	}

	func testDictatedPunctuationAndEmbeddedNewlinesBecomePrintableKeys() {
		var buffer = StreamTextBuffer()
		let text = "“Let’s… go” — ＯＫ！\nNext"
		XCTAssertEqual(buffer.update(text, marked: false), "\"Let's... go\" - OK! Next".map(String.init))
	}

	func testUnsentCharactersCannotDeleteHostText() {
		var buffer = StreamTextBuffer()
		XCTAssertEqual(buffer.update("Go👋\u{fffc}", marked: false), ["G", "o"])
		XCTAssertEqual(buffer.update("Go", marked: false), [])
		XCTAssertEqual(buffer.update("", marked: false), ["BACKSPACE", "BACKSPACE"])
		XCTAssertEqual(buffer.update("", marked: false), [])
	}
}
