import UIKit

/// UIKit needs a native editing surface for dictation and marked text. The stream
/// draws the actual field and caret, and owns all touches above this view.
final class StreamTextInput: UITextView, UITextViewDelegate {
	private weak var controller: ParsecViewController?
	private var buffer = StreamTextBuffer()

	init(controller: ParsecViewController) {
		self.controller = controller
		super.init(frame: CGRect(x: 0, y: 0, width: 48, height: 40), textContainer: nil)
		delegate = self
		backgroundColor = .clear
		textColor = .clear
		tintColor = .clear
		isAccessibilityElement = false
		accessibilityElementsHidden = true
		autocorrectionType = .no
		autocapitalizationType = .none
		spellCheckingType = .no
		smartQuotesType = .no
		smartDashesType = .no
		smartInsertDeleteType = .no
		if #available(iOS 17.0, *) { inlinePredictionType = .no }
	}

	required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

	override var undoManager: UndoManager? { nil }

	func resetContext() {
		buffer = StreamTextBuffer()
		if textStorage.length > 0 { text = "" }
	}

	func textViewDidChange(_ textView: UITextView) {
		guard controller?.acceptsSoftwareInput == true else {
			resetContext()
			return
		}
		let keys = buffer.update(textStorage.string, marked: markedTextRange != nil)
		for key in keys {
			CParsec.sendVirtualKeyboardInput(text: key, delayRelease: keys.count == 1)
		}
		if markedTextRange == nil && textStorage.length > 512 { resetContext() }
	}

	override func unmarkText() {
		super.unmarkText()
		// Committing marked text can leave the string unchanged.
		textViewDidChange(self)
	}

	override func insertDictationResult(_ dictationResult: [UIDictationPhrase]) {
		guard controller?.acceptsSoftwareInput == true else { return }
		let phrase = dictationResult.map(\.text).joined()
		if !phrase.isEmpty { super.insertText(phrase) }
	}

	override func insertText(_ text: String) {
		guard text == "\n", markedTextRange == nil else {
			super.insertText(text)
			return
		}
		if controller?.acceptsSoftwareInput == true { CParsec.sendVirtualKeyboardInput(text: "ENTER") }
		resetContext()
	}

	override func deleteBackward() {
		if textStorage.length == 0 && markedTextRange == nil {
			if controller?.acceptsSoftwareInput == true { CParsec.sendVirtualKeyboardInput(text: "BACKSPACE") }
		} else {
			super.deleteBackward()
		}
	}

	func textViewDidEndEditing(_ textView: UITextView) {
		resetContext()
		controller?.softwareKeyboardDidClose()
	}

	// Route physical keys directly so UIKit cannot also edit the local text.
	override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
		controller?.pressesBegan(presses, with: event)
	}

	override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
		controller?.pressesEnded(presses, with: event)
	}

	override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
		controller?.pressesCancelled(presses, with: event)
	}
}
