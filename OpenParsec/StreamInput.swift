import UIKit
import ParsecSDK

final class StreamInputState {
	let hostID: String?
	let store = HostViewportStore()
	var pendingViewport: SavedViewport?
	var viewportStreamSize: CGSize?
	var viewportHasAppeared = false
	var preserveRestoredViewport = false

	var pendingDirectPress: DispatchWorkItem?
	var directPressActive = false
	var directTouchWasPressed = false
	var twoFingerGesture: TwoFingerGesture?
	var threeFingerGesture: ThreeFingerPanGesture?
	var threeFingerDidMove = false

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
	}

	func updateViewportStreamSize(_ size: CGSize) {
		guard size.width > 0, size.height > 0 else { return }
		guard size != streamInput.viewportStreamSize || streamInput.pendingViewport != nil else { return }
		if streamInput.pendingViewport == nil { streamInput.pendingViewport = currentViewport() }
		streamInput.viewportStreamSize = size
		restoreViewportIfNeeded()
	}

	private func currentViewport() -> SavedViewport? {
		guard isViewLoaded, let viewportStreamSize = streamInput.viewportStreamSize else { return nil }
		return SavedViewport(viewport: ZoomViewport(scale: scrollView.zoomScale, offset: scrollView.contentOffset),
			contentSize: contentView.bounds.size,
			viewportSize: CGSize(width: lastLaidOutWidth, height: lastLaidOutHeight),
			streamSize: viewportStreamSize, scaling: SettingsHandler.videoScaling)
	}

	func saveViewport() {
		guard streamInput.pendingViewport == nil, let hostID = streamInput.hostID, let viewport = currentViewport() else { return }
		streamInput.store.save(viewport, for: hostID)
	}

	func restoreViewportIfNeeded() {
		guard streamInput.viewportHasAppeared, let pendingViewport = streamInput.pendingViewport,
			  let viewportStreamSize = streamInput.viewportStreamSize,
			  let restored = pendingViewport.restored(contentSize: contentView.bounds.size,
				viewportSize: scrollView.bounds.size, streamSize: viewportStreamSize, scaling: SettingsHandler.videoScaling,
				scaleRange: scrollView.minimumZoomScale...scrollView.maximumZoomScale) else { return }
		streamInput.pendingViewport = nil
		streamInput.preserveRestoredViewport = true
		scrollView.zoomScale = restored.scale
		scrollView.setContentOffset(restored.offset, animated: false)
		positionCursorOverlay()
	}

	func resetZoom() {
		flushAllTouches()
		streamInput.pendingViewport = nil
		if let hostID = streamInput.hostID { streamInput.store.remove(for: hostID) }
		UIView.animate(withDuration: 0.25, animations: {
			self.scrollView.zoomScale = 1.0
			self.scrollView.contentOffset = .zero
			self.saveViewport()
		}, completion: { _ in
			self.positionCursorOverlay()
		})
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
		let viewport = ZoomViewport(scale: scrollView.zoomScale, offset: scrollView.contentOffset)
		let next = viewport.pinching(by: scaleFactor, from: previousAnchor, to: anchor,
			contentSize: contentView.bounds.size, viewportSize: scrollView.bounds.size,
			bottomInset: scrollView.contentInset.bottom,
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
		let maxX = max(0, scrollView.contentSize.width - scrollView.bounds.width)
		let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height + bottomInset)
		targetX = min(max(0, targetX), maxX)
		targetY = min(max(0, targetY), maxY)
		scrollView.setContentOffset(CGPoint(x: targetX, y: targetY), animated: false)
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
}
