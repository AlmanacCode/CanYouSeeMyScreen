import Foundation
import Testing

@testable import Transcription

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
