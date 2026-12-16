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

@testable import Connect
import Testing

struct ContentTypeTests {
    @Test
    func parsesMediaTypeAndParameters() {
        let contentType = ContentType(#"Application/JSON; Charset="UTF-8"; foo=bar; foo=baz"#)
        #expect(contentType.mediaType == "application/json")
        #expect(contentType.parameters == ["charset": "UTF-8", "foo": "bar"])
    }

    @Test
    func parsesMediaTypeWithoutParameters() {
        let contentType = ContentType("application/connect+proto")
        #expect(contentType.mediaType == "application/connect+proto")
        #expect(contentType.parameters.isEmpty)
    }

    @Test(arguments: [
        ("application/json", true),
        ("application/json; charset=utf-8", true),
        ("application/json; charset=UTF-8", true),
        (#"application/json; charset="utf-8""#, true),
        ("application/json; foo=bar; charset=utf-8", true),
        ("application/json; foo=bar", true),
        ("application/json; charset=iso-8859-1", false),
        ("application/json; foo=bar; charset=iso-8859-1", false),
        ("application/jsonx", false),
        ("application/proto", false),
    ])
    func matchesJSONContentTypes(rawValue: String, matches: Bool) {
        #expect(
            ContentType(rawValue).matchesConnect(mediaType: "application/json", codecName: "json")
                == matches
        )
    }

    @Test(arguments: [
        ("application/connect+proto", true),
        ("application/connect+proto; foo=bar", true),
        ("application/connect+proto; charset=iso-8859-1", true),
        ("application/connect+protobuf", false),
    ])
    func matchesProtoContentTypes(rawValue: String, matches: Bool) {
        #expect(
            ContentType(rawValue).matchesConnect(
                mediaType: "application/connect+proto", codecName: "proto"
            ) == matches
        )
    }
}
