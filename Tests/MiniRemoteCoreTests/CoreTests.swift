import RoyalVNCKit
import XCTest
@testable import MiniRemoteCore

final class AddressPolicyTests: XCTestCase {
    func testOnlyTailscaleRangesAreAccepted() {
        for good in ["100.64.0.0", "100.101.102.103", "100.127.255.255", "fd7a:115c:a1e0::1"] {
            XCTAssertTrue(AddressPolicy.isTailscale(good), good)
        }
        for bad in ["100.63.255.255", "100.128.0.0", "192.168.0.10", "10.0.0.1", "127.0.0.1", "8.8.8.8",
                    "fd7a:115c:a1e1::1", "::1", "mini", "", "100.101.102.103.evil.com"] {
            XCTAssertFalse(AddressPolicy.isTailscale(bad), bad)
        }
    }

    func testPastedAddressesAreCleaned() {
        XCTAssertEqual(AddressPolicy.normalise("  vnc://david@mac-mini/ \n"), "mac-mini")
        XCTAssertEqual(AddressPolicy.normalise("100.101.102.103"), "100.101.102.103")
    }

    func testRefusesWithoutTailscale() throws {
        try XCTSkipIf(AddressPolicy.isTailscaleRunning())
        XCTAssertThrowsError(try AddressPolicy.resolve("127.0.0.1")) {
            XCTAssertEqual($0 as? AddressPolicy.Failure, .tailscaleOff)
        }
    }
}

final class ModifierTrackerTests: XCTestCase {
    private typealias Change = ModifierTracker.Change
    private let leftCommand: UInt = 1 << 20 | 0x8
    private let rightCommand: UInt = 1 << 20 | 0x10

    func testPressAndRelease() {
        var tracker = ModifierTracker()
        XCTAssertEqual(tracker.update(flags: leftCommand), [Change(key: .command, isDown: true)])
        XCTAssertEqual(tracker.update(flags: leftCommand), [])
        XCTAssertEqual(tracker.update(flags: 0), [Change(key: .command, isDown: false)])
    }

    func testBothSidesAreSeparate() {
        var tracker = ModifierTracker()
        _ = tracker.update(flags: leftCommand)
        XCTAssertEqual(tracker.update(flags: leftCommand | rightCommand), [Change(key: .rightCommand, isDown: true)])
        XCTAssertEqual(tracker.update(flags: rightCommand), [Change(key: .command, isDown: false)])
    }

    func testFlagsWithoutSideCountAsLeft() {
        var tracker = ModifierTracker()
        XCTAssertEqual(tracker.update(flags: 1 << 17), [Change(key: .shift, isDown: true)])
    }

    func testReleaseAllLeavesNothingHeld() {
        var tracker = ModifierTracker()
        _ = tracker.update(flags: leftCommand | 1 << 17 | 0x2)
        XCTAssertEqual(tracker.releaseAll().count, 2)
        XCTAssertEqual(tracker.releaseAll(), [])
        XCTAssertEqual(tracker.update(flags: 0), [])
    }
}

final class KeyTranslatorTests: XCTestCase {
    func testLettersAndSymbols() {
        XCTAssertEqual(KeyTranslator.key(forKeyCode: 0, shift: false, capsLock: false), VNCKeyCode(0x61)) // a
        XCTAssertEqual(KeyTranslator.key(forKeyCode: 0, shift: true, capsLock: false), VNCKeyCode(0x41))  // A
        XCTAssertEqual(KeyTranslator.key(forKeyCode: 0, shift: false, capsLock: true), VNCKeyCode(0x41))  // A
        XCTAssertEqual(KeyTranslator.key(forKeyCode: 18, shift: true, capsLock: false), VNCKeyCode(0x21)) // !
    }

    func testSpecialKeys() {
        XCTAssertEqual(KeyTranslator.key(forKeyCode: 36, shift: false, capsLock: false), .return)
        XCTAssertEqual(KeyTranslator.key(forKeyCode: 53, shift: false, capsLock: false), .escape)
        XCTAssertEqual(KeyTranslator.key(forKeyCode: 123, shift: true, capsLock: false), .leftArrow)
    }
}

final class ReconnectPolicyTests: XCTestCase {
    private let dropped = VNCError.connection(.closed)

    func testWrongPasswordIsNeverRetried() {
        let error = VNCError.authentication(.securityHandshakingFailed(reason: nil))
        XCTAssertEqual(ReconnectPolicy.decide(error: error, wasConnected: true, attempt: 0), .stop)
    }

    func testDroppedSessionBacksOffThenStops() {
        XCTAssertEqual(ReconnectPolicy.decide(error: dropped, wasConnected: true, attempt: 0), .retry(after: 1))
        XCTAssertEqual(ReconnectPolicy.decide(error: dropped, wasConnected: true, attempt: 3), .retry(after: 8))
        XCTAssertEqual(ReconnectPolicy.decide(error: dropped, wasConnected: true, attempt: 9), .retry(after: 15))
        XCTAssertEqual(ReconnectPolicy.decide(error: dropped, wasConnected: true, attempt: 20), .stop)
    }

    func testFirstConnectionFailureIsReported() {
        XCTAssertEqual(ReconnectPolicy.decide(error: dropped, wasConnected: false, attempt: 0), .stop)
    }

    func testShortKeyIsRetriedAtOnce() {
        let error = VNCError.authentication(.ardAuthenticationFailed)
        XCTAssertEqual(ReconnectPolicy.decide(error: error, wasConnected: false, attempt: 0), .retryNow)
    }
}
