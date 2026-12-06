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
    private let keyboardDismisser = KeyboardDismisser()

    init(rootView: Content, title: String? = nil, hidesNavigationBar: Bool = false, hidesBackButton: Bool = false) {
        self.hidesNavigationBar = hidesNavigationBar
        super.init(rootView: rootView)
        self.title = title
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.hidesBackButton = hidesBackButton
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        keyboardDismisser.attach(to: view)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(hidesNavigationBar, animated: animated)
    }
}

/// Закрывает клавиатуру по тапу на свободное место.
/// Нажатия по полям ввода пропускает, а кнопки продолжают работать (cancelsTouchesInView = false).
final class KeyboardDismisser: NSObject, UIGestureRecognizerDelegate {
    private weak var view: UIView?

    func attach(to view: UIView) {
        self.view = view
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)
    }

    @objc private func handleTap() {
        view?.endEditing(true)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var current = touch.view
        while let candidate = current {
            if candidate is UITextField || candidate is UITextView { return false }
            current = candidate.superview
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
