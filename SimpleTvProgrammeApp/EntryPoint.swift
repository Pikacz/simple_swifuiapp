// Here you find all entry point functions (AppDelegate / SceneDelegate)
// and some fundamental types in application

import Combine
import UIKit
import SwiftUI


// MARK: - AppDelegate -

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        return true
    }

    // MARK: UISceneSession Lifecycle

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        return UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
    }

    func application(
        _ application: UIApplication,
        didDiscardSceneSessions sceneSessions: Set<UISceneSession>
    ) {
    }
}

// MARK: - SceneDelegate -

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?


    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = (scene as? UIWindowScene) else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = MainNavigationController(
            rootViewController:  AppScreen.main.makeViewController(appModel: AppModel(osLayer: .default))
        )
        window.makeKeyAndVisible()
        self.window = window
    }

    func sceneDidDisconnect(_ scene: UIScene) {
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
    }

    func sceneWillResignActive(_ scene: UIScene) {
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
    }
}

// MARK: - Screens -

enum AppScreen {
    case main
    
    func makeViewController(
        appModel: AppModel
    ) -> UIViewController {
        switch self {
        case .main:
            return MainScreenViewController(model: appModel)
        }
    }
}

// MARK: - MainNavigationController -

fileprivate final class AppNavigationBar: UINavigationBar {
    override init(frame: CGRect) {
        super.init(frame: frame)
        initialize()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        initialize()
    }
    
    private func initialize() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = AppColorUiKit.hex020215
        appearance.titleTextAttributes = [
            .foregroundColor: AppColorUiKit.hexFFFFFF
        ]
        standardAppearance = appearance
        tintColor = AppColorUiKit.hexFFFFFF
        isTranslucent = false
        prefersLargeTitles = false
    }
}

fileprivate final class MainNavigationController: UINavigationController {
    override init(rootViewController: UIViewController) {
        super.init(navigationBarClass: AppNavigationBar.self, toolbarClass: nil)
        self.viewControllers = [rootViewController]
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }
}

// MARK: - AppModel -

@MainActor
protocol ModelRepository {
    func _onRefreshTick(currentTime: TimeInterval)
    // Note that I did not implement logging in - these are just for demonstration purposes
    func _onUserLoggedOut()
    func _onUserLoggedIn()
}

@MainActor
class AppModel {
#if DEBUG
    static let previewInstance: AppModel = {
        if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            return AppModel(osLayer: .default)
        }
        fatalError("AppModel.previewInstance is only menat for previewing views. Propagate AppModel from AppDelegate")
    }()
#endif
    
    let currentTime = CurrentValueSubject<Date, Never>(Date())
    let apiService: ApiService
    let images: ServerImagesRepository
    private(set) var epg: EpgRepository!
    
    let timeFormatter: TimeFormatter
    
    @inline(__always)
    private var allRepositories: [ModelRepository] {
        return [
            images,
            epg,
        ]
    }
    
    
    fileprivate init(osLayer: OsLayer) {
        timeFormatter = TimeFormatter(osLayer: osLayer)
        images = ServerImagesRepository(osLayer: osLayer)
        apiService = ApiService(osLayer: osLayer, imagesRepository: images)
        epg = EpgRepository(
            osLayer: osLayer,
            apiService: apiService,
            onError: { [weak self] error in
                self?.onServerError(error: error)
            }
        )
        
        refreshTick(osLayer: osLayer)
        Task { @MainActor [weak self] in
            while let self {
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                } catch {
                    fatalError("Main refresh loop did broke!")
                }
                self.refreshTick(osLayer: osLayer)
            }
        }
    }
    
    @inline(__always)
    private func refreshTick(osLayer: OsLayer) {
        let currentTime = osLayer.currentDate()
        let currentTimeFloat = currentTime.timeIntervalSince1970
        
        self.currentTime.value = currentTime
        for repository in self.allRepositories {
            repository._onRefreshTick(currentTime: currentTimeFloat)
        }
    }
    
    func onServerError(error: ApiService.DefaultError) {
        switch error {
        case .unauthenticated:
            // TODO: Present dialog to user?
            logOutUser()
        }
    }
    
    func logOutUser() {
        // TODO: login screen & navigation to login screen is not implemented yet!
        for repository in allRepositories {
            repository._onUserLoggedOut()
        }
    }
    
    func userDidLogIn(
        token: String,
        system: String
    ) {
        apiService.system = system
        apiService.token = token
        for repository in allRepositories {
            repository._onUserLoggedIn()
        }
        
    }
}

