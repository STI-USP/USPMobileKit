#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
consumer="${1:?Informe o diretório do projeto Cardapio USP}/Cardapio USP/Core/Service"
build="${2:?Informe o DerivedData do OIDCHarness}/Build"
maps="$build/Intermediates.noindex/GeneratedModuleMaps-iphonesimulator"
modules=()
for module in AppAuthCore AppAuth USPAuthKit; do
  modules+=(-Xcc "-fmodule-map-file=$maps/$module.modulemap")
done
xcrun --sdk iphonesimulator swiftc -typecheck -swift-version 5 \
  -target "$(uname -m)-apple-ios16.6-simulator" \
  -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
  -Xcc "-I$2/SourcePackages/checkouts/AppAuth-iOS/Sources/AppAuthCore" \
  -I "$build/Products/Debug-iphonesimulator" "${modules[@]}" \
  "$consumer/AuthenticationService.swift" "$consumer/AuthTestMode.swift" \
  Host/CardapioOIDCProvider.swift
