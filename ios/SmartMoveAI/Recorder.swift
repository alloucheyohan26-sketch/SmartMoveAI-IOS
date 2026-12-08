import Foundation
import CoreMotion
import CoreLocation
import Combine

/// Enregistre l'accéléromètre et le gyroscope à 50 Hz dans un CSV,
/// au MÊME format que l'appli Android :  mode,sensor,timestamp_ns,x,y,z
///
/// Conversions pour que les fichiers iPhone et Android soient comparables :
///  - accéléromètre : iOS donne des "g" avec le signe inverse d'Android
///    -> valeur Android = -valeur iOS × 9,81  (m/s²)
///  - gyroscope : rad/s, mêmes axes et même sens -> inchangé
final class Recorder: ObservableObject {

    static let shared = Recorder()

    @Published private(set) var mode: Mode? = nil
    @Published private(set) var startDate: Date? = nil
    @Published private(set) var liveAcc: [Float] = Array(repeating: 0, count: 300)
    @Published private(set) var liveGyro: [Float] = Array(repeating: 0, count: 300)

    private let motion = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 1   // une seule file : pas de mélange dans le fichier
        q.name = "smartmove.capteurs"
        return q
    }()
    private var handle: FileHandle?
    private var buffer = ""
    private var linesSinceFlush = 0
    private var currentTag = ""

    // tampons pour l'affichage en direct
    private let lock = NSLock()
    private var bufA = [Float](repeating: 0, count: 300)
    private var bufG = [Float](repeating: 0, count: 300)
    private var ia = 0
    private var ig = 0
    private var uiTimer: Timer?

    private let keeper = BackgroundKeeper()

    static var sessionsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sessions", isDirectory: true)
    }

    var isRecording: Bool { mode != nil }

    /// Démarre une session. Renvoie false si les capteurs ne sont pas disponibles.
    func start(_ m: Mode) -> Bool {
        guard mode == nil else { return false }
        guard motion.isAccelerometerAvailable, motion.isGyroAvailable else { return false }

        let dir = Recorder.sessionsDir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyyMMdd_HHmmss"
        let url = dir.appendingPathComponent("session_\(m.rawValue)_\(fmt.string(from: Date())).csv")
        guard FileManager.default.createFile(atPath: url.path, contents: nil),
              let h = try? FileHandle(forWritingTo: url) else { return false }
        handle = h
        buffer = "mode,sensor,timestamp_ns,x,y,z\n"
        linesSinceFlush = 0
        currentTag = m.rawValue
        lock.lock(); bufA = Array(repeating: 0, count: 300); bufG = Array(repeating: 0, count: 300); ia = 0; ig = 0; lock.unlock()

        motion.accelerometerUpdateInterval = 0.02
        motion.gyroUpdateInterval = 0.02
        let g = 9.81
        motion.startAccelerometerUpdates(to: queue) { [weak self] data, _ in
            guard let self = self, let d = data else { return }
            let x = -d.acceleration.x * g, y = -d.acceleration.y * g, z = -d.acceleration.z * g
            self.append("accelerometer", d.timestamp, x, y, z)
            let n = Float((x * x + y * y + z * z).squareRoot())
            self.lock.lock(); self.bufA[self.ia % 300] = abs(n - 9.81); self.ia += 1; self.lock.unlock()
        }
        motion.startGyroUpdates(to: queue) { [weak self] data, _ in
            guard let self = self, let d = data else { return }
            let r = d.rotationRate
            self.append("gyroscope", d.timestamp, r.x, r.y, r.z)
            let n = Float((r.x * r.x + r.y * r.y + r.z * r.z).squareRoot())
            self.lock.lock(); self.bufG[self.ig % 300] = n; self.ig += 1; self.lock.unlock()
        }

        keeper.start()   // garde l'appli active écran éteint
        mode = m
        startDate = Date()
        uiTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.publishLive()
        }
        return true
    }

    func stop() {
        guard mode != nil else { return }
        motion.stopAccelerometerUpdates()
        motion.stopGyroUpdates()
        queue.addOperation { [weak self] in
            guard let self = self else { return }
            self.flush()
            try? self.handle?.close()
            self.handle = nil
        }
        queue.waitUntilAllOperationsAreFinished()
        keeper.stop()
        uiTimer?.invalidate()
        uiTimer = nil
        mode = nil
        startDate = nil
    }

    // appelé uniquement depuis la file des capteurs
    private func append(_ sensor: String, _ ts: TimeInterval, _ x: Double, _ y: Double, _ z: Double) {
        buffer += String(format: "%@,%@,%lld,%.6f,%.6f,%.6f\n",
                         currentTag, sensor, Int64(ts * 1e9), x, y, z)
        linesSinceFlush += 1
        if linesSinceFlush >= 100 { flush() }   // écrit sur le disque environ chaque seconde
    }

    private func flush() {
        guard !buffer.isEmpty, let h = handle, let data = buffer.data(using: .utf8) else { return }
        h.write(data)
        buffer = ""
        linesSinceFlush = 0
    }

    private func publishLive() {
        lock.lock()
        let a = (0..<300).map { bufA[(ia + $0) % 300] }
        let gy = (0..<300).map { bufG[(ig + $0) % 300] }
        lock.unlock()
        liveAcc = a
        liveGyro = gy
    }
}

/// Sur iPhone, une appli est mise en pause quand l'écran s'éteint.
/// Pour continuer à enregistrer dans la poche, on garde une localisation
/// basse précision active pendant la session (petite flèche bleue en haut de l'écran).
/// La position n'est PAS enregistrée.
final class BackgroundKeeper: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
    }

    func start() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
