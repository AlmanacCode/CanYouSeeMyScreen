import Foundation
import Testing

@testable import Wispr

@Test func wisprBindingsSkipOnlyMalformedKeys() throws {
    let json = """
        {"prefs":{"activeDictationSession":null,"user":{"shortcuts":{
            "63":"ptt","49+63":"popo","59+63":"lens","53":"dismiss","63+oops":"invalid"
        }}}}
        """
    struct Config: Decodable { let prefs: FlowPreferences }
    let prefs = try JSONDecoder().decode(Config.self, from: Data(json.utf8)).prefs
    let bindings = try prefs.bindings()
    #expect(bindings.count == 4)
    #expect(bindings.contains(WisprBinding(keys: [63], action: "ptt")))
    #expect(bindings.contains(WisprBinding(keys: [63, 49], action: "popo")))
    #expect(bindings.contains(WisprBinding(keys: [63, 59], action: "lens")))
    #expect(bindings.contains(WisprBinding(keys: [53], action: "dismiss")))
}

@Test func commandModeControlsOnlyLens() throws {
    for (field, enabled) in [
        (#""commandModeEnabled":false,"#, false),
        (#""commandModeEnabled":true,"#, true),
        (#""commandModeEnabled":"unknown","#, true),
        ("", true),
    ] {
        let json = """
            {"activeDictationSession":null,"user":{\(field)"shortcuts":{"63":"ptt","59+63":"lens"}}}
            """
        let prefs = try JSONDecoder().decode(FlowPreferences.self, from: Data(json.utf8))
        let bindings = try prefs.bindings()
        #expect(bindings.first { $0.action == "lens" }?.active == enabled)
        #expect(bindings.first { $0.action == "ptt" }?.active == true)
    }
}

@Test func earlySpaceAndStartLinkCannotBothActivateHandsFree() {
    var spaceFirst = FlowActivation()
    var sent = 0
    #expect(spaceFirst.relaySpace { sent += 1; return true })
    #expect(spaceFirst.requestLink() == false)
    #expect(!spaceFirst.relaySpace { sent += 1; return true })

    var linkFirst = FlowActivation()
    #expect(linkFirst.requestLink() == true)
    #expect(!linkFirst.relaySpace { sent += 1; return true })
    #expect(linkFirst.requestLink() == false)
    #expect(sent == 1)
}

@Test @MainActor func missingShortcutTapDoesNotClaimAnActivation() {
    var activation = FlowActivation()
    let unarmed = FlowPaste(pid: 42)
    #expect(!activation.relaySpace { unarmed.promote(proxy: nil) })
    #expect(activation.requestLink() == true)
}

@Test func handsFreeJoinRequiresTheOriginalLiveDictation() throws {
    let press = Date(timeIntervalSince1970: 100)
    let active = FlowPreferences.Session(uuid: "observed", startTimestamp: 100_010)
    let snapshot = try #require(WisprFlow.HandsFreeSession(active, since: press))
    #expect(snapshot.matches(active))
    #expect(!snapshot.matches(nil))
    // Swift 6.1's #expect cannot evaluate these inline.
    let later = snapshot.matches(.init(uuid: "later", startTimestamp: 100_010))
    let restarted = snapshot.matches(.init(uuid: "observed", startTimestamp: 100_011))
    #expect(!later && !restarted)
    #expect(WisprFlow.HandsFreeSession(active, since: press.addingTimeInterval(1)) == nil)
    #expect(FlowSession(joining: snapshot).origin == .handsFree)
}

@Test func realSpaceCanPromoteAConfirmedHoldThatPredatesTheLink() throws {
    let press = Date(timeIntervalSince1970: 100)
    let link = press.addingTimeInterval(0.4)
    let active = FlowPreferences.Session(uuid: "held", startTimestamp: 100_032)
    let hold = try #require(FlowSession(active, firstFn: press, link: link))
    var activation = FlowActivation()
    #expect(activation.requestLink() == true)
    #expect(!activation.relaySpace { true })
    #expect(activation.relaySpace(physicalSpaceOnHold: hold.origin == .pushToTalk) { true })
    #expect(!activation.relaySpace(physicalSpaceOnHold: true) { true })
}
