import Foundation
import XCTest
@testable import LadePilot

@MainActor
final class APIClientTests: XCTestCase {
    override func tearDown() {
        MockURLProtocol.handler = nil
        super.tearDown()
    }

    private func makeClient() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return APIClient(
            baseURL: URL(string: "https://api.example.test")!,
            session: URLSession(configuration: configuration)
        )
    }

    func testLoginPostsJSONAndDecodesToken() async throws {
        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/auth/token")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")

            let body = MockURLProtocol.bodyData(from: request)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
            XCTAssertEqual(json["username"], "u@example.com")
            XCTAssertEqual(json["password"], "secret")

            return MockURLProtocol.response(status: 200, body: #"{"bearerToken":"tok"}"#)
        }

        let response = try await makeClient().login(username: "u@example.com", password: "secret")
        XCTAssertEqual(response.bearerToken, "tok")
    }

    func testAuthorizedGetAddsBearerHeader() async throws {
        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/user/profile")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
            return MockURLProtocol.response(status: 200, body: #"{"userName":"u@example.com"}"#)
        }

        let client = makeClient()
        client.bearerToken = "test-token"
        let profile: Profile = try await client.profile()
        XCTAssertEqual(profile.userName, "u@example.com")
    }

    func test401InvokesUnauthorizedCallbackAndThrows() async throws {
        MockURLProtocol.handler = { _ in
            MockURLProtocol.response(
                status: 401,
                body: #"{"status":"UNAUTHORIZED","statusCode":401,"message":"Full authentication is required"}"#
            )
        }

        let client = makeClient()
        var didReceiveUnauthorized = false
        client.onUnauthorized = { didReceiveUnauthorized = true }

        do {
            let _: Profile = try await client.profile()
            XCTFail("Expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error, .http(
                statusCode: 401,
                message: "Full authentication is required",
                fields: [:]
            ))
        }

        XCTAssertTrue(didReceiveUnauthorized)
    }

    func testLogin401DoesNotInvokeUnauthorizedCallback() async throws {
        MockURLProtocol.handler = { _ in
            MockURLProtocol.response(status: 401, body: #"{"message":"Credentials are invalid"}"#)
        }

        let client = makeClient()
        client.onUnauthorized = { XCTFail("A rejected login must not trigger a re-login") }

        do {
            _ = try await client.login(username: "u@example.com", password: "wrong")
            XCTFail("Expected an error")
        } catch {}
    }

    func testHTTPErrorDecodesMessageAndFields() async throws {
        MockURLProtocol.handler = { _ in
            MockURLProtocol.response(
                status: 400,
                body: #"{"status":"BAD_REQUEST","statusCode":400,"message":"Request has errors","errors":{"zoom":"must not be null"}}"#
            )
        }

        let client = makeClient()
        do {
            let _: [MapDevice] = try await client.mapDevices(MapRequest(
                zoom: 8,
                bounds: Bounds(
                    northEast: Coordinate(lat: 49, lng: 17),
                    southWest: Coordinate(lat: 46, lng: 9)
                )
            ))
            XCTFail("Expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error, .http(
                statusCode: 400,
                message: "Request has errors",
                fields: ["zoom": "must not be null"]
            ))
        }
    }

    func testSessionsQueryUsesPagingParameters() async throws {
        MockURLProtocol.handler = { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let map = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value) })
            XCTAssertEqual(map["page"], "2")
            XCTAssertEqual(map["onlyRfidResults"], "false")
            XCTAssertEqual(map["onlyBillableSessions"], "false")
            return MockURLProtocol.response(
                status: 200,
                body: #"{"pageSize":20,"totalCount":0,"pageNumber":2,"totalPages":3,"data":[]}"#
            )
        }

        let client = makeClient()
        client.bearerToken = "test-token"
        let page: PagedResponse<ChargeSession> = try await client.sessions(page: 2)
        XCTAssertEqual(page.pageNumber, 2)
        XCTAssertEqual(page.data.count, 0)
    }
}
