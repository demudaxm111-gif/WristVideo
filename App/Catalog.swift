import Foundation

struct Clip: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let channel: String
    let length: String
    var page: URL { URL(string: "https://www.youtube.com/watch?v=" + id)! }
    var poster: URL? { URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg") }
}

enum VideoIssue: String, LocalizedError {
    case empty = "Роликов нет или YouTube не ответил. Попробуй ссылку на видео."
    case phone = "Открой WristVideo на сопряжённом iPhone и повтори."
    case stream = "Нет совместимого видео со звуком. Попробуй другой публичный ролик."
    case address = "Нужна ссылка YouTube на отдельное видео."
    var errorDescription: String? { rawValue }
}

enum Catalog {
    static func valid(_ id: String) -> Bool {
        id.utf8.count == 11 && id.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }

    static func identifier(_ input: String) -> String? {
        let value = input.contains("://") ? input : "https://" + input
        guard let u = URLComponents(string: value), let host = u.host?.lowercased(),
              ["https","http"].contains(u.scheme ?? "") else { return nil }
        let parts = u.path.split(separator: "/").map(String.init)
        var id: String?
        if host == "youtu.be" { id = parts.first }
        if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            if parts.first == "watch" { id = u.queryItems?.first(where: { $0.name == "v" })?.value }
            if parts.count >= 2 && ["shorts","embed","live"].contains(parts[0]) { id = parts[1] }
        }
        guard let id, valid(id) else { return nil }
        return id
    }

    typealias Object = [String:Any]
    static func label(_ obj: Any?) -> String {
        guard let obj = obj as? Object else { return "" }
        if let text = obj["simpleText"] as? String { return text }
        return (obj["runs"] as? [Object])?.compactMap { $0["text"] as? String }.joined() ?? ""
    }

    static func parse(_ html: String) throws -> [Clip] {
        guard let start = html.range(of: #"ytInitialData\s*=\s*\{"#,options: .regularExpression) else { throw VideoIssue.empty }
        let rest = html[html.index(before:start.upperBound)...]
        var depth = 0, quoted = false, escaped = false
        var json = Data()
        for byte in rest.utf8 {
            json.append(byte)
            if escaped { escaped = false; continue }
            if byte == 92 && quoted { escaped = true; continue }
            if byte == 34 { quoted.toggle() }
            if quoted { continue }
            if byte == 123 { depth += 1 }
            if byte == 125 { depth -= 1; if depth == 0 { break } }
        }
        let root = try JSONSerialization.jsonObject(with: json)
        var results = [Clip]()
        func collect(_ node: Any) {
            guard results.count < 15 else { return }
            if let list = node as? [Any] { for child in list { collect(child) }; return }
            guard let obj = node as? Object else { return }
            if let video = (obj["videoRenderer"] ?? obj["compactVideoRenderer"] ?? obj["videoWithContextRenderer"]) as? Object,
               let id = video["videoId"] as? String, valid(id), !results.contains(where: { $0.id == id }) {
                let name = label(video["title"])
                results.append(Clip(id:id,title:name.isEmpty ? id : name,
                    channel:label(video["ownerText"] ?? video["shortBylineText"]),length:label(video["lengthText"])))
                return
            }
            for child in obj.values { collect(child) }
        }
        collect(root)
        if results.isEmpty { throw VideoIssue.empty }
        return results
    }

    static func search(_ input: String) async throws -> [Clip] {
        let q = input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !q.isEmpty else { throw VideoIssue.empty }
        if let id = identifier(q) {
            let item = Clip(id:id,title:"YouTube · " + id,channel:"",length:"")
            var u = URLComponents(string:"https://www.youtube.com/oembed")!
            u.queryItems = [URLQueryItem(name:"url",value:item.page.absoluteString),URLQueryItem(name:"format",value:"json")]
            if let (bytes,_) = try? await URLSession.shared.data(for: URLRequest(url:u.url!,timeoutInterval:6)),
               let obj = try? JSONSerialization.jsonObject(with: bytes) as? Object,
               let name = obj["title"] as? String {
                return [Clip(id:id,title:name,channel:obj["author_name"] as? String ?? "",length:"")]
            }
            return [item]
        }
        if q.contains("://") { throw VideoIssue.address }
        var u = URLComponents(string:"https://www.youtube.com/results")!
        u.queryItems = [URLQueryItem(name:"search_query",value:q),URLQueryItem(name:"hl",value:"ru")]
        let (data,response) = try await URLSession.shared.data(for: URLRequest(url:u.url!,timeoutInterval:16))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw VideoIssue.empty }
        return try parse(String(decoding:data,as:UTF8.self))
    }
}
