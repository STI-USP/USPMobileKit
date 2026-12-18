import SwiftUI
import OIDCSpike

struct PilotSettings: Decodable {
    let issuer: URL
    let clientID: String
    let protectedGET: URL
    let additionalScopes: [String]
    let numberClaim: String
    let affiliationsClaim: String

    static let loginURL = URL(string: "br.usp.tests.oidcspike:/login")!
    static let logoutURL = URL(string: "br.usp.tests.oidcspike:/logout")!

    func validate() throws {
        for url in [issuer, protectedGET] {
            guard url.scheme == "https", let host = url.host, !host.isEmpty,
                  !host.lowercased().hasSuffix(".invalid"), url.user == nil, url.password == nil,
                  url.query == nil, url.fragment == nil else { throw SessionError.invalidConfiguration }
        }
        guard !clientID.isEmpty, !numberClaim.isEmpty, !affiliationsClaim.isEmpty,
              numberClaim != affiliationsClaim else { throw SessionError.invalidConfiguration }
    }
}

@MainActor
final class PilotModel: ObservableObject {
    @Published private(set) var status = "Configuração de HML ausente"
    @Published private(set) var busy = false
    @Published private(set) var local = false
    @Published private(set) var profile = ""
    @Published private(set) var configured = false
    private var pilot: Pilot?
    private var provider: CardapioOIDCProvider?
    let presenter = UIViewController()

    init() {
        guard let file = Bundle.main.url(forResource: "Pilot.local", withExtension: "json") else { return }
        do {
            let settings = try JSONDecoder().decode(PilotSettings.self, from: Data(contentsOf: file))
            try settings.validate()
            let pilot = try Pilot(issuer: settings.issuer, client: settings.clientID,
                                  redirect: PilotSettings.loginURL, api: settings.protectedGET)
            self.pilot = pilot
            provider = CardapioOIDCProvider(client: pilot, scopes: settings.additionalScopes,
                mapping: ProfileClaims(number: settings.numberClaim, affiliations: settings.affiliationsClaim))
            local = pilot.hasLocalSession
            configured = true
            status = local ? "Sessão restaurada. Verifique o acesso." : "Pronto para entrar"
        } catch {
            status = "Falha ao abrir a configuração ou a sessão local."
        }
    }

    func resume(_ url: URL) { _ = pilot?.resume(url) }

    func verify(_ policy: LoginPolicy) async {
        guard !busy, let provider, let pilot else { return }
        busy = true
        defer { busy = false; local = pilot.hasLocalSession }
        profile = ""
        status = "Verificando acesso…"
        guard await provider.verify(from: presenter, policy: policy) else {
            status = "Login ou leitura protegida sem confirmação."
            return
        }
        status = "Leitura protegida concluída"
        if let user = provider.currentUser, let data = user.data as? [String: Any] {
            let count = (data["vinculo"] as? [[String: Any]])?.count ?? 0
            let number = data["numeroUSP"] == nil ? "ausente" : "presente"
            profile = "Número USP " + number + " · Vínculos: " + String(count)
        } else {
            profile = "Perfil indisponível nesta sessão"
        }
    }

    enum Exit { case local, revoke, shared }

    func logout(_ option: Exit) async {
        guard !busy, let pilot, let provider else { return }
        busy = true
        defer { busy = false; local = pilot.hasLocalSession }
        profile = ""
        provider.invalidate()
        do {
            switch option {
            case .local:
                try pilot.logoutLocally()
                status = "Sessão local encerrada"
            case .revoke:
                try await pilot.revokeAndLogout()
                status = "Revogação confirmada"
            case .shared:
                let result = try await pilot.logoutIncludingSSO(from: presenter,
                    postLogoutRedirect: PilotSettings.logoutURL)
                let app = result.application == .completed ? "Revogação confirmada" : "Verifique a saída do app"
                status = app + " · SSO: " + String(describing: result.browser)
            }
        } catch {
            status = "Saída sem confirmação. Verifique a limpeza local."
        }
    }
}

private struct PresentationAnchor: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

@main
struct Host: App {
    @StateObject private var model = PilotModel()
    @State private var confirmSSO = false

    var body: some Scene {
        WindowGroup {
            NavigationView {
                Form {
                    Section("Cardápio USP · Homologação") {
                        Text(model.status)
                        if model.busy { ProgressView() }
                        if !model.profile.isEmpty { Text(model.profile) }
                    }
                    if model.configured {
                        Section("Acesso") {
                            Button(model.local ? "Verificar acesso" : "Entrar e verificar acesso") {
                                Task { await model.verify(.shared) }
                            }
                            if !model.local {
                                Button("Solicitar novo login") { Task { await model.verify(.reauthenticate) } }
                            }
                        }
                        if model.local {
                            Section("Saída") {
                                Button("Limpar sessão local") { Task { await model.logout(.local) } }
                                Button("Revogar acesso do app") { Task { await model.logout(.revoke) } }
                                Button("Encerrar também o SSO", role: .destructive) { confirmSSO = true }
                            }
                        }
                    } else {
                        Section("Preparação") {
                            Text("Confira Pilot.local.json na pasta Host e gere o projeto novamente com XcodeGen.")
                        }
                    }
                }
                .disabled(model.busy)
                .navigationTitle("Piloto OIDC")
                .background(PresentationAnchor(controller: model.presenter))
                .confirmationDialog("A saída pode afetar outros apps da USP.", isPresented: $confirmSSO,
                                    titleVisibility: .visible) {
                    Button("Encerrar SSO", role: .destructive) { Task { await model.logout(.shared) } }
                }
            }
            .navigationViewStyle(.stack)
            .onOpenURL { model.resume($0) }
        }
    }
}
