import XCTest
@testable import DewCore

/// "Bring over your SigmaOS data?": when it's offered, and what "Bring it over" does.
@MainActor
final class SigmaOSOfferTests: XCTestCase {
  private var transport: FakeDewTransport!
  private var defaults: UserDefaults!
  private var suite: String!

  override func setUp() async throws {
    transport = FakeDewTransport()
    suite = "sigmaos-offer-tests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suite)
  }

  override func tearDown() async throws {
    defaults.removePersistentDomain(forName: suite)
  }

  /// Signed in to `ann@x.com` (imported from SigmaOS or not), with SigmaOS on this Mac unless `installed` is false.
  private func backend(signedIn: Bool = true, importedProfile: Bool = false, installed: Bool = true, dataImported: Bool = false) async -> DewBackend {
    let user = DewTestConfig.user(email: "ann@x.com", name: "Ann", imported: importedProfile)
    transport.set("POST", "/v1/auth/email/verify", .json(["token": "dew_session", "user": user, "isNew": false]))
    transport.set("POST", "/v1/auth/email/start", Response204.value)
    transport.set("GET", "/v1/me", .json(DewTestConfig.me(user: user)))
    let b = DewBackend(config: DewTestConfig.config, transport: transport, tokenStore: MemoryDewTokenStore(), defaults: defaults)
    b.sigmaOSInstalled = { installed }
    b.sigmaOSDataImported = { dataImported }
    b.readSigmaOSSession = { SigmaOSSession(token: "sigmaos-token") }
    if signedIn {
      await b.account.signIn(email: "ann@x.com")
      await b.account.submitCode("123456")
    }
    return b
  }

  func testOfferedOnceWhenSigmaOSIsHereAndSomethingIsLeft() async {
    let b = await backend()
    XCTAssertTrue(SigmaOSOffer.shouldOffer(b, defaults: defaults))
    SigmaOSOffer.markShown(defaults: defaults)
    XCTAssertFalse(SigmaOSOffer.shouldOffer(b, defaults: defaults), "once per profile")
    XCTAssertTrue(SigmaOSOffer.hasSomethingToBringOver(b), "Settings › Account still has it")
  }

  /// Setup's import step listed SigmaOS here: they chose there, so this Mac's data isn't offered after setup, though
  /// Settings › Account keeps it.
  func testAfterASetupThatListedSigmaOSItIsntOffered() async {
    let b = await backend()
    SigmaOSOffer.markListedInSetup(defaults: defaults)
    XCTAssertFalse(SigmaOSOffer.shouldOffer(b, defaults: defaults))
    XCTAssertTrue(SigmaOSOffer.hasSomethingToBringOver(b), "Settings › Account still has it")
  }

  /// A dev copy or test run (`LaunchOptions.offersSigmaOSData` off): no question, no Settings row, no account check, though
  /// SigmaOS is here with everything left.
  func testNotOfferedInADevCopy() async {
    let b = await backend()
    b.offersSigmaOSData = false
    XCTAssertFalse(SigmaOSOffer.shouldOffer(b, defaults: defaults))
    XCTAssertFalse(SigmaOSOffer.hasSomethingToBringOver(b), "nor in Settings › Account")
    let cloud = await backend(installed: false)
    cloud.offersSigmaOSData = false
    transport.set("GET", "/v1/me/sigmaos", .json(found))
    await cloud.checkSigmaOSAccount()
    XCTAssertTrue(transport.requests("GET", "/v1/me/sigmaos").isEmpty, "Dew's server isn't asked either")
    b.offersSigmaOSData = true
    XCTAssertTrue(SigmaOSOffer.shouldOffer(b, defaults: defaults), "--sigmaos-offer brings it back")
  }

