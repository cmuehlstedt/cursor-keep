import XCTest
@testable import KeepCore
final class FixturePolicyTests: XCTestCase {
    func testProtectedRootsAndArgumentModes() {
        let protected = "/synthetic/home/Library/Application Support"
        for root in [protected,protected+"/Cursor Notes",protected.uppercased()+"/NATIVE-V1","/synthetic/home","/"] { XCTAssertFalse(FixtureRootPolicy.allows(root,protectedPath:protected)) }
        XCTAssertTrue(FixtureRootPolicy.allows("/synthetic/isolated-fixture",protectedPath:protected))
        XCTAssertTrue(FixtureRootPolicy.allows(protected+" Elsewhere",protectedPath:protected))
        XCTAssertTrue(FixtureArguments.valid(["app"]))
        for flag in ["--self-check","--check-existing","--root","--helper","--transfer","--launch-check","--simulate-login","--capture","--backdrop","--benchmark"] { XCTAssertFalse(FixtureArguments.valid(["app",flag])) }
        XCTAssertFalse(FixtureArguments.valid(["app","--fixture"]))
        XCTAssertFalse(FixtureArguments.valid(["app","--fixture","--root","relative"]))
        XCTAssertTrue(FixtureArguments.valid(["app","--fixture","--root","/synthetic/isolated","--self-check"]))
    }
}
