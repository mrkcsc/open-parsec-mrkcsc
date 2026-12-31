import UIKit
import ParsecSDK

final class StreamInputState {
	let hostID: String?
	let store = HostViewportStore()
	var pendingViewport: SavedViewport?
	var viewportStreamSize: CGSize?
	var viewportScaling = SettingsHandler.videoScaling
	var viewportHasAppeared = false
	var preserveRestoredViewport = false

	var pendingDirectPress: DispatchWorkItem?
	var directPressActive = false
	var directTouchWasPressed = false
	var twoFingerGesture: TwoFingerGesture?
	var threeFingerGesture: ThreeFingerPanGesture?
	var threeFingerDidMove = false

	var keyboardFrameInScreen = CGRect.null
	var keyboardViewportShift: CGFloat = 0
	var lastTapContentPoint: CGPoint?
	var autoKeyboardTimer: Timer?
	var autoKeyboardTrigger = AutoKeyboardTrigger()
	var physicalControlKeys = Set<UIKeyboardHIDUsage>()
	var physicalCommandKeys = Set<UIKeyboardHIDUsage>()

	init(hostID: String?) {
		self.hostID = hostID
		if let hostID, SettingsHandler.zoomEnabled {
			pendingViewport = store.load(for: hostID)
			preserveRestoredViewport = pendingViewport != nil
		}
	}
}

extension ParsecViewController {
	// MARK: - Saved viewport

	func prepareViewportForResize() {
		streamInput.pendingViewport = streamInput.pendingViewport ?? currentViewport()
		streamInput.keyboardViewportShift = 0
		scrollView.contentInset = .zero
	}

	func updateViewportStreamSize(_ size: CGSize) {
		guard size.width > 0, size.height > 0 else { return }
		let scaling = SettingsHandler.videoScaling
		guard size != streamInput.viewportStreamSize || scaling != streamInput.viewportScaling ||
			streamInput.pendingViewport != nil else { return }
		if streamInput.pendingViewport == nil { streamInput.pendingViewport = currentViewport() }
		streamInput.viewportStreamSize = size
		streamInput.viewportScaling = scaling
		restoreViewportIfNeeded()
	}

	private var streamSize: CGSize {
		streamInput.viewportStreamSize ?? CGSize(width: CGFloat(CParsec.hostWidth), height: CGFloat(CParsec.hostHeight))
	}

	var panBounds: PanBounds {
		PanBounds(contentSize: contentView.bounds.size, viewportSize: scrollView.bounds.size, streamSize: streamSize,
			scaling: SettingsHandler.videoScaling, zoom: scrollView.zoomScale, bottomInset: scrollView.contentInset.bottom)
	}

	private func currentViewport() -> SavedViewport? {
		guard isViewLoaded, let viewportStreamSize = streamInput.viewportStreamSize else { return nil }
		return SavedViewport(viewport: ZoomViewport(scale: scrollView.zoomScale, offset: scrollView.contentOffset),
			contentSize: contentView.bounds.size,
			viewportSize: CGSize(width: lastLaidOutWidth, height: lastLaidOutHeight),
			streamSize: viewportStreamSize, scaling: streamInput.viewportScaling, keyboardShift: streamInput.keyboardViewportShift)
	}

	func saveViewport() {
		guard streamInput.pendingViewport == nil, let hostID = streamInput.hostID, let viewport = currentViewport() else { return }
		streamInput.store.save(viewport, for: hostID)
	}

	func restoreViewportIfNeeded() {
		defer {
			if !streamInput.keyboardFrameInScreen.isNull { updateKeyboardViewport() }
		}
		guard streamInput.viewportHasAppeared, let pendingViewport = streamInput.pendingViewport,
			  let viewportStreamSize = streamInput.viewportStreamSize,
			  let restored = pendingViewport.restored(contentSize: contentView.bounds.size,
				viewportSize: scrollView.bounds.size, streamSize: viewportStreamSize, scaling: SettingsHandler.videoScaling,
				scaleRange: scrollView.minimumZoomScale...scrollView.maximumZoomScale) else { return }
		streamInput.pendingViewport = nil
		streamInput.preserveRestoredViewport = true
		streamInput.keyboardViewportShift = 0
		scrollView.zoomScale = restored.scale
		scrollView.setContentOffset(restored.offset, animated: false)
		positionCursorOverlay()
	}

	func resetZoom() {
		flushAllTouches()
		streamInput.pendingViewport = nil
		if let hostID = streamInput.hostID { streamInput.store.remove(for: hostID) }
		streamInput.keyboardViewportShift = 0
		UIView.animate(withDuration: 0.25, animations: {
			self.scrollView.zoomScale = 1.0
			self.scrollView.contentOffset = .zero
			if self.keyboardVisible { self.updateKeyboardViewport() }
			self.saveViewport()
		}, completion: { _ in
			self.positionCursorOverlay()
		})
	}

