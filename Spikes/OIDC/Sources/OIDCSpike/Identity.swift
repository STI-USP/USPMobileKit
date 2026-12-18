import Foundation
import CoreFoundation
import USPAuthKit

/// Provisional mapper names, selected by the app for its realm.
public struct ProfileClaims: Sendable {
    let number: String
    let affiliations: String

    public init(number: String = "numeroUSP", affiliations: String = "vinculos") {
        self.number = number
        self.affiliations = affiliations
    }
}

public enum IdentityError: Error, Equatable {
    case missingIDToken, invalidIdentity, invalidNumber, invalidAffiliations
}

/// A local presentation snapshot. API permissions remain the server's responsibility.
public struct InstitutionalIdentity {
    public let issuer: URL
    public let subject: String
    public let numeroUSP: String?
    public let user: USPAuthUser

    static func subject(in claims: [AnyHashable: Any], issuer: URL, client: String) throws -> String {
        let audiences = claims["aud"] as? [String] ?? (claims["aud"] as? String).map { [$0] } ?? []
        guard claims["iss"] as? String == issuer.absoluteString,
              audiences.contains(client),
              (claims["azp"] == nil && audiences.count == 1) || claims["azp"] as? String == client,
              let subject = claims["sub"] as? String,
              !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw IdentityError.invalidIdentity
        }
        return subject
    }

    init(claims: [AnyHashable: Any], issuer: URL, client: String, mapping: ProfileClaims) throws {
        self.issuer = issuer
        subject = try Self.subject(in: claims, issuer: issuer, client: client)
        if let raw = claims[mapping.number], !(raw is NSNull) {
            guard let digits = Self.digits(raw) else { throw IdentityError.invalidNumber }
            numeroUSP = digits
        } else {
            numeroUSP = nil
        }

        var profile: [String: Any] = [:]
        for (key, field) in [("preferred_username", "loginUsuario"), ("name", "nomeUsuario"),
                             ("email", "emailPrincipalUsuario"), ("phone_number", "numeroTelefoneFormatado")] {
            profile[field] = claims[key] as? String
        }
        if let raw = claims[mapping.affiliations], !(raw is NSNull) {
            guard let items = raw as? [[String: Any]] else { throw IdentityError.invalidAffiliations }
            profile["vinculo"] = try items.map(Self.affiliation)
        }
        user = USPAuthUser(dictionary: profile)
    }

    private static func digits(_ raw: Any) -> String? {
        let value: String
        if let string = raw as? String {
            value = string
        } else if let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            value = number.stringValue
        } else {
            return nil
        }
        guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return value
    }

    private static func affiliation(_ item: [String: Any]) throws -> [String: Any] {
        var result: [String: Any] = [:]
        for field in ["codigoSetor", "codigoUnidade"] {
            guard let raw = item[field], !(raw is NSNull) else { continue }
            guard let digits = digits(raw), let code = Int(digits) else {
                throw IdentityError.invalidAffiliations
            }
            result[field] = code
        }
        for field in ["nomeUnidade", "nomeVinculo", "siglaUnidade", "tipoVinculo"] {
            result[field] = item[field] as? String
        }
        guard !result.isEmpty else { throw IdentityError.invalidAffiliations }
        return result
    }
}
