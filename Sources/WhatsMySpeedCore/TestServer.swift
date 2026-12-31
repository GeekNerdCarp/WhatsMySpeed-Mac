import Foundation

/// A place to test against. Only LibreSpeed and M-Lab let the app choose; the raw value is "service/city".
public enum TestServer: String, Codable, CaseIterable {
    case automatic
    case columbus = "mlab/Columbus", indianapolis = "mlab/Indianapolis"
    case detroit = "librespeed/Detroit", grandRapids = "librespeed/Grand Rapids"
    case chicago = "librespeed/Chicago", chicagoMLab = "mlab/Chicago"
    case atlanta = "librespeed/Atlanta", newYork = "librespeed/New York", denver = "librespeed/Denver"
    case lasVegas = "librespeed/Las Vegas", losAngeles = "librespeed/Los Angeles"
    case amsterdam = "librespeed/Amsterdam", argalasti = "librespeed/Argalasti", belgrade = "librespeed/Belgrade"
    case frankfurt = "librespeed/Frankfurt", helsinki = "librespeed/Helsinki", london = "librespeed/London"
    case noviSad = "librespeed/Novi Sad", poznan = "librespeed/Poznan", prague = "librespeed/Prague"
    case rome = "librespeed/Roma", tokyo = "librespeed/Tokyo"

    /// Nil for automatic, which leaves the choice to whichever service runs the test.
    public var service: TestService? { TestService(rawValue: String(rawValue.prefix { $0 != "/" })).flatMap { $0 == .automatic ? nil : $0 } }
    /// As the service spells it.
    var city: String { String(rawValue.drop { $0 != "/" }.dropFirst()) }
    public var name: String { self == .rome ? "Rome" : city }

    var unavailable: SpeedTestError {
        SpeedTestError(message: "The \(name) server isn't available right now. Choose another server, or Automatic.")
    }

    /// Where to ask M-Lab for servers, and the airport code in the names of that city's machines.
    var mlabSite: (latitude: Double, longitude: Double, code: String)? {
        switch self {
        case .columbus: return (39.96, -83.00, "cmh")
        case .indianapolis: return (39.77, -86.16, "ind")
        case .chicagoMLab: return (41.88, -87.63, "ord")
        default: return nil
        }
    }
}
