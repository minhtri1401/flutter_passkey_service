import Cocoa
import FlutterMacOS
import XCTest

@testable import flutter_passkey_service

class RunnerTests: XCTestCase {

  func testFromBase64UrlDecodesUnpaddedInput() {
    XCTAssertEqual(Data.fromBase64Url("AQID"), Data([1, 2, 3]))
  }

}
