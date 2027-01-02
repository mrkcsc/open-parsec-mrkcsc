import Foundation

struct TaildropRoute {
	static let pickerName = "OpenParsec Taildrop"
	let peerID: String
	private let defaults: UserDefaults

	init(peerID: String, defaults: UserDefaults = .standard) {
		self.peerID = peerID
		self.defaults = defaults
	}

	// Parsec display names can change or be shared by multiple computers.
	private var key: String { "taildrop.shortcut." + peerID }

	var usesPicker: Bool {
		get { defaults.bool(forKey: "taildrop.useDevicePicker") }
		nonmutating set { defaults.set(newValue, forKey: "taildrop.useDevicePicker") }
	}

	var destination: String? {
		shortcut ?? (usesPicker ? Self.pickerName : nil)
	}

	var shortcut: String? {
		get { defaults.string(forKey: key) }
		nonmutating set {
			let name = newValue?.trimmingCharacters(in: .whitespacesAndNewlines)
			defaults.set(name?.isEmpty == false ? name : nil, forKey: key)
		}
	}
}

struct TaildropRequest {
	enum Outcome: String, CaseIterable {
		case success, cancel, error
	}

	let id = UUID()
	let shortcut: String
	let scheme: String

	var url: URL? {
		var components = URLComponents()
		components.scheme = "shortcuts"
		components.host = "x-callback-url"
		components.path = "/run-shortcut"
		components.queryItems = [
			URLQueryItem(name: "name", value: shortcut),
			URLQueryItem(name: "input", value: "text"),
			URLQueryItem(name: "text", value: id.uuidString)
		] + Outcome.allCases.map {
			URLQueryItem(name: "x-" + $0.rawValue, value: "\(scheme)://\($0.rawValue)/\(id.uuidString)")
		}
		components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
		return components.url
	}

	func outcome(for url: URL) -> Outcome? {
		guard url.scheme == scheme, url.path == "/" + id.uuidString, let host = url.host else { return nil }
		return Outcome(rawValue: host)
	}
}
