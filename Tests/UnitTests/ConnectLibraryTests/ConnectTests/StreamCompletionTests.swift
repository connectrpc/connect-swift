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
import Foundation
import SwiftProtobuf
import Testing

private typealias Request = Connectrpc_Conformance_V1_BidiStreamRequest
private typealias Response = Connectrpc_Conformance_V1_BidiStreamResponse

/// Covers a transport close that arrives while an asynchronous interceptor is still handling the
/// completion from the protocol's end-of-stream message. The async stream ends at its first
/// completion, so these check what the interceptor receives.
@Suite(.timeLimit(.minutes(1)))
struct StreamCompletionTests {
    @Test
    func connectStreamEndsOnceWithAnAsynchronousInterceptor() async throws {
        let results = try await self.interceptedResults(
            networkProtocol: .connect,
            contentType: "application/connect+json",
            endOfStream: Self.envelope(Data("{}".utf8), flags: 0b00000010)
        )
        Self.expectSingleSuccessfulCompletion(results)
    }

    @Test
    func grpcWebStreamEndsOnceWithAnAsynchronousInterceptor() async throws {
        let results = try await self.interceptedResults(
            networkProtocol: .grpcWeb,
            contentType: "application/grpc-web+json",
            endOfStream: Self.envelope(Data("grpc-status: 0\r\n".utf8), flags: 0b10000000)
        )
        Self.expectSingleSuccessfulCompletion(results)
    }

    private func interceptedResults(
        networkProtocol: NetworkProtocol, contentType: String, endOfStream: Data
    ) async throws -> [StreamResult<Response>] {
        let transport = CapturingStreamHTTPClient()
        let interceptor = DelayingInterceptor()
        let client = ProtocolClient(
            httpClient: transport,
            config: ProtocolClientConfig(
                host: "http://localhost",
                networkProtocol: networkProtocol,
                interceptors: [InterceptorFactory { _ in interceptor }]
            )
        )
        let stream: any BidirectionalAsyncStreamInterface<Request, Response> =
            client.bidirectionalStream(path: "/test", headers: [:])
        try stream.send(Request())

        let callbacks = try #require(transport.responseCallbacks.value)
        callbacks.receiveResponseHeaders(["content-type": [contentType]])
        callbacks.receiveResponseData(
            Self.envelope(try JSONCodec().serialize(message: Response()), flags: 0)
        )
        callbacks.receiveResponseData(endOfStream)
        callbacks.receiveClose(.ok, [:], nil)
        interceptor.queue.activate()

        for await _ in stream.results() {}
        // Flush anything the interceptor queued after the stream ended.
        interceptor.queue.sync {}
        return interceptor.receivedResults.value.compactMap { $0 as? StreamResult<Response> }
    }

    private static func expectSingleSuccessfulCompletion(_ results: [StreamResult<Response>]) {
        let completions = results.filter { result in
            if case .complete = result {
                return true
            }
            return false
        }
        #expect(completions.count == 1)
        guard case .complete(let code, let error, _) = results.last else {
            Issue.record("Expected the stream to end with a completion, got \(results)")
            return
        }
        #expect(code == .ok)
        #expect(error == nil)
    }

    private static func envelope(_ payload: Data, flags: UInt8) -> Data {
        var data = Envelope.packMessage(payload, using: nil)
        data[0] = flags
        return data
    }
}

/// Records every typed stream result it receives, then holds it on an inactive serial queue until
/// the test activates it.
private final class DelayingInterceptor: StreamInterceptor, Sendable {
    let queue = DispatchQueue(label: "DelayingInterceptor", attributes: .initiallyInactive)
    let receivedResults = Locked([any Sendable]())

    func handleStreamResult<Message: ProtobufMessage>(
        _ result: StreamResult<Message>,
        proceed: @escaping @Sendable (StreamResult<Message>) -> Void
    ) {
        self.receivedResults.perform { $0.append(result) }
        self.queue.async { proceed(result) }
    }
}

/// Exposes the response callbacks of the last stream it started.
private final class CapturingStreamHTTPClient: HTTPClientInterface, Sendable {
    let responseCallbacks = Locked<ResponseCallbacks?>(nil)

    func unary(
        request: HTTPRequest<Data?>,
        onMetrics: @escaping @Sendable (HTTPMetrics) -> Void,
        onResponse: @escaping @Sendable (HTTPResponse) -> Void
    ) -> Cancelable {
        Issue.record("Unexpected unary request")
        return Cancelable {}
    }

    func stream(
        request: HTTPRequest<Data?>,
        responseCallbacks: ResponseCallbacks
    ) -> RequestCallbacks<Data> {
        self.responseCallbacks.value = responseCallbacks
        return RequestCallbacks(cancel: {}, sendData: { _ in }, sendClose: {})
    }
}
