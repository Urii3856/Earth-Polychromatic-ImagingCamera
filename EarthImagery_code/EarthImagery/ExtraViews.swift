import SwiftUI
import MapKit

// Повноекранний перегляд із масштабуванням і переміщенням
struct ZoomView: View
{
    let item: EarthImage

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View
    {
        CachedImage(url: item.url(folder: "png"))
            .scaleEffect(scale)
            .offset(offset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(magnification.simultaneously(with: drag))
            .onTapGesture(count: 2)
            {
                withAnimation { reset() }
            }
            .background(Color.black)
            .clipped()
            .navigationTitle("Масштаб \(Int(scale * 100))%")
            .navigationBarTitleDisplayMode(.inline)
    }

    private var magnification: some Gesture
    {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(lastScale * value.magnification, 1), 6)
            }
            .onEnded { _ in
                lastScale = scale
                if scale == 1
                {
                    withAnimation { reset() }
                }
            }
    }

    private var drag: some Gesture
    {
        DragGesture()
            .onChanged { value in
                guard scale > 1 else { return }
                offset = CGSize(width: lastOffset.width + value.translation.width,
                                height: lastOffset.height + value.translation.height)
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }

    private func reset()
    {
        scale = 1
        lastScale = 1
        offset = .zero
        lastOffset = .zero
    }
}

// Обертання Землі: почерговий показ знімків за добу
struct AnimationView: View
{
    let images: [EarthImage]

    @State private var index = 0
    @State private var isPlaying = false
    @State private var delay = 0.7

    var body: some View
    {
        VStack(spacing: 16)
        {
            if images.indices.contains(index)
            {
                CachedImage(url: images[index].url(folder: "jpg"))
                    .frame(maxHeight: .infinity)
                Text(images[index].date)
                    .font(.headline)
                    .monospacedDigit()
                Text("Кадр \(index + 1) з \(images.count)")
                    .foregroundStyle(.secondary)
            }
            if images.count > 1
            {
                Slider(value: frameBinding,
                       in: 0...Double(images.count - 1),
                       step: 1)
            }
            HStack(spacing: 32)
            {
                Button { step(-1) } label:
                {
                    Image(systemName: "backward.frame.fill")
                }
                .accessibilityLabel("Попередній кадр")
                Button { isPlaying.toggle() } label:
                {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                }
                .accessibilityLabel(isPlaying ? "Пауза" : "Відтворити")
                Button { step(1) } label:
                {
                    Image(systemName: "forward.frame.fill")
                }
                .accessibilityLabel("Наступний кадр")
            }
            .font(.title)
            Picker("Швидкість", selection: $delay)
            {
                Text("Повільно").tag(1.5)
                Text("Звичайно").tag(0.7)
                Text("Швидко").tag(0.3)
            }
            .pickerStyle(.segmented)
        }
        .padding()
        .navigationTitle("Анімація доби")
        .task(id: isPlaying)
        {
            while isPlaying && !Task.isCancelled
            {
                try? await Task.sleep(for: .seconds(delay))
                if !Task.isCancelled
                {
                    step(1)
                }
            }
        }
    }

    private var frameBinding: Binding<Double>
    {
        Binding(
            get: { Double(index) },
            set: { index = Int($0) }
        )
    }

    private func step(_ value: Int)
    {
        guard !images.isEmpty else { return }
        index = (index + value + images.count) % images.count
    }
}

// Астрономічні дані про момент зйомки
struct DistanceSection: View
{
    let item: EarthImage

    var body: some View
    {
        if let satellite = item.satellite, let moon = item.moon, let sun = item.sun
        {
            GroupBox("Положення в космосі")
            {
                VStack(spacing: 8)
                {
                    row("До супутника", kilometres(satellite.length))
                    row("Від супутника до Місяця", kilometres(satellite.distance(to: moon)))
                    row("До Сонця", kilometres(sun.length))
                    row("Кут Сонце–Земля–супутник",
                        String(format: "%.1f°", satellite.angle(to: sun)))
                }
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View
    {
        LabeledContent(title, value: value)
            .font(.subheadline)
    }

    private func kilometres(_ value: Double) -> String
    {
        "\(Int(value).formatted()) км"
    }
}

// Карта з точкою, на яку спрямована камера
struct MapSection: View
{
    let coordinates: Coordinates

    private var center: CLLocationCoordinate2D
    {
        CLLocationCoordinate2D(latitude: coordinates.lat, longitude: coordinates.lon)
    }

    var body: some View
    {
        GroupBox("Центр кадру на карті")
        {
            Map(initialPosition: .region(MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(latitudeDelta: 60, longitudeDelta: 60))))
                {
                Marker("Центр кадру", coordinate: center)
            }
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

// Налаштування: ключ API та кеш
struct SettingsView: View
{
    @AppStorage("apiKey") private var apiKey = ""
    @State private var cacheSize = 0

    var body: some View
    {
        Form
        {
            Section
            {
                SecureField("DEMO_KEY", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Link("Отримати ключ", destination: URL(string: "https://api.nasa.gov")!)
            }
            header:
            {
                Text("Ключ NASA API")
            }
            footer:
            {
                Text("Якщо поле порожнє, використовується DEMO_KEY.")
            }
            Section("Збережені зображення")
            {
                LabeledContent("Розмір кешу",
                               value: ByteCountFormatter.string(fromByteCount: Int64(cacheSize),
                                                                countStyle: .file))
                Button("Очистити кеш", role: .destructive)
                {
                    ImageCache.shared.clear()
                    cacheSize = 0
                }
            }
        }
        .navigationTitle("Налаштування")
        .onAppear
        {
            cacheSize = ImageCache.shared.sizeInBytes()
        }
    }
}
