import CoreHID
import Foundation

@available(macOS 15, *)
func startCoreHIDProbe() -> Task<Void, Never> {
    Task.detached {
        let manager = HIDDeviceManager()
        do {
            for try await notification in await manager.monitorNotifications(matchingCriteria: [
                .init(primaryUsage: HIDUsage(page: 1, usage: 6))
            ]) {
                guard case let .deviceMatched(reference) = notification,
                      let client = HIDDeviceClient(deviceReference: reference) else { continue }
                let elements = await client.elements
                let observed = elements.filter {
                    $0.usage.page != 7 || ($0.usage.usage ?? 0) >= 224 || $0.usage.usage == 44
                }
                print("corehid matched internal=\(await client.isBuiltIn) watched_elements=\(observed.count)")
                Task {
                    do {
                        for try await update in await client.monitorNotifications(
                            reportIDsToMonitor: [], elementsToMonitor: observed
                        ) {
                            if case let .elementUpdates(values) = update {
                                print("corehid t=\(DispatchTime.now().uptimeNanoseconds) values=\(values.count)")
                            }
                        }
                    } catch {
                        print("corehid watch error=\(error)")
                    }
                }
            }
        } catch {
            print("corehid match error=\(error)")
        }
    }
}

@available(macOS 15, *)
func checkVirtualKeyboard() async -> Bool {
    // A single standard HID Left Control input bit and seven padding bits.
    let descriptor = Data([
        0x05, 0x01, 0x09, 0x06, 0xa1, 0x01, 0x05, 0x07,
        0x09, 0xe0, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01,
        0x95, 0x01, 0x81, 0x02, 0x75, 0x07, 0x95, 0x01, 0x81, 0x03, 0xc0
    ])
    return HIDVirtualDevice(properties: .init(
        descriptor: descriptor, vendorID: 0x0000, product: "Shortcut Test Keyboard"
    )) != nil
}
