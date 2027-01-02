import SwiftUI
import UIKit

private final class KeyboardBarButton: UIButton {
	private let highlight = UIView()
	override var isHighlighted: Bool { didSet { updateBackground() } }
	override var isSelected: Bool { didSet { updateBackground() } }

	private func updateBackground() {
		highlight.isHidden = !isHighlighted && !isSelected
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		highlight.frame = bounds.insetBy(dx: 1, dy: 4)
	}

	init(title: String? = nil, symbol: String? = nil, label: String? = nil) {
		super.init(frame: .zero)
		tintColor = .white
		highlight.isUserInteractionEnabled = false
		highlight.backgroundColor = UIColor.white.withAlphaComponent(0.18)
		highlight.layer.cornerRadius = 10
		highlight.layer.cornerCurve = .continuous
		highlight.isHidden = true
		insertSubview(highlight, at: 0)
		if let symbol {
			setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
		}
		if let title {
			setTitle(title, for: .normal)
			setTitleColor(.white, for: .normal)
			titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
		}
		if let label { accessibilityLabel = localizedString(label) }
	}

	required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class StreamKeyboardBar: UIView, UIScrollViewDelegate {
	private weak var controller: ParsecViewController?
	private let panel = UIView()
	private let row = UIStackView()
	private let extraKeys = UIScrollView()
	private let keys = UIStackView()
	private let pageIndicator = UIPageControl()
	private var modifiers: [String: UIButton] = [:]
	private var repeatTimer: Timer?
	private weak var repeatingKey: UIButton?
	let panHandle = UIImageView(image: UIImage(systemName: "arrow.up.and.down"))

	// Keep the accessory height stable so expanding the keys doesn't reload the keyboard.
	var clearBand: CGFloat { extraKeys.isHidden ? max(0, bounds.height - 48) : 0 }

	init(controller: ParsecViewController) {
		self.controller = controller
		super.init(frame: CGRect(x: 0, y: 0, width: controller.view.bounds.width, height: 94))
		autoresizingMask = [.flexibleWidth]
		panel.backgroundColor = UIColor(Color.streamInk).withAlphaComponent(0.97)
		panel.layer.cornerRadius = 16
		panel.layer.cornerCurve = .continuous
		panel.layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor
		panel.layer.borderWidth = 1
		addSubview(panel)
		panel.addSubview(row)
		panel.addSubview(extraKeys)
		row.distribution = .fillEqually
		row.semanticContentAttribute = .spatial

		panHandle.contentMode = .center
		panHandle.tintColor = .white
		panHandle.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
		panHandle.isUserInteractionEnabled = true
		panHandle.isAccessibilityElement = true
		panHandle.addGestureRecognizer(UIPanGestureRecognizer(target: controller, action: #selector(controller.handlePanHandle(_:))))
		let reset = UITapGestureRecognizer(target: controller, action: #selector(controller.handlePanHandleDoubleTap(_:)))
		reset.numberOfTapsRequired = 2
		panHandle.addGestureRecognizer(reset)
		row.addArrangedSubview(panHandle)

		let copy = KeyboardBarButton(symbol: "doc.on.doc", label: "Copy selected text from host")
		copy.addTarget(controller.clipboard, action: #selector(StreamClipboardController.copySelection), for: .touchUpInside)
		row.addArrangedSubview(copy)
		row.addArrangedSubview(controller.clipboard.makePasteControl(iconOnly: true))
		let photo = KeyboardBarButton(symbol: "photo", label: "Send photo")
		photo.addTarget(controller.clipboard.images, action: #selector(StreamImageTransfer.choosePhoto), for: .touchUpInside)
		row.addArrangedSubview(photo)

		for direction in ["left", "up", "down", "right"] {
			let key = direction.uppercased()
			let button = KeyboardBarButton(symbol: "arrow." + direction, label: direction.capitalized + " arrow")
			button.addAction(UIAction { [weak self] _ in self?.sendKey(key) }, for: .primaryActionTriggered)
			// Touches start on contact. VoiceOver and keyboard activation use the same primary action.
			let hold = UILongPressGestureRecognizer(target: self, action: #selector(holdArrow(_:)))
			hold.minimumPressDuration = 0
			button.addGestureRecognizer(hold)
			row.addArrangedSubview(button)
		}

		let more = KeyboardBarButton(symbol: "ellipsis.circle", label: "Show more keys")
		more.addTarget(self, action: #selector(toggleExtraKeys(_:)), for: .touchUpInside)
		row.addArrangedSubview(more)
		let done = KeyboardBarButton(symbol: "keyboard.chevron.compact.down", label: "Hide keyboard")
		done.addTarget(controller, action: #selector(controller.doneTapped), for: .touchUpInside)
		row.addArrangedSubview(done)
		configureExtraKeys()
	}

	required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

	override func layoutSubviews() {
		super.layoutSubviews()
		panel.frame = bounds.inset(by: UIEdgeInsets(top: clearBand, left: safeAreaInsets.left + 6,
			bottom: 4, right: safeAreaInsets.right + 6))
		let width = max(0, panel.bounds.width - 8)
		row.frame = CGRect(x: 4, y: panel.bounds.height - 44, width: width, height: 44)
		extraKeys.frame = CGRect(x: 4, y: 1, width: width, height: 44)
		// Keep navigation, editing and function keys in complete groups when paging.
		let pages: CGFloat = width >= 1200 ? 1 : (width >= 600 ? 2 : 4)
		keys.frame = CGRect(x: 0, y: 0, width: width * pages, height: 44)
		extraKeys.contentSize = keys.bounds.size
		pageIndicator.numberOfPages = Int(pages)
		pageIndicator.isHidden = extraKeys.isHidden || pages == 1
		pageIndicator.center = CGPoint(x: panel.bounds.midX, y: extraKeys.frame.maxY)
	}

	func scrollViewDidScroll(_ scrollView: UIScrollView) {
		guard scrollView.bounds.width > 0 else { return }
		pageIndicator.currentPage = Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded())
	}

	override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
		panel.frame.contains(point)
	}

	private func configureExtraKeys() {
		extraKeys.isHidden = true
		extraKeys.isPagingEnabled = true
		extraKeys.showsHorizontalScrollIndicator = false
		extraKeys.delegate = self
		keys.distribution = .fillEqually
		extraKeys.addSubview(keys)
		pageIndicator.isUserInteractionEnabled = false
		pageIndicator.accessibilityElementsHidden = true
		pageIndicator.overrideUserInterfaceStyle = .dark
		pageIndicator.bounds.size = CGSize(width: 110, height: 32)
		pageIndicator.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
		panel.addSubview(pageIndicator)

		func addKey(_ title: String, _ key: String, label: String? = nil, modifier: Bool = false) {
			let button = KeyboardBarButton(title: title, label: label)
			if modifier { modifiers[key] = button }
			button.addAction(UIAction { [weak self] _ in self?.sendKey(key) }, for: .primaryActionTriggered)
			keys.addArrangedSubview(button)
		}

		addKey("Esc", "UIKeyInputEscape", label: "Escape")
		addKey("Tab", "TAB")
		addKey("Shift", "SHIFT", modifier: true)
		addKey("Ctrl", "CONTROL", label: "Control", modifier: true)
		addKey("Alt", "LALT", modifier: true)
		addKey("Cmd", "LGUI", label: "Command", modifier: true)
		addKey("Del", "DELETE", label: "Forward delete")
		addKey("Home", "HOME")
		addKey("End", "END")
		addKey("PgUp", "PAGEUP", label: "Page up")
		addKey("PgDn", "PAGEDOWN", label: "Page down")
		addKey("Ins", "INSERT", label: "Insert")
		for number in 1...12 { addKey("F\(number)", "F\(number)") }
	}

	@objc private func toggleExtraKeys(_ sender: UIButton) {
		extraKeys.isHidden.toggle()
		sender.isSelected = !extraKeys.isHidden
		sender.accessibilityLabel = localizedString(extraKeys.isHidden ? "Show more keys" : "Hide extra keys")
		setNeedsLayout()
		controller?.updateKeyboardViewport()
		if extraKeys.isHidden {
			releaseKeys(sendToHost: true)
		} else {
			extraKeys.setContentOffset(.zero, animated: false)
		}
	}

	func isModifierHeld(_ key: String) -> Bool {
		modifiers[key]?.isSelected == true
	}

	private func sendKey(_ key: String) {
		guard let controller, controller.acceptsSoftwareInput else {
			stopRepeating()
			return
		}
		controller.streamTextInput.resetContext()
		if let button = modifiers[key] {
			button.isSelected.toggle()
			CParsec.sendVirtualKeyboardInput(text: key, isOn: button.isSelected)
		} else {
			CParsec.sendVirtualKeyboardInput(text: key)
		}
	}

	@objc private func holdArrow(_ gesture: UILongPressGestureRecognizer) {
		guard let button = gesture.view as? UIButton else { return }
		switch gesture.state {
		case .began:
			stopRepeating()
			repeatingKey = button
			button.isHighlighted = true
			let timer = Timer(fire: Date(timeIntervalSinceNow: 0.4), interval: 0.075, repeats: true) { [weak button] timer in
				guard let button, button.window != nil else { timer.invalidate(); return }
				button.sendActions(for: .primaryActionTriggered)
			}
			repeatTimer = timer
			RunLoop.main.add(timer, forMode: .common)
			button.sendActions(for: .primaryActionTriggered)
		case .changed where button.bounds.contains(gesture.location(in: button)):
			break
		default:
			if button === repeatingKey { stopRepeating() }
		}
	}

	private func stopRepeating() {
		repeatTimer?.invalidate()
		repeatTimer = nil
		repeatingKey?.isHighlighted = false
		repeatingKey = nil
	}

	func releaseKeys(sendToHost: Bool) {
		stopRepeating()
		for (key, button) in modifiers where button.isSelected {
			button.isSelected = false
			if sendToHost { CParsec.sendVirtualKeyboardInput(text: key, isOn: false) }
		}
	}
}