	// MARK: - Keyboard

	@objc func keyboardWillChangeFrame(notification: NSNotification) {
		guard let window = viewIfLoaded?.window,
			  let frame = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
		if let screen = notification.object as? UIScreen, screen != window.screen { return }
		cancelAutoKeyboard()
		streamInput.keyboardFrameInScreen = frame
		updateKeyboardViewport(notification: notification)
		onKeyboardVisibilityChanged?(keyboardVisible)
	}

	@objc func keyboardWillHide(notification: NSNotification) {
		cancelAutoKeyboard()
		streamInput.keyboardFrameInScreen = .null
		updateKeyboardViewport(notification: notification)
		onKeyboardVisibilityChanged?(false)
	}

	private func updateKeyboardViewport(notification: NSNotification? = nil) {
		guard let window = viewIfLoaded?.window, scrollView != nil else { return }
		let keyboard: CGRect
		if streamInput.keyboardFrameInScreen.isNull {
			keyboard = .null
		} else {
			let frameInWindow = window.convert(streamInput.keyboardFrameInScreen, from: window.screen.coordinateSpace)
			let fullFrame = view.convert(frameInWindow, from: window)
			// The clear strip above the accessory buttons still shows the stream.
			let band = min(accessoryClearBand, fullFrame.height)
			keyboard = CGRect(x: fullFrame.minX, y: fullFrame.minY + band,
				width: fullFrame.width, height: fullFrame.height - band)
		}
		let intersection = view.bounds.intersection(keyboard)
		keyboardVisible = !intersection.isNull && !intersection.isEmpty
		let layout = KeyboardViewport.avoiding(keyboard, viewportSize: view.bounds.size,
			contentSize: contentView.bounds.size, streamSize: streamSize,
			scaling: SettingsHandler.videoScaling, zoom: scrollView.zoomScale, offset: scrollView.contentOffset,
			previousShift: streamInput.keyboardViewportShift, tapPoint: streamInput.lastTapContentPoint)
		keyboardHeight = layout.coveredBottom
		streamInput.keyboardViewportShift = layout.shift
		pinnedToKeyboard = layout.pictureFitsAboveKeyboard
		updatePanHandle()
		if keyboardCoversPicture && SettingsHandler.cursorMode == .direct { onKeyboardCoversPicture?() }
		let changes = {
			self.scrollView.contentInset.bottom = layout.bottomInset
			self.scrollView.setContentOffset(layout.offset, animated: false)
			self.positionCursorOverlay()
		}
		let duration = (notification?.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0
		let curve = (notification?.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? NSNumber)?.uintValue ?? 0
		guard duration > 0 else { changes(); return }
		UIView.animate(withDuration: duration, delay: 0,
			options: [UIView.AnimationOptions(rawValue: curve << 16), .beginFromCurrentState, .allowUserInteraction],
			animations: changes)
	}

	private func requestAutoKeyboard() {
		cancelAutoKeyboard()
		guard SettingsStore.shared.autoKeyboard, !keyboardVisible else { return }
		streamInput.autoKeyboardTrigger.arm(at: CACurrentMediaTime())
		let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] timer in
			guard let self else { timer.invalidate(); return }
			self.checkAutoKeyboard()
		}
		streamInput.autoKeyboardTimer = timer
		RunLoop.main.add(timer, forMode: .common)
	}

	private func checkAutoKeyboard() {
		guard SettingsStore.shared.autoKeyboard, !keyboardVisible, !keysPaused, activeTouches.isEmpty,
			  viewIfLoaded?.window != nil, UIApplication.shared.applicationState == .active,
			  ParsecBackgroundManager.shared.hasActiveConnection,
			  !ParsecBackgroundManager.shared.isMarkedForReconnect else {
			cancelAutoKeyboard()
			return
		}
		let mouse = CParsec.mouseInfo
		let textCursor = !mouse.cursorHidden && !mouse.mousePositionRelative &&
			mouse.cursorImg.map { TextCursorDetector.matches($0,
				hotspot: CGPoint(x: mouse.cursorHotX, y: mouse.cursorHotY)) } == true
		if streamInput.autoKeyboardTrigger.shouldOpen(at: CACurrentMediaTime(), textCursor: textCursor) {
			cancelAutoKeyboard()
			setKeyboardVisible(true)
		} else if !streamInput.autoKeyboardTrigger.isPending {
			cancelAutoKeyboard()
		}
	}

	func cancelAutoKeyboard() {
		streamInput.autoKeyboardTimer?.invalidate()
		streamInput.autoKeyboardTimer = nil
		streamInput.autoKeyboardTrigger.cancel()
	}

	// MARK: - Touch input

	func scheduleDirectPress() {
		// Give a second finger time to land before pressing the host mouse.
		let press = DispatchWorkItem { [weak self] in self?.beginDirectPress() }
		streamInput.pendingDirectPress = press
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: press)
	}

	func beginDirectPress() {
		streamInput.pendingDirectPress?.cancel()
		streamInput.pendingDirectPress = nil
		guard isDragging, activeTouches.count == 1, !streamInput.directPressActive,
			  SettingsHandler.cursorMode == .direct, !keysPaused, !DataManager.model.isBlocked,
			  let touch = activeTouches.first else { return }
		cursorContentPos = clampToContent(contentView.convert(touch.location(in: view), from: view))
		CParsec.sendMousePosition(Int32(cursorContentPos.x), Int32(cursorContentPos.y))
		CParsec.sendMouseClickMessage(ParsecMouseButton(rawValue: 1), true)
		streamInput.directPressActive = true
		streamInput.directTouchWasPressed = true
		positionCursorOverlay()
	}

	func endCursorIfNeeded() {
		streamInput.pendingDirectPress?.cancel()
		streamInput.pendingDirectPress = nil
		if streamInput.directPressActive {
			CParsec.sendMouseClickMessage(ParsecMouseButton.init(rawValue: 1), false)
			streamInput.directPressActive = false
		}
	}

	func beginTwoFinger() {
		guard activeTouches.count == 2 else { return }
		twoFingerResidual = false
		twoFingerDidMove = false
		accumulatedScrollY = 0.0
		streamInput.twoFingerGesture = TwoFingerGesture(first: activeTouches[0].location(in: view),
			second: activeTouches[1].location(in: view))
	}

	func beginThreeFinger() {
		guard activeTouches.count == 3 else { return }
		streamInput.threeFingerGesture = ThreeFingerPanGesture(first: activeTouches[0].location(in: view),
			second: activeTouches[1].location(in: view), third: activeTouches[2].location(in: view))
	}

	func handleThreeFinger() {
		guard let update = streamInput.threeFingerGesture?.update(first: activeTouches[0].location(in: view),
			second: activeTouches[1].location(in: view), third: activeTouches[2].location(in: view)) else { return }
		streamInput.threeFingerDidMove = true
		applyViewportChange(scaleFactor: 1, from: update.previousMidpoint, to: update.midpoint)
	}

	func applyViewportChange(scaleFactor: CGFloat, from previousAnchor: CGPoint, to anchor: CGPoint) {
		streamInput.pendingViewport = nil
		// A user-chosen viewport should survive keyboard dismissal.
		streamInput.keyboardViewportShift = 0
		let viewport = ZoomViewport(scale: scrollView.zoomScale, offset: scrollView.contentOffset)
		let next = viewport.pinching(by: scaleFactor, from: previousAnchor, to: anchor,
			contentSize: contentView.bounds.size, viewportSize: scrollView.bounds.size,
			streamSize: streamSize, scaling: SettingsHandler.videoScaling, bottomInset: scrollView.contentInset.bottom,
			scaleRange: scrollView.minimumZoomScale...scrollView.maximumZoomScale)
		scrollView.zoomScale = next.scale
		pinnedToKeyboard = false
		updatePanHandle()
		scrollView.setContentOffset(next.offset, animated: false)
		positionCursorOverlay()
	}

	@discardableResult
	func prepareTouchpadCursor() -> Bool {
		guard scrollView.zoomScale > 1, !CParsec.mouseInfo.mousePositionRelative else { return false }
		let visible = CGRect(x: 0, y: 0, width: view.bounds.width,
							 height: max(1, view.bounds.height - scrollView.contentInset.bottom))
		let visibleContent = contentView.convert(visible, from: view)
		guard !visibleContent.contains(cursorContentPos) else { return false }
		// A pinch can leave the cursor offscreen. Reposition it only when mouse input resumes.
		cursorContentPos = clampToContent(CGPoint(x: visibleContent.midX, y: visibleContent.midY))
		return true
	}

	func keepCursorVisible() {
		guard scrollView.zoomScale > 1.0 else { return }
		let zoom = scrollView.zoomScale
		let bottomInset = keyboardVisible ? keyboardHeight : 0.0
		let visibleWidth = view.bounds.width
		let visibleHeight = view.bounds.height - bottomInset
		let cursorX = cursorContentPos.x * zoom
		let cursorY = cursorContentPos.y * zoom
		let marginX = min(44, visibleWidth / 4)
		let marginY = min(44, visibleHeight / 4)
		var targetX = scrollView.contentOffset.x
		var targetY = scrollView.contentOffset.y
		targetX = min(max(targetX, cursorX - visibleWidth + marginX), cursorX - marginX)
		targetY = min(max(targetY, cursorY - visibleHeight + marginY), cursorY - marginY)
		let target = panBounds.clamped(CGPoint(x: targetX, y: targetY))
		if abs(target.y - scrollView.contentOffset.y) > 0.01 { streamInput.keyboardViewportShift = 0 }
		scrollView.setContentOffset(target, animated: false)
	}

	func setCursorMode(_ mode: CursorMode) {
		guard SettingsHandler.cursorMode != mode else { return }
		flushAllTouches()
		cursorDidMoveThisTouch = true
		twoFingerDidMove = true
		SettingsHandler.cursorMode = mode
	}

	func handleStreamTap(at location: CGPoint) {
		guard UIApplication.shared.applicationState == .active, !keysPaused, !DataManager.model.isBlocked,
			  ParsecBackgroundManager.shared.hasActiveConnection else { return }
		if SettingsHandler.cursorMode == .touchpad {
			if prepareTouchpadCursor() {
				CParsec.sendMousePosition(Int32(cursorContentPos.x), Int32(cursorContentPos.y))
				positionCursorOverlay()
			}
			lastTapTime = CACurrentMediaTime()
			lastTapScreen = location
		}
		if SettingsHandler.cursorMode == .touchpad || !streamInput.directTouchWasPressed {
			endCursorIfNeeded()
			tapMouse(button: 1, at: location)
		}
		streamInput.lastTapContentPoint = CParsec.mouseInfo.mousePositionRelative ? nil : cursorContentPos
		requestAutoKeyboard()
	}

	func tapMouse(button: Int, at location: CGPoint) {
		let contentLocation = clampToContent(contentView.convert(location, from: view))
		if SettingsHandler.cursorMode == .direct {
			// Match the click locally so the host's cursor echo doesn't pan the zoomed view.
			cursorContentPos = contentLocation
			positionCursorOverlay()
		}
		touchController.onTap(typeOfTap: button, location: contentLocation)
	}

	// MARK: - Host shortcuts

	func trackModifier(_ key: UIKeyboardHIDUsage?, pressed: Bool) {
		if pressed {
			streamTextInput.resetContext()
			streamInput.preserveRestoredViewport = false
		}
		guard let key else { return }
		switch key {
		case .keyboardLeftControl, .keyboardRightControl:
			if pressed { streamInput.physicalControlKeys.insert(key) } else { streamInput.physicalControlKeys.remove(key) }
		case .keyboardLeftGUI, .keyboardRightGUI:
			if pressed { streamInput.physicalCommandKeys.insert(key) } else { streamInput.physicalCommandKeys.remove(key) }
		default:
			break
		}
	}

	func showWindowOverview() {
		guard UIApplication.shared.applicationState == .active,
			  ParsecBackgroundManager.shared.hasActiveConnection,
			  !ParsecBackgroundManager.shared.isMarkedForReconnect,
			  !DataManager.model.isBlocked, CParsec.getStatus() == PARSEC_OK else { return }
		switch DataManager.model.hostOperatingSystem {
		case .windows: sendShortcut(KEY_TAB, usesGUI: true)
		case .macOS: sendShortcut(KEY_UP, usesGUI: false)
		case .unknown: break
		}
	}

	func sendShortcut(_ key: ParsecKeycode, usesGUI: Bool) {
		streamTextInput.resetContext()
		cancelAutoKeyboard()
		let modifier = usesGUI ? KEY_LGUI : KEY_LCTRL
		let name = usesGUI ? "LGUI" : "CONTROL"
		let toolbarHeld = keyboardAccessoriesView.map {
			toolbarButtons(in: $0).contains { $0.keyText == name && $0.isOn }
		} ?? false
		let physicallyHeld = usesGUI ? (!streamInput.physicalCommandKeys.isEmpty || optCmdRemapActive) : !streamInput.physicalControlKeys.isEmpty
		let pressModifier = !toolbarHeld && !physicallyHeld
		if pressModifier { CParsec.sendKeyboardMessage(keyCode: modifier.rawValue, pressed: true) }
		CParsec.sendKeyboardMessage(keyCode: key.rawValue, pressed: true)
		CParsec.sendKeyboardMessage(keyCode: key.rawValue, pressed: false)
		if pressModifier { CParsec.sendKeyboardMessage(keyCode: modifier.rawValue, pressed: false) }
	}
}
