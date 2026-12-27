import Foundation
import mParticle_Apple_SDK
import ObjectiveC.runtime
import UIKit

// MARK: - AutoScreenProbeViewController

private final class AutoScreenProbeViewController: UIViewController {}

// MARK: - AutoScreenDetailViewController

private final class AutoScreenDetailViewController: UIViewController {
    var onViewDidAppear: (() -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onViewDidAppear?()
    }
}

// MARK: - AutoScreenTestSceneDelegate

@objc(AutoScreenTestSceneDelegate)
private final class AutoScreenTestSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        _ = session
        _ = connectionOptions
        guard let windowScene = scene as? UIWindowScene else { return }
        let testWindow = UIWindow(windowScene: windowScene)
        testWindow.frame = windowScene.coordinateSpace.bounds
        testWindow.rootViewController = AutoScreenProbeViewController()
        testWindow.makeKeyAndVisible()
        window = testWindow
        if let appDelegate = UIApplication.shared.delegate as? AutoScreenTestAppDelegate {
            appDelegate.attachWindow(testWindow)
        }
    }
}

// MARK: - AutoScreenTestAppDelegate

private final class AutoScreenTestAppDelegate: UIResponder, UIApplicationDelegate {
    // MARK: Internal

    var window: UIWindow?

    func attachWindow(_ newWindow: UIWindow) {
        window = newWindow
        startScenarioIfReady()
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        _ = application
        _ = options
        let configuration = UISceneConfiguration(
            name: connectingSceneSession.configuration.name,
            sessionRole: connectingSceneSession.role
        )
        configuration.delegateClass = AutoScreenTestSceneDelegate.self
        configuration.storyboard = nil
        return configuration
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        _ = launchOptions
        registerRoktKitStubClassIfNeeded()

        let env = ProcessInfo.processInfo.environment
        let scenario = env["MPARTICLE_AUTO_SCREEN_SCENARIO"] ?? "unknown"
        let apiKey = env["MPARTICLE_API_KEY"] ?? ("us1-" + String(repeating: "0", count: 32))
        let apiSecret = env["MPARTICLE_API_SECRET"] ?? "fake-secret-for-integration-tests"

        let hasSceneManifest = Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest") != nil
        if !hasSceneManifest {
            let testWindow: UIWindow
            if let windowScene = application.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                testWindow = UIWindow(windowScene: windowScene)
                testWindow.frame = windowScene.coordinateSpace.bounds
            } else {
                testWindow = UIWindow(frame: UIScreen.main.bounds)
            }
            testWindow.rootViewController = AutoScreenProbeViewController()
            testWindow.makeKeyAndVisible()
            attachWindow(testWindow)
        }

        let options = MParticleOptions(key: apiKey, secret: apiSecret)
        let identityRequest = MPIdentityApiRequest.withEmptyUser()
        identityRequest.email = "foo@example.com"
        identityRequest.customerId = "123456"
        options.identifyRequest = identityRequest
        options.logLevel = .verbose
        options.onIdentifyComplete = { [weak self] _, error in
            DispatchQueue.main.async {
                if let error {
                    print("AutoScreen integration identify failed: \(error.localizedDescription)")
                    exit(4)
                }
                self?.identifiedScenario = scenario
                self?.startScenarioIfReady()
                DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) { [weak self] in
                    if self?.didStartFlow != true {
                        print("AutoScreen integration window was not attached before timeout")
                        exit(2)
                    }
                }
            }
        }

        let networkOptions = MPNetworkOptions()
        networkOptions.configHost = "127.0.0.1"
        networkOptions.eventsHost = "127.0.0.1"
        networkOptions.identityHost = "127.0.0.1"
        networkOptions.pinningDisabled = true
        options.networkOptions = networkOptions

        MParticle.sharedInstance().start(with: options)

        DispatchQueue.main.asyncAfter(deadline: .now() + 30.0) { [weak self] in
            if self?.identifiedScenario == nil {
                print("AutoScreen integration timed out waiting for identify")
                exit(3)
            }
        }
        return true
    }

    // MARK: Private

    private var identifiedScenario: String?
    private var didStartFlow = false
    private var didLogControlEvent = false

    private func registerRoktKitStubClassIfNeeded() {
        // MPBackendController.isRoktKitPresent checks NSClassFromString("MPKitRokt").
        // Registering a minimal runtime stub lets this app verify screen_view_id
        // injection without linking the external Rokt kit package.
        guard NSClassFromString("MPKitRokt") == nil,
              let stubClass = objc_allocateClassPair(NSObject.self, "MPKitRokt", 0) else {
            return
        }
        objc_registerClassPair(stubClass)
    }

    private func startScenarioIfReady() {
        guard !didStartFlow,
              let scenario = identifiedScenario,
              window?.rootViewController != nil else {
            return
        }
        didStartFlow = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            guard let rootViewController = self?.window?.rootViewController else {
                exit(2)
            }
            let detailViewController = AutoScreenDetailViewController()
            detailViewController.modalPresentationStyle = .fullScreen
            detailViewController.onViewDidAppear = { [weak self] in
                guard let self, !self.didLogControlEvent else { return }
                self.didLogControlEvent = true
                // Allow the swizzled viewDidAppear hook to emit before flushing the batch.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    let mparticle = MParticle.sharedInstance()
                    mparticle.logEvent(
                        "AutoScreenCheckDone",
                        eventType: .other,
                        eventInfo: ["scenario": scenario]
                    )
                    mparticle.upload()

                    DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
                        exit(0)
                    }
                }
            }
            rootViewController.present(detailViewController, animated: false)

            DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) { [weak self] in
                if self?.didLogControlEvent != true {
                    print("AutoScreenDetailViewController did not appear before timeout")
                    exit(5)
                }
            }
        }
    }
}

func runAutoScreenIntegrationTest() -> Never {
    UIApplicationMain(
        CommandLine.argc,
        CommandLine.unsafeArgv,
        nil,
        NSStringFromClass(AutoScreenTestAppDelegate.self)
    )
    exit(0)
}