  func testNotOfferedWithoutSigmaOSOrWithNothingLeft() async {
    let notInstalled = await backend(installed: false)
    XCTAssertFalse(SigmaOSOffer.shouldOffer(notInstalled, defaults: defaults))
    XCTAssertFalse(SigmaOSOffer.hasSomethingToBringOver(notInstalled))
    let allDone = await backend(importedProfile: true, dataImported: true)
    XCTAssertFalse(SigmaOSOffer.shouldOffer(allDone, defaults: defaults))
    let profileLeft = await backend(dataImported: true)
    XCTAssertTrue(SigmaOSOffer.shouldOffer(profileLeft, defaults: defaults), "the name and photo are still worth offering")
    let signedOut = await backend(signedIn: false)
    XCTAssertFalse(SigmaOSOffer.shouldOffer(signedOut, defaults: defaults), "offered once the account is in")
  }

  func testNotOfferedWhileANewAccountIsAskedItsName() async {
    let user = DewTestConfig.user(email: "ann@x.com", name: "")
    transport.set("POST", "/v1/auth/email/verify", .json(["token": "dew_session", "user": user, "isNew": true]))
    transport.set("POST", "/v1/auth/email/start", Response204.value)
    transport.set("GET", "/v1/me", .json(DewTestConfig.me(user: user)))
    transport.set("PATCH", "/v1/me", .json(["user": DewTestConfig.user(email: "ann@x.com", name: "Ann")]))
    let b = DewBackend(config: DewTestConfig.config, transport: transport, tokenStore: MemoryDewTokenStore(), defaults: defaults)
    b.sigmaOSInstalled = { true }
    var settled = 0
    b.account.onSignInSettled = { settled += 1 }
    await b.account.signIn(email: "ann@x.com")
    await b.account.submitCode("123456")
    XCTAssertEqual(b.account.signInStep, .askForName)
    XCTAssertFalse(SigmaOSOffer.shouldOffer(b, defaults: defaults))
    await b.account.continueSignIn(name: "Ann")
    XCTAssertEqual(settled, 1, "the app offers then")
    XCTAssertTrue(SigmaOSOffer.shouldOffer(b, defaults: defaults))
  }

  /// An account linked to its SigmaOS account (signed in with SigmaOS in an early build, or brought over on another Mac).
  func testAnAccountLinkedToSigmaOSIsNotOffered() async {
    let user = DewTestConfig.user(email: "ann@x.com", name: "Ann", providers: ["sigmaos"], imported: true)
    transport.set("GET", "/v1/me", .json(DewTestConfig.me(user: user)))
    let b = DewBackend(config: DewTestConfig.config, transport: transport, tokenStore: MemoryDewTokenStore(token: "dew_linked"), defaults: defaults)
    b.sigmaOSInstalled = { true }
    await b.account.checkIn()
    XCTAssertEqual(b.account.profile?.providers, [.sigmaOS])
    XCTAssertFalse(SigmaOSOffer.shouldOffer(b, defaults: defaults), "the account is marked brought over: not on another Mac or profile either")
    XCTAssertTrue(SigmaOSOffer.hasSomethingToBringOver(b), "the data can still come from Settings")
  }

  func testBringItOverRunsWhatIsLeft() async {
    let b = await backend()
    var dataImports = 0
    b.importSigmaOSData = { dataImports += 1 }
    transport.set("POST", "/v1/me/import/sigmaos", .json(["user": DewTestConfig.user(email: "ann@x.com", name: "Ann", imported: true)]))
    await b.bringOverSigmaOS()
    XCTAssertEqual(dataImports, 1)
    XCTAssertEqual(transport.requests("POST", "/v1/me/import/sigmaos").first?.jsonBody as? [String: String], ["sigmaosToken": "sigmaos-token"])
    XCTAssertEqual(b.account.profile?.importedFromSigmaOS, true)

    let done = await backend(importedProfile: true, dataImported: true)
    done.importSigmaOSData = { dataImports += 1 }
    await done.bringOverSigmaOS()
    XCTAssertEqual(dataImports, 1, "nothing twice")
    XCTAssertEqual(transport.requests("POST", "/v1/me/import/sigmaos").count, 1)
  }

