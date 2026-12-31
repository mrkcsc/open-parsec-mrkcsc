import XCTest
@testable import OpenParsecGestures

final class KeyboardViewportTests: XCTestCase {
	private let portrait = CGSize(width: 400, height: 900)

	func testUnknownStreamSizeFallsBackToContentBounds() {
		XCTAssertEqual(VideoScaling.fit.streamRect(streamSize: .zero, contentSize: portrait),
			CGRect(origin: .zero, size: portrait))
	}
}
