import XCTest
@testable import OpenParsecClipboard

final class TaildropRouteTests: XCTestCase {
	func testPickerAppliesOnlyToUnlinkedHosts() throws {
		let suite = UUID().uuidString
		let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
		defer { defaults.removePersistentDomain(forName: suite) }
		let laptop = TaildropRoute(peerID: "laptop", defaults: defaults)
		let desktop = TaildropRoute(peerID: "desktop", defaults: defaults)
		XCTAssertNil(laptop.destination)
		desktop.shortcut = "Send to PC"
		laptop.usesPicker = true
		XCTAssertEqual(laptop.destination, "OpenParsec Taildrop")
		XCTAssertEqual(desktop.destination, "Send to PC")
		desktop.shortcut = nil
		XCTAssertEqual(desktop.destination, "OpenParsec Taildrop")
		desktop.usesPicker = false
		XCTAssertNil(laptop.destination)
	}

	func testShortcutsAreOptInAndScopedToTheParsecHost() throws {
		let suite = UUID().uuidString
		let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
		defer { defaults.removePersistentDomain(forName: suite) }
		let laptop = TaildropRoute(peerID: "laptop", defaults: defaults)
		let desktop = TaildropRoute(peerID: "desktop", defaults: defaults)
		XCTAssertNil(laptop.shortcut)
		laptop.shortcut = "  Send to Mac\n"
		XCTAssertEqual(TaildropRoute(peerID: "laptop", defaults: defaults).shortcut, "Send to Mac")
		XCTAssertNil(desktop.shortcut)
		desktop.shortcut = "Send to PC"
		laptop.shortcut = "  "
		XCTAssertNil(laptop.shortcut)
		XCTAssertEqual(desktop.shortcut, "Send to PC")
		desktop.shortcut = nil
		XCTAssertNil(desktop.shortcut)
	}

	func testShortcutReceivesOnlyATransferIdentifierAndMatchingCallbacks() throws {
		let name = "A+B & C #1 📷"
		let request = TaildropRequest(shortcut: name, scheme: "test.taildrop")
		let url = try XCTUnwrap(request.url)
		let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
		XCTAssertEqual(components.scheme, "shortcuts")
		XCTAssertEqual(components.host, "x-callback-url")
		XCTAssertEqual(components.path, "/run-shortcut")
		XCTAssertTrue(url.absoluteString.contains("A%2BB"))
		let items = try XCTUnwrap(components.queryItems)
		func value(_ key: String) -> String? { items.first { $0.name == key }?.value }
		XCTAssertEqual(value("name"), name)
		XCTAssertEqual(value("input"), "text")
		XCTAssertEqual(value("text"), request.id.uuidString)
		let next = TaildropRequest(shortcut: name, scheme: request.scheme)
		for outcome in TaildropRequest.Outcome.allCases {
			let callback = try XCTUnwrap(value("x-" + outcome.rawValue))
			let result = try XCTUnwrap(URL(string: callback + "?result=done"))
			XCTAssertEqual(request.outcome(for: result), outcome)
			XCTAssertNil(next.outcome(for: result))
		}
		XCTAssertNil(request.outcome(for: try XCTUnwrap(URL(string: "other://success/\(request.id)"))))
		XCTAssertNil(request.outcome(for: try XCTUnwrap(URL(string: "test.taildrop://unknown/\(request.id)"))))
	}
}
