import AppKit
import Carbon
import Foundation

private typealias Descriptor = NSAppleEventDescriptor

enum HostFailure: Error {
    case invalidRequest
    case chromeUnavailable
    case windowUnavailable
    case automationDenied
    case automationFailed(Int = 0, String = "")

    var code: String {
        switch self {
        case .invalidRequest: return "invalid_request"
        case .chromeUnavailable: return "chrome_unavailable"
        case .windowUnavailable: return "window_unavailable"
        case .automationDenied: return "automation_denied"
        case .automationFailed: return "automation_failed"
        }
    }
}

struct BrowserWindow: Encodable {
    let id: Int32
    let name: String
    let minimized: Bool
    let tabCount: Int32
    let profile: String?
}

struct ChromeWindows {
    private let target: Descriptor
    private let hasScriptableProfiles: Bool

    init() throws {
        let chromePID = getppid()
        guard let chrome = NSRunningApplication(processIdentifier: chromePID),
              chrome.bundleIdentifier == "com.google.Chrome" else {
            throw HostFailure.chromeUnavailable
        }
        target = Descriptor(processIdentifier: chromePID)
        let dictionary = chrome.bundleURL?
            .appendingPathComponent("Contents/Resources/scripting.sdef")
        hasScriptableProfiles = dictionary
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }?
            .contains("code=\"CrPf\"") ?? false
    }

    func list() throws -> [BrowserWindow] {
        let allOrdinal = Descriptor(enumCode: OSType(kAEAll))
        guard let allSelection = Descriptor(descriptorType: DescType(typeAbsoluteOrdinal),
                                            data: allOrdinal.data) else {
            throw HostFailure.automationFailed()
        }
        let all = try object(cWindow, formAbsolutePosition, allSelection)
        let windowSpecifiers = try request(kAECoreSuite, kAEGetData, direct: all,
                                           operation: "list windows")
        var result: [BrowserWindow] = []
        for position in 0..<windowSpecifiers.numberOfItems {
            guard let window = windowSpecifiers.atIndex(position + 1) else { continue }
            do {
                let minimized = try browserWindowState(of: window)
                guard let idText = try read(pID, of: window).stringValue,
                      let id = Int32(idText), id > 0 else { continue }
                let name = try read(givenNameProperty, of: window).stringValue ?? ""
                let count = try request(kAECoreSuite, kAECountElements, direct: window,
                                        parameter: (keyAEObjectClass, .init(typeCode: tabClass)),
                                        operation: "count tabs")
                let profile = hasScriptableProfiles ? profileName(of: window) : nil
                result.append(BrowserWindow(id: id, name: name, minimized: minimized,
                                            tabCount: count.int32Value, profile: profile))
            } catch HostFailure.windowUnavailable {
                // The record was closed, private, or a standalone web app.
            }
        }
        return result
    }

    func rename(_ id: Int32, to name: String) throws {
        let window = try object(cWindow, formUniqueID, .init(string: String(id)))
        _ = try browserWindowState(of: window)
        try write(givenNameProperty, of: window, value: .init(string: name))
    }

    func focus(_ id: Int32) throws {
        let window = try object(cWindow, formUniqueID, .init(string: String(id)))
        if try browserWindowState(of: window) {
            try write(minimizedProperty, of: window, value: .init(boolean: false))
        }
        try write(pIndex, of: window, value: .init(int32: 1))
    }

    private func browserWindowState(of window: Descriptor) throws -> Bool {
        guard try read(modeProperty, of: window).stringValue == "normal" else {
            throw HostFailure.windowUnavailable
        }
        let minimized = try read(minimizedProperty, of: window).booleanValue
        // Chrome exposes hidden, borderless placeholder windows for standalone web apps.
        // Real browser windows can be minimized or on another Space.
        guard try (minimized
            || read(minimizableProperty, of: window).booleanValue
            || read(closeableProperty, of: window).booleanValue
            || read(visibleProperty, of: window).booleanValue)
        else { throw HostFailure.windowUnavailable }
        return minimized
    }

    private func profileName(of window: Descriptor) -> String? {
        guard let profile = try? property(profileClass, of: window),
              let name = try? read(pName, of: profile) else { return nil }
        return name.stringValue
    }

    private func read(_ code: OSType, of item: Descriptor) throws -> Descriptor {
        try request(kAECoreSuite, kAEGetData, direct: property(code, of: item),
                    operation: "read \(String(code, radix: 16))")
    }

    private func write(_ code: OSType, of item: Descriptor, value: Descriptor) throws {
        _ = try request(kAECoreSuite, kAESetData, direct: property(code, of: item),
                        parameter: (keyAEData, value), operation: "write \(String(code, radix: 16))")
    }

    private func property(_ code: OSType, of item: Descriptor) throws -> Descriptor {
        try object(cProperty, formPropertyID, .init(typeCode: code), in: item)
    }

    private func object(_ kind: OSType, _ form: Int, _ selection: Descriptor,
                        in container: Descriptor = .null()) throws -> Descriptor {
        guard let context = container.aeDesc, let key = selection.aeDesc else {
            throw HostFailure.automationFailed()
        }
        var specifier = AEDesc()
        var contextValue = context.pointee
        var keyValue = key.pointee
        let status = CreateObjSpecifier(kind, &contextValue, DescType(form),
                                        &keyValue, false, &specifier)
        guard status == noErr else { throw HostFailure.automationFailed(Int(status), "object specifier") }
        return Descriptor(aeDescNoCopy: &specifier)
    }

    private func request(_ group: AEEventClass, _ command: AEEventID, direct: Descriptor,
                         parameter: (AEKeyword, Descriptor)? = nil, operation: String) throws -> Descriptor {
        let event = Descriptor(eventClass: group, eventID: command,
                               targetDescriptor: target,
                               returnID: AEReturnID(kAutoGenerateReturnID),
                               transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(direct, forKeyword: AEKeyword(keyDirectObject))
        if let (key, value) = parameter { event.setParam(value, forKeyword: key) }
        let reply: Descriptor
        do {
            reply = try event.sendEvent(options: .defaultOptions, timeout: 24)
        } catch {
            throw classify((error as NSError).code, operation)
        }
        if let error = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber)),
           error.int32Value != 0 {
            throw classify(Int(error.int32Value), operation)
        }
        return reply.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)) ?? .null()
    }

    private func classify(_ error: Int, _ operation: String) -> HostFailure {
        switch error {
        case -1743, -1744: return .automationDenied
        case -1728, -1719: return .windowUnavailable
        case -600, -609: return .chromeUnavailable
        default: return .automationFailed(error, operation)
        }
    }
}

private let tabClass: OSType = 0x43725462 // CrTb
private let givenNameProperty: OSType = 0x474E616D // GNam
private let minimizedProperty: OSType = 0x706D6E64 // pmnd
private let minimizableProperty: OSType = 0x69736D6E // ismn
private let closeableProperty: OSType = 0x68636C62 // hclb
private let visibleProperty: OSType = 0x70766973 // pvis
private let modeProperty: OSType = 0x6D6F6465 // mode
private let profileClass: OSType = 0x43725066 // CrPf
