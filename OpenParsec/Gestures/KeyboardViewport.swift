import Foundation

struct KeyboardViewport {
	let offset: CGPoint
	let bottomInset: CGFloat
	let shift: CGFloat
	let coveredBottom: CGFloat
	let pictureFitsAboveKeyboard: Bool

	static func avoiding(_ keyboard: CGRect, viewportSize: CGSize, contentSize: CGSize,
						 streamSize: CGSize, scaling: VideoScaling = .fit, zoom: CGFloat, offset: CGPoint,
						 previousShift: CGFloat, tapPoint: CGPoint?) -> KeyboardViewport {
		let viewport = CGRect(origin: .zero, size: viewportSize)
		let occlusion = viewport.intersection(keyboard)
		let bounds = PanBounds(contentSize: contentSize, viewportSize: viewportSize, streamSize: streamSize,
			scaling: scaling, zoom: zoom)
		let base = CGPoint(x: bounds.clamped(offset).x, y: max(0, offset.y - previousShift))
		guard !occlusion.isNull, !occlusion.isEmpty else {
			return KeyboardViewport(offset: bounds.clamped(base), bottomInset: 0, shift: 0, coveredBottom: 0,
				pictureFitsAboveKeyboard: false)
		}

		let stream = bounds.stream
		let visibleStream = CGRect(x: stream.minX * zoom - base.x, y: stream.minY * zoom - base.y,
			width: stream.width * zoom, height: stream.height * zoom).intersection(viewport)
		var target = visibleStream
		if let tapPoint, stream.contains(tapPoint) {
			let screenPoint = CGPoint(x: tapPoint.x * zoom - base.x, y: tapPoint.y * zoom - base.y)
			if visibleStream.contains(screenPoint) {
				// A click is a hint for the input location, not knowledge of the host's focused field.
				target = CGRect(x: screenPoint.x - 16, y: screenPoint.y - 16, width: 32, height: 32)
					.intersection(visibleStream)
			}
		}
		let overlap = target.intersection(occlusion)
		let shift = overlap.isNull || overlap.isEmpty ? 0 : max(0, target.maxY - occlusion.minY)
		let coversBottom = occlusion.maxY >= viewport.maxY - 1 &&
			occlusion.minX <= viewport.minX && occlusion.maxX >= viewport.maxX
		let coveredBottom = coversBottom ? occlusion.height : 0
		let maxY = max(0, contentSize.height * zoom - viewportSize.height)
		let next = CGPoint(x: base.x, y: base.y + shift)
		let fits = coveredBottom > 0 && zoom <= 1 &&
			stream.minY >= next.y && stream.maxY - next.y <= viewport.height - coveredBottom
		return KeyboardViewport(offset: next, bottomInset: max(coveredBottom, next.y - maxY),
			shift: shift, coveredBottom: coveredBottom, pictureFitsAboveKeyboard: fits)
	}
}
