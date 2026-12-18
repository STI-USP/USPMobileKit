#if os(iOS)
import AppAuth
import Foundation

protocol SessionStorage {
    func load() throws -> Data?
    func write(_ data: Data) throws
    func clear() throws
}

extension Vault: SessionStorage {}

struct SessionScope {
    let issuer: URL
    let client: String
    let redirect: URL
    let api: URL

    // Keep the original Keychain address so the spike can upgrade in place.
    var account: String {
        get throws {
            try JSONEncoder().encode([issuer.absoluteString, client, redirect.absoluteString,
                                      api.absoluteString]).base64EncodedString()
        }
    }

    func accepts(_ state: OIDAuthState) -> Bool {
        let request = state.lastAuthorizationResponse.request
        return state.isAuthorized && state.refreshToken?.isEmpty == false &&
            request.configuration.issuer == issuer && request.clientID == client &&
            request.redirectURL == redirect && request.clientSecret == nil &&
            request.configuration.tokenEndpoint.scheme == "https" &&
            request.configuration.authorizationEndpoint.scheme == "https"
    }
}

public enum SessionStoreError: Error {
    case newerFormat
    case incompatibleState
}

struct SessionStore {
    private struct Header: Decodable { let version: Int }
    private struct Record: Codable {
        let version: Int
        let account: String
        let archive: Data
    }

    let scope: SessionScope
    let storage: SessionStorage

    func save(_ state: OIDAuthState) throws {
        guard scope.accepts(state) else { throw SessionStoreError.incompatibleState }
        let archive = try NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: true)
        let record = try Record(version: 2, account: scope.account, archive: archive)
        try storage.write(JSONEncoder().encode(record))
    }

    func restore() throws -> OIDAuthState? {
        // Storage errors must never enter the corrupt-record recovery path.
        guard let data = try storage.load() else { return nil }
        let decoder = JSONDecoder()
        let archive: Data
        let legacy = data.starts(with: "bplist00".utf8)
        if legacy {
            archive = data
        } else {
            if let header = try? decoder.decode(Header.self, from: data), header.version > 2 {
                throw SessionStoreError.newerFormat
            }
            guard let record = try? decoder.decode(Record.self, from: data),
                  record.version == 2, record.account == (try scope.account) else {
                try storage.clear()
                return nil
            }
            archive = record.archive
        }
        guard let state = try? NSKeyedUnarchiver.unarchivedObject(ofClass: OIDAuthState.self, from: archive),
              scope.accepts(state) else {
            try storage.clear()
            return nil
        }
        if legacy { try save(state) }
        return state
    }
}
#endif
