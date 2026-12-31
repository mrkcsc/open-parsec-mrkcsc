import SwiftUI
import ParsecSDK

struct MainView: View {
	var controller: ContentView?
	@Environment(\.railEdge) private var railEdge

	// Host page vars
	@State var hostCountStr: String = localizedFormat("%d hosts", 0)
	@State var refreshTime: String = ""

	@State var hosts: [IdentifiableHostInfo] = []
	private static var lastHosts: [IdentifiableHostInfo] = []
	private static var lastRefreshTime = ""

	// Friend page vars
	@State var friendCountStr: String = localizedFormat("%d friends", 0)

	@State var userInfo: IdentifiableUserInfo?
	@State var friends: [IdentifiableUserInfo] = []

	// Global vars
	@State var showBaseAlert: Bool = false
	@State var baseAlertText: String = ""

	@State var showLogoutAlert: Bool = false

	@State var isConnecting: Bool = false
	@State var waitingForApproval: Bool = false
	@State var retryingConnect: Bool = false
	@State var connectPolls = 0
	@State var connectingToName: String = ""
	@State var pollTimer: Timer?
	@State var approvalStartedAt: Date?
	@State var connectStartedAt = Date()
	@State private var attemptPolicy = ConnectionAttemptPolicy()
	@State private var approvalPolls = 0
	@State private var showConnectionHelp = false

	@State var isRefreshing: Bool = false
	@State var refreshError: String?

	@State var inSettings: Bool = false
	@State var sessionExpired: Bool = false

	@State private var lastHostShown: String?

	var busy: Bool {
		isConnecting || inSettings
	}

	init(_ controller: ContentView?) {
		self.controller = controller
	}

