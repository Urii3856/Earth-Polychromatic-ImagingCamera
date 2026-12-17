import Foundation
import Observation

@MainActor
@Observable
final class EarthImageViewModel
{
    private(set) var images: [EarthImage] = []
    private(set) var availableDates: Set<String> = []
    private(set) var favorites: [EarthImage] = []
    private(set) var selectedDate: String?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var collection: ImageCollection = .natural

    private let service: EarthImageProviding
    private let store: FavoritesStore

    init(service: EarthImageProviding = EPICService())
    {
        self.service = service
        let store = FavoritesStore()
        self.store = store
        favorites = store.load()
    }

    // Перший запуск: список дат, потім знімки за останню
    func start() async
    {
        guard availableDates.isEmpty else { return }
        isLoading = true
        errorMessage = nil
        do
        {
            let requested = collection
            let dates = try await service.availableDates(in: requested)
            guard requested == collection else { return }
            availableDates = Set(dates)
            if let latest = availableDates.max()
            {
                await load(date: latest)
                return
            }
        }
        catch
        {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func load(date: String) async
    {
        selectedDate = date
        images = []
        isLoading = true
        errorMessage = nil
        do
        {
            let requested = collection
            let result = try await service.images(for: date, in: requested)
            guard requested == collection else { return }
            guard date == selectedDate else { return }   // обрано вже іншу дату
            images = result
        }
        catch
        {
            guard date == selectedDate else { return }
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    // Перемикання між природними та покращеними кольорами
    func change(to newCollection: ImageCollection) async
    {
        guard newCollection != collection else { return }
        collection = newCollection
        availableDates = []
        images = []
        selectedDate = nil
        await start()
    }

    func retry() async
    {
        if let date = selectedDate
        {
            await load(date: date)
        }
        else
        {
            await start()
        }
    }

    func isFavorite(_ item: EarthImage) -> Bool
    {
        favorites.contains { $0.id == item.id }
    }

    func toggleFavorite(_ item: EarthImage)
    {
        if isFavorite(item)
        {
            favorites.removeAll { $0.id == item.id }
            store.remove(id: item.id)
        }
        else
        {
            favorites.append(item)
            store.add(item)
        }
    }
}
