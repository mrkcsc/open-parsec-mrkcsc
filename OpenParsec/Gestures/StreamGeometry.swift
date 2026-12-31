import Foundation
import CoreGraphics

struct PictureRect {
	let x: Float
	let y: Float
	let sx: Float
	let sy: Float
}

enum VideoScaling: Int {
	case fit
	case fill
	case stretch

	func picture(hostWidth: Float, hostHeight: Float, clientWidth: Float, clientHeight: Float) -> PictureRect {
		var sx = clientWidth / hostWidth
		var sy = clientHeight / hostHeight
		switch self {
		case .fit:
			sx = min(sx, sy)
			sy = sx
		case .fill:
			sx = max(sx, sy)
			sy = sx
		case .stretch:
			break
		}
		return PictureRect(x: (clientWidth - hostWidth * sx) / 2, y: (clientHeight - hostHeight * sy) / 2,
			sx: sx, sy: sy)
	}

	func streamRect(streamSize: CGSize, contentSize: CGSize) -> CGRect {
		guard streamSize.width > 0, streamSize.height > 0 else {
			return CGRect(origin: .zero, size: contentSize)
		}
		let p = picture(hostWidth: Float(streamSize.width), hostHeight: Float(streamSize.height),
			clientWidth: Float(contentSize.width), clientHeight: Float(contentSize.height))
		return CGRect(x: CGFloat(p.x), y: CGFloat(p.y),
			width: contentSize.width - 2 * CGFloat(p.x), height: contentSize.height - 2 * CGFloat(p.y))
	}
}

struct PanBounds {
	let stream: CGRect
	let horizontal: ClosedRange<CGFloat>
	let vertical: ClosedRange<CGFloat>

	init(contentSize: CGSize, viewportSize: CGSize, streamSize: CGSize, scaling: VideoScaling,
		 zoom: CGFloat, bottomInset: CGFloat = 0) {
		stream = scaling.streamRect(streamSize: streamSize, contentSize: contentSize)

		// The renderer centers the desktop in the canvas. Exclude the scaled bars at
		// both ends, collapsing the range to its midpoint when the desktop fits.
		func limits(canvas: CGFloat, visible: CGFloat, border: CGFloat) -> ClosedRange<CGFloat> {
			let travel = max(0, canvas * zoom - visible)
			let inset = min(travel / 2, max(0, border * zoom))
			return inset...(travel - inset)
		}
		horizontal = limits(canvas: contentSize.width, visible: viewportSize.width, border: stream.minX)
		vertical = limits(canvas: contentSize.height, visible: max(0, viewportSize.height - bottomInset), border: stream.minY)
	}

	func clamped(_ offset: CGPoint) -> CGPoint {
		CGPoint(x: min(horizontal.upperBound, max(horizontal.lowerBound, offset.x)),
			y: min(vertical.upperBound, max(vertical.lowerBound, offset.y)))
	}
}
