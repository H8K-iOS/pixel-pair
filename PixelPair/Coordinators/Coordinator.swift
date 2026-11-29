import SwiftUI
import UIKit

@MainActor
protocol Coordinator: AnyObject {
    var childCoordinators: [Coordinator] { get set }
    var navigationController: UINavigationController { get }
    func start()
}

extension Coordinator {
    func addChild(_ coordinator: Coordinator) {
        childCoordinators.append(coordinator)
    }

    func removeChild(_ coordinator: Coordinator) {
        childCoordinators.removeAll { $0 === coordinator }
    }
}

/// UIHostingController, который сам прячет или показывает навбар для своего экрана.
final class HostingController<Content: View>: UIHostingController<Content> {
    private let hidesNavigationBar: Bool

    init(rootView: Content, title: String? = nil, hidesNavigationBar: Bool = false) {
        self.hidesNavigationBar = hidesNavigationBar
        super.init(rootView: rootView)
        self.title = title
        navigationItem.largeTitleDisplayMode = .never
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(hidesNavigationBar, animated: animated)
    }
}
