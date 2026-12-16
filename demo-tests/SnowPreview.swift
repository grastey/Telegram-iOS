import UIKit

@main
final class SnowPreviewApp: UIResponder, UIApplicationDelegate {}

@objc(SnowPreviewSceneDelegate)
final class SnowPreviewSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = SnowPreviewController()
        self.window = window
        window.makeKeyAndVisible()
    }
}

final class SnowPreviewController: UIViewController {
    private let accountId: Int64 = -9000044
    private var snow: GhostGramSnowView!
    private var results: [String: Bool] = [:]
    private var options = GhostGramSnowSettings.Options()

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = UIColor(red: 0.65, green: 0.83, blue: 0.94, alpha: 1)
        let background = UIView(frame: self.view.bounds)
        background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let gradient = CAGradientLayer()
        gradient.frame = background.bounds
        gradient.colors = [UIColor(red: 0.65, green: 0.86, blue: 0.84, alpha: 1).cgColor,
                           UIColor(red: 0.69, green: 0.76, blue: 0.95, alpha: 1).cgColor]
        background.layer.addSublayer(gradient)
        self.view.addSubview(background)
        self.options.enabled = false
        self.options.style = 1
        self.options.opacity = 0.95
        self.options.density = 0.8
        self.options.size = 0.75
        self.options.saveEnergy = false
        GhostGramSnowSettings.setOptions(self.options, accountId: self.accountId)
        self.snow = GhostGramSnowView(accountId: self.accountId)
        self.snow.frame = self.view.bounds
        self.snow.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(self.snow)
        for (index, text) in ["РЎРѕРѕР±С‰РµРЅРёРµ РѕСЃС‚Р°С‘С‚СЃСЏ РЅР°Рґ СЃРЅРµРіРѕРј", "РЎРЅРµРі РїРѕРІРµСЂС… СЃРІРµС‚Р»С‹С… РѕР±РѕРµРІ"].enumerated() {
            let bubble = UILabel(frame: CGRect(x: 24, y: CGFloat(240 + index * 110), width: self.view.bounds.width - 48, height: 76))
            bubble.backgroundColor = .white
            bubble.textColor = .black
            bubble.textAlignment = .center
            bubble.numberOfLines = 2
            bubble.font = .systemFont(ofSize: 18)
            bubble.text = text
            bubble.layer.cornerRadius = 18
            bubble.clipsToBounds = true
            self.view.addSubview(bubble)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Wait relative to the previous PNG write even on a slow simulator.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            self.capture("00-off")
            try? await Task.sleep(nanoseconds: 600_000_000)
            self.options.enabled = true
            GhostGramSnowSettings.setOptions(self.options, accountId: self.accountId)
            self.results["seededImmediately"] = self.snow.visibleParticleCount > 0
            try? await Task.sleep(nanoseconds: 400_000_000)
            self.capture("01-flakes")
            try? await Task.sleep(nanoseconds: 1600_000_000)
            self.capture("02-motion")
            try? await Task.sleep(nanoseconds: 500_000_000)
            self.options.style = 0
            GhostGramSnowSettings.setOptions(self.options, accountId: self.accountId)
            self.results["circlesSeeded"] = self.snow.visibleParticleCount > 0
            try? await Task.sleep(nanoseconds: 400_000_000)
            self.capture("03-circles")
            try? await Task.sleep(nanoseconds: 500_000_000)
            self.options.enabled = false
            GhostGramSnowSettings.setOptions(self.options, accountId: self.accountId)
            self.results["disabledClearsParticles"] = self.snow.visibleParticleCount == 0
            try? await Task.sleep(nanoseconds: 400_000_000)
            self.capture("04-disabled")
            try? await Task.sleep(nanoseconds: 400_000_000)
            self.options.enabled = true
            GhostGramSnowSettings.setOptions(self.options, accountId: self.accountId)
            self.snow.removeFromSuperview()
            self.results["detachingStopsRendering"] = self.snow.visibleParticleCount == 0
            self.view.insertSubview(self.snow, at: 1)
            self.results["reattachingRestoresSnow"] = self.snow.visibleParticleCount > 0
            let geometry: [String: Double] = ["width": Double(self.view.bounds.width), "height": Double(self.view.bounds.height)]
            try? JSONSerialization.data(withJSONObject: geometry).write(to: self.documents.appendingPathComponent("snow-size.json"))
            let path = self.documents.appendingPathComponent("snow-qa.json")
            try? JSONSerialization.data(withJSONObject: self.results, options: .prettyPrinted).write(to: path, options: .atomic)
        }
    }

    private var documents: URL {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private func capture(_ name: String) {
        let image = UIGraphicsImageRenderer(bounds: self.view.bounds).image { _ in
            self.view.drawHierarchy(in: self.view.bounds, afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: self.documents.appendingPathComponent(name + ".png"))
    }
}
