import CryptoKit
import Foundation
import Network
import Testing
@testable import FerryKit

@Test func txtRecordCarriesTheDeviceID() {
    let id = FerryDeviceID()
    let record = FerryService.record(deviceID: id)
    #expect(FerryService.deviceID(in: record) == id)
    #expect(FerryService.deviceID(in: NWTXTRecord()) == nil)
}

@Test func deviceIDIdentityRoundTrips() {
    let id = FerryDeviceID()
    #expect(FerryDeviceID(identity: id.identity) == id)
}

@Test func serviceNameFitsInABonjourLabel() {
    #expect(FerryService.fitting("   ") == FerryService.fallbackName)
    let long = String(repeating: "a", count: 62) + "é"
    let fitted = FerryService.fitting(long)
    #expect(fitted == String(repeating: "a", count: 62))
    #expect(Data(fitted.utf8).count <= FerryService.maximumNameUTF8Bytes)
    let full = FerryService.fitting(String(repeating: "b", count: 200))
    #expect(Data(full.utf8).count == FerryService.maximumNameUTF8Bytes)
}

@Test func transcriptRoundTripsTheDeviceIDsAndKey() {
    let client = FerryDeviceID()
    let server = FerryDeviceID()
    let key = SymmetricKey(size: .bits256)
    let hello = PairingTranscript.decodeHello(
        PairingTranscript.encodeHello(PairingTranscript.Hello(deviceID: client))
    )
    #expect(hello == PairingTranscript.Hello(deviceID: client))

    let welcome = PairingTranscript.decodeWelcome(
        PairingTranscript.encodeWelcome(PairingTranscript.Welcome(deviceID: server, sharedKey: key))
    )
    #expect(welcome?.deviceID == server)
    #expect(keyBytes(welcome?.sharedKey) == keyBytes(key))
    #expect(PairingTranscript.isConfirm(PairingTranscript.encodeConfirm()))
    #expect(PairingTranscript.decodeHello(PairingTranscript.encodeConfirm()) == nil)
}

@Test func passcodeIsSixDigits() throws {
    let passcode = try PairingPasscode(digits: "042815")
    #expect(passcode.digits == "042815")
    let generated = PairingPasscode.generate()
    #expect(generated.digits.count == PairingPasscode.digitCount)
    #expect(generated.digits.allSatisfy { $0.isASCII && $0.isNumber })
    #expect(throws: PairingError.invalidPasscode) {
        try PairingPasscode(digits: "12345")
    }
    #expect(throws: PairingError.invalidPasscode) {
        try PairingPasscode(digits: "12345a")
    }
}

@Test func pairingParametersIncludePeerToPeer() throws {
    let pairing = try FerryPairing(store: MemoryPairingKeyStore())
    let passcode = try PairingPasscode(digits: "042815")
    #expect(try pairing.passcodeParameters(passcode).includePeerToPeer)
    #expect(try pairing.listenerParameters(passcode: passcode).includePeerToPeer)
}

@Test func deviceIDPersistsInTheStore() throws {
    let store = MemoryPairingKeyStore()
    let first = try FerryPairing(store: store)
    let second = try FerryPairing(store: store)
    #expect(first.localDeviceID == second.localDeviceID)
    #expect(try first.trustedDeviceIDs().isEmpty)
}

func keyBytes(_ key: SymmetricKey?) -> Data? {
    key?.withUnsafeBytes { Data($0) }
}