	var body: some View {
		ZStack {
			TabView {
				PageNavigation {
					pageList(hostCountStr) {
						VStack {
							if sessionExpired {
								HStack {
									Text("Your Parsec session expired")
										.foregroundColor(Color("Foreground"))
									Spacer()
									Button(action: logout) {
										Text("Sign In")
											.fontWeight(.semibold)
											.foregroundColor(Color("AccentColor"))
											.frame(minWidth: 44, minHeight: 44)
											.contentShape(Rectangle())
									}
								}
								.padding(.horizontal, 12)
								.padding(.vertical, 2)
								.background(Rectangle().fill(Color("BackgroundPrompt")))
								.cornerRadius(8)
								.frame(maxWidth: 400)
								.padding(.horizontal)
							}
							if let refreshError = refreshError {
								HStack {
									Text(refreshError)
										.foregroundColor(Color("Foreground"))
									Spacer()
									Button(action: refreshHosts) {
										Text("Retry")
											.fontWeight(.semibold)
											.foregroundColor(Color("AccentColor"))
											.frame(minWidth: 44, minHeight: 44)
											.contentShape(Rectangle())
									}
								}
								.padding(.horizontal, 12)
								.padding(.vertical, 2)
								.background(Rectangle().fill(Color("BackgroundPrompt")))
								.cornerRadius(8)
								.frame(maxWidth: 400)
								.padding(.horizontal)
							}
							if isRefreshing {
								HStack(spacing: 8) {
									ActivityIndicator(isAnimating: $isRefreshing, style: .medium, tint: UIColor(named: "Foreground") ?? .white)
										.frame(width: 20, height: 20)
									Text("Refreshing hosts...")
										.foregroundColor(Color("Foreground"))
								}
							} else if !refreshTime.isEmpty {
								Text(refreshTime)
									.font(.subheadline)
									.multilineTextAlignment(.center)
									.opacity(0.5)
							}
							if let lastHost = lastHostShown, !isConnecting {
								VStack(spacing: 0) {
									HStack {
										VStack(alignment: .leading, spacing: 4) {
											Text("Last connected")
												.font(.system(size: 12))
												.opacity(0.5)
											Text(lastHost)
												.font(.system(size: 16, weight: .medium))
										}
										Spacer()
										Button(action: reconnectLastHost) {
											Text("Reconnect")
												.lineLimit(1)
												.fixedSize()
												.foregroundColor(.white)
												.padding(.horizontal, 16)
												.frame(minHeight: 44)
												.background(Color("AccentColor"))
												.cornerRadius(8)
										}
										Button(action: clearLastHost) {
											Image(systemName: "xmark")
												.foregroundColor(Color("Foreground"))
												.opacity(0.5)
												.frame(width: 44, height: 44)
												.contentShape(Rectangle())
										}
									}
									.padding()
									HStack {
										Toggle("Reconnect on app launch", isOn: Binding(
											get: { SettingsHandler.autoConnectOnLaunch },
											set: { SettingsHandler.autoConnectOnLaunch = $0 }
										))
										.font(.system(size: 13))
										.opacity(0.7)
									}
									.padding(.horizontal)
									.padding(.bottom, 10)
								}
								.frame(maxWidth: 400)
								.background(Rectangle().fill(Color("BackgroundCard")))
								.cornerRadius(8)
							}
							ForEach(hosts) { host in
								HostCard(host: host) { connectTo(host) }
							}
						}
					}
					.toolbar {
						ToolbarItem(placement: .topBarTrailing) {
							Button(action: refreshHosts) {
								Label("Refresh", systemImage: "arrow.clockwise")
							}
							.disabled(isRefreshing)
						}
						accountActions
					}
				}
				.tabItem { Label("Hosts", systemImage: "desktopcomputer") }

				PageNavigation {
					pageList(friendCountStr) {
						VStack {
							if let user = userInfo {
								Text("You")
									.multilineTextAlignment(.center)
									.opacity(0.5)
								HStack {
									URLImage(url: URL(string: "https://parsecusercontent.com/cors-resize-image/w=48,h=48,fit=crop,background=white,q=90,f=jpeg/avatars/\(String(user.id))/avatar"),
										output:
										{
											$0
												.resizable()
												.aspectRatio(contentMode: .fit)
												.frame(width: 48, height: 48)
												.cornerRadius(6)
										},
										placeholder:
										{
											Image("IconTransparent")
												.resizable()
												.aspectRatio(contentMode: .fit)
												.frame(width: 48, height: 48)
												.background(Rectangle().fill(Color("BackgroundPrompt")))
												.cornerRadius(6)
										})
									Text("\(user.username)#\(String(user.id))")
										.font(.system(size: 16, weight: .medium))
										.multilineTextAlignment(.center)
									Spacer()
								}
								.padding(8)
								.background(Color("BackgroundCard"))
								.cornerRadius(12)
							}
							if friends.count > 0 {
								Text("Friends")
									.multilineTextAlignment(.center)
									.opacity(0.5)
								ForEach(friends) { i in
									HStack {
										URLImage(url: URL(string: "https://parsecusercontent.com/cors-resize-image/w=48,h=48,fit=crop,background=white,q=90,f=jpeg/avatars/\(String(i.id))/avatar"),
											output:
											{
												$0
													.resizable()
													.aspectRatio(contentMode: .fit)
													.frame(width: 48, height: 48)
													.cornerRadius(6)
											},
											placeholder:
											{
												Image("IconTransparent")
													.resizable()
													.aspectRatio(contentMode: .fit)
													.frame(width: 48, height: 48)
													.background(Rectangle().fill(Color("BackgroundPrompt")))
													.cornerRadius(6)
											})
										Text("\(i.username)#\(String(i.id))")
											.font(.system(size: 16, weight: .medium))
											.multilineTextAlignment(.center)
										Spacer()
//										Button(action:{ }, label:{ Image(systemName:"ellipsis.circle.fill") })
//											.font(.system(size:20))
//											.foregroundColor(Color("AccentColor"))
//											.padding(8)
									}
									.padding(8)
									.background(Color("BackgroundCard"))
									.cornerRadius(12)
								}
							}
						}
					}
					.toolbar { accountActions }
				}
				.tabItem { Label("Friends", systemImage: "person.2.fill") }
			}
			.tint(Color("AccentColor"))
			.overlay {
				if let railEdge {
					HStack { Divider() }
						.frame(maxWidth: .infinity, alignment: railEdge == .leading ? .leading : .trailing)
						.ignoresSafeArea(.container, edges: .vertical)
						.allowsHitTesting(false)
				}
			}
			.alert("Are you sure you want to logout?", isPresented: $showLogoutAlert) {
				Button("Logout", role: .destructive, action: logout)
				Button("Cancel", role: .cancel) {}
			}
			.alert(isPresented: $showBaseAlert) {
				if showConnectionHelp {
					return Alert(title: Text("Connection failed"), message: Text(baseAlertText),
						primaryButton: .default(Text("Open App Settings"), action: {
							if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
						}), secondaryButton: .cancel(Text("OK")))
				}
				return Alert(title: Text(baseAlertText))
			}
			.onAppear(perform: initView)
			.onDisappear {
				pollTimer?.invalidate()
				ParsecBackgroundManager.shared.onShortcutReconnect = nil
			}
			.disabled(busy) // disable view if busy

			// Settings screen
			SettingsView(visible: $inSettings)

			// Loading elements
			if isConnecting {
				VStack(spacing: 12) {
					ActivityIndicator(isAnimating: $isConnecting, style: .large, tint: .white)
					Text(waitingForApproval ? localizedFormat("Waiting for %@ to approve you...", connectingToName) : retryingConnect ? localizedFormat("%@ didn't answer, trying again...", connectingToName) : localizedFormat("Requesting connection to %@...", connectingToName))
						.font(.system(size: 16, weight: .medium))
						.foregroundColor(.white)
						.multilineTextAlignment(.center)
						.padding(.horizontal)
					Button(action: cancelConnection) {
						Text("Cancel")
							.font(.system(size: 15, weight: .semibold))
							.foregroundColor(.white)
							.padding(.horizontal, 20)
							.frame(minHeight: 44)
							.background(Color.white.opacity(0.2))
							.cornerRadius(8)
					}
					.padding(.top, 4)
					if SettingsHandler.showConnectionLog {
						ConnectionLogPanel()
					}
				}
				.frame(maxWidth: .infinity, maxHeight: .infinity)
				.background(Color.black.opacity(0.85).edgesIgnoringSafeArea(.all))
			}
		}
		.foregroundColor(Color("Foreground"))
	}

