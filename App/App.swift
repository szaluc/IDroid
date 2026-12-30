import SwiftUI
import UniformTypeIdentifiers

@main struct TinyDroidApp: App {
    var body: some Scene { WindowGroup { Library() } }
}

struct Library: View {
    @State private var apks: [URL] = []
    @State private var picking = false
    @State private var failure: String?
    private let docs = URL.documentsDirectory

    var body: some View {
        NavigationStack {
            List {
                if let failure { Text(failure).foregroundStyle(.red) }
                ForEach(apks, id: \.self) { url in
                    VStack(alignment: .leading) {
                        Text(url.lastPathComponent)
                        Text(report(url)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onDelete { set in
                    set.forEach { try? FileManager.default.removeItem(at: apks[$0]) }
                    reload()
                }
            }
            .navigationTitle("TinyDroid")
            .toolbar { Button("Добавить APK", systemImage: "plus") { picking = true } }
            .fileImporter(isPresented: $picking,
                          allowedContentTypes: [UTType(filenameExtension: "apk") ?? .data],
                          onCompletion: add)
            .onAppear(perform: reload)
        }
    }

    private func reload() {
        let all = (try? FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
        apks = all.filter { $0.pathExtension.lowercased() == "apk" }
    }

    private func add(_ result: Result<URL, Error>) {
        do {
            let src = try result.get()
            let scoped = src.startAccessingSecurityScopedResource()
            defer { if scoped { src.stopAccessingSecurityScopedResource() } }
            let dst = docs.appending(path: src.lastPathComponent)
            if !FileManager.default.fileExists(atPath: dst.path) {
                try FileManager.default.copyItem(at: src, to: dst)
            }
            failure = nil
        } catch {
            failure = "Не удалось добавить APK: \(error.localizedDescription)"
        }
        reload()
    }
}

func report(_ url: URL) -> String {
    let names = zipNames(url)
    if !names.contains("AndroidManifest.xml") { return "Это не APK" }
    let libs = names.filter { $0.hasPrefix("lib/") }
    if libs.isEmpty { return "Только Java/Kotlin: лучший кандидат" }
    if libs.contains(where: { $0.hasPrefix("lib/arm64-v8a/") }) { return "Есть ARM64-код: кандидат" }
    return "Нет ARM64-библиотек: не поддерживается"
}

/// File names from the ZIP central directory.
func zipNames(_ url: URL) -> [String] {
    guard let d = try? Data(contentsOf: url, options: .mappedIfSafe), d.count >= 22 else { return [] }
    func le(_ at: Int, _ n: Int) -> Int { (0..<n).reduce(0) { $0 | Int(d[at + $1]) << (8 * $1) } }
    var end = d.count - 22
    while end > max(0, d.count - 65557), le(end, 4) != 0x06054b50 { end -= 1 }
    guard le(end, 4) == 0x06054b50 else { return [] }
    var at = le(end + 16, 4)
    var names: [String] = []
    for _ in 0..<le(end + 10, 2) {
        guard at + 46 <= d.count, le(at, 4) == 0x02014b50 else { break }
        let n = le(at + 28, 2)
        guard at + 46 + n <= d.count else { break }
        names.append(String(decoding: d[(at + 46)..<(at + 46 + n)], as: UTF8.self))
        at += 46 + n + le(at + 30, 2) + le(at + 32, 2)
    }
    return names
}
