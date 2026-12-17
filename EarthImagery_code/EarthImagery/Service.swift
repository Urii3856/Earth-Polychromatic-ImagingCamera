import Foundation
import SwiftData

protocol EarthImageProviding
{
    func availableDates(in collection: ImageCollection) async throws -> [String]
    func images(for date: String, in collection: ImageCollection) async throws -> [EarthImage]
}

struct EPICService: EarthImageProviding
{
    private let base = "https://api.nasa.gov/EPIC/api"

    func availableDates(in collection: ImageCollection) async throws -> [String]
    {
        try await load("\(base)/\(collection.rawValue)/available")
    }

    func images(for date: String, in collection: ImageCollection) async throws -> [EarthImage]
    {
        try await load("\(base)/\(collection.rawValue)/date/\(date)")
    }

    private func load<T: Decodable>(_ address: String) async throws -> T
    {
        guard let url = URL(string: "\(address)?api_key=\(APIConfig.key)") else { throw APIError.badURL }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200
        {
            throw APIError.badResponse(http.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

// Постійна модель SwiftData
@Model
final class FavoriteImage
{
    @Attribute(.unique) var identifier: String
    var payload: Data          // закодований EarthImage
    var addedAt: Date

    init(identifier: String, payload: Data, addedAt: Date = .now)
    {
        self.identifier = identifier
        self.payload = payload
        self.addedAt = addedAt
    }
}

// Локальне збереження улюблених
@MainActor
final class FavoritesStore
{
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init()
    {
        do
        {
            container = try ModelContainer(for: FavoriteImage.self)
        }
        catch
        {
            fatalError("Не вдалося створити сховище: \(error)")
        }
    }

    private func entities() -> [FavoriteImage]
    {
        let descriptor = FetchDescriptor<FavoriteImage>(sortBy: [SortDescriptor(\.addedAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    func load() -> [EarthImage]
    {
        entities().compactMap { try? JSONDecoder().decode(EarthImage.self, from: $0.payload) }
    }

    func add(_ item: EarthImage)
    {
        guard let data = try? JSONEncoder().encode(item) else { return }
        context.insert(FavoriteImage(identifier: item.id, payload: data))
        try? context.save()
    }

    func remove(id: String)
    {
        for entity in entities() where entity.identifier == id
        {
            context.delete(entity)
        }
        try? context.save()
    }
}