	private func pageList<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
		ScrollView {
			VStack {
				if railEdge != nil {
					Text(title)
						.font(.title3.weight(.semibold))
						.accessibilityAddTraits(.isHeader)
				}
				content()
			}
			.padding()
			.frame(maxWidth: .infinity)
		}
		.contentShape(Rectangle())
		.background(Color("BackgroundGray"), ignoresSafeAreaEdges: .vertical)
		.background(Color("BackgroundTab"))
		.navigationTitle(railEdge == nil ? title : "")
		.navigationBarTitleDisplayMode(.inline)
	}

	@ToolbarContentBuilder
	private var accountActions: some ToolbarContent {
		ToolbarItem(placement: .primaryAction) {
			Button {
				withAnimation(.easeInOut(duration: 0.24)) { inSettings = true }
			} label: {
				Label("Settings", systemImage: "gear")
			}
		}
		ToolbarItem(placement: logoutPlacement) {
			Button(role: .destructive, action: { showLogoutAlert = true }) {
				Label("Logout", systemImage: "rectangle.portrait.and.arrow.right")
			}
		}
	}

	private var logoutPlacement: ToolbarItemPlacement {
		if #available(iOS 16.0, *) { return .secondaryAction }
		return .topBarLeading
	}

	func initView() {
		lastHostShown = ParsecBackgroundManager.shared.lastPeerId != nil ? ParsecBackgroundManager.shared.lastHostname : nil
		if hosts.isEmpty && !MainView.lastHosts.isEmpty {
			hosts = MainView.lastHosts
			hostCountStr = hostCountText(hosts.count)
			refreshTime = MainView.lastRefreshTime
		}
		refreshHosts()
		refreshSelf()
		refreshFriends()

		ParsecBackgroundManager.shared.onShouldReconnect = { peerId in
			if let host = hosts.first(where: { $0.id == peerId }) {
				connectTo(host)
			} else {
				refreshHosts()
			}
		}

		NetworkWatcher.shared.onReturn = {
			guard NetworkHandler.clinfo != nil, !ParsecBackgroundManager.shared.hasActiveConnection else { return }
			refreshHosts()
			refreshFriends()
		}
		NetworkWatcher.shared.start()

		ParsecBackgroundManager.shared.onShortcutReconnect = {
			if !isConnecting { reconnectLastHost() }
		}
		let pending = ParsecBackgroundManager.shared.reconnectPending
		ParsecBackgroundManager.shared.reconnectPending = false

		NetworkWatcher.shared.whenKnown {
			if (SettingsHandler.autoConnectOnLaunch && ParsecBackgroundManager.shared.resumeOnLaunch || pending) && !isConnecting && !ParsecBackgroundManager.shared.hasActiveConnection, ParsecBackgroundManager.shared.lastPeerId != nil {
				reconnectLastHost()
			}
		}
	}

	func reconnectLastHost() {
		guard let peerId = ParsecBackgroundManager.shared.lastPeerId else { return }
		let hostname = ParsecBackgroundManager.shared.lastHostname ?? peerId
		let user = UserInfo(id: 0, name: "", warp: false, team_id: "")
		let stub = IdentifiableHostInfo(id: peerId, hostname: hostname, user: user, connections: 0)
		appNote(hosts.isEmpty ? "[connect] last host from the saved id, host list not loaded yet" : "[connect] last host from the saved id, host list loaded")
		connectTo(stub)
	}

	func clearLastHost() {
		ParsecBackgroundManager.shared.disableAutoReconnect()
		lastHostShown = nil
	}

	func refreshHosts() {
		guard !isRefreshing else { return }
		withAnimation {
			isRefreshing = true

			let clinfo = NetworkHandler.clinfo
			if clinfo == nil {
				isRefreshing = false
				sessionExpired = true
				return
			}

			let apiURL = URL(string: "https://kessel-api.parsec.app/v2/hosts?mode=desktop&public=false")!

			var request = URLRequest(url: apiURL)
			request.httpMethod = "GET"
			request.setValue("application/json", forHTTPHeaderField: "Content-Type")
			request.setValue("Bearer \(clinfo!.session_id)", forHTTPHeaderField: "Authorization")
			request.setValue("parsec/150-93b Windows/11 libmatoya/4.0", forHTTPHeaderField: "User-Agent")

			let task = URLSession.shared.dataTask(with: request) { (data, response, _) in
				DispatchQueue.main.async {
					defer { isRefreshing = false }

					if let data = data {
						guard let statusCode = (response as? HTTPURLResponse)?.statusCode else { return }
						if statusCode == 401 {
							refreshError = nil
							sessionExpired = true
							return
						}
						let decoder = JSONDecoder()

						if statusCode == 200 { // 200 OK
							sessionExpired = false
							guard let info: HostInfoList = try? decoder.decode(HostInfoList.self, from: data) else {
								refreshError = localizedString("Couldn't refresh hosts: bad response")
								return
							}
							refreshError = nil
							hosts.removeAll()
							if let datas = info.data {
								datas.forEach { h in
									hosts.append(IdentifiableHostInfo(id: h.peer_id, hostname: h.name, user: h.user, connections: h.players))
								}
							}
							if let lastId = ParsecBackgroundManager.shared.lastPeerId, let current = hosts.first(where: { $0.id == lastId }), current.hostname != ParsecBackgroundManager.shared.lastHostname {
								ParsecBackgroundManager.shared.lastHostname = current.hostname
								if lastHostShown != nil { lastHostShown = current.hostname }
							}

							hostCountStr = hostCountText(hosts.count)

							let formatter = DateFormatter()
							formatter.dateStyle = .short
							formatter.timeStyle = .short
							refreshTime = localizedFormat("Last refreshed at %@", formatter.string(from: Date()))
							MainView.lastHosts = hosts
							MainView.lastRefreshTime = refreshTime
						} else if statusCode == 403, let info: ErrorInfo = try? decoder.decode(ErrorInfo.self, from: data) { // 403 Forbidden
							refreshError = localizedFormat("Couldn't refresh hosts: %@", info.error)
						} else {
							refreshError = localizedFormat("Couldn't refresh hosts (HTTP %d)", statusCode)
						}
					} else {
						refreshError = localizedString("Can't reach Parsec")
					}
				}
			}
			task.resume()
		}
	}

	func hostCountText(_ count: Int) -> String {
		return localizedFormat(count == 1 ? "%d host" : "%d hosts", count)
	}

	func refreshSelf() {
		withAnimation {
			let clinfo = NetworkHandler.clinfo
			if clinfo == nil {
				return
			}

			let apiURL = URL(string: "https://kessel-api.parsec.app/me")!

			var request = URLRequest(url: apiURL)
			request.httpMethod = "GET"
			request.setValue("application/json", forHTTPHeaderField: "Content-Type")
			request.setValue("Bearer \(clinfo!.session_id)", forHTTPHeaderField: "Authorization")
			request.setValue("parsec/150-93b Windows/11 libmatoya/4.0", forHTTPHeaderField: "User-Agent")

			let task = URLSession.shared.dataTask(with: request) { (data, response, _) in
				DispatchQueue.main.async {
					if let data = data {
						guard let statusCode = (response as? HTTPURLResponse)?.statusCode else { return }
						if statusCode == 401 {
							sessionExpired = true
							return
						}
						let decoder = JSONDecoder()

						if statusCode == 200 { // 200 OK
							guard let selfInfo = try? decoder.decode(SelfInfo.self, from: data) else { return }
							userInfo = IdentifiableUserInfo(id: selfInfo.data.id, username: selfInfo.data.name)
						} else {
							guard let info: ErrorInfo = try? decoder.decode(ErrorInfo.self, from: data) else { return }

							baseAlertText = localizedFormat("Error gathering user info: %@", info.error)
							showConnectionHelp = false
							showBaseAlert = true
						}
					}
				}
			}
			task.resume()
		}
	}

	func refreshFriends() {
		withAnimation {
			let clinfo = NetworkHandler.clinfo
			if clinfo == nil {
				return
			}

			let apiURL = URL(string: "https://kessel-api.parsec.app/friendships")!

			var request = URLRequest(url: apiURL)
			request.httpMethod = "GET"
			request.setValue("application/json", forHTTPHeaderField: "Content-Type")
			request.setValue("Bearer \(clinfo!.session_id)", forHTTPHeaderField: "Authorization")
			request.setValue("parsec/150-93b Windows/11 libmatoya/4.0", forHTTPHeaderField: "User-Agent")

			let task = URLSession.shared.dataTask(with: request) { (data, response, _) in
				DispatchQueue.main.async {
					if let data = data {
						guard let statusCode = (response as? HTTPURLResponse)?.statusCode else { return }
						if statusCode == 401 {
							sessionExpired = true
							return
						}
						let decoder = JSONDecoder()

						if statusCode == 200 { // 200 OK
							guard let info: FriendInfoList = try? decoder.decode(FriendInfoList.self, from: data) else { return }
							friends.removeAll()
							if let datas = info.data {
								datas.forEach { f in
									friends.append(IdentifiableUserInfo(id: f.user_id, username: f.user_name))
								}
							}

							friendCountStr = localizedFormat(friends.count == 1 ? "%d friend" : "%d friends", friends.count)
						} else {
							guard let info: ErrorInfo = try? decoder.decode(ErrorInfo.self, from: data) else { return }

							baseAlertText = localizedFormat("Error gathering friends: %@", info.error)
							showConnectionHelp = false
							showBaseAlert = true
						}
					}
				}
			}
			task.resume()
		}
	}

	func connectTo(_ who: IdentifiableHostInfo, retried: Bool = false) {
		showConnectionHelp = false
		if NetworkWatcher.shared.noNetwork {
			appNote("[connect] no network, not trying")
			withAnimation {
				isConnecting = false
				waitingForApproval = false
				retryingConnect = false
			}
			baseAlertText = localizedString("No network connection")
			showBaseAlert = true
			return
		}

		if let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) {
			let scale = window.screen.nativeScale
			ParsecResolution.updateClientResolution(width: Int(window.bounds.width * scale), height: Int(window.bounds.height * scale))
		} else {
			// no key window yet on a launch reconnect, without this it asks the host for 3840x2160
			let screen = UIScreen.main
			let scale = screen.nativeScale
			ParsecResolution.updateClientResolution(width: Int(screen.bounds.width * scale), height: Int(screen.bounds.height * scale))
		}

		pollTimer?.invalidate()
		pollTimer = nil
		CParsec.initialize()
		DataManager.model.reset()
		ParsecBackgroundManager.shared.reconnectAttempts = 0
		connectingToName = who.hostname
		retryingConnect = retried
		withAnimation { isConnecting = true }

		connectStartedAt = Date()
		let status = CParsec.connect(who.id)
		appNote("[connect] started, status %d, network %@", status.rawValue, NetworkWatcher.shared.interfaceDescription)
		connectPolls = 0
		attemptPolicy = ConnectionAttemptPolicy()
		approvalPolls = 0
		approvalStartedAt = nil

		// Polling status
		pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
			MainActor.assumeIsolated {
				pollConnect(who)
			}
		}
	}

	func pollConnect(_ who: IdentifiableHostInfo) {
		guard isConnecting, attemptPolicy.tick(isActive: UIApplication.shared.applicationState == .active) else { return }
		let status = CParsec.getStatus()
		connectPolls += 1

		if let err = CParsec.setupError, err.at > connectStartedAt, status == PARSEC_CONNECTING || status == CONNECT_WRN_APPROVAL {
			CParsec.setupError = nil
			appNote("[connect] SDK setup failed after %d polls, retried %@: %@", connectPolls, localizedString(retryingConnect ? "yes" : "no"), err.line)
			retryOrGiveUp(who)
			return
		}

		if status == PARSEC_CONNECTING {
			if attemptPolicy.timedOut { retryOrGiveUp(who) }
			return
		}

		if ConnectionAttemptPolicy.shouldRetry(isPeerFailure: status.isPeerConnectionFailure, alreadyRetried: retryingConnect) {
			appNote("[connect] retrying peer setup, code %d", status.rawValue)
			retryOrGiveUp(who)
			return
		}

		if status == CONNECT_WRN_APPROVAL {
			if approvalStartedAt == nil {
				appNote("[connect] status %d after %d polls, retried %@", status.rawValue, connectPolls, localizedString(retryingConnect ? "yes" : "no"))
				if connectPolls >= 20 {
					retryOrGiveUp(who)
					return
				}
			}
			approvalStartedAt = approvalStartedAt ?? Date()
			approvalPolls += 1
			attemptPolicy = ConnectionAttemptPolicy()
			if !waitingForApproval { withAnimation { waitingForApproval = true } }
			if approvalPolls < 60 { return }
		}

		withAnimation {
			isConnecting = false
			waitingForApproval = false
			retryingConnect = false
		}
		appNote("[connect] result %d", status.rawValue)

		if status == PARSEC_OK {
			ParsecBackgroundManager.shared.connectionDidGoLive(peerId: who.id, hostname: hosts.first(where: { $0.id == who.id })?.hostname ?? who.hostname)
			if let c = controller {
				c.setView(.parsec)
			}
		} else {
			CParsec.disconnect()
			baseAlertText = status.connectionMessage(connecting: true)
			showConnectionHelp = status.isLocalNetworkFailure
			showBaseAlert = true
		}

		pollTimer?.invalidate()
	}

	func retryOrGiveUp(_ who: IdentifiableHostInfo) {
		pollTimer?.invalidate()
		CParsec.disconnect()
		if !retryingConnect {
			connectTo(who, retried: true)
			return
		}
		withAnimation {
			isConnecting = false
			retryingConnect = false
			waitingForApproval = false
		}
		baseAlertText = localizedFormat("%@ didn't answer the connection request", who.hostname)
		showBaseAlert = true
	}

	func cancelConnection() {
		appNote("[connect] cancelled")
		withAnimation {
			isConnecting = false
			waitingForApproval = false
			retryingConnect = false
		}

		CParsec.disconnect()

		pollTimer?.invalidate()
	}

	func logout() {
		MainView.lastHosts = []
		MainView.lastRefreshTime = ""
		removeFromKeychain(key: GLBDataModel.shared.SessionKeyChainKey)
		NetworkHandler.clinfo = nil
		ParsecBackgroundManager.shared.disableAutoReconnect()
		if let c = controller {
			c.setView(.login)
		}
	}

	func removeFromKeychain(key: String) {
		let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key]
		let status = SecItemDelete(query as CFDictionary)
		if status == errSecSuccess {
			print("Successfully removed data from keychain.")
		}
	}
}

