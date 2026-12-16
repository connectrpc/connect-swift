// Copyright 2022-2025 The Connect Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import Foundation

/// A parsed `content-type` header value, split into its media type and parameters.
/// https://www.rfc-editor.org/rfc/rfc9110#section-8.3.1
struct ContentType: Equatable {
    /// The lowercased media type (e.g., `application/json`).
    let mediaType: String
    /// Parameters keyed by their lowercased names, with surrounding quotes removed from values.
    /// If a parameter is repeated, the first occurrence is kept.
    ///
    /// For example, `application/json; Charset="UTF-8"; foo=bar; foo=baz` produces
    /// `["charset": "UTF-8", "foo": "bar"]`.
    let parameters: [String: String]

    init(_ rawValue: String) {
        let components = rawValue.split(separator: ";", omittingEmptySubsequences: false)
        self.mediaType = (components.first.map(String.init) ?? "")
            .trimmingCharacters(in: .whitespaces)
            .lowercased()

        var parameters = [String: String]()
        for component in components.dropFirst() {
            guard let separatorIndex = component.firstIndex(of: "=") else {
                continue
            }

            let name = component[..<separatorIndex]
                .trimmingCharacters(in: .whitespaces)
                .lowercased()
            var value = component[component.index(after: separatorIndex)...]
                .trimmingCharacters(in: .whitespaces)
            if value.count >= 2 && value.hasPrefix("\"") && value.hasSuffix("\"") {
                value = String(value.dropFirst().dropLast())
            }
            if !name.isEmpty && parameters[name] == nil {
                parameters[name] = value
            }
        }
        self.parameters = parameters
    }

    /// Determines whether this content type matches the specified media type for a Connect
    /// response. Unknown parameters are ignored, but a `charset` parameter on a JSON content type
    /// must be `utf-8`.
    /// https://connectrpc.com/docs/protocol
    ///
    /// - parameter expectedMediaType: The expected lowercased media type.
    /// - parameter codecName: The name of the codec used for the request.
    ///
    /// - returns: True if the content type matches.
    func matchesConnect(mediaType expectedMediaType: String, codecName: String) -> Bool {
        if self.mediaType != expectedMediaType {
            return false
        }

        if codecName == "json", let charset = self.parameters["charset"] {
            return charset.lowercased() == "utf-8"
        }
        return true
    }
}
