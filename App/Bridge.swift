import Foundation
import Combine
import WatchConnectivity
#if os(iOS)
import YouTubeKit
#endif

final class Bridge: NSObject, ObservableObject, WCSessionDelegate {
    @Published var received: Clip?
    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated { read(session.receivedApplicationContext) }
    }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String:Any]) {
        read(applicationContext)
    }
    private func read(_ data: [String:Any]) {
        guard let bytes = data["clip"] as? Data, let item = try? JSONDecoder().decode(Clip.self,from:bytes),
              Catalog.valid(item.id) else { return }
        DispatchQueue.main.async { self.received = item }
    }
    func send(_ clip: Clip) throws {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { throw VideoIssue.phone }
        try WCSession.default.updateApplicationContext(["clip":try JSONEncoder().encode(clip)])
    }
    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    func session(_ session: WCSession, didReceiveMessage message: [String:Any],
                 replyHandler: @escaping ([String:Any])->Void) {
        guard let id = message["video"] as? String, Catalog.valid(id) else { replyHandler(["error":true]); return }
        Task {
            do {
                let video = YouTube(videoID:id,methods:[.local])
                let streams = try await video.streams
                guard let stream = streams.filterVideoAndAudio().filter({ $0.isNativelyPlayable && $0.fileExtension == .mp4 }).lowestResolutionStream()
                    else { throw VideoIssue.stream }
                try await stream.waitUntilAvailable()
                replyHandler(["url":stream.url.absoluteString])
            } catch { replyHandler(["error":true]) }
        }
    }
    #else
    func playback(_ clip: Clip) async throws -> URL {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { throw VideoIssue.phone }
        return try await withCheckedThrowingContinuation { continuation in
            session.sendMessage(["video":clip.id],replyHandler: { answer in
                guard let value = answer["url"] as? String,let u = URL(string:value),
                      u.scheme == "https",let host = u.host?.lowercased(),
                      host == "googlevideo.com" || host.hasSuffix(".googlevideo.com") else {
                    continuation.resume(throwing:VideoIssue.stream)
                    return
                }
                continuation.resume(returning:u)
            }, errorHandler: { _ in continuation.resume(throwing:VideoIssue.phone) })
        }
    }
    #endif
}
