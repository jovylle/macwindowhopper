// ReportConfig.swift
// The supportdesk endpoint and key for "Report a problem", read from the app's Info.plist (MWHSupportURL and
// MWHSupportKey). scripts/build-app.sh writes the two keys only when MWH_SUPPORT_URL and MWH_SUPPORT_KEY are both set.
// Without a usable pair there is no config, and the window offers Copy report and Open a GitHub issue only.
//
// Gotchas:
// - The key is kept in memory and used only as the x-supportdesk-key header. It is never printed, logged, shown in the
//   disclosure or written to a file. Do not add a print of this struct.
// - An endpoint that ReportRequest.isAllowed refuses (not https, unless localhost or 127.0.0.1) counts as not
//   configured. The window does not say why; the README says what a maintainer must set.
// - The key is shipped inside the app, so anyone can read it from the bundle. The server's rate limits and strict
//   schema are the real protection (docs/PRIVACY.md).

import Foundation
import MacWindowHopperCore

struct ReportConfig {
    /// The Info.plist keys, as the build script writes them.
    enum InfoKey {
        static let endpoint = "MWHSupportURL"
        static let key = "MWHSupportKey"
    }

    let endpoint: URL
    let key: String

    init(endpoint: URL, key: String) {
        self.endpoint = endpoint
        self.key = key
    }

    /// nil when either key is missing, blank, or the endpoint is not allowed.
    init?(info: [String: Any]?) {
        guard let info,
              let text = info[InfoKey.endpoint] as? String,
              let endpoint = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              ReportRequest.isAllowed(endpoint),
              let key = info[InfoKey.key] as? String
        else { return nil }
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { return nil }
        self.init(endpoint: endpoint, key: trimmedKey)
    }
}
