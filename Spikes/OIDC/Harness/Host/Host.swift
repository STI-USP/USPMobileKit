import SwiftUI
import USPAuthKit
import USPOIDCKit

struct PilotSettings: Decodable {
    let issuer: URL
    let clientID: String
    let protectedGET: URL
    let additionalScopes: [String]
    let numberClaim: String
    let affiliationsClaim: String

    static let loginURL = URL(string: "br.usp.tests.ecardoidc:/login")!
    static let logoutURL = URL(string: "br.usp.tests.ecardoidc:/logout")!

    @MainActor static func makeClient(in bundle: Bundle) throws -> USPAuthClient {
        guard let file = bundle.url(forResource: "Pilot.local", withExtension: "json") else {
            throw SessionError.invalidConfiguration
        }
        let settings = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
        try settings.validate()
        return try USPAuthClient(issuer: settings.issuer, client: settings.clientID,
            redirect: loginURL, protectedGET: settings.protectedGET,
            scopes: settings.additionalScopes, numberClaim: settings.numberClaim,
            affiliationsClaim: settings.affiliationsClaim)
    }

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
    private let selection: USPAuthSelection?
    private var provider: USPAuthClient? { selection?.oidc }
    var legacy: Bool { selection?.oauth1 != nil }
    let presenter = UIViewController()

    init(bundle: Bundle = .main) {
        let mode = bundle.object(forInfoDictionaryKey: "USPAuthMode") as? String
        selection = USPAuthSelection(mode: mode, makeOAuth1: {
            guard let defaults = UserDefaults(suiteName: "br.usp.tests.oidcspike.oauth1") else { return nil }
            return USPAuthService(userDefaults: defaults)
        }, makeOIDC: {
            try? PilotSettings.makeClient(in: bundle)
        })
        if let provider {
            local = provider.hasLocalSession
            configured = true
            status = local ? "Sessão restaurada. Verifique o acesso." : "Pronto para entrar"
        } else if legacy {
            status = "OAuth1 selecionado em ambiente isolado. Login real desabilitado."
        } else {
            status = "Modo ou configuração de autenticação indisponível."
        }
    }

    func resume(_ url: URL) { _ = selection?.resume(url) }

    func verify(_ policy: LoginPolicy) async {
        guard !busy, let provider else { return }
        busy = true
        defer { busy = false; local = provider.hasLocalSession }
        profile = ""
        status = "Verificando acesso…"
        do {
            let user = try await provider.verify(from: presenter, policy: policy)
            status = "Leitura protegida concluída"
            profile = "Número USP presente · Vínculos: " + String(user.quantidadeVinculos)
        } catch is IdentityError {
            status = "Confira as claims de identidade e número USP."
        } catch {
            status = "Login ou leitura protegida sem confirmação."
        }
    }

    enum Exit { case local, revoke, shared }

    func logout(_ option: Exit) async {
        guard !busy, let provider else { return }
        busy = true
        defer { busy = false; local = provider.hasLocalSession }
        profile = ""
        do {
            switch option {
            case .local:
                try provider.logoutLocally()
                status = "Sessão local encerrada"
            case .revoke:
                try await provider.revokeAndLogout()
                status = "Revogação confirmada"
            case .shared:
                let result = try await provider.logoutIncludingSSO(from: presenter,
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
                    Section("e-Card USP · Homologação") {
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
                    } else if !model.legacy {
                        Section("Preparação") {
                            Text("Confira USP_AUTH_MODE e Pilot.local.json na pasta Host e gere o projeto novamente com XcodeGen.")
                        }
                    }
                }
                .disabled(model.busy)
                .navigationTitle("Piloto de autenticação")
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
