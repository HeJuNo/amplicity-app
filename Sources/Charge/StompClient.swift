import Foundation

@MainActor
final class StompClient: NSObject, URLSessionWebSocketDelegate {
    var onConnected: (() -> Void)?
    var onFrame: ((StompFrame) -> Void)?
    var onDisconnected: (() -> Void)?

    private let url: URL
    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private var parser = StompFrameParser()
    private var subscriptions: [(id: String, destination: String)] = []
    private var isActive = false
    private var isConnected = false
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?

    init(url: URL = Config.webSocketURL) {
        self.url = url
        super.init()
    }

    func connect() {
        guard !isActive else {
            Log.charge.debug("websocket: connect ignored, already active")
            return
        }
        Log.charge.info("websocket: open \(url.host ?? "-")\(url.path)")
        isActive = true
        open()
    }

    func subscribe(id: String, destination: String) {
        subscriptions.removeAll { $0.id == id }
        subscriptions.append((id, destination))
        Log.charge.debug("websocket: subscribe id=\(id) destination=\(destination) connected=\(isConnected)")
        if isConnected {
            sendSubscribe(id: id, destination: destination)
        }
    }

    func disconnect() {
        Log.charge.debug("websocket: disconnect")
        isActive = false
        isConnected = false
        receiveTask?.cancel()
        heartbeatTask?.cancel()
        reconnectTask?.cancel()
        receiveTask = nil
        heartbeatTask = nil
        reconnectTask = nil
        onConnected = nil
        onFrame = nil
        onDisconnected = nil
        if task != nil {
            send("DISCONNECT\n\n\0")
        }
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        subscriptions.removeAll()
    }

    private func open() {
        Log.charge.debug("websocket: opening connection")
        reconnectTask?.cancel()
        session?.invalidateAndCancel()

        let configuration = URLSessionConfiguration.default
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        self.session = session
        parser = StompFrameParser()
        isConnected = false

        let task = session.webSocketTask(with: url)
        self.task = task
        task.resume()
        listen(on: task)
    }

    private func listen(on task: URLSessionWebSocketTask) {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    let message = try await task.receive()
                    switch message {
                    case let .string(text):
                        self.handle(Data(text.utf8))
                    case let .data(data):
                        self.handle(data)
                    @unknown default:
                        break
                    }
                } catch {
                    Log.charge.error("websocket: receive failed: \(Log.describe(error))")
                    return
                }
            }
        }
    }

    private func handle(_ data: Data) {
        parser.append(data)
        while let frame = parser.next() {
            if frame.command == "CONNECTED" {
                isConnected = true
                Log.charge.info("websocket: STOMP connected, subscriptions=\(subscriptions.count)")
                startHeartbeat()
                onConnected?()
                for subscription in subscriptions {
                    sendSubscribe(id: subscription.id, destination: subscription.destination)
                }
            } else {
                Log.charge.debug("websocket: frame \(frame.command)")
                onFrame?(frame)
            }
        }
    }

    private func sendSubscribe(id: String, destination: String) {
        Log.charge.debug("websocket: sending SUBSCRIBE id=\(id) destination=\(destination)")
        send("SUBSCRIBE\nid:\(id)\ndestination:\(destination)\n\n\0")
    }

    private func sendConnect() {
        send("CONNECT\naccept-version:1.2\nhost:api.amplicity.eu\nheart-beat:15000,15000\n\n\0")
    }

    private func send(_ text: String) {
        task?.send(.string(text)) { error in
            if let error {
                Log.charge.error("websocket: send failed: \(Log.describe(error))")
            }
        }
    }

    private func startHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled, let self, self.isConnected else { return }
                self.send("\n")
            }
        }
    }

    private func scheduleReconnect() {
        guard isActive, reconnectTask == nil else { return }
        Log.charge.info("websocket: reconnecting in 5s")
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self, self.isActive else { return }
            self.reconnectTask = nil
            self.open()
        }
    }

    private func handleClose() {
        Log.charge.info("websocket: closed, active=\(isActive)")
        isConnected = false
        heartbeatTask?.cancel()
        onDisconnected?()
        if isActive {
            scheduleReconnect()
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocolName: String?
    ) {
        Task { @MainActor in
            Log.charge.info("websocket: transport open, protocol=\(protocolName ?? "-")")
            self.sendConnect()
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        Task { @MainActor in
            Log.charge.info("websocket: transport closed code=\(closeCode.rawValue)")
            self.handleClose()
        }
    }
}
