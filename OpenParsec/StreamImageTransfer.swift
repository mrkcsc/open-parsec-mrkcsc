import AppIntents
import ImageIO
import ParsecSDK
import PhotosUI
import UIKit
import UniformTypeIdentifiers

@available(iOS 16.0, *)
struct GetOpenParsecImage: AppIntent {
	static let title: LocalizedStringResource = "Get OpenParsec Image"
	static let description = IntentDescription("Use Shortcut Input for Transfer, then pass the image to Tailscale’s Send File action.")

	@Parameter(title: "Transfer") var transfer: String

	@MainActor
	func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
		guard let image = StreamImageTransfer.takeImage(transfer) else {
			throw TransferError.expired
		}
		return .result(value: IntentFile(fileURL: image.file, type: image.type))
	}

	private enum TransferError: LocalizedError {
		case expired
		var errorDescription: String? { "Choose an image in OpenParsec and try again." }
	}
}

private final class TransferImage {
	let file: URL
	let type: UTType

	init?(_ data: Data) {
		guard let source = CGImageSourceCreateWithData(data as CFData, nil),
			  CGImageSourceGetCount(source) > 0, let identifier = CGImageSourceGetType(source),
			  let type = UTType(identifier as String), type.conforms(to: .image),
			  let ext = type.preferredFilenameExtension else { return nil }
		// Tailscale's Send File action needs a file URL that remains valid until the shortcut returns.
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("OpenParsec-\(UUID().uuidString.prefix(8)).\(ext)")
		do {
			try data.write(to: url, options: [.atomic, .completeFileProtection])
		} catch { return nil }
		file = url
		self.type = type
	}

	deinit { try? FileManager.default.removeItem(at: file) }
}

@MainActor
final class StreamImageTransfer: NSObject, PHPickerViewControllerDelegate {
	private weak var controller: ParsecViewController?
	private let service: ParsecService
	private static weak var active: StreamImageTransfer?
	private var request: TaildropRequest?
	private var image: TransferImage?
	private var issued = false
	private var generation: Int?
	private var route: TaildropRoute?
	private var restoreKeyboard = false

	init(controller: ParsecViewController, service: ParsecService) {
		self.controller = controller
		self.service = service
	}

	private var sameSession: Bool {
		let manager = ParsecBackgroundManager.shared
		return controller?.viewIfLoaded?.window != nil && manager.hasActiveConnection &&
			!manager.isMarkedForReconnect && !DataManager.model.isBlocked &&
			service === CParsec.parsecImpl && generation == service.connectionGeneration &&
			route?.peerID == manager.lastPeerId
	}

	@objc func choosePhoto() {
		guard begin(), let controller else { return }
		var config = PHPickerConfiguration()
		config.filter = .images
		config.selectionLimit = 1
		config.preferredAssetRepresentationMode = .current
		let picker = PHPickerViewController(configuration: config)
		picker.delegate = self
		controller.present(picker, animated: true)
	}

