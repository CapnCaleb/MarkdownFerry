import Foundation
import Network
import Synchronization
import Testing
import UIKit
import FerryKit
@testable import MarkdownFerry

@Test
@MainActor
func viewerSessionReleasesWithoutBrowsing() throws {
    weak var weakSession: ViewerSession?
    do {
        let session = ViewerSession(browsing: false, pairing: try FerryPairing(store: ViewerMemoryKeyStore()))
        weakSession = session
        #expect(session.browser.macs.isEmpty)
        #expect(session.pairingAvailable)
    }
    #expect(weakSession == nil)
}

@Test
@MainActor
func macLibraryReleasesAfterItAsksForAPasscode() async throws {
    weak var weakModel: MacLibraryModel?
    do {
        let model = MacLibraryModel(
            mac: sampleMac,
            pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
            deviceName: "iPhone"
        )
        weakModel = model
        await model.connect()
        #expect(model.phase == .needsPasscode)
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func aWatchingWindowReleases() async {
    let body = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "hello")
    let channel = ScriptedChannel(body: body)
    weak var weakModel: DocumentWindowModel?
    do {
        let model = DocumentWindowModel(
            windowID: DocumentWindowID(),
            documentID: body.id,
            channel: channel
        )
        weakModel = model
        model.loadIfNeeded()
        await waitUntil { model.phase == .ready }
        #expect(model.text == "hello")
        channel.push(.changed(edited(body.id)))
        #expect(model.updateAvailable)
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func macLibraryReleasesWithoutConnecting() throws {
    weak var weakModel: MacLibraryModel?
    do {
        let model = MacLibraryModel(
            mac: sampleMac,
            pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
            deviceName: "iPhone"
        )
        weakModel = model
        #expect(model.macName == "Office Mac")
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func anOpenWindowKeepsItsThemeWhenAnotherWindowChangesThePick() async throws {
    let suite = "MarkdownFerryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preference = ReadingThemePreference(defaults: defaults)
    let session = ViewerSession(
        browsing: false,
        pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
        themes: preference
    )
    let library = try #require(session.library(for: sampleMac))
    let documentID = DocumentID()

    let first = session.makeDocumentWindow(session.open(macID: library.macID, documentID: documentID))
    let second = session.makeDocumentWindow(session.open(macID: library.macID, documentID: documentID))
    #expect(first.themeID == .automatic)
    #expect(second.themeID == .automatic)
    #expect(first.text == nil)

    first.selectTheme(.gridglow)
    #expect(first.themeID == .gridglow)
    #expect(second.themeID == .automatic)
    #expect(preference.identifier == .gridglow)

    let third = session.makeDocumentWindow(session.open(macID: library.macID, documentID: documentID))
    #expect(third.themeID == .gridglow)
    #expect(second.themeID == .automatic)

    let restored = session.makeDocumentWindow(DocumentWindowID())
    #expect(restored.phase == .gone)
    #expect(restored.text == nil)
    #expect(restored.themeID == .gridglow)

    let stored = defaults.persistentDomain(forName: suite) ?? [:]
    #expect(stored.count == 1)
    #expect(stored[ReadingThemePreference.storageKey] as? String == ReadingTheme.gridglow.rawValue)
}

@Test
@MainActor
func themeChangesDoNotStoreTheDocument() async throws {
    let suite = "MarkdownFerryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preference = ReadingThemePreference(defaults: defaults)
    let body = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "secret text")
    let model = DocumentWindowModel(
        windowID: DocumentWindowID(),
        documentID: body.id,
        channel: ScriptedChannel(body: body),
        preference: preference
    )
    model.loadIfNeeded()
    await waitUntil { model.phase == .ready }
    #expect(model.text == "secret text")
    model.selectTheme(.sepia)
    let stored = defaults.persistentDomain(forName: suite) ?? [:]
    let blob = stored.values.map { String(describing: $0) }.joined(separator: " ")
    #expect(stored.count == 1)
    #expect(stored[ReadingThemePreference.storageKey] as? String == ReadingTheme.sepia.rawValue)
    #expect(!blob.contains("secret"))
    #expect(!blob.contains("Notes"))
}

@Test
@MainActor
func anUnknownThemeIdentifierFallsBackToAutomatic() throws {
    let suite = "MarkdownFerryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preference = ReadingThemePreference(defaults: defaults)
    defaults.set("nope", forKey: ReadingThemePreference.storageKey)
    #expect(preference.identifier == .automatic)
    defaults.set(3, forKey: ReadingThemePreference.storageKey)
    #expect(preference.identifier == .automatic)
    let model = DocumentWindowModel.restored(preference: preference)
    #expect(model.themeID == .automatic)
    #expect(model.phase == .gone)
    #expect(model.text == nil)
}

@Test
@MainActor
func aNewlyOpenedDocumentUsesTheSavedTheme() throws {
    let suite = "MarkdownFerryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(ReadingTheme.gridglow.rawValue, forKey: ReadingThemePreference.storageKey)

    let preference = ReadingThemePreference(defaults: defaults)
    #expect(preference.identifier == .gridglow)
    let session = ViewerSession(
        browsing: false,
        pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
        themes: preference
    )

    let local = session.makeDocumentWindow(session.openLocal(title: "Notes.md", markdown: "# Notes"))
    #expect(local.phase == .ready)
    #expect(local.themeID == .gridglow)
    #expect(local.text == "# Notes")

    let opener = DocumentOpener()
    let inAppID = session.openLocal(title: "Local.md", markdown: "# Local")
    opener.openDocument(inAppID, in: session, supportsMultipleWindows: false) { _ in }
    let presented = try #require(opener.presented)
    let inApp = session.makeDocumentWindow(presented)
    #expect(inApp.themeID == .gridglow)
    #expect(inApp.text == "# Local")

    let library = try #require(session.library(for: sampleMac))
    let mac = session.makeDocumentWindow(session.open(macID: library.macID, documentID: DocumentID()))
    #expect(mac.themeID == .gridglow)
    #expect(mac.text == nil)

    let relaunchedDefaults = ReadingThemePreference(defaults: defaults)
    #expect(relaunchedDefaults.identifier == .gridglow)
    let relaunched = ViewerSession(
        browsing: false,
        pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
        themes: relaunchedDefaults
    )
    let again = relaunched.makeDocumentWindow(relaunched.openLocal(title: "Again.md", markdown: "again"))
    #expect(again.themeID == .gridglow)
    #expect(again.text == "again")

    local.selectTheme(.paper)
    #expect(local.themeID == .paper)
    #expect(inApp.themeID == .gridglow)
    #expect(preference.identifier == .paper)
    let next = session.makeDocumentWindow(session.openLocal(title: "Next.md", markdown: "next"))
    #expect(next.themeID == .paper)
}

@Test
@MainActor
func anOpenDocumentKeepsTheThemeItCapturedWhenAnotherDocumentPicks() throws {
    let suite = "MarkdownFerryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(ReadingTheme.paper.rawValue, forKey: ReadingThemePreference.storageKey)
    let preference = ReadingThemePreference(defaults: defaults)
    let session = ViewerSession(
        browsing: false,
        pairing: nil,
        themes: preference
    )

    let first = session.makeDocumentWindow(session.openLocal(title: "A.md", markdown: "alpha"))
    #expect(first.themeID == .paper)
    #expect(first.text == "alpha")
    first.loadIfNeeded()
    #expect(first.themeID == .paper)

    let second = session.makeDocumentWindow(session.openLocal(title: "B.md", markdown: "beta"))
    #expect(second.themeID == .paper)
    second.loadIfNeeded()

    second.selectTheme(.night)
    #expect(second.themeID == .night)
    #expect(preference.identifier == .night)
    #expect(defaults.string(forKey: ReadingThemePreference.storageKey) == ReadingTheme.night.rawValue)
    #expect(first.themeID == .paper)

    // Appearing again calls load once more. A later call does not read the saved theme.
    first.loadIfNeeded()
    second.loadIfNeeded()
    #expect(first.themeID == .paper)
    #expect(first.text == "alpha")
    #expect(second.themeID == .night)

    let openedAfter = session.makeDocumentWindow(session.openLocal(title: "C.md", markdown: "gamma"))
    #expect(openedAfter.themeID == .night)
    #expect(first.themeID == .paper)

    defaults.set(ReadingTheme.gridglow.rawValue, forKey: ReadingThemePreference.storageKey)
    first.loadIfNeeded()
    second.loadIfNeeded()
    #expect(first.themeID == .paper)
    #expect(second.themeID == .night)
    #expect(openedAfter.themeID == .night)
    #expect(preference.identifier == .gridglow)

    let stored = defaults.persistentDomain(forName: suite) ?? [:]
    #expect(stored.count == 1)
    #expect(stored[ReadingThemePreference.storageKey] as? String == ReadingTheme.gridglow.rawValue)
}

@Test
@MainActor
func aThemedWindowReleases() throws {
    let suite = "MarkdownFerryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    weak var weakModel: DocumentWindowModel?
    do {
        let model = DocumentWindowModel.restored(preference: ReadingThemePreference(defaults: defaults))
        weakModel = model
        model.selectTheme(.night)
        #expect(model.themeID == .night)
        #expect(model.text == nil)
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func documentWindowReleases() {
    weak var weakModel: DocumentWindowModel?
    do {
        let model = DocumentWindowModel.restored()
        weakModel = model
        #expect(model.phase == .gone)
        #expect(model.text == nil)
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func restoredWindowKeepsNoText() async {
    let model = DocumentWindowModel.restored()
    model.loadIfNeeded()
    await waitForPhase(model)
    #expect(model.phase == .gone)
    #expect(model.text == nil)
    #expect(!model.updateAvailable)
}

@Test
@MainActor
func reopeningFetchesAgainAndANoticeDoesNotReplaceTheText() async {
    let first = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "hello")
    let channel = ScriptedChannel(body: first)
    let model = DocumentWindowModel(windowID: DocumentWindowID(), documentID: first.id, channel: channel)
    model.loadIfNeeded()
    await waitUntil { model.phase == .ready }
    #expect(model.text == "hello")
    #expect(channel.fetches == 1)

    channel.push(.changed(edited(first.id)))
    #expect(model.updateAvailable)
    #expect(model.text == "hello")

    channel.body = DocumentBody(id: first.id, displayName: "Notes.md", markdown: "edited")
    await model.reload()
    #expect(model.text == "edited")
    #expect(!model.updateAvailable)
    #expect(channel.fetches == 2)

    let again = DocumentWindowModel(windowID: DocumentWindowID(), documentID: first.id, channel: channel)
    again.loadIfNeeded()
    await waitUntil { again.phase == .ready }
    #expect(again.text == "edited")
    #expect(channel.fetches == 3)
}

@Test
@MainActor
func aNoticeForAnotherDocumentDoesNotOfferAReload() async {
    let body = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "hello")
    let channel = ScriptedChannel(body: body)
    let model = DocumentWindowModel(windowID: DocumentWindowID(), documentID: body.id, channel: channel)
    model.loadIfNeeded()
    await waitUntil { model.phase == .ready }
    channel.push(.changed(edited(DocumentID())))
    #expect(!model.updateAvailable)
    #expect(model.text == "hello")
    channel.push(.removed(id: body.id))
    #expect(model.removed)
    #expect(model.text == "hello")
    #expect(!model.updateAvailable)
}

@Test
@MainActor
func anAddedDocumentDoesNotReplaceOpenText() async {
    let body = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "hello")
    let channel = ScriptedChannel(body: body)
    let model = DocumentWindowModel(windowID: DocumentWindowID(), documentID: body.id, channel: channel)
    model.loadIfNeeded()
    await waitUntil { model.phase == .ready }
    channel.push(.added(DocumentListing(
        id: DocumentID(),
        displayName: "Other.md",
        contentHash: ContentHash(of: "other"),
        modifiedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )))
    #expect(model.text == "hello")
    #expect(!model.updateAvailable)
    #expect(!model.removed)
}

private func edited(_ id: DocumentID) -> DocumentListing {
    DocumentListing(
        id: id,
        displayName: "Notes.md",
        contentHash: ContentHash(of: "edited"),
        modifiedAt: Date(timeIntervalSince1970: 1_700_000_100)
    )
}

@Test
@MainActor
func aNewDateWithTheSameTextDoesNotOfferAReload() async {
    let body = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "hello")
    let channel = ScriptedChannel(body: body)
    let model = DocumentWindowModel(windowID: DocumentWindowID(), documentID: body.id, channel: channel)
    model.loadIfNeeded()
    await waitUntil { model.phase == .ready }
    channel.push(.changed(DocumentListing(
        id: body.id,
        displayName: "Notes.md",
        contentHash: ContentHash(of: "hello"),
        modifiedAt: .now
    )))
    #expect(!model.updateAvailable)
}

@Test
@MainActor
func aWatchedDocumentSaysHowLongAgoItChanged() {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    func text(_ secondsAgo: TimeInterval) -> String {
        ModifiedText.relative(to: now.addingTimeInterval(-secondsAgo), now: now, locale: Locale(identifier: "en_US"))
    }
    #expect(text(0) == "Just now")
    #expect(text(59) == "Just now")
    // The Mac's clock can be ahead of the phone's.
    #expect(text(-30) == "Just now")
    #expect(text(60) == "1 minute ago")
    #expect(text(3 * 3600) == "3 hours ago")
    #expect(text(2 * 86_400) == "2 days ago")
}

@Test
@MainActor
func aLocalFileStaysInMemoryAndIsGoneAfterRelaunch() async throws {
    let suite = "MarkdownFerryTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preference = ReadingThemePreference(defaults: defaults)
    let session = ViewerSession(
        browsing: false,
        pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
        themes: preference
    )

    let windowID = session.openLocal(title: "Notes.md", markdown: "secret text")
    let opened = session.makeDocumentWindow(windowID)
    #expect(opened.phase == .ready)
    #expect(opened.title == "Notes.md")
    #expect(opened.text == "secret text")
    #expect(opened.themeID == .automatic)
    #expect(!opened.updateAvailable)
    #expect(!opened.removed)

    opened.loadIfNeeded()
    try await Task.sleep(for: .milliseconds(50))
    await opened.reload()
    #expect(opened.phase == .ready)
    #expect(opened.text == "secret text")

    opened.selectTheme(.sepia)
    let next = session.makeDocumentWindow(session.openLocal(title: "Other.md", markdown: "other"))
    #expect(opened.themeID == .sepia)
    #expect(next.themeID == .sepia)
    #expect(next.text == "other")

    let restored = session.makeDocumentWindow(DocumentWindowID())
    #expect(restored.phase == .gone)
    #expect(restored.text == nil)

    let data = try JSONEncoder().encode(windowID)
    let encoded = String(decoding: data, as: UTF8.self)
    #expect(!encoded.contains("secret"))
    #expect(!encoded.contains("Notes"))

    let stored = defaults.persistentDomain(forName: suite) ?? [:]
    let blob = stored.values.map { String(describing: $0) }.joined(separator: " ")
    #expect(stored[ReadingThemePreference.storageKey] as? String == ReadingTheme.sepia.rawValue)
    #expect(!blob.contains("secret"))
    #expect(!blob.contains("Notes"))
}

@Test
@MainActor
func aLocalWindowReleases() {
    weak var weakModel: DocumentWindowModel?
    do {
        let model = DocumentWindowModel(
            windowID: DocumentWindowID(),
            title: "Notes.md",
            markdown: "secret text",
            preference: .standard
        )
        weakModel = model
        #expect(model.phase == .ready)
        #expect(model.text == "secret text")
        #expect(model.title == "Notes.md")
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func unpairedMacAsksForAPasscode() async throws {
    let model = MacLibraryModel(
        mac: sampleMac,
        pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
        deviceName: "iPhone"
    )
    await model.connect()
    #expect(model.phase == .needsPasscode)
    #expect(model.passcodePrompt == .firstTime)
    #expect(model.documents.isEmpty)
    #expect(!model.hasStoredKey)
}

@Test
@MainActor
func aRestoredIdentifierIsNotAnOpenDocument() throws {
    let session = ViewerSession(browsing: false, pairing: try FerryPairing(store: ViewerMemoryKeyStore()))
    let mac = sampleMac
    let library = try #require(session.library(for: mac))
    #expect(library.macID == mac.id)
    let documentID = DocumentID()
    let windowID = session.open(macID: mac.id, documentID: documentID)
    let opened = session.makeDocumentWindow(windowID)
    #expect(opened.phase == .loading)
    #expect(opened.text == nil)

    let restored = session.makeDocumentWindow(DocumentWindowID())
    #expect(restored.phase == .gone)
    #expect(restored.text == nil)

    let data = try JSONEncoder().encode(windowID)
    let text = String(decoding: data, as: UTF8.self)
    #expect(!text.contains("hello"))
    #expect(!text.contains(documentID.rawValue.uuidString))
    let decoded = try JSONDecoder().decode(DocumentWindowID.self, from: data)
    #expect(decoded == windowID)
}

@Test
@MainActor
func unpairClearsTheLibraryList() async throws {
    let pairing = try FerryPairing(store: ViewerMemoryKeyStore())
    let model = MacLibraryModel(mac: sampleMac, pairing: pairing, deviceName: "iPhone")
    await model.connect()
    model.unpair()
    #expect(model.phase == .needsPasscode)
    #expect(model.documents.isEmpty)
    #expect(try pairing.isPaired(with: model.macID) == false)
}

@Test
@MainActor
func historyScreenReleases() {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "MarkdownFerry-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    weak var weakModel: HistoryModel?
    do {
        let model = HistoryModel(
            store: OpenHistoryStore(fileURL: directory.appending(path: "history.json"))
        )
        weakModel = model
        model.record(fileName: "Notes.md", computerName: "Office Mac", at: Date(timeIntervalSince1970: 10))
        #expect(model.sections.map(\.computerName) == ["Office Mac"])
        #expect(model.sections.first?.entries.map(\.fileName) == ["Notes.md"])
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func thisDeviceHistoryNameFollowsTheIdiom() {
    #expect(HistoryModel.computerName(on: .phone) == "On This iPhone")
    #expect(HistoryModel.computerName(on: .pad) == "On This iPad")
}

@Test
@MainActor
func openingFromAMacRecordsTheLibraryNameAndARestoredWindowDoesNot() {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "MarkdownFerry-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let session = ViewerSession(
        browsing: false,
        pairing: nil,
        history: HistoryModel(store: OpenHistoryStore(fileURL: directory.appending(path: "history.json"))),
        localComputerName: "On This iPhone"
    )
    let windowID = session.open(
        macID: sampleMac.id,
        documentID: DocumentID(),
        fileName: "Plan.md",
        computerName: sampleMac.name
    )
    #expect(session.history.computerNames == ["Office Mac"])
    #expect(session.history.sections.first?.entries.map(\.fileName) == ["Plan.md"])

    _ = session.open(macID: sampleMac.id, documentID: DocumentID())
    _ = session.makeDocumentWindow(windowID)
    _ = session.makeDocumentWindow(nil)
    let restored = session.makeDocumentWindow(DocumentWindowID())
    #expect(session.history.history.entries.count == 1)
    #expect(restored.phase == .gone)
    #expect(restored.text == nil)
}

@Test
@MainActor
func aLocalFileRecordsItsTitleAndNotItsText() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = OpenHistoryStore(fileURL: directory.appending(path: "history.json"))
    let session = ViewerSession(
        browsing: false,
        pairing: nil,
        history: HistoryModel(store: store),
        localComputerName: "On This iPhone"
    )
    let notes = directory.appending(path: "Notes.md")
    try Data("secret text\n".utf8).write(to: notes)
    let rejected = directory.appending(path: "Main.swift")
    try Data("secret source\n".utf8).write(to: rejected)

    #expect(throws: LocalMarkdownError.unsupportedType) {
        try session.openFile(at: rejected)
    }
    #expect(session.history.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))

    let windowID = try session.openFile(at: notes)
    let opened = session.makeDocumentWindow(windowID)
    #expect(opened.text == "secret text\n")
    #expect(opened.title == "Notes.md")
    #expect(session.history.sections.map(\.computerName) == ["On This iPhone"])
    #expect(session.history.sections.first?.entries.map(\.fileName) == ["Notes.md"])

    _ = try session.openFile(at: notes)
    #expect(session.history.history.entries.count == 1)

    let saved = try String(decoding: Data(contentsOf: store.fileURL), as: UTF8.self)
    #expect(saved.contains("Notes.md"))
    #expect(saved.contains("On This iPhone"))
    #expect(!saved.contains("secret"))
    #expect(!saved.contains("Main.swift"))
}

@Test
@MainActor
func theHistoryFilterIsNotSavedAndFallsBackWhenThatComputerIsGone() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = OpenHistoryStore(fileURL: directory.appending(path: "history.json"))
    let model = HistoryModel(store: store)
    model.record(fileName: "A.md", computerName: "Office Mac", at: Date(timeIntervalSince1970: 10))
    model.record(fileName: "B.md", computerName: "Home Mac", at: Date(timeIntervalSince1970: 20))
    let saved = try Data(contentsOf: store.fileURL)
    model.setFilter("Home Mac")
    #expect(model.sections.map(\.computerName) == ["Home Mac"])
    #expect(try Data(contentsOf: store.fileURL) == saved)

    let reloaded = HistoryModel(store: store)
    #expect(reloaded.filter == nil)
    #expect(reloaded.computerNames == ["Home Mac", "Office Mac"])

    reloaded.setFilter("Office Mac")
    reloaded.delete(computerName: "Office Mac", fileName: "A.md")
    #expect(reloaded.filter == nil)
    #expect(reloaded.sections.map(\.computerName) == ["Home Mac"])

    reloaded.clear()
    let cleared = HistoryModel(store: store)
    #expect(cleared.isEmpty)
    #expect(cleared.filter == nil)
}

@Test
@MainActor
func aSceneThatSupportsMultipleWindowsOpensAWindow() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let session = makeSession(directory: directory)
    let opener = DocumentOpener()
    let windowID = session.openLocal(title: "Notes.md", markdown: "secret text")
    var opened: [DocumentWindowID] = []

    opener.openDocument(windowID, in: session, supportsMultipleWindows: true) { opened.append($0) }

    #expect(opener.destination(supportsMultipleWindows: true) == .window)
    #expect(opened == [windowID])
    #expect(opener.presented == nil)
    #expect(session.makeDocumentWindow(windowID).text == "secret text")
    #expect(session.history.isEmpty)
}

@Test
@MainActor
func aSceneWithoutMultipleWindowsPresentsInTheScene() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let session = makeSession(directory: directory)
    let opener = DocumentOpener()
    let windowID = session.openLocal(title: "Notes.md", markdown: "secret text")
    var opened: [DocumentWindowID] = []

    opener.openDocument(windowID, in: session, supportsMultipleWindows: false) { opened.append($0) }

    #expect(opener.destination(supportsMultipleWindows: false) == .inApp)
    #expect(opened.isEmpty)
    #expect(opener.presented == windowID)
    #expect(session.makeDocumentWindow(windowID).text == "secret text")
}

@Test
@MainActor
func anInAppOpenReplacesTheDocumentAlreadyShowing() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let session = makeSession(directory: directory)
    let opener = DocumentOpener()
    let first = session.openLocal(title: "A.md", markdown: "alpha")
    let second = session.openLocal(title: "B.md", markdown: "beta")
    var opened: [DocumentWindowID] = []

    opener.openDocument(first, in: session, supportsMultipleWindows: false) { opened.append($0) }
    opener.openDocument(second, in: session, supportsMultipleWindows: true) { opened.append($0) }
    #expect(opened == [second])
    #expect(opener.presented == first)
    #expect(session.makeDocumentWindow(first).text == "alpha")

    opener.openDocument(second, in: session, supportsMultipleWindows: false) { opened.append($0) }
    #expect(opened == [second])
    #expect(opener.presented == second)
    #expect(session.makeDocumentWindow(first).phase == .gone)
    #expect(session.makeDocumentWindow(first).text == nil)
    #expect(session.makeDocumentWindow(second).text == "beta")
}

@Test
@MainActor
func anInAppOpenRecordsHistoryOnce() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let session = makeSession(directory: directory)
    let opener = DocumentOpener()
    let notes = directory.appending(path: "Notes.md")
    try Data("secret text\n".utf8).write(to: notes)
    var opened: [DocumentWindowID] = []

    let windowID = try session.openFile(at: notes)
    opener.openDocument(windowID, in: session, supportsMultipleWindows: false) { opened.append($0) }
    #expect(opened.isEmpty)
    #expect(opener.presented == windowID)
    #expect(session.history.history.entries.count == 1)
    let historyFile = directory.appending(path: "history.json")
    let saved = try Data(contentsOf: historyFile)
    #expect(!String(decoding: saved, as: UTF8.self).contains("secret"))

    let showing = session.makeDocumentWindow(windowID)
    #expect(showing.text == "secret text\n")
    #expect(showing.title == "Notes.md")
    _ = session.makeDocumentWindow(windowID)
    #expect(session.history.history.entries.count == 1)
    #expect(try Data(contentsOf: historyFile) == saved)

    opener.dismiss(in: session)
    #expect(opener.presented == nil)
    let gone = session.makeDocumentWindow(windowID)
    #expect(gone.phase == .gone)
    #expect(gone.text == nil)
    _ = session.makeDocumentWindow(windowID)
    opener.dismiss(in: session)
    #expect(session.history.history.entries.count == 1)
    #expect(session.history.sections.map(\.computerName) == ["On This iPhone"])
    #expect(try Data(contentsOf: historyFile) == saved)

    let again = try session.openFile(at: notes)
    opener.openDocument(again, in: session, supportsMultipleWindows: false) { opened.append($0) }
    #expect(opened.isEmpty)
    #expect(opener.presented == again)
    #expect(session.history.history.entries.count == 1)
    #expect(session.makeDocumentWindow(again).text == "secret text\n")
}

