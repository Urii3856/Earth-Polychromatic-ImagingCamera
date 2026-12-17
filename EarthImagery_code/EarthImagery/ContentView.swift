import SwiftUI

struct ContentView: View
{
    @State private var viewModel = EarthImageViewModel()
    @State private var showCalendar = false

    var body: some View
    {
        NavigationStack
        {
            content
                .navigationTitle(viewModel.selectedDate ?? "Земля")
                .toolbar
                {
                    ToolbarItem(placement: .topBarLeading)
                    {
                        NavigationLink
                        {
                            FavoritesView(viewModel: viewModel)
                        }
                        label:
                        {
                            Image(systemName: "heart.fill")
                        }
                        .accessibilityLabel("Улюблені")
                    }
                    ToolbarItem(placement: .topBarTrailing)
                    {
                        NavigationLink
                        {
                            SettingsView()
                        }
                        label:
                        {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Налаштування")
                    }
                    ToolbarItem(placement: .topBarTrailing)
                    {
                        Button { showCalendar = true } label:
                        {
                            Image(systemName: "calendar")
                        }
                        .accessibilityLabel("Обрати дату")
                        .disabled(viewModel.availableDates.isEmpty)
                    }
                }
                .navigationDestination(for: EarthImage.self) { item in
                    DetailView(item: item, viewModel: viewModel)
                }
                .sheet(isPresented: $showCalendar)
                {
                    CalendarView(available: viewModel.availableDates,
                                 selected: viewModel.selectedDate) { date in
                        showCalendar = false
                        Task { await viewModel.load(date: date) }
                    }
                    .presentationDetents([.medium, .large])
                }
                .task { await viewModel.start() }
        }
    }

    private var collectionBinding: Binding<ImageCollection>
    {
        Binding(
            get: { viewModel.collection },
            set: { value in Task { await viewModel.change(to: value) } }
        )
    }

    @ViewBuilder private var content: some View
    {
        if viewModel.isLoading
        {
            ProgressView("Завантаження…")
        }
        else if let message = viewModel.errorMessage
        {
            ContentUnavailableView
            {
                Label("Помилка", systemImage: "wifi.exclamationmark")
            }
            description:
            {
                Text(message)
            }
            actions:
            {
                Button("Повторити") { Task { await viewModel.retry() } }
            }
        }
        else if viewModel.images.isEmpty
        {
            ContentUnavailableView("Немає знімків", systemImage: "globe")
        }
        else
        {
            List
            {
                Picker("Кольори", selection: collectionBinding)
                {
                    ForEach(ImageCollection.allCases) { value in
                        Text(value.title).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                NavigationLink
                {
                    AnimationView(images: viewModel.images)
                }
                label:
                {
                    Label("Анімація доби", systemImage: "play.circle")
                }
                ForEach(viewModel.images) { ImageRow(item: $0) }
            }
        }
    }
}

struct ImageRow: View
{
    let item: EarthImage

    var body: some View
    {
        NavigationLink(value: item)
        {
            HStack(spacing: 12)
            {
                CachedImage(url: item.url(folder: "thumbs"))
                .frame(width: 80, height: 80)
                VStack(alignment: .leading)
                {
                    Text(item.date.suffix(8)).font(.headline)
                    Text(item.caption).font(.caption)
                        .foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
    }
}

struct DetailView: View
{
    let item: EarthImage
    let viewModel: EarthImageViewModel

    var body: some View
    {
        ScrollView
        {
            VStack(alignment: .leading, spacing: 12)
            {
                NavigationLink
                {
                    ZoomView(item: item)
                }
                label:
                {
                    CachedImage(url: item.url(folder: "jpg"))
                        .frame(minHeight: 300)
                }
                .accessibilityLabel("Відкрити знімок на весь екран")
                Text(item.date).font(.headline)
                Text(item.caption)
                Label("Широта \(item.centroidCoordinates.lat, specifier: "%.2f"), довгота \(item.centroidCoordinates.lon, specifier: "%.2f")",
                      systemImage: "location")
                    .foregroundStyle(.secondary)
                DistanceSection(item: item)
                MapSection(coordinates: item.centroidCoordinates)
            }
            .padding()
        }
        .navigationTitle("Деталі")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar
        {
            Button { viewModel.toggleFavorite(item) } label:
            {
                Image(systemName: viewModel.isFavorite(item) ? "heart.fill" : "heart")
            }
            .accessibilityLabel("Улюблене")
            if let url = item.shareURL
            {
                ShareLink(item: url, subject: Text("Знімок Землі"),
                          message: Text("\(item.caption) (\(item.date))"))
            }
        }
    }
}

struct FavoritesView: View
{
    let viewModel: EarthImageViewModel

    var body: some View
    {
        Group
        {
            if viewModel.favorites.isEmpty
            {
                ContentUnavailableView("Ще немає улюблених", systemImage: "heart")
            }
            else
            {
                List(viewModel.favorites) { ImageRow(item: $0) }
            }
        }
        .navigationTitle("Улюблені")
    }
}

// Власний календар
struct CalendarView: View
{
    let available: Set<String>
    let onSelect: (String) -> Void
    let selected: String?
    @State private var year: Int
    @State private var month: Int

    private let calendar = Calendar(identifier: .gregorian)
    private let columns = Array(repeating: GridItem(.flexible()), count: 7)
    private let monthNames = ["Січень", "Лютий", "Березень", "Квітень", "Травень", "Червень",
                              "Липень", "Серпень", "Вересень", "Жовтень", "Листопад", "Грудень"]

    init(available: Set<String>, selected: String?, onSelect: @escaping (String) -> Void)
    {
        self.available = available
        self.selected = selected
        self.onSelect = onSelect
        let parts = (selected ?? "2015-06-13").split(separator: "-").compactMap { Int($0) }
        _year = State(initialValue: parts[0])
        _month = State(initialValue: parts[1])
    }

    private var firstDay: Date
    {
        calendar.date(from: DateComponents(year: year, month: month, day: 1))!
    }

    // nil = порожня клітинка перед 1-м числом (тиждень з понеділка)
    private var cells: [Int?]
    {
        let offset = (calendar.component(.weekday, from: firstDay) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: firstDay)!.count
        return Array(repeating: nil, count: offset) + (1...count).map { $0 }
    }

    var body: some View
    {
        ScrollView
        {
            VStack(spacing: 16)
            {
                HStack
                {
                    arrow("chevron.left.2", "Попередній рік") { year -= 1 }
                    arrow("chevron.left", "Попередній місяць") { shift(-1) }
                    Spacer()
                    Text("\(monthNames[month - 1]) \(String(year))").font(.headline)
                    Spacer()
                    arrow("chevron.right", "Наступний місяць") { shift(1) }
                    arrow("chevron.right.2", "Наступний рік") { year += 1 }
                }
                LazyVGrid(columns: columns, spacing: 8)
                {
                    ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"], id: \.self)
                    {
                        Text($0).font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                        if let day
                        {
                            dayButton(day)
                        }
                        else
                        {
                            Color.clear.frame(height: 44)
                        }
                    }
                }
            }
            .padding()
        }
    }

    private func arrow(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View
    {
        Button(action: action)
        {
            Image(systemName: icon).frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
    }

    private func dayButton(_ day: Int) -> some View
    {
        let key = String(format: "%04d-%02d-%02d", year, month, day)
        let enabled = available.contains(key)
        return Button { onSelect(key) } label:
        {
            Text("\(day)")
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(key == selected ? Color.accentColor.opacity(0.25) : .clear, in: Circle())
        }
        .disabled(!enabled)
    }

    private func shift(_ value: Int)
    {
        let date = calendar.date(byAdding: .month, value: value, to: firstDay)!
        year = calendar.component(.year, from: date)
        month = calendar.component(.month, from: date)
    }
}

#Preview {
    ContentView()
}
