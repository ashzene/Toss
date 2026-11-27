import AppKit
import ApplicationServices
import Carbon.HIToolbox

private struct FocusedChatLease: ChatLease {
    let app: NSRunningApplication
    let window: AXUIElement
    let title: String?
    let composerElement: AXUIElement
    let document: AXUIElement?
    let context: [String?]
    let draft: String
    let caret: Int

    var pid: pid_t { app.processIdentifier }
    var isNewDraft: Bool { false }

    func sameDestination(as other: any ChatLease) -> Bool {
        guard let other = other as? Self, app == other.app, !app.isTerminated,
              CFEqual(window, other.window), CFEqual(composerElement, other.composerElement),
              title == other.title, context == other.context else { return false }
        switch (document, other.document) {
        case (nil, nil): return true
        case let (old?, new?): return CFEqual(old, new)
        default: return false
        }
    }
}

// The system's current editor determines the destination. Composer ancestry is
// checked only for window ownership, secure fields and document identity.
@MainActor
final class FocusedChatTarget: ChatTarget {
    private let kind: TargetKind
    private let accessibilityTarget: ChatTarget
    private(set) var diagnosticSummary = "keyboard_focus"
    private(set) var latestConfirmedAttachmentFrame: CGRect?
    private(set) var latestPasteConsumptionFilename: String?
    private(set) var lastComposerCount = 0
    var latestPasteConsumptionConfirmed: Bool { latestPasteConsumptionFilename != nil }
    var latestAttachmentGeometryStatus: String { latestConfirmedAttachmentFrame == nil ? "not-confirmed" : "focused-editor" }
    var accessibilityPreparationSummary: String { accessibilityTarget.accessibilityPreparationSummary }

    init(kind: TargetKind, accessibilityTarget: ChatTarget) {
        self.kind = kind
        self.accessibilityTarget = accessibilityTarget
    }

    func prepareAccessibility() async throws {
        try await accessibilityTarget.prepareAccessibility()
    }

