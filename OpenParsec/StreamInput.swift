import UIKit
import ParsecSDK

final class StreamInputState {
	var twoFingerGesture: TwoFingerGesture?
	var threeFingerGesture: ThreeFingerPanGesture?
	var threeFingerDidMove = false
}

extension ParsecViewController {
	// MARK: - Touch input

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
}
