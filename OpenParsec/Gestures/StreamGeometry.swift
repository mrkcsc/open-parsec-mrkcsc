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
