// Package.swift
// swift-tools-version: 6.1
// USPMobileKit — infraestrutura compartilhada para apps iOS da STI/USP.
//
// Products independentes:
//   • USPOIDCKit          — OIDC experimental para homologação
//   • USPAuthKit          — autenticação OAuth 1.0a
//   • USPObservabilityKit — instrumentação de requests (Mobile API Observability Contract)
//   • USPJourneyKit       — jornadas funcionais e integração Firebase
//
// Cada app importa somente o(s) product(s) de que precisa.
// Não existe dependência entre USPAuthKit e USPObservabilityKit.

import PackageDescription
import Foundation

// Captura as compilation conditions vindas do app
let extraFlags: [SwiftSetting] = {
    guard let raw = ProcessInfo.processInfo
            .environment["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] else { return [] }

    let flags = raw.split(whereSeparator: \.isWhitespace).map(String.init)
    return flags.contains("DEV") ? [.define("DEV")] : []
}()

let package = Package(
  name: "USPMobileKit",
  platforms: [
    .iOS(.v15),
  ],
  products: [
    // ─── Autenticação ──────────────────────────────────────────────────────────
    .library(
      name: "USPAuthKit",
      targets: ["USPAuthKit"]
    ),

    .library(name: "USPOIDCKit", targets: ["USPOIDCKit"]),

    // ─── Observabilidade ───────────────────────────────────────────────────────
    .library(
      name: "USPObservabilityKit",
      targets: ["USPObservabilityKit"]
    ),

    // W3C Trace Context mínimo pertence ao USPObservabilityKit e não usa OTel SDK.
    // Um adapter OpenTelemetry futuro só deve existir quando tracing completo for aprovado.

    .library(name: "USPJourneyKit", targets: ["USPJourneyKit"]),
  ],
  dependencies: [
    .package(url: "https://github.com/openid/AppAuth-iOS.git", exact: "3.1.0")
  ],
  targets: [
    .target(
      name: "USPOIDCKit",
      dependencies: [
        "USPAuthKit",
        .product(name: "AppAuth", package: "AppAuth-iOS", condition: .when(platforms: [.iOS]))
      ],
      swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .testTarget(name: "USPOIDCKitTests", dependencies: ["USPOIDCKit"]),
    .target(
      name: "USPJourneyKit",
      resources: [.process("PrivacyInfo.xcprivacy")],
      swiftSettings: [.swiftLanguageMode(.v6)]
    ),
    .testTarget(
      name: "USPJourneyKitTests",
      dependencies: ["USPJourneyKit"],
      resources: [.process("Fixtures")],
      swiftSettings: [.swiftLanguageMode(.v6)]
    ),

    // ── USPAuthKit ─────────────────────────────────────────────────────────────
    // Target Objective-C/C legado. Não possui dependências SPM externas.
    // API pública preservada integralmente (zero breaking changes).
    .target(
      name: "USPAuthKit",
      resources: [
        .process("PrivacyInfo.xcprivacy")
      ],
      publicHeadersPath: "include",
      cSettings: [
        .headerSearchPath("Authentication"),
        .headerSearchPath("Authentication/Composition"),
        .headerSearchPath("Authentication/Provider"),
        .headerSearchPath("Authentication/Provider/OAuth1"),
        .headerSearchPath("Authentication/Provider/OAuth1/Crypto"),
        .headerSearchPath("Configuration"),
        .headerSearchPath("Infrastructure/Browser"),
        .headerSearchPath("Infrastructure/Networking"),
        .headerSearchPath("Infrastructure/Security"),
        .headerSearchPath("Legacy/Persistence"),
        .headerSearchPath("MobileBackend"),
        .headerSearchPath("Profile"),
        .headerSearchPath("Session")
      ],
      swiftSettings: extraFlags
    ),
    .testTarget(
      name: "USPAuthKitTests",
      dependencies: [
        "USPAuthKit",
        .target(name: "USPAuthKitObjCFixture", condition: .when(platforms: [.iOS]))
      ],
      // Internal Objective-C tests run in the iOS harness; SwiftPM cannot mix languages.
      exclude: ["Authentication", "Infrastructure", "MobileBackend", "Session", "Support",
                "Profile/USPProfilePreservationTests.m",
                "Compatibility/USPAuthFacadeCompatibilityTests.m", "Compatibility/ObjectiveC"]
    ),
    // Test-only Objective-C consumer; not exported by either library product.
    .target(
      name: "USPAuthKitObjCFixture",
      dependencies: ["USPAuthKit"],
      path: "Tests/USPAuthKitTests/Compatibility/ObjectiveC",
      publicHeadersPath: "include"
    ),

    // ── USPObservabilityKit ────────────────────────────────────────────────────
    // Target Swift puro. Não depende de USPAuthKit nem de dependências externas.
    // Responsabilidade: Mobile API Observability Contract (USP-* + traceparent).
    .target(
      name: "USPObservabilityKit",
      path: "Sources/USPObservabilityKit",
      resources: [
        .process("PrivacyInfo.xcprivacy")
      ],
      swiftSettings: [
        .swiftLanguageMode(.v6)
      ]
    ),
    .testTarget(
      name: "USPObservabilityKitTests",
      dependencies: ["USPObservabilityKit"],
      path: "Tests/USPObservabilityKitTests"
    ),
    .testTarget(
      name: "USPMobileKitCompatibilityTests",
      dependencies: ["USPAuthKit", "USPObservabilityKit", "USPJourneyKit", "USPOIDCKit"],
      path: "Tests/USPMobileKitCompatibilityTests"
    ),

  ]
)