#if DEBUG
func previewStaticImage(url: String) -> ServerImagesRepository.ServerImage {
    return AppModel.previewInstance.images.withContext {
        $0.getStaticImage(URL(string: url)!)
    }
}

func previewChannelLogo(url: String) -> ServerImagesRepository.ServerImage {
    return AppModel.previewInstance.images.withContext {
        $0.getChannelLogo(URL(string: url)!)
    }
}

func previewSlides(url: String) -> ServerImagesRepository.ServerImage {
    return AppModel.previewInstance.images.withContext {
        $0.getSlides(URL(string: url)!)
    }
}
#endif

// MARK: - Dependency Injection -

// I would argue that these are all things you need to inject in order to write any unit test you want.
nonisolated final class OsLayer: Sendable {
    
    static let `default`: OsLayer = OsLayer(
        createUrlSession: {
            URLSession(configuration: $0)
        },
        currentDate: { Date() },
        currentCalendar: { Calendar.current },
        currentLocale: { Locale.current },
        fileManager: { FileManager.default }
    )
    
    // Just create urlSession
    // -> we inject networking so in tests we can override server responses
    let createUrlSession: @Sendable (_ configuration: URLSessionConfiguration) -> URLSession
    
    // Just return current date
    // -> we inject current date so in tests we can override current time
    let currentDate: @Sendable () -> Date
    
    // Just return current calendar
    // -> we inject current date so in tests we can override Callendar.current
    let currentCalendar: @Sendable () -> Calendar
    
    // Just return current locale
    // -> we inject current date so in tests we can override Locale.current
    let currentLocale: @Sendable () -> Locale
    
    // Just return File Manager
    // -> we inject current date so in tests we can override hard drive access.
    let fileManager: @Sendable () -> FileManager
    
    
    // mach_absolute_time is helpful for in code performance measurements.
    // I think that unit testing for machAbsoluteTime would be over-engineering.
    // If you disagree feel free to change :)
    func machAbsoluteTime() -> UInt64 {
        return mach_absolute_time()
    }
    
    private let timebaseNumerator: UInt64
    private let timebaseDenominator: UInt64
    private let timebaseSecondsRatio: TimeInterval
    
    // `machAbsoluteTime` returns some arbitrary values that are usefull only
    // for diffing. Nanoseconds are a bit easier to understand to humans :)
    func machAbsoluteTimeToNanoseconds(diff: UInt64) -> UInt64 {
        return diff * timebaseNumerator / timebaseDenominator
    }
    
    func machAbsoluteTimeToSeconds(diff: UInt64) -> TimeInterval {
        return Double(diff) * timebaseSecondsRatio
    }
    
    
    init(
        createUrlSession: @escaping @Sendable (_: URLSessionConfiguration) -> URLSession,
        currentDate: @escaping @Sendable () -> Date,
        currentCalendar: @escaping @Sendable () -> Calendar,
        currentLocale: @escaping @Sendable () -> Locale,
        fileManager: @escaping @Sendable () -> FileManager
    ) {
        self.createUrlSession = createUrlSession
        self.currentDate = currentDate
        self.currentCalendar = currentCalendar
        self.currentLocale = currentLocale
        self.fileManager = fileManager
        
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        timebaseNumerator = UInt64(timebase.numer)
        timebaseDenominator = UInt64(timebase.denom)
        timebaseSecondsRatio = TimeInterval(timebase.numer) / (TimeInterval(timebase.denom) * 1_000_000_000.0)
    }
}
