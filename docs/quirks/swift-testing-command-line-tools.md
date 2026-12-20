# Swift Testing with Command Line Tools alone

Tested with Swift 6.0.2. Plain swift test failed with “no such module
'Testing'”. Adding the developer frameworks search path built the tests,
then XCTest asked xcrun for a platform path that this installation lacks.

Run scripts/test.sh. It adds the framework and runtime search paths and
uses --disable-xctest on the Command Line Tools installation. The four
Swift Testing cases then ran successfully.
