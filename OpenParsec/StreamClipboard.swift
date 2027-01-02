import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ParsecSDK

final class StreamClipboardController: UIResponder, ObservableObject {
	let images: StreamImageTransfer
	@Published private(set) var message: String?
	@Published private(set) var isPasting = false
	@Published var usesCommand: Bool {
		didSet { UserDefaults.standard.set(usesCommand, forKey: "clipboardUsesCommand") }
	}
	private let service: ParsecService
	private let shortcut: (ParsecKeycode, Bool) -> Void
	private var backgroundObserver: NSObjectProtocol?
	private var pasteRequest = UUID()

	init(controller: ParsecViewController, service: ParsecService, shortcut: @escaping (ParsecKeycode, Bool) -> Void) {
		images = StreamImageTransfer(controller: controller, service: service)
		self.service = service
		self.shortcut = shortcut
		usesCommand = UserDefaults.standard.object(forKey: "clipboardUsesCommand") as? Bool ?? true
		super.init()
		pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers:
			[UTType.image.identifier] + NSString.readableTypeIdentifiersForItemProvider)
		backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification,
			object: nil, queue: .main) { [weak self] _ in
			self?.pasteRequest = UUID()
			self?.isPasting = false
		}
	}

	deinit {
		if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
	}

	private var isActive: Bool {
		UIApplication.shared.applicationState == .active && CParsec.parsecImpl === service &&
			service.getStatus() == PARSEC_OK && !DataManager.model.isBlocked
	}

	func receive(_ text: String) -> Bool {
		guard isActive, !text.isEmpty else { return false }
		// Universal Clipboard could otherwise echo this text to the host.
		UIPasteboard.general.setItems([["public.utf8-plain-text": text]], options: [.localOnly: true])
		message = "Copied from host"
		return true
	}

	@objc func copySelection() {
		guard !isPasting else { return }
		guard isActive else { message = "Connect to the host to copy text."; return }
		message = "Copy requested"
		shortcut(KEY_C, usesCommand)
	}

	override func canPaste(_ itemProviders: [NSItemProvider]) -> Bool {
		!isPasting && itemProviders.contains {
			$0.hasItemConformingToTypeIdentifier(UTType.image.identifier) || $0.canLoadObject(ofClass: NSString.self)
		}
	}

	override func paste(itemProviders: [NSItemProvider]) {
		guard !isPasting, isActive else { return }
		if let image = itemProviders.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }) {
			images.pasteImage(image)
			return
		}
		guard let provider = itemProviders.first(where: { $0.canLoadObject(ofClass: NSString.self) }) else { return }
		let generation = service.connectionGeneration
		let request = UUID()
		pasteRequest = request
		isPasting = true
		message = nil
		provider.loadObject(ofClass: NSString.self) { [weak self] object, error in
			DispatchQueue.main.async {
				guard let self, self.pasteRequest == request else { return }
				guard error == nil, let text = object as? String else {
					self.isPasting = false
					self.message = "Could not read clipboard text."
					return
				}
				self.send(text, generation: generation, request: request)
			}
		}
	}

	override func paste(_ sender: Any?) {
		guard !isPasting, isActive else { return }
		if UIPasteboard.general.hasImages {
			paste(itemProviders: UIPasteboard.general.itemProviders)
			return
		}
		guard let text = UIPasteboard.general.string else { message = "Copy text or an image first."; return }
		pasteRequest = UUID()
		isPasting = true
		send(text, generation: service.connectionGeneration, request: pasteRequest)
	}

	private func send(_ text: String, generation: Int, request: UUID) {
		guard isActive, generation == service.connectionGeneration else {
			isPasting = false
			message = "Connection changed. Tap Paste again."
			return
		}
		if let error = ClipboardText.validationError(text) {
			isPasting = false
			message = error
			return
		}
		guard !text.isEmpty else { isPasting = false; message = "Copy some text first."; return }
		guard service.sendUserData(type: .clipboard, message: Data(text.utf8)) == PARSEC_OK else {
			isPasting = false
			message = "Could not send the clipboard. Try again."
			return
		}
		let command = usesCommand
		// Clipboard updates and keyboard input take separate paths through the host.
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
			guard let self, self.pasteRequest == request else { return }
			self.isPasting = false
			guard self.isActive, generation == self.service.connectionGeneration else {
				self.message = "Connection changed. Tap Paste again."
				return
			}
			self.shortcut(KEY_V, command)
			self.message = "Paste sent"
		}
	}

	func makePasteControl(iconOnly: Bool = false) -> UIView {
		if #available(iOS 16.0, *) {
			let config = UIPasteControl.Configuration()
			config.displayMode = iconOnly ? .iconOnly : .iconAndLabel
			config.baseForegroundColor = .white
			config.baseBackgroundColor = iconOnly ? .clear : UIColor.black.withAlphaComponent(0.8)
			config.cornerRadius = 8
			let control = UIPasteControl(configuration: config)
			control.target = self
			control.accessibilityHint = localizedString("Paste text into the host or send a copied image as a file")
			return control
		}
		let button = UIButton(type: .system)
		if iconOnly {
			button.setImage(UIImage(systemName: "doc.on.clipboard"), for: .normal)
			button.tintColor = .white
			button.accessibilityLabel = localizedString("Paste")
		} else {
			button.setTitle(localizedString("Paste"), for: .normal)
			button.setTitleColor(.white, for: .normal)
		}
		button.addTarget(self, action: #selector(paste(_:)), for: .touchUpInside)
		return button
	}
}

struct StreamClipboardControls: View {
	@ObservedObject var clipboard: StreamClipboardController
	let enabled: Bool

	var body: some View {
		VStack(spacing: 4) {
			HStack(spacing: 4) {
				Button(action: clipboard.copySelection) {
					Label("Copy", systemImage: "doc.on.doc")
						.font(.system(size: 14, weight: .medium))
						.frame(maxWidth: .infinity, minHeight: 44)
				}
				.accessibilityLabel("Copy selected text from host")
				StreamPasteButton(clipboard: clipboard)
					.frame(width: 90, height: 44)
			}
			.disabled(!enabled || clipboard.isPasting)
			Menu {
				Button("Mac (⌘C / ⌘V)") { clipboard.usesCommand = true }
				Button("Windows / Linux (Ctrl+C / Ctrl+V)") { clipboard.usesCommand = false }
			} label: {
				Text("Shortcuts: \(clipboard.usesCommand ? "Mac ⌘" : "Ctrl")")
					.font(.caption)
					.frame(maxWidth: .infinity, minHeight: 32)
			}
			if let message = clipboard.message {
				Text(localizedString(message))
					.font(.caption2)
					.multilineTextAlignment(.center)
					.fixedSize(horizontal: false, vertical: true)
			}
		}
		.padding(.horizontal, 6)
		.padding(.bottom, 6)
	}
}

private struct StreamPasteButton: UIViewRepresentable {
	let clipboard: StreamClipboardController
	func makeUIView(context: Context) -> UIView { clipboard.makePasteControl() }
	func updateUIView(_ uiView: UIView, context: Context) {
		uiView.isUserInteractionEnabled = context.environment.isEnabled
	}
}