@Test
@MainActor
func aRepeatedFileURLIsOpenedOnce() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let opener = DocumentOpener()
    let notes = directory.appending(path: "Inbox").appending(path: "Notes.md")
    let other = directory.appending(path: "Other.md")
    let web = try #require(URL(string: "https://example.com/notes"))

    opener.receive(fileURL: notes)
    opener.receive(fileURL: notes)
    opener.receive(fileURL: web)
    #expect(opener.pendingFileURL == notes)
    #expect(opener.takePendingFileURLs() == [notes])
    #expect(opener.takePendingFileURLs().isEmpty)

    opener.receive(fileURL: notes)
    #expect(opener.pendingFileURL == nil)
    opener.finishedOpening(notes)
    opener.receive(fileURL: notes)
    #expect(opener.pendingFileURL == nil)

    try Data("other\n".utf8).write(to: other)
    opener.receive(fileURL: other)
    opener.receive(fileURL: web)
    #expect(opener.takePendingFileURLs() == [other])
    opener.finishedOpening(other)
    opener.receive(fileURL: other)
    #expect(opener.pendingFileURL == other)
}

@Test
@MainActor
func documentOpenerReleases() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    weak var weakOpener: DocumentOpener?
    do {
        let session = makeSession(directory: directory)
        let opener = DocumentOpener()
        weakOpener = opener
        let windowID = session.openLocal(title: "Notes.md", markdown: "secret text")
        opener.openDocument(windowID, in: session, supportsMultipleWindows: false) { _ in }
        #expect(opener.presented == windowID)
        opener.dismiss(in: session)
        #expect(opener.presented == nil)
        #expect(session.makeDocumentWindow(windowID).text == nil)
    }
    #expect(weakOpener == nil)
}

