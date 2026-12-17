import Foundation

enum APIConfig
{
    static var key: String
    {
        let saved = UserDefaults.standard.string(forKey: "apiKey") ?? ""
        return saved.isEmpty ? "DEMO_KEY" : saved
    }
}

// Набір знімків: природні або покращені кольори
enum ImageCollection: String, CaseIterable, Identifiable
{
    case natural
    case enhanced

    var id: String { rawValue }

    var title: String
    {
        switch self
        {
        case .natural: return "Природні"
        case .enhanced: return "Покращені"
        }
    }
}

// Положення тіла в системі координат J2000, км
struct Position: Codable, Hashable
{
    let x: Double
    let y: Double
    let z: Double

    var length: Double { (x * x + y * y + z * z).squareRoot() }

    func distance(to other: Position) -> Double
    {
        Position(x: x - other.x, y: y - other.y, z: z - other.z).length
    }

    // Кут між двома напрямками від центра Землі, градуси
    func angle(to other: Position) -> Double
    {
        let dot = x * other.x + y * other.y + z * other.z
        let cosine = dot / (length * other.length)
        return acos(min(max(cosine, -1), 1)) * 180 / .pi
    }
}

struct Coordinates: Codable, Hashable
{
    let lat: Double
    let lon: Double
}

struct EarthImage: Codable, Identifiable, Hashable
{
    let identifier: String
    let image: String
    let caption: String
    let date: String                 // "2015-10-31 00:36:33"
    let centroidCoordinates: Coordinates

    let satellite: Position?
    let moon: Position?
    let sun: Position?

    var id: String { identifier }

    var collection: ImageCollection
    {
        image.contains("_RGB_") ? .enhanced : .natural
    }

    enum CodingKeys: String, CodingKey
    {
        case identifier, image, caption, date
        case centroidCoordinates = "centroid_coordinates"
        case satellite = "dscovr_j2000_position"
        case moon = "lunar_j2000_position"
        case sun = "sun_j2000_position"
    }

    // folder: "thumbs" (мініатюра), "jpg" або "png"
    func url(folder: String) -> URL?
    {
        let path = date.prefix(10).replacingOccurrences(of: "-", with: "/")
        let ext = folder == "png" ? "png" : "jpg"
        return URL(string: "https://api.nasa.gov/EPIC/archive/\(collection.rawValue)/\(path)/\(folder)/\(image).\(ext)?api_key=\(APIConfig.key)")
    }

    // Публічне посилання без ключа, щоб не передати його іншим
    var shareURL: URL?
    {
        let path = date.prefix(10).replacingOccurrences(of: "-", with: "/")
        return URL(string: "https://epic.gsfc.nasa.gov/archive/\(collection.rawValue)/\(path)/jpg/\(image).jpg")
    }
}

enum APIError: LocalizedError
{
    case badURL
    case badResponse(Int)

    var errorDescription: String?
    {
        switch self
        {
        case .badURL: return "Некоректна адреса запиту"
        case .badResponse(let code): return "Помилка сервера: \(code)"
        }
    }
}
