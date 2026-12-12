import SwiftUI
#if os(watchOS)
import WatchKit
struct Movie: WKInterfaceObjectRepresentable {
    let source: URL
    func makeWKInterfaceObject(context: Context) -> WKInterfaceMovie {
        let movie = WKInterfaceMovie()
        movie.setMovieURL(source)
        return movie
    }
    func updateWKInterfaceObject(_ object: WKInterfaceMovie, context: Context) {}
}
#endif

@main
struct WristVideo: App {
    @StateObject private var bridge = Bridge()
    var body: some Scene {
        WindowGroup {
            Home().environmentObject(bridge)
                .preferredColorScheme(.dark)
                .tint(.mint)
        }
    }
}

private struct Poster: View {
    let item: Clip
    var body: some View {
        AsyncImage(url:item.poster) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            ZStack {
                LinearGradient(colors:[.indigo,.black],startPoint:.topLeading,endPoint:.bottomTrailing)
                Image(systemName:"play.circle.fill").font(.title).foregroundStyle(.mint)
            }
        }
        .aspectRatio(16.0/9.0,contentMode:.fit)
        .overlay(alignment:.bottomTrailing) {
            if !item.length.isEmpty {
                Text(item.length).font(.caption2.bold()).padding(4).background(.black.opacity(0.8),in:Capsule()).padding(4)
            }
        }.clipShape(RoundedRectangle(cornerRadius:13))
    }
}

private struct Card: View {
    let clip: Clip
    var body: some View {
        NavigationLink(value:clip) {
            VStack(alignment:.leading,spacing:4) {
                Poster(item:clip)
                Text(clip.title).font(.headline).lineLimit(3)
                if !clip.channel.isEmpty { Text(clip.channel).foregroundStyle(.secondary).font(.caption).lineLimit(1) }
            }
        }.buttonStyle(.plain)
    }
}

struct Home: View {
    @EnvironmentObject private var bridge: Bridge
    @AppStorage("saved") private var saved = Data()
    @State private var query = ""
    @State private var items = [Clip]()
    @State private var errorText = ""
    @State private var loading = false
    @State private var favoriteMode = false
    @State private var request: Task<Void,Never>?
    private var favorites: [Clip] { (try? JSONDecoder().decode([Clip].self,from:saved)) ?? [] }

    private func search() {
        request?.cancel()
        favoriteMode = false
        items = []
        errorText = ""
        loading = true
        let term = query
        request = Task {
            do {
                let found = try await Catalog.search(term)
                guard !Task.isCancelled else { return }
                items = found
            } catch {
                guard !Task.isCancelled else { return }
                errorText = (error as? VideoIssue)?.rawValue ?? "Не удалось выполнить поиск. Проверь интернет или введи ссылку."
            }
            loading = false
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:12) {
                    TextField("Запрос или ссылка",text:$query).onSubmit { search() }
                    #if os(iOS)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    #endif
                    HStack {
                        Button { search() } label: {
                            Label("Найти",systemImage:"magnifyingglass").frame(maxWidth:.infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                        Button { favoriteMode.toggle() } label: {
                            Image(systemName:favoriteMode ? "star.fill":"star").foregroundStyle(.yellow)
                        }.buttonStyle(.bordered).accessibilityLabel("Избранное")
                    }
                    if favoriteMode {
                        Text("Избранное").bold()
                        if favorites.isEmpty { Text("Открой ролик и нажми звезду.").foregroundStyle(.secondary) }
                        ForEach(favorites) { Card(clip:$0) }
                    } else if loading {
                        ProgressView("Поиск…")
                    } else {
                        if !errorText.isEmpty { Text(errorText).font(.footnote).foregroundStyle(.orange) }
                        if let last = bridge.received,items.isEmpty {
                            #if os(iOS)
                            Text("С часов").bold()
                            #else
                            Text("С iPhone").bold()
                            #endif
                            Card(clip:last)
                        }
                        if items.isEmpty {
                            #if os(watchOS)
                            Text("Для просмотра открой WristVideo на iPhone. Попробуй короткое видео.").font(.footnote).foregroundStyle(.secondary)
                            #else
                            Text("Выбери видео и отправь его на часы. Оставь приложение открытым, пока часы готовят видео.").foregroundStyle(.secondary)
                            #endif
                            ForEach(["Природа за минуту","Космос","Смешные коты"],id:\.self) { topic in
                                Button(topic) { query = topic; search() }.buttonStyle(.bordered)
                            }
                        }
                        ForEach(items) { Card(clip:$0) }
                        if !items.isEmpty { Button("На главную") { items = []; query = "" } }
                    }
                }.padding(.horizontal,8).padding(.bottom)
            }
            .navigationTitle("WristVideo")
            .navigationDestination(for:Clip.self) { item in Details(item:item) }
        }
    }
}

private struct Details: View {
    let item: Clip
    @EnvironmentObject private var bridge: Bridge
    @AppStorage("saved") private var saved = Data()
    @State private var note = ""
    @State private var preparing = false
    @State private var media: URL?
    private var favorites: [Clip] { (try? JSONDecoder().decode([Clip].self,from:saved)) ?? [] }
    private var marked: Bool { favorites.contains { $0.id == item.id } }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:10) {
                #if os(watchOS)
                if let media {
                    Movie(source:media).id(media).frame(height:100)
                    Text("Нажми ▶ и дождись загрузки.").font(.caption2)
                } else { Poster(item:item) }
                if preparing { ProgressView("Подготовка…") }
                else {
                    Button(media == nil ? "Смотреть" : "Обновить видео") {
                        preparing = true
                        note = ""
                        media = nil
                        Task {
                            do { media = try await bridge.playback(item) }
                            catch { note = error.localizedDescription }
                            preparing = false
                        }
                    }.buttonStyle(.borderedProminent)
                }
                #else
                Poster(item:item)
                Link("Открыть в YouTube",destination:item.page).buttonStyle(.borderedProminent)
                #endif
                if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(.orange) }
                Text(item.title).font(.headline)
                Text(item.channel).font(.caption).foregroundStyle(.secondary)
                Button {
                    var all = favorites.filter { $0.id != item.id }
                    if !marked { all.insert(item,at:0) }
                    if let data = try? JSONEncoder().encode(Array(all.prefix(100))) { saved = data }
                } label: { Label(marked ? "Убрать" : "В избранное",systemImage:marked ? "star.fill":"star") }
                .buttonStyle(.bordered)
                #if os(iOS)
                Button("На часы") { send() }.buttonStyle(.bordered)
                #else
                Button("На iPhone") { send() }.buttonStyle(.bordered)
                #endif
            }.padding(.horizontal,8)
        }.navigationTitle("YouTube")
    }
    private func send() {
        do { try bridge.send(item); note = "Добавлено в очередь передачи. Открой главный экран на другом устройстве." }
        catch { note = "Проверь сопряжение и запусти WristVideo на обоих устройствах." }
    }
}