struct MainView_Previews: PreviewProvider {
	static var previews: some View {
		MainView(nil)
	}
}

struct IdentifiableHostInfo: Identifiable {
	var id: String // Peer ID
	var hostname: String // Computer's Display Name
	var user: UserInfo // User Data
	var connections: Int // User's Connected To This Host
}

struct IdentifiableUserInfo: Identifiable {
	var id: Int // User ID
	var username: String // User Display Name
}

private struct HostCard: View {
	let host: IdentifiableHostInfo
	let connect: () -> Void

	@Environment(\.dynamicTypeSize) private var typeSize

	var body: some View {
		Group {
			if typeSize.isAccessibilitySize {
				VStack(alignment: .leading, spacing: 12) {
					avatar
					details
					connectButton
				}
			} else {
				HStack(spacing: 12) {
					avatar
					details
					connectButton
				}
			}
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 12)
		.frame(maxWidth: 400)
		.background(Color("BackgroundCard"))
		.cornerRadius(8)
		.contextMenu {
			Button(action: { UIPasteboard.general.string = host.hostname }) {
				Label("Copy Name", systemImage: "doc.on.doc")
			}
		}
	}

	private var avatar: some View {
		URLImage(url: URL(string: "https://parsecusercontent.com/cors-resize-image/w=64,h=64,fit=crop,background=white,q=90,f=jpeg/avatars/\(host.user.id)/avatar")) { image in
			image.resizable().scaledToFit()
		} placeholder: {
			Image("IconTransparent").resizable().scaledToFit()
		}
		.frame(width: 48, height: 48)
		.background(Color("BackgroundPrompt"))
		.cornerRadius(8)
		.accessibilityHidden(true)
	}

