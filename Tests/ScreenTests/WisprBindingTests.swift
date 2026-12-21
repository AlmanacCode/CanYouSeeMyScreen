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