    func focusedWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == kind.bundleID else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + 0.08
        let focus = attributes(AXUIElementCreateApplication(app.processIdentifier), ["AXFocusedWindow"], until: deadline)
        return element(focus["AXFocusedWindow"])
    }

    func locateLease() throws -> any ChatLease {
        diagnosticSummary = "keyboard_focus; stage=reading"
        lastComposerCount = 0
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == kind.bundleID, !app.isHidden, !app.isTerminated,
              !IsSecureEventInputEnabled() else { throw TargetFailure.focusFailed }

        let deadline = ProcessInfo.processInfo.systemUptime + 0.30
        let application = AXUIElementCreateApplication(app.processIdentifier)
        let system = AXUIElementCreateSystemWide()
        let appFocus = attributes(application, ["AXFocusedWindow", "AXFocusedUIElement"], until: deadline)
        var rawSystemFocus: CFTypeRef?
        AXUIElementSetMessagingTimeout(system, 0.035)
        let systemFocusResult = AXUIElementCopyAttributeValue(system, "AXFocusedUIElement" as CFString, &rawSystemFocus)
        guard let window = element(appFocus["AXFocusedWindow"]),
              let editor = element(appFocus["AXFocusedUIElement"])
        else { throw TargetFailure.focusFailed }
        // The system-wide AX element can be unavailable for an app. If it
        // reports a focus, it must agree with the editor or one of its containers.
        let systemEditor = systemFocusResult == .success ? element(rawSystemFocus) : nil
        var systemAgrees = systemEditor.map { CFEqual($0, editor) } ?? true

        let windowInfo = attributes(window, ["AXRole", "AXSubrole", "AXTitle", "AXSheets",
                                              "AXModal", "AXMinimized"], until: deadline)
        guard windowInfo["AXRole"] as? String == "AXWindow",
              windowInfo["AXSubrole"] as? String == "AXStandardWindow",
              windowInfo["AXModal"] as? Bool != true, windowInfo["AXMinimized"] as? Bool != true,
              (windowInfo["AXSheets"] as? [AXUIElement] ?? []).isEmpty
        else { throw TargetFailure.windowUnavailable }

        let ancestry = ["AXParent", "AXRole", "AXSubrole", "AXHidden", "AXEnabled",
                        "AXModal", "AXContainsProtectedContent", "AXProtectedContent"]
        let info = attributes(editor, ancestry + ["AXFocused", "AXEditable", "AXIsEditable"], until: deadline)
        var owner: pid_t = 0
        var settable = DarwinBoolean(false)
        guard AXUIElementGetPid(editor, &owner) == .success, owner == app.processIdentifier,
              info["AXRole"] as? String == "AXTextArea", info["AXFocused"] as? Bool == true,
              permitsEditor(info) else { throw TargetFailure.focusFailed }
        let editability = ["AXEditable", "AXIsEditable"].compactMap { info[$0] as? Bool }
        guard !editability.contains(false),
              editability.contains(true) ||
                (AXUIElementIsAttributeSettable(editor, "AXValue" as CFString, &settable) == .success && settable.boolValue)
        else { throw TargetFailure.focusFailed }

        var ancestor = element(info["AXParent"])
        var document: AXUIElement?
        var context: [String?] = []
        for _ in 0..<96 {
            guard let item = ancestor, ProcessInfo.processInfo.systemUptime < deadline else { break }
            if let systemEditor, CFEqual(systemEditor, item) { systemAgrees = true }
            if CFEqual(item, window) {
                guard systemAgrees else { throw TargetFailure.focusFailed }
                let draft = try editorDraft(editor, until: deadline)
                guard let caret = draft.caret else { throw TargetFailure.selectionUnavailable }
                let currentFocus = attributes(application, ["AXFocusedWindow", "AXFocusedUIElement"], until: deadline)
                guard let currentWindow = element(currentFocus["AXFocusedWindow"]), CFEqual(window, currentWindow),
                      let currentEditor = element(currentFocus["AXFocusedUIElement"]), CFEqual(editor, currentEditor),
                      NSWorkspace.shared.frontmostApplication == app, !IsSecureEventInputEnabled()
                else { throw TargetFailure.targetChanged }
                diagnosticSummary = "keyboard_focus; stage=bound"
                lastComposerCount = 1
                return FocusedChatLease(app: app, window: window, title: windowInfo["AXTitle"] as? String,
                                        composerElement: editor, document: document, context: context,
                                        draft: draft.text, caret: caret)
            }
            let node = attributes(item, ancestry, until: deadline)
            guard permitsEditor(node) else { break }
            if document == nil, node["AXRole"] as? String == "AXWebArea" {
                document = item
                context = documentContext(item, until: deadline)
            }
            ancestor = element(node["AXParent"])
        }
        throw TargetFailure.focusFailed
    }

    func locateForCaptureLease(shouldContinue: (pid_t) -> Bool) async throws -> any ChatLease {
        do {
            let lease = try locateLease()
            guard shouldContinue(lease.pid) else { throw TargetFailure.targetChanged }
            return lease
        } catch TargetFailure.focusFailed {
            return try await recoverComposerFocus(shouldContinue: shouldContinue)
        }
    }

    private func recoverComposerFocus(shouldContinue: (pid_t) -> Bool) async throws -> FocusedChatLease {
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == kind.bundleID,
              !app.isTerminated, !IsSecureEventInputEnabled(), shouldContinue(app.processIdentifier)
        else { throw TargetFailure.focusFailed }
        let pid = app.processIdentifier
        let application = AXUIElementCreateApplication(pid)
        let focusKeys = ["AXFocusedWindow", "AXFocusedUIElement"]
        let initial = attributes(application, focusKeys, until: ProcessInfo.processInfo.systemUptime + 0.08)
        guard let window = element(initial["AXFocusedWindow"]) else { throw TargetFailure.windowUnavailable }
        var originalFocus = element(initial["AXFocusedUIElement"])
        var restoredClaudeRenderer = false
        let editor: AXUIElement
        if let codex = accessibilityTarget as? StrictTarget {
            do {
                editor = try codex.recognizedComposer(shouldContinue: shouldContinue)
            } catch TargetFailure.composerUnavailable {
                // Dot's generic “Message” field requires its established identity proof.
                editor = try accessibilityTarget.locateLease().composerElement
            }
        } else if let claude = accessibilityTarget as? ClaudeTarget {
            if let recognized = try claude.recognizedComposer() {
                editor = recognized
            } else {
                // Electron can stop exposing its web tree without relaunching.
                // Restore it once, and stay in the window that owned the press.
                guard shouldContinue(pid), NSWorkspace.shared.frontmostApplication == app,
                      sameElement(window, focusedWindow()), !IsSecureEventInputEnabled()
                else { throw TargetFailure.targetChanged }
                try await claude.refreshAccessibility(for: pid)
                restoredClaudeRenderer = true
                try Task.checkCancellation()
                let refreshed = attributes(application, focusKeys, until: ProcessInfo.processInfo.systemUptime + 0.08)
                guard shouldContinue(pid), NSWorkspace.shared.frontmostApplication == app,
                      sameElement(window, element(refreshed["AXFocusedWindow"])), !IsSecureEventInputEnabled()
                else { throw TargetFailure.targetChanged }
                let restoredComposer: AXUIElement
                do {
                    guard let recognized = try claude.recognizedComposer()
                    else { throw TargetFailure.claudeRendererUnavailable }
                    restoredComposer = recognized
                } catch let error as TargetFailure where [
                    .windowUnavailable, .windowsAmbiguous, .treeUnavailable, .webAreaUnavailable,
                    .composerUnavailable, .composersAmbiguous, .conversationUnavailable
                ].contains(error) {
                    throw TargetFailure.claudeRendererUnavailable
                }
                do {
                    guard let lease = try locateLease() as? FocusedChatLease,
                          lease.pid == pid, CFEqual(lease.window, window),
                          CFEqual(lease.composerElement, restoredComposer), shouldContinue(pid)
                    else { throw TargetFailure.targetChanged }
                    diagnosticSummary = "keyboard_focus; stage=claude-accessibility-restored"
                    return lease
                } catch TargetFailure.focusFailed {
                    originalFocus = element(refreshed["AXFocusedUIElement"])
                    editor = restoredComposer
                } catch TargetFailure.windowUnavailable {
                    throw TargetFailure.targetChanged
                }
            }
        } else {
            editor = try accessibilityTarget.locateLease().composerElement
        }

        func inspectCurrentEditor() throws -> UnfocusedEditorProof {
            do { return try inspectUnfocusedEditor(editor, in: window, pid: pid) }
            catch TargetFailure.focusFailed where restoredClaudeRenderer {
                throw TargetFailure.claudeRendererUnavailable
            }
        }
        let originalProof = try inspectCurrentEditor()
        // A synchronous AX search can delay delivery of a click or key event to
        // the monitor. Give the run loop a turn before changing keyboard focus.
        try await Task.sleep(nanoseconds: 20_000_000)
        guard shouldContinue(pid), NSWorkspace.shared.frontmostApplication == app, !IsSecureEventInputEnabled()
        else { throw TargetFailure.targetChanged }
        let currentProof = try inspectCurrentEditor()
        guard originalProof.matches(currentProof) else { throw TargetFailure.targetChanged }
        let current = attributes(application, focusKeys, until: ProcessInfo.processInfo.systemUptime + 0.08)
        guard let currentWindow = element(current["AXFocusedWindow"]), CFEqual(window, currentWindow),
              sameElement(originalFocus, element(current["AXFocusedUIElement"])),
              shouldContinue(pid), NSWorkspace.shared.frontmostApplication == app, !IsSecureEventInputEnabled()
        else { throw TargetFailure.targetChanged }
        // Only one focus write is authorized for this press. A failed write or
        // readback must not restart discovery with a different window.
        guard AXUIElementSetAttributeValue(editor, "AXFocused" as CFString, kCFBooleanTrue) == .success
        else { throw TargetFailure.targetChanged }
        for _ in 0..<6 {
            try Task.checkCancellation()
            guard shouldContinue(pid), NSWorkspace.shared.frontmostApplication == app
            else { throw TargetFailure.targetChanged }
            do {
                guard let lease = try locateLease() as? FocusedChatLease,
                      CFEqual(lease.window, window), CFEqual(lease.composerElement, editor),
                      let document = lease.document, CFEqual(document, originalProof.document),
                      lease.context == originalProof.context,
                      lease.draft.utf8.elementsEqual(originalProof.draft.utf8)
                else { throw TargetFailure.targetChanged }
                diagnosticSummary = "keyboard_focus; stage=recovered"
                return lease
            } catch let error as TargetFailure where error == .focusFailed || error == .selectionUnavailable {
                try await Task.sleep(nanoseconds: 25_000_000)
            } catch TargetFailure.windowUnavailable {
                throw TargetFailure.targetChanged
            }
        }
        throw TargetFailure.targetChanged
    }

    private struct UnfocusedEditorProof {
        let document: AXUIElement
        let context: [String?]
        let draft: String
        let caret: Int?

        func matches(_ other: Self) -> Bool {
            CFEqual(document, other.document) && context == other.context &&
                caret == other.caret && draft.utf8.elementsEqual(other.draft.utf8)
        }
    }

    private func inspectUnfocusedEditor(_ editor: AXUIElement, in window: AXUIElement,
                                        pid: pid_t) throws -> UnfocusedEditorProof {
        let deadline = ProcessInfo.processInfo.systemUptime + 0.25
        let keys = ["AXParent", "AXRole", "AXSubrole", "AXHidden", "AXEnabled",
                    "AXModal", "AXContainsProtectedContent", "AXProtectedContent"]
        let info = attributes(editor, keys + ["AXEditable", "AXIsEditable"], until: deadline)
        var owner: pid_t = 0
        var settable = DarwinBoolean(false)
        let editability = ["AXEditable", "AXIsEditable"].compactMap { info[$0] as? Bool }
        guard AXUIElementGetPid(editor, &owner) == .success, owner == pid,
              info["AXRole"] as? String == "AXTextArea", permitsEditor(info),
              !editability.contains(false),
              editability.contains(true) ||
                (AXUIElementIsAttributeSettable(editor, "AXValue" as CFString, &settable) == .success && settable.boolValue)
        else { throw TargetFailure.targetChanged }

        var item = element(info["AXParent"])
        var document: AXUIElement?
        for _ in 0..<96 {
            guard let ancestor = item, ProcessInfo.processInfo.systemUptime < deadline else { break }
            let node = attributes(ancestor, keys + ["AXSheets", "AXMinimized"], until: deadline)
            guard permitsEditor(node) else { break }
            if CFEqual(ancestor, window) {
                guard let document, node["AXRole"] as? String == "AXWindow",
                      node["AXSubrole"] as? String == "AXStandardWindow", node["AXMinimized"] as? Bool != true,
                      (node["AXSheets"] as? [AXUIElement] ?? []).isEmpty else { throw TargetFailure.targetChanged }
                let context = documentContext(document, until: deadline)
                guard context.contains(where: { $0?.isEmpty == false }) else { throw TargetFailure.targetChanged }
                let draft = try editorDraft(editor, until: deadline)
                return UnfocusedEditorProof(document: document, context: context, draft: draft.text, caret: draft.caret)
            }
            if document == nil, node["AXRole"] as? String == "AXWebArea" { document = ancestor }
            item = element(node["AXParent"])
        }
        throw TargetFailure.targetChanged
    }

    private func editorDraft(_ editor: AXUIElement, until deadline: TimeInterval) throws -> (text: String, caret: Int?) {
        let draft = attributes(editor, ["AXValue", "AXNumberOfCharacters", "AXSelectedTextRange"], until: deadline)
        var caret: Int?
        if let selection = draft["AXSelectedTextRange"], CFGetTypeID(selection) == AXValueGetTypeID() {
            var range = CFRange()
            if AXValueGetValue(selection as! AXValue, .cfRange, &range),
               range.location >= 0, range.location != NSNotFound {
                guard range.length == 0 else { throw TargetFailure.selectedText }
                caret = range.location
            }
        }
        if let value = draft["AXValue"] as? String { return (value, caret) }
        if draft["AXNumberOfCharacters"] as? Int == 0, (caret == nil || caret == 0), hasNoValue(draft["AXValue"]) {
            return ("", caret)
        }
        throw TargetFailure.focusFailed
    }

    private func sameElement(_ first: AXUIElement?, _ second: AXUIElement?) -> Bool {
        switch (first, second) {
        case (nil, nil): return true
        case let (a?, b?): return CFEqual(a, b)
        default: return false
        }
    }

    func revalidateLease(_ lease: any ChatLease, requireFocused: Bool) throws {
        guard let lease = lease as? FocusedChatLease,
              let current = try locateLease() as? FocusedChatLease,
              lease.sameDestination(as: current), lease.caret == current.caret,
              lease.draft.utf8.elementsEqual(current.draft.utf8) else { throw TargetFailure.targetChanged }
    }

    func focusLease(_ lease: any ChatLease) async throws {
        try revalidateLease(lease, requireFocused: true)
    }

    func verifyAppendLease(_ lease: any ChatLease, expectedFilename: String) throws -> AppendReadback {
        latestConfirmedAttachmentFrame = nil
        latestPasteConsumptionFilename = nil
        guard let lease = lease as? FocusedChatLease, !lease.app.isTerminated
        else { throw TargetFailure.targetChanged }
        // This bounded readback looks for the exact capture beside the leased
        // editor. It has no role in choosing where to paste.
        guard let frame = AttachmentSighting.probe(composer: lease.composerElement, filename: expectedFilename,
                                                    timeLimit: 0.13)
        else { return .pending }
        latestConfirmedAttachmentFrame = frame
        latestPasteConsumptionFilename = expectedFilename
        return .confirmed
    }

    func raiseLeaseWindow(_ lease: any ChatLease) async throws {
        throw TargetFailure.targetChanged
    }

    func openLeaseConversation(_ lease: any ChatLease) throws {
        throw TargetFailure.targetChanged
    }

    private func permitsEditor(_ info: [String: AnyObject]) -> Bool {
        guard let role = info["AXRole"] as? String else { return false }
        let subrole = info["AXSubrole"] as? String
        return !["AXSheet", "AXDialog", "AXMenu", "AXMenuBar"].contains(role) &&
            subrole != "AXSecureTextField" && info["AXHidden"] as? Bool != true &&
            info["AXEnabled"] as? Bool != false && info["AXModal"] as? Bool != true &&
            info["AXContainsProtectedContent"] as? Bool != true && info["AXProtectedContent"] as? Bool != true
    }

    private func documentContext(_ document: AXUIElement, until deadline: TimeInterval) -> [String?] {
        let keys = ["AXURL", "AXDocument", "AXTitle"]
        let identity = attributes(document, keys, until: deadline)
        return keys.map { (identity[$0] as? URL)?.absoluteString ?? (identity[$0] as? String) }
    }

    private func element(_ value: AnyObject?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func hasNoValue(_ value: AnyObject?) -> Bool {
        guard let value else { return true }
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return false }
        let ax = value as! AXValue
        var error = AXError.failure
        return AXValueGetType(ax) == .axError && AXValueGetValue(ax, .axError, &error) && error == .noValue
    }

    private func attributes(_ item: AXUIElement, _ keys: [String], until deadline: TimeInterval) -> [String: AnyObject] {
        let time = deadline - ProcessInfo.processInfo.systemUptime
        guard time > 0 else { return [:] }
        AXUIElementSetMessagingTimeout(item, Float(min(time, 0.045)))
        var result: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(item, keys as CFArray, [], &result) == .success,
              let values = result as? [AnyObject], values.count == keys.count else { return [:] }
        return Dictionary(uniqueKeysWithValues: zip(keys, values))
    }
}