	private var details: some View {
		VStack(alignment: .leading, spacing: 3) {
			Text(host.hostname)
				.font(.headline)
			HStack(spacing: 6) {
				// Allow a wrap before the numeric tag without adding a visible space.
				Text("\(host.user.name)\u{200B}#\(String(host.user.id))")
					.lineLimit(typeSize.isAccessibilitySize ? nil : 2)
					.minimumScaleFactor(0.85)
				if host.connections > 0 {
					Label(String(host.connections), systemImage: "person.fill")
						.fixedSize()
				}
			}
			.font(.subheadline)
			.opacity(0.65)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}

	private var connectButton: some View {
		Button(action: connect) {
			Text("Connect")
				.foregroundColor(.white)
				.padding(.horizontal, 16)
				.frame(minHeight: 44)
				.background(Color("AccentColor"))
				.cornerRadius(8)
		}
		.fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
	}
}

private struct PageNavigation<Content: View>: View {
	@ViewBuilder let content: Content

	var body: some View {
		if #available(iOS 16.0, *) {
			NavigationStack { content }
		} else {
			NavigationView { content }
				.navigationViewStyle(.stack)
		}
	}
}

private extension EnvironmentValues {
	var railEdge: HorizontalEdge? {
		if #available(iOS 27.1, *) { return toolbarVerticalEdge }
		return nil
	}
}