  /// When macOS kept SigmaOS's folder, the data could come without its logins, and the profile not at all. "Bring it
  /// over" runs the data half again with the profile, for the logins (the store itself isn't merged twice).
  func testBringItOverAfterAnImportWithoutLoginsOrProfileRunsTheDataHalfAgain() async {
    let b = await backend(dataImported: true)
    var dataImports = 0
    b.importSigmaOSData = { dataImports += 1 }
    transport.set("POST", "/v1/me/import/sigmaos", .json(["user": DewTestConfig.user(email: "ann@x.com", name: "Ann", imported: true)]))
    await b.bringOverSigmaOS()
    XCTAssertEqual(dataImports, 1, "its logins")
    XCTAssertEqual(b.account.profile?.importedFromSigmaOS, true, "and the profile")

    // Logins read once already, the profile still to come (it failed, or SigmaOS wasn't signed in): only the profile is
    // tried again, so a login removed in Dew since isn't brought back.
    let logins = await backend(dataImported: true)
    logins.sigmaOSLoginsImported = { true }
    logins.importSigmaOSData = { dataImports += 1 }
    await logins.bringOverSigmaOS()
    XCTAssertEqual(dataImports, 1, "not the data half again")
    XCTAssertEqual(logins.account.profile?.importedFromSigmaOS, true)
  }

  /// macOS 27 keeps SigmaOS's container from Dew: "Bring it over" asks for it first, and reads the sign-in only once
  /// the data import is done (read at once, it fails while the folder is kept, and says SigmaOS isn't signed in).
  func testBringItOverAsksForSigmaOSsFolderFirstAndReadsTheSignInAfterTheData() async {
    let b = await backend()
    let reads = ReadLog()
    let read = b.readSigmaOSSession
    b.readSigmaOSSession = { reads.add(); return read() }
    var steps: [String] = []
    b.allowReadingSigmaOS = { steps.append("allow, sign-in read \(reads.count)x"); return true }
    b.importSigmaOSData = {
      await Task.yield()
      steps.append("data in, sign-in read \(reads.count)x")
    }
    transport.set("POST", "/v1/me/import/sigmaos", .json(["user": DewTestConfig.user(email: "ann@x.com", name: "Ann", imported: true)]))
    await b.bringOverSigmaOS()
    XCTAssertEqual(steps, ["allow, sign-in read 0x", "data in, sign-in read 0x"], "the folder first, then the whole data import")
    XCTAssertEqual(reads.count, 1, "then the sign-in")
    XCTAssertEqual(b.account.profile?.importedFromSigmaOS, true)
  }

  func testClosingSigmaOSsFolderPanelBringsNothingAndSaysNothingWrong() async {
    let b = await backend()
    var dataImports = 0
    var toasts: [String] = []
    b.toast = { title, _, _, _ in toasts.append(title) }
    b.allowReadingSigmaOS = { false }
    b.importSigmaOSData = { dataImports += 1 }
    let reads = ReadLog()
    b.readSigmaOSSession = { reads.add(); return nil }
    await b.bringOverSigmaOS()
    XCTAssertEqual(dataImports, 0)
    XCTAssertEqual(reads.count, 0, "the sign-in isn't read")
    XCTAssertEqual(toasts, [], "no \"SigmaOS isn't signed in\"")
    XCTAssertTrue(transport.requests("POST", "/v1/me/import/sigmaos").isEmpty)
  }

  // MARK: Without SigmaOS on this Mac

  private let found: [String: Any] = ["available": true, "hasAccount": true, "emailProven": true,
                                      "lastUsed": ["at": 1_793_600_000.0]]

