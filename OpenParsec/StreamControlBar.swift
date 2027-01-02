import SwiftUI

extension ParsecView {
	private var hostControlsEnabled: Bool {
		!isReconnecting && !connectionLost && !waitingForNetwork && !dataModel.isBlocked
	}

	private var controlBar: some View {
		StreamControlBar(showMenu: showMenu, showKeyboard: showKeyboard,
			menuButtonVisible: !hideOverlay, keyboardButtonVisible: !hideKeyboardButton,
			koreanKeyboard: koreanKeyboard, windowOverviewEnabled: hostControlsEnabled && dataModel.hostOperatingSystem != .unknown,
			windowOverviewLabel: dataModel.hostOperatingSystem.windowOverviewLabel,
			onMenu: {
				showMenu.toggle()
				if showMenu { ParsecView.getHostUserData() }
			}, onKeyboard: toggleKeyboard, onWindowOverview: parsecViewController.showWindowOverview,
			onKoreanInput: parsecViewController.toggleKoreanInput)
	}

	@ViewBuilder var sessionControls: some View {
		if showMenu && verticalSizeClass == .compact {
			HStack(alignment: .top, spacing: 8) {
				controlBar
				menuPanel
			}
		} else {
			if !hideOverlay || !hideKeyboardButton { controlBar }
			if showMenu { menuPanel }
		}
	}

	@ViewBuilder var touchAndClipboardRows: some View {
		StreamClipboardControls(clipboard: parsecViewController.clipboard, enabled: hostControlsEnabled)
			.foregroundColor(.white)
		Button(action: parsecViewController.clipboard.images.choosePhoto) {
			sessionRow("Send Photo", "photo")
		}
		.disabled(!hostControlsEnabled)
		if #available(iOS 16.0, *) {
			Button(action: parsecViewController.clipboard.images.configure) {
				sessionRow("Taildrop Shortcut", "paperplane")
			}
			.disabled(!hostControlsEnabled)
		}
		Button(action: parsecViewController.resetZoom) {
			sessionRow("Reset Zoom", "arrow.counterclockwise")
		}
		Button(action: { settingsStore.autoKeyboard.toggle() }) {
			sessionRow("Auto Keyboard", "keyboard", localizedString(settingsStore.autoKeyboard ? "ON" : "OFF"))
		}
	}
}

struct StreamControlBar: View {
	let showMenu: Bool
	let showKeyboard: Bool
	let menuButtonVisible: Bool
	let keyboardButtonVisible: Bool
	let koreanKeyboard: Bool
	let windowOverviewEnabled: Bool
	let windowOverviewLabel: String
	let onMenu: () -> Void
	let onKeyboard: () -> Void
	let onWindowOverview: () -> Void
	let onKoreanInput: () -> Void

	var body: some View {
		HStack(spacing: 4) {
			if menuButtonVisible {
				control("slider.horizontal.3", label: showMenu ? "Close session menu" : "Session menu",
					isActive: showMenu, action: onMenu)
			}
			if keyboardButtonVisible {
				control("keyboard", label: showKeyboard ? "Hide keyboard" : "Show keyboard",
					isActive: showKeyboard, action: onKeyboard)
			}
			if menuButtonVisible {
				control("rectangle.3.group", label: windowOverviewLabel, action: onWindowOverview)
					.disabled(!windowOverviewEnabled)
					.opacity(windowOverviewEnabled ? 1 : 0.4)
				if koreanKeyboard {
					Button("한/영", action: onKoreanInput)
						.font(.system(size: 16, weight: .semibold))
						.frame(minWidth: 44, minHeight: 44)
						.accessibilityLabel("Toggle Korean input on Windows")
				}
			}
		}
		.fixedSize()
		.padding(6)
		.modifier(StreamPanelStyle())
		.accessibilityElement(children: .contain)
	}

	private func control(_ symbol: String, label: String, isActive: Bool = false,
						 action: @escaping () -> Void) -> some View {
		Button(action: action) {
			Image(systemName: symbol)
				.font(.system(size: 20, weight: .medium))
				.frame(width: 44, height: 44)
				.background(RoundedRectangle(cornerRadius: 10, style: .continuous)
					.fill(Color.white.opacity(isActive ? 0.18 : 0)))
				.contentShape(Rectangle())
		}
		.buttonStyle(PlainButtonStyle())
		.accessibilityLabel(Text(localizedString(label)))
	}
}

struct StreamStatsPanel: View {
	let info: String
	let renderInfo: String

	var body: some View {
		Text([info, renderInfo].filter { !$0.isEmpty }
			.flatMap { $0.components(separatedBy: "    ") }
			.map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }
			.joined(separator: "    "))
			.font(.system(size: 11, design: .monospaced))
			.multilineTextAlignment(.center)
			.lineSpacing(3)
			.lineLimit(nil)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity)
			.padding(.horizontal, 12)
			.padding(.vertical, 10)
			.modifier(StreamPanelStyle())
	}
}

private struct StreamPanelStyle: ViewModifier {
	func body(content: Content) -> some View {
		content
			.foregroundColor(.white)
			.background(Color.streamInk.opacity(0.97))
			.clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
			.overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
				.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
			.shadow(color: Color.black.opacity(0.2), radius: 8, y: 3)
	}
}
