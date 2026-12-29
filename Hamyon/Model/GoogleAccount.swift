import CryptoKit
import Foundation
import Security

/// The Google account the person signed in with, for their own Drive only.
///
/// The device talks to Google directly: an iPhone client has no secret, `code_verifier` (PKCE) stands in for it,
/// so no server of ours is needed. The key to the account lies in the keychain of this device.
actor GoogleAccount {
    /// The iOS client from Google Cloud Console (docs/release.md). It is not a secret: every sign-in page shows it.
    /// Were it nil, Google would not be offered at all.
    nonisolated static let registeredClient: String? = "477395422602-5143hvfkh2dg3hvign9ggdcosd3c7abb.apps.googleusercontent.com"

    nonisolated static var clientID: String? {
        #if DEBUG
        // `-HamyonGoogleClient <id>`: trying a client without writing it into the code.
        if let given = UserDefaults.standard.string(forKey: "HamyonGoogleClient") { return given }
        #endif
        return registeredClient
    }

    /// Only the folder of this app: other files on the Drive are out of reach.
    static let scope = "https://www.googleapis.com/auth/drive.appdata"

    struct Session: Codable, Equatable {
        /// Nil when Google no longer takes it: the person has to sign in again.
        var refreshToken: String?
        var id: String
        var person: CloudPerson
    }

    private let clientID: String
    private let web: URLSession
    private let safe: any Safe
    private var session: Session?
    private var access: (token: String, until: Date)?

    init(clientID: String, web: URLSession = GoogleAccount.plainWeb, safe: any Safe = Keychain(name: "google")) {
        self.clientID = clientID
        self.web = web
        self.safe = safe
        session = safe.load().flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
    }

    /// Nothing is kept on the disk: answers hold the person's money records.
    nonisolated static let plainWeb: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        settings.urlCache = nil
        settings.timeoutIntervalForRequest = 30
        return URLSession(configuration: settings)
    }()

    var isSignedIn: Bool { session?.refreshToken != nil }
    var person: CloudPerson? { session?.person }

    func id() throws -> String {
        guard let session, session.refreshToken != nil else { throw CloudProblem.noAccount }
        return session.id
    }

    // MARK: Signing in

    func signIn(_ browser: SignInBrowser) async throws {
        guard !isSignedIn else { return }
        let verifier = Self.random(), state = Self.random()
        // «123-abc.apps.googleusercontent.com» comes back to «com.googleusercontent.apps.123-abc:/…».
        let scheme = clientID.split(separator: ".").reversed().joined(separator: ".")
        let back = scheme + ":/oauth2redirect"
        var page = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        page.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: back),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: Self.scope),
            URLQueryItem(name: "code_challenge", value: Self.challenge(verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            // Whoever signed out may want another account.
            URLQueryItem(name: "prompt", value: "select_account"),
        ]
        guard let url = page.url else { throw CloudProblem.other(tr("неверный адрес входа")) }
        let answer = try await browser(url, scheme)
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw CloudProblem.other(tr("ответ пришёл не на этот вход")) }
        if let error = value("error") { throw error == "access_denied" ? CloudProblem.cancelled : CloudProblem.other("Google: \(error)") }
        guard let code = value("code") else { throw CloudProblem.other(tr("Google не подтвердил вход")) }

        let tokens = try await ask(["code": code, "code_verifier": verifier, "redirect_uri": back, "grant_type": "authorization_code"])
        // The page lets the person sign in and still refuse the access.
        guard tokens.scope?.split(separator: " ").contains(Substring(Self.scope)) == true else { throw CloudProblem.denied }
        guard let refresh = tokens.refresh_token else { throw CloudProblem.other(tr("Google не дал постоянный доступ")) }
        let person = try await whoIs(tokens.access_token)
        let new = Session(refreshToken: refresh, id: person.permissionId, person: CloudPerson(name: person.displayName, email: person.emailAddress))
        try keep(new)
        access = (tokens.access_token, .now.addingTimeInterval(tokens.expires_in))
    }

    /// Only on this device. Taking the access back at Google would sign the person's other devices out too.
    func signOut() {
        session = nil
        access = nil
        safe.remove()
    }

    // MARK: The key for requests

    /// `refused`: the key Google has just turned down.
    func token(refused: String? = nil) async throws -> String {
        if let access, access.token != refused, access.until > .now.addingTimeInterval(60) { return access.token }
        guard let refresh = session?.refreshToken else { throw CloudProblem.noAccount }
        let tokens: Tokens
        do {
            tokens = try await ask(["refresh_token": refresh, "grant_type": "refresh_token"])
        } catch CloudProblem.noAccount {
            // Signed in anew while the old key was being turned down: the new one stays.
            if session?.refreshToken == refresh {
                access = nil
                session?.refreshToken = nil
                if let session { try? keep(session) }
            }
            throw CloudProblem.noAccount
        }
        guard session?.refreshToken == refresh else { throw CloudProblem.noAccount }
        access = (tokens.access_token, .now.addingTimeInterval(tokens.expires_in))
        return tokens.access_token
    }

    private struct Tokens: Decodable {
        var access_token: String
        var expires_in: Double
        var refresh_token: String?
        var scope: String?
    }

    private func ask(_ fields: [String: String]) async throws -> Tokens {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let all = fields.merging(["client_id": clientID]) { own, _ in own }
        request.httpBody = Data(all.map { "\($0)=\(Self.escaped($1))" }.joined(separator: "&").utf8)
        let (data, status) = try await GoogleDrive.load(request, web)
        switch status {
        case 200: return try JSONDecoder().decode(Tokens.self, from: data)
        case 429, 500...: throw CloudProblem.busy
        default:
            let reason = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
            throw reason == "invalid_grant" ? CloudProblem.noAccount : CloudProblem.other("Google: \(reason ?? String(status))")
        }
    }

    private struct Person: Decodable { var permissionId: String; var displayName: String?; var emailAddress: String? }

    private func whoIs(_ token: String) async throws -> Person {
        struct About: Decodable { var user: Person }
        var request = URLRequest(url: URL(string: "https://www.googleapis.com/drive/v3/about?fields=user(permissionId,displayName,emailAddress)")!)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        let (data, status) = try await GoogleDrive.load(request, web)
        guard status == 200 else { throw GoogleDrive.problem(status, data) }
        return try JSONDecoder().decode(About.self, from: data).user
    }

    private func keep(_ new: Session) throws {
        try safe.save(JSONEncoder().encode(new))
        session = new
    }

    // MARK: Small things

    /// 256 bits from the system's secure generator.
    private static func random() -> String { SymmetricKey(size: .bits256).withUnsafeBytes { base64url(Data($0)) } }
    static func challenge(_ verifier: String) -> String { base64url(Data(SHA256.hash(data: Data(verifier.utf8)))) }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static func escaped(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? ""
    }
}

/// A place for one secret.
nonisolated protocol Safe: Sendable {
    func load() -> Data?
    func save(_ data: Data) throws
    func remove()
}

/// The system keychain. The secret stays on this device: it goes neither to iCloud nor to a copy of the phone.
nonisolated struct Keychain: Safe {
    let name: String

    private var place: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.azizov.hamyon", kSecAttrAccount: name]
    }

    func load() -> Data? {
        var found: CFTypeRef?
        let query = place.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { own, _ in own }
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess else { return nil }
        return found as? Data
    }

    func save(_ data: Data) throws {
        let value: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(place as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(place.merging(value) { own, _ in own } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw CloudProblem.other(tr("вход не сохранился на устройстве (\(status))")) }
    }

    func remove() { SecItemDelete(place as CFDictionary) }
}