  /// Asked (by setup's import step), Dew's server says whether the address has a SigmaOS account and when it was last
  /// used, nothing more (no session, no device). The answer is for setup alone: no question after setup, no Settings ›
  /// Account row, "Bring it over" there doesn't reach it, and nothing is kept for the next launch.
  func testWithoutSigmaOSHereTheCheckFindsTheAccountForSetupOnly() async {
    transport.set("GET", "/v1/me/sigmaos", .json(found))
    let b = await backend(installed: false)
    XCTAssertTrue(transport.requests("GET", "/v1/me/sigmaos").isEmpty, "signing in alone asks nothing")

    let listed = await b.checkSigmaOSAccount()
    XCTAssertTrue(listed)
    XCTAssertEqual(b.sigmaOSAccount, SigmaOSAccountCheck(available: true, hasAccount: true, emailProven: true,
                                                         lastUsed: .init(at: 1_793_600_000)))
    XCTAssertEqual(transport.requests("GET", "/v1/me/sigmaos").first?.value(forHTTPHeaderField: "Authorization"), "Bearer dew_session")
    XCTAssertTrue(transport.requests("POST", "/v1/me/import/sigmaos/cloud").isEmpty, "nothing of the session before Bring it over")
    XCTAssertFalse(SigmaOSOffer.hasSomethingToBringOver(b), "no Settings › Account row for it")
    XCTAssertFalse(SigmaOSOffer.shouldOffer(b, defaults: defaults), "no question after setup")
    b.toast = { _, _, _, _ in }
    await b.bringOverSigmaOS()
    XCTAssertTrue(transport.requests("POST", "/v1/me/import/sigmaos/cloud").isEmpty, "Bring it over without SigmaOS here brings nothing")
    XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.lowercased().contains("sigmaos") }, "nothing kept")

    let again = await backend(installed: false)
    XCTAssertNil(again.sigmaOSAccount, "the next launch knows nothing")
  }

  /// Answers an earlier version kept in the account's settings may name a device: they go (on every Mac, setup or not).
  func testAnswersAnEarlierVersionKeptAreForgotten() throws {
    let old = try JSONSerialization.data(withJSONObject: ["available": true, "hasAccount": true, "emailProven": true,
                                                          "lastUsed": ["at": 1_793_600_000.0, "device": "Ann's MacBook"]])
    defaults.set(["ann@x.com": old], forKey: SigmaOSOffer.oldAccountsDefaultsKey)
    let b = DewBackend(config: DewTestConfig.config, transport: transport, tokenStore: MemoryDewTokenStore(), defaults: defaults)
    b.forgetKeptSigmaOSAccountChecks()
    XCTAssertNil(defaults.object(forKey: SigmaOSOffer.oldAccountsDefaultsKey), "the old answers are gone")
  }

  func testOfferNamesSavedPasswordsOnlyWhenThereAreSome() {
    XCTAssertEqual(SigmaOSOffer.message(hasPasswords: true),
                   "Your workspaces, pages, history, signed-in sites and saved passwords from SigmaOS on this Mac.")
    XCTAssertEqual(SigmaOSOffer.message(hasPasswords: false),
                   "Your workspaces, pages, history and signed-in sites from SigmaOS on this Mac.")
  }

  /// Off on the server, a failure or the limits give nothing (asked once per launch, not at every check-in); signed out
  /// asks nothing.
  func testTheCheckKeepsOnlyAnAnswer() async {
    let b = await backend(installed: false)
    transport.set("GET", "/v1/me/sigmaos", .json(["available": false, "hasAccount": false, "emailProven": false]))
    let off = await b.checkSigmaOSAccount()
    XCTAssertFalse(off)
    XCTAssertNil(b.sigmaOSAccount, "off on the server: no answer")
    transport.set("GET", "/v1/me/sigmaos", .json(found))
    await b.checkSigmaOSAccount()
    XCTAssertEqual(transport.requests("GET", "/v1/me/sigmaos").count, 1, "once per launch")

    let failing = await backend(installed: false)
    transport.set("GET", "/v1/me/sigmaos", .json(["error": ["code": "sigmaos_unavailable", "message": "SigmaOS is down."]], status: 502))
    let failed = await failing.checkSigmaOSAccount()
    XCTAssertFalse(failed)
    XCTAssertNil(failing.sigmaOSAccount)

    let none = await backend(installed: false)
    transport.set("GET", "/v1/me/sigmaos", .json(["available": true, "hasAccount": false, "emailProven": false]))
    let noAccount = await none.checkSigmaOSAccount()
    XCTAssertFalse(noAccount, "nothing to list")
    XCTAssertEqual(none.sigmaOSAccount?.hasAccount, false, "the answer, for this launch")

    let signedOut = await backend(signedIn: false, installed: false)
    let before = transport.requests("GET", "/v1/me/sigmaos").count
    await signedOut.checkSigmaOSAccount()
    XCTAssertEqual(transport.requests("GET", "/v1/me/sigmaos").count, before)
  }

  /// Which SigmaOS rows setup lists (`SigmaOSSources`): this Mac's SigmaOS alone for most, the account in its place when
  /// there's no store, both (newer first) on a barely-used Mac.
  func testSetupListsTheAccountOnlyWhereThisMacsSigmaOSLooksOlder() {
    let used = Date(timeIntervalSince1970: 1_793_600_000)
    let account = SigmaOSAccountCheck(available: true, hasAccount: true, emailProven: true, lastUsed: .init(at: used.timeIntervalSince1970))
    let day: TimeInterval = 24 * 60 * 60
    typealias L = SigmaOSSources.Listing
    let rows: [(String, SigmaOSAccountCheck?, Bool, Bool, Date?, L)] = [
      ("not found", nil, true, true, used, L(local: true, account: false, accountFirst: false)),
      ("no account", SigmaOSAccountCheck(available: true, hasAccount: false), true, true, nil, L(local: true, account: false, accountFirst: false)),
      ("off", SigmaOSAccountCheck(available: false, hasAccount: true), false, false, nil, L(local: false, account: false, accountFirst: false)),
      ("no SigmaOS here", account, false, false, nil, L(local: false, account: true, accountFirst: true)),
      ("app here, no store", account, true, false, nil, L(local: false, account: true, accountFirst: true)),
      ("store changed the same day", account, true, true, used.addingTimeInterval(-day / 2), L(local: true, account: false, accountFirst: false)),
      ("store changed after", account, true, true, used.addingTimeInterval(day), L(local: true, account: false, accountFirst: false)),
      ("account used 2 days later", account, true, true, used.addingTimeInterval(-2 * day), L(local: true, account: true, accountFirst: true)),
      ("store date unreadable", account, true, true, nil, L(local: true, account: true, accountFirst: false)),
      ("no last use", SigmaOSAccountCheck(available: true, hasAccount: true), true, true, used, L(local: true, account: true, accountFirst: false)),
    ]
    for (name, check, listed, store, changed, expected) in rows {
      XCTAssertEqual(SigmaOSSources.listing(check: check, localListed: listed, localStore: store, localChanged: changed), expected, name)
    }
  }

  /// The store's date for that rule: the later of `Model.sqlite` and its write-ahead log, nil without a store.
  func testStoreLastChangedIsTheLaterOfTheStoreAndItsLog() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("sigmaos-date-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: home) }
    let locator = SigmaOSStoreLocator(homeDirectory: home)
    XCTAssertNil(locator.storeLastChanged(), "no store")
    let store = locator.candidateStoreURLs()[0]
    try FileManager.default.createDirectory(at: store.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data().write(to: store)
    let old = Date(timeIntervalSince1970: 1_700_000_000), new = Date(timeIntervalSince1970: 1_790_000_000)
    try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: store.path)
    XCTAssertEqual(locator.storeLastChanged(), old)
    let wal = URL(fileURLWithPath: store.path + "-wal")
    try Data().write(to: wal)
    try FileManager.default.setAttributes([.modificationDate: new], ofItemAtPath: wal.path)
    XCTAssertEqual(locator.storeLastChanged(), new)
  }

  private func dump(cookies: Bool = true) -> [String: Any] {
    var d: [String: Any] = ["properties": ["time": 1_790_000_000.25], "workspaces": [],
                            "pagePreferences": [["host": "meet.example", "enableCamera": 1], ["enableNotifications": 1]]]
    if cookies { d["cookies"] = ["default": [["domain": ".a.com", "path": "/", "name": "sid", "value": "1", "secure": true]]] }
    return d
  }

  /// Dew's server's import answer; the session's link is on another host, downloaded without credentials.
  private func cloudImport(session: Bool = true, emailProven: Bool = true) {
    var answer: [String: Any] = ["user": DewTestConfig.user(email: "ann@x.com", name: "Ann", providers: ["email", "sigmaos"], picture: "https://cdn.example/ann.png", imported: true),
                                 "emailProven": emailProven]
    answer["session"] = session ? ["url": "https://files.sigmaos.test/dump/one-time", "time": 1_790_000_000.25] : NSNull()
    transport.set("POST", "/v1/me/import/sigmaos/cloud", .json(answer))
    transport.set("GET", "/dump/one-time", .json(dump()))
  }

  /// Setup's trade (`tradeSigmaOSAccount`): the name and photo through Dew's server, then the last cloud session from a
  /// link on another host, downloaded without credentials.
  func testTheTradeBringsTheLastCloudSessionThroughDewsServer() async throws {
    let b = await backend(installed: false)
    cloudImport()
    let trade = try await b.tradeSigmaOSAccount()
    let download = try XCTUnwrap(transport.requests("GET", "/dump/one-time").first)
    XCTAssertEqual(download.url?.host, "files.sigmaos.test")
    XCTAssertNil(download.value(forHTTPHeaderField: "Authorization"), "the link needs no credentials, and Dew's token never goes to SigmaOS")
    XCTAssertEqual(trade.session?.snapshot.sourceStoreUUID, "sigmaos-cloud:1790000000.25")
    XCTAssertEqual(trade.session?.cookieCount, 1)
    XCTAssertEqual(trade.session?.snapshot.pagePreferences.count, 2, "a proven account's site settings come")
    XCTAssertEqual(b.account.profile?.importedFromSigmaOS, true)
    XCTAssertEqual(b.account.profile?.profileURL?.absoluteString, "https://cdn.example/ann.png")
  }

  /// Skip named the account after its mascot: the name is cleared first, so the server brings the SigmaOS name over it.
  func testTheTradeBringsTheSigmaOSNameOverAMascotsName() async throws {
    let b = await backend(installed: false)
    let mascot = MemberMascot.name(MemberMascot.key(for: "u_1"))
    transport.set("GET", "/v1/me", .json(DewTestConfig.me(user: DewTestConfig.user(email: "ann@x.com", name: mascot))))
    await b.account.checkIn()
    XCTAssertEqual(b.account.profile?.name, mascot)
    transport.set("PATCH", "/v1/me", .json(["user": DewTestConfig.user(email: "ann@x.com", name: "")]))
    cloudImport(session: false)
    _ = try await b.tradeSigmaOSAccount()
    XCTAssertEqual(transport.requests("PATCH", "/v1/me").first?.jsonBody as? [String: String], ["name": ""])
    XCTAssertEqual(b.account.profile?.name, "Ann")
  }

  func testLoginsAndSiteSettingsStayBehindUnlessSigmaOSsEmailLinkProvedTheAddress() async throws {
    let b = await backend(installed: false)
    cloudImport(emailProven: false)
    let trade = try await b.tradeSigmaOSAccount()
    XCTAssertEqual(trade.session?.cookieCount, 0, "no website logins planted")
    XCTAssertEqual(trade.session?.snapshot.pagePreferences.count, 0, "no camera, microphone or notification grants, no default row")
  }

  func testNoCloudSessionOrAFailureBringsNoData() async throws {
    let b = await backend(installed: false)
    cloudImport(session: false)
    let trade = try await b.tradeSigmaOSAccount()
    XCTAssertNil(trade.session, "SigmaOS never saved a cloud session")
    XCTAssertTrue(transport.requests("GET", "/dump/one-time").isEmpty)
    XCTAssertEqual(b.account.profile?.importedFromSigmaOS, true, "the name and photo still came")

    let other = await backend(installed: false)
    transport.set("POST", "/v1/me/import/sigmaos/cloud", .json(["error": ["code": "cloud_import_off", "message": "Not available yet."]], status: 410))
    do {
      _ = try await other.tradeSigmaOSAccount()
      XCTFail("the trade throws")
    } catch {
      XCTAssertEqual(DewBackend.sigmaOSTradeMessage(error), "Not available yet.")
    }
  }
}

/// Counts reads of SigmaOS's sign-in (a `@Sendable` closure's).
private final class ReadLog: @unchecked Sendable {
  private let lock = NSLock()
  private var n = 0
  var count: Int { lock.withLock { n } }
  func add() { lock.withLock { n += 1 } }
}
