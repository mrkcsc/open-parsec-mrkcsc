// swift-tools-version: 5.9
import PackageDescription

let package = Package(
	name: "OpenParsecGestures",
	targets: [
		.target(name: "OpenParsecKeyboard", path: "OpenParsec/Keyboard"),
		.testTarget(name: "OpenParsecKeyboardTests", dependencies: ["OpenParsecKeyboard"], path: "Tests/Keyboard"),
		.target(name: "OpenParsecClipboard", path: "OpenParsec/Clipboard"),
		.testTarget(name: "OpenParsecClipboardTests", dependencies: ["OpenParsecClipboard"], path: "Tests/Clipboard"),
		.target(name: "OpenParsecGestures", path: "OpenParsec/Gestures"),
		.testTarget(name: "OpenParsecGesturesTests", dependencies: ["OpenParsecGestures"], path: "Tests/Gestures")
	]
)
