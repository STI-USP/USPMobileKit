import UIKit

// Harness fixture for Cardápio USP 4076254e. The app already defines both types.
// check-cardapio.sh compiles the adapter against the actual consumer instead.
struct AuthenticatedUserSnapshot {
    let name: String?
    let login: String?
    let identifier: String?
    let data: Any?
}

@MainActor
protocol AuthenticationProviding: AnyObject {
    var isAuthenticated: Bool { get }
    var currentUser: AuthenticatedUserSnapshot? { get }
    func ensureLoggedIn(from viewController: UIViewController,
                        completion: @escaping @MainActor @Sendable (Bool) -> Void)
    func logout()
}
