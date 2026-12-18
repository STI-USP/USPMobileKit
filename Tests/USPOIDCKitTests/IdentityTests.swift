import XCTest
@testable import USPOIDCKit

final class IdentityTests: XCTestCase {
    private let issuer = URL(string: "https://issuer.invalid/realm")!

    private func resolve(_ values: [String: Any], mapping: ProfileClaims = ProfileClaims()) throws -> InstitutionalIdentity {
        var claims: [String: Any] = ["iss": issuer.absoluteString, "aud": "pilot", "sub": "subject-A"]
        claims.merge(values) { _, new in new }
        return try InstitutionalIdentity(claims: claims, issuer: issuer, client: "pilot", mapping: mapping)
    }

    func testInstitutionalProfilePreservesOrderAndSeparatesIdentifiers() throws {
        let identity = try resolve([
            "preferred_username": "example", "name": "Exemplo", "email": "example@example.invalid",
            "numeroUSP": "00042", "wsuserid": "ignored", "loginUsuario": "ignored",
            "vinculos": [
                ["codigoSetor": "12", "codigoUnidade": 1, "nomeVinculo": "Primeiro", "tipoVinculo": "A"],
                ["codigoSetor": NSNull(), "nomeUnidade": "Unidade", "siglaUnidade": "B"]
            ]
        ])
        XCTAssertEqual(identity.subject, "subject-A")
        XCTAssertEqual(identity.issuer, issuer)
        XCTAssertEqual(identity.numeroUSP, "00042")
        XCTAssertEqual(identity.user.loginUsuario, "example")
        XCTAssertEqual(identity.user.nomeUsuario, "Exemplo")
        XCTAssertEqual(identity.user.emailPrincipalUsuario, "example@example.invalid")
        XCTAssertEqual(identity.user.wsuserid, "")
        XCTAssertEqual(identity.user.vinculos.map(\.codigoSetor), [12, 0])
        XCTAssertEqual(identity.user.vinculos.first?.codigoUnidade, 1)
        XCTAssertEqual(identity.user.vinculos.first?.nomeVinculo, "Primeiro")
        XCTAssertEqual(identity.user.vinculos.last?.siglaUnidade, "B")
    }

    func testOptionalClaimsDoNotFallBackToSubject() throws {
        let identity = try resolve(["name": NSNull(), "vinculos": NSNull(), "email": false])
        XCTAssertNil(identity.numeroUSP)
        XCTAssertTrue(identity.user.loginUsuario.isEmpty)
        XCTAssertTrue(identity.user.nomeUsuario.isEmpty)
        XCTAssertTrue(identity.user.emailPrincipalUsuario.isEmpty)
        XCTAssertTrue(identity.user.vinculos.isEmpty)
    }

    func testExplicitMappingAndMultipleAudiences() throws {
        let identity = try resolve(["aud": ["pilot", "other"], "azp": "pilot", "custom_id": 42,
                                    "links": [["tipoVinculo": "A"]]],
                                   mapping: ProfileClaims(number: "custom_id", affiliations: "links"))
        XCTAssertEqual(identity.numeroUSP, "42")
        XCTAssertEqual(identity.user.vinculos.first?.tipoVinculo, "A")
    }

    func testRejectsUnrelatedClaims() {
        for values: [String: Any] in [["aud": "other"], ["iss": "https://other.invalid"],
                                     ["sub": " "], ["sub": 1], ["aud": ["other", "pilot"]],
                                     ["azp": "other"]] {
            XCTAssertThrowsError(try resolve(values)) {
                XCTAssertEqual($0 as? IdentityError, .invalidIdentity)
            }
        }
    }

    func testRejectsInvalidNumber() {
        for value: Any in [true, -1, 1.5, "1e2", "", [1]] {
            XCTAssertThrowsError(try resolve(["numeroUSP": value])) {
                XCTAssertEqual($0 as? IdentityError, .invalidNumber)
            }
        }
    }

    func testMalformedLinksDoNotReachObjectiveC() {
        for value: Any in ["invalid", [NSNull()], [["unknown": 1]], [["codigoSetor": false]],
                           [["codigoUnidade": ["invalid"]]], [["codigoUnidade": "999999999999999999999"]]] {
            XCTAssertThrowsError(try resolve(["vinculos": value])) {
                XCTAssertEqual($0 as? IdentityError, .invalidAffiliations)
            }
        }
    }
}