@Test
@MainActor
func anInAppDocumentModelReleases() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let session = makeSession(directory: directory)
    let windowID = session.openLocal(title: "Notes.md", markdown: "secret text")
    weak var weakModel: DocumentWindowModel?
    do {
        let model = session.makeDocumentWindow(windowID)
        weakModel = model
        #expect(model.text == "secret text")
    }
    #expect(weakModel == nil)
    session.releaseWindow(windowID)
    let gone = session.makeDocumentWindow(windowID)
    #expect(gone.phase == .gone)
    #expect(gone.text == nil)
}

@MainActor
private func makeSession(directory: URL) -> ViewerSession {
    ViewerSession(
        browsing: false,
        pairing: nil,
        history: HistoryModel(
            store: OpenHistoryStore(fileURL: directory.appending(path: "history.json"))
        ),
        localComputerName: "On This iPhone"
    )
}

private func makeTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appending(path: "MarkdownFerry-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private let sampleMac = DiscoveredMac(
    deviceID: FerryDeviceID(rawValue: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!),
    name: "Office Mac",
    endpoint: .hostPort(host: "127.0.0.1", port: 9)
)

@MainActor
private func waitForPhase(_ model: DocumentWindowModel) async {
    await waitUntil { model.phase != .loading }
}

@MainActor
private func waitUntil(_ ready: () -> Bool) async {
    for _ in 0..<50 {
        if ready() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
private final class ScriptedChannel: DocumentChannel {
    let macName = "Office Mac"
    var body: DocumentBody
    private(set) var fetches = 0
    private var handler: (@MainActor (FerryDocumentNotice) -> Void)?

    init(body: DocumentBody) {
        self.body = body
    }

    func fetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody {
        fetches += 1
        guard id == body.id else { throw .notFound }
        return body
    }

    func send(_ review: Review) async throws(FerryClientError) {}

    func watchNotices(_ handler: @escaping @MainActor (FerryDocumentNotice) -> Void) -> NoticeSubscription {
        self.handler = handler
        return NoticeSubscription {}
    }

    func push(_ notice: FerryDocumentNotice) {
        handler?(notice)
    }
}

private final class ViewerMemoryKeyStore: PairingKeyStore, Sendable {
    private let values = Mutex<[String: Data]>([:])

    func data(for account: String) throws(PairingKeyStoreError) -> Data? {
        values.withLock { $0[account] }
    }

    func set(_ data: Data, for account: String) throws(PairingKeyStoreError) {
        values.withLock { stored in
            stored[account] = data
        }
    }

    func remove(_ account: String) throws(PairingKeyStoreError) {
        values.withLock { stored in
            _ = stored.removeValue(forKey: account)
        }
    }

    func accounts() throws(PairingKeyStoreError) -> [String] {
        values.withLock { Array($0.keys) }
    }
}

@Test
@MainActor
func onlyASixDigitCodeCanPairAndAResetMacSaysSo() async throws {
    let model = MacLibraryModel(
        mac: sampleMac,
        pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
        deviceName: "iPhone",
        wasReset: true
    )
    await model.connect()
    #expect(model.phase == .needsPasscode)
    #expect(model.noLongerRecognized)
    model.passcodeDigits = "12345"
    #expect(!model.passcodeIsComplete)
    await model.submitPasscode()
    #expect(model.phase == .needsPasscode)
    model.passcodeDigits = "123456"
    #expect(model.passcodeIsComplete)
}

@Test
@MainActor
func aPairedMacThatIsAwayStaysListedAndSaysItIsUnreachable() async throws {
    let store = ViewerMemoryKeyStore()
    let id = FerryDeviceID()
    try store.set(Data(repeating: 7, count: 32), for: "peer.\(id.rawValue.uuidString)")
    let pairing = try FerryPairing(store: store)
    try pairing.rememberDeviceName("Office Mac", for: id)
    let session = ViewerSession(browsing: false, pairing: pairing)
    let row = try #require(session.knownMacs.first)
    #expect(row.name == "Office Mac")
    #expect(row.isPaired)
    #expect(row.discovered == nil)

    let library = try #require(session.library(for: row))
    await library.connect()
    #expect(library.phase == .failed(.unreachable))
    #expect(library.passcodePrompt == nil)

    // Unpairing a Mac that is away has no code to ask for.
    library.unpair()
    session.refreshPaired()
    #expect(library.phase == .failed(.unreachable))
    #expect(session.knownMacs.isEmpty)
}
