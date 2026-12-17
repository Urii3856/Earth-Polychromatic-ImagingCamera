import SwiftUI

// Кеш файлів зображень для перегляду без інтернету
struct ImageCache
{
    static let shared = ImageCache()

    private var folder: URL
    {
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return root.appendingPathComponent("EarthImages", isDirectory: true)
    }

    // API-ключ у назву файлу не потрапляє
    private func fileURL(for url: URL) -> URL
    {
        let type = url.deletingLastPathComponent().lastPathComponent
        return folder.appendingPathComponent("\(type)_\(url.lastPathComponent)")
    }

    func data(for url: URL) async throws -> Data
    {
        let file = fileURL(for: url)
        if let saved = try? Data(contentsOf: file)
        {
            return saved
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200
        {
            throw APIError.badResponse(http.statusCode)
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        return data
    }

    func sizeInBytes() -> Int
    {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { total, file in
            let values = try? file.resourceValues(forKeys: [.fileSizeKey])
            return total + (values?.fileSize ?? 0)
        }
    }

    func clear()
    {
        try? FileManager.default.removeItem(at: folder)
    }
}

// Зображення з кешем, індикатором та повторним завантаженням
struct CachedImage: View
{
    let url: URL?

    @State private var image: UIImage?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View
    {
        Group
        {
            if let image
            {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            }
            else if failed
            {
                Image(systemName: "exclamationmark.arrow.circlepath")
                    .font(.title)
                    .foregroundStyle(.secondary)
                    .onTapGesture { attempt += 1 }
                    .accessibilityLabel("Повторити завантаження")
            }
            else
            {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: "\(url?.absoluteString ?? "")\(attempt)")
        {
            await load()
        }
    }

    private func load() async
    {
        failed = false
        image = nil
        guard let url else
        {
            failed = true
            return
        }
        do
        {
            let data = try await ImageCache.shared.data(for: url)
            image = UIImage(data: data)
            failed = image == nil
        }
        catch
        {
            failed = !Task.isCancelled
        }
    }
}