	func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
		picker.dismiss(animated: true) { [weak self] in
			guard let provider = results.first?.itemProvider else { self?.finish(); return }
			self?.load(provider)
		}
	}

	func pasteImage(_ provider: NSItemProvider) {
		guard begin() else { return }
		load(provider)
	}

	private func begin() -> Bool {
		guard generation == nil, let controller, !controller.keysPaused, controller.presentedViewController == nil,
			  let peer = ParsecBackgroundManager.shared.lastPeerId, !peer.isEmpty,
			  UIApplication.shared.applicationState == .active, service.getStatus() == PARSEC_OK else { return false }
		route = TaildropRoute(peerID: peer)
		generation = service.connectionGeneration
		guard sameSession else { finish(); return false }
		restoreKeyboard = controller.streamTextInput.isFirstResponder
		if restoreKeyboard { controller.setKeyboardVisible(false) }
		controller.keysPaused = true
		return true
	}

	private func load(_ provider: NSItemProvider) {
		guard sameSession, let identifier = provider.registeredTypeIdentifiers.first(where: {
			UTType($0)?.conforms(to: .image) == true
		}) else { finish(); return }
		provider.loadDataRepresentation(forTypeIdentifier: identifier) { [weak self] data, _ in
			let image = data.flatMap(TransferImage.init)
			DispatchQueue.main.async {
				guard let self else { return }
				guard self.sameSession, UIApplication.shared.applicationState == .active else { self.finish(); return }
				guard let image else {
					self.problem("Couldn’t read that image. Try another photo or copy it again.")
					return
				}
				self.image = image
				if #available(iOS 16.0, *), let shortcut = self.route?.destination {
					self.run(shortcut)
				} else {
					self.share(image)
				}
			}
		}
	}

	private func share(_ image: TransferImage) {
		guard sameSession, let controller else { finish(); return }
		let sheet = UIActivityViewController(activityItems: [image.file], applicationActivities: nil)
		if let popover = sheet.popoverPresentationController {
			popover.sourceView = controller.view
			popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 1, height: 1)
			popover.permittedArrowDirections = []
		}
		sheet.completionWithItemsHandler = { [weak self] _, _, _, _ in
			self?.finish()
		}
		controller.present(sheet, animated: true)
	}

	private func run(_ shortcut: String) {
		guard let bundle = Bundle.main.bundleIdentifier else { finish(); return }
		let request = TaildropRequest(shortcut: shortcut, scheme: bundle.lowercased() + ".taildrop")
		guard let url = request.url else { problem("Check your Taildrop shortcut name."); return }
		self.request = request
		Self.active = self
		UIApplication.shared.open(url) { [weak self] opened in
			guard let self, self.request?.id == request.id else { return }
			if !opened { self.problem("Couldn’t open Shortcuts.") }
		}
		DispatchQueue.main.asyncAfter(deadline: .now() + 120) { [weak self] in
			if self?.request?.id == request.id { self?.finish() }
		}
	}

	fileprivate static func takeImage(_ transfer: String) -> TransferImage? {
		guard let active, let request = active.request, transfer == request.id.uuidString,
			  !active.issued, active.sameSession else { return nil }
		active.issued = true
		return active.image
	}

	static func returned(from url: URL) {
		guard let active, let outcome = active.request?.outcome(for: url) else { return }
		if outcome == .error || (outcome == .success && !active.issued) {
			active.problem("Open Tailscale and check the shortcut in the session menu. You can also choose Tailscale from Share.")
		} else {
			active.finish()
		}
	}

	static func resumed() {
		// Switching back by hand can skip the Shortcuts callback.
		guard let active, let id = active.request?.id else { return }
		DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak active] in
			if active?.request?.id == id { active?.finish() }
		}
	}

	private func problem(_ message: String) {
		request = nil
		if Self.active === self { Self.active = nil }
		guard sameSession, let controller else { finish(); return }
		let alert = UIAlertController(title: "Image transfer", message: message, preferredStyle: .alert)
		if let image {
			alert.addAction(UIAlertAction(title: "Share Image…", style: .default) { [weak self] _ in
				self?.share(image)
			})
		}
		alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in self?.finish() })
		controller.present(alert, animated: true)
	}

	private func finish() {
		let reopen = restoreKeyboard && sameSession
		if Self.active === self { Self.active = nil }
		generation = nil
		request = nil
		image = nil
		issued = false
		restoreKeyboard = false
		controller?.keysPaused = false
		if reopen { controller?.setKeyboardVisible(true) }
	}

	@objc func configure() {
		guard begin(), let controller, let route else { return }
		let host = ParsecBackgroundManager.shared.lastHostname ?? "this host"
		let prompt = UIAlertController(title: "Taildrop",
			message: "Leave blank to use the default. Device Picker requires “\(TaildropRoute.pickerName)” with Ask Each Time.",
			preferredStyle: .alert)
		prompt.addTextField {
			$0.placeholder = "Shortcut for \(host)"
			$0.text = route.shortcut
			$0.autocorrectionType = .no
		}
		prompt.addAction(UIAlertAction(title: "Save for This Host", style: .default) { [weak self, weak prompt] _ in
			if let name = prompt?.textFields?.first?.text { route.shortcut = name }
			self?.finish()
		})
		let toggleTitle = route.usesPicker ? "Default to Share Sheet" : "Default to Device Picker"
		prompt.addAction(UIAlertAction(title: toggleTitle, style: .default) { [weak self] _ in
			route.usesPicker.toggle()
			self?.finish()
		})
		prompt.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in self?.finish() })
		controller.present(prompt, animated: true)
	}
}
