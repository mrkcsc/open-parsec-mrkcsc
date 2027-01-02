import UIKit
import ParsecSDK

// Mirrors text between UIPasteboard and the host over user data ID 7, which the stock host
// handles in both directions when its app_copy_paste setting allows it.
final class ClipboardSync {
	static let shared = ClipboardSync()

	weak var receiver: StreamClipboardController?
	private let pollInterval: TimeInterval = 1
	private var timer: Timer?

	// Persisted so a copy made before launching the app still reaches the host, while an
	// unchanged pasteboard does not overwrite the host clipboard on every connection.
	private var lastChangeCount = UserDefaults.standard.integer(forKey: "lastClipboardChangeCount") {
		didSet { UserDefaults.standard.set(lastChangeCount, forKey: "lastClipboardChangeCount") }
	}

	func start() {
		stop()
		// Polling because UIPasteboard.changedNotification misses copies made in other apps.
		timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
			self?.sendIfChanged()
		}
		sendIfChanged()
	}

	func stop() {
		timer?.invalidate()
		timer = nil
	}

	@MainActor
	func receive(_ text: String) {
		guard receiver?.receive(text) == true else { return }
		// A host copy must not be sent straight back by the next poll.
		lastChangeCount = UIPasteboard.general.changeCount
	}

	private func sendIfChanged() {
		guard SettingsHandler.clipboardSync, !DataManager.model.isBlocked else { return }
		let pasteboard = UIPasteboard.general
		guard pasteboard.changeCount != lastChangeCount,
			UIApplication.shared.applicationState == .active,
			CParsec.getStatus() == PARSEC_OK else { return }

		// Mark it seen before reading, so a declined paste prompt is not repeated every poll.
		lastChangeCount = pasteboard.changeCount
		guard !pasteboard.hasImages, pasteboard.hasStrings, let text = pasteboard.string else { return }

		guard ClipboardText.validationError(text) == nil else { return }
		CParsec.sendUserData(type: .clipboard, message: Data(text.utf8))
	}
}
