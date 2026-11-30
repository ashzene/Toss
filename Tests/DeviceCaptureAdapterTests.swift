import AppKit
@main @MainActor
struct DeviceCaptureAdapterTests {
    static var checks = 0
    static func check(_ value: @autoclosure () -> Bool, _ label: String) {
        precondition(value(), label); checks += 1
    }
    // Allow asynchronous queue handoffs and simulated AX focus recovery to finish.
    static func settle() async throws { try await Task.sleep(nanoseconds: 320_000_000) }
    static func fixture() -> DeviceCaptureAdapterFixture {
        TargetActivator.alwaysReady = true; TargetActivator.front = .chatGPT
        TargetActivator.activations = 0; TargetActivator.delay = 0
        let f = DeviceCaptureAdapterFixture()
        _ = f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false)
        return f
    }
    static func main() async throws {
        do {
            let ready = 100.0
            check(PasteInputPolicy.opportunity(readyAt: ready, lastEdit: nil, now: ready) == .releasedKeys,
                  "idle delivery can proceed as soon as the screenshot is ready")
            check(PasteInputPolicy.opportunity(readyAt: ready, lastEdit: 100.2, now: 100.59) == .waiting &&
                  PasteInputPolicy.opportunity(readyAt: ready, lastEdit: 100.2, now: 100.61) == .releasedKeys,
                  "typing postpones delivery until 400 ms after the latest edit")
            check(PasteInputPolicy.opportunity(readyAt: ready, lastEdit: 103.99, now: 103.99) == .waiting &&
                  PasteInputPolicy.opportunity(readyAt: ready, lastEdit: 103.99, now: 104) == .continuedTyping,
                  "continuous edits can yield at four seconds measured from the image receipt")
            let textKey = ModifierSnapshot(ordinaryKey: true, onlyTextKeysDown: true)
            let navigationKey = ModifierSnapshot(ordinaryKey: true)
            let shortcut = ModifierSnapshot(command: true, ordinaryKey: true, onlyTextKeysDown: true)
            check(PasteInputPolicy.canPost(tracked: textKey, live: textKey, opportunity: .continuedTyping),
                  "the four-second opportunity permits a positively identified printing key")
            check(!PasteInputPolicy.canPost(tracked: textKey, live: navigationKey, opportunity: .continuedTyping) &&
                  !PasteInputPolicy.canPost(tracked: shortcut, live: textKey, opportunity: .continuedTyping) &&
                  !PasteInputPolicy.canPost(tracked: textKey, live: textKey, opportunity: .continuedTyping, selectingWithMouse: true),
                  "navigation, active command shortcuts, and a mouse selection drag still block posting")
        }
        // Reproduces the reported cycle with actual startCapture/locateAfterActivation:
        // a visible composer has no current-chat marker until it is focused.
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
            f.padTarget.requiresFocus = true
            f.selectCapture(.options, at: now)
            try await settle()
            check(f.transaction != nil && f.setupErrors == 0,
                  "unfocused frontmost composer must recover before declaring target failure")
            check(f.padTarget.focusRecoveries == 1, "first press focuses the identified composer automatically")
        }
        for ranQueueWhilePaused in [false, true] {
            let f = fixture()
            let retryAt = ProcessInfo.processInfo.systemUptime - 1
            f.admitCapture(.options, at: retryAt - 1, deviceClass: .iPad)
            f.newDraftInteraction.recordInput(pid: TargetKind.chatGPT.pid, editing: false)
            // The fixture records manual fallback without publishing to the clipboard.
            f.manualDeliveryPaused = true
            f.captureWorkers[.iPad]!.finish()
            await f.pasteTask?.value
            check(f.manualDeliveries == [.iPad] && f.deliveries.isEmpty && f.transaction == nil,
                  "the previous iPad screenshot finished with manual paste")
            if ranQueueWhilePaused { f.startQueuedPress(waited: 1) }

            TargetActivator.alwaysReady = false
            TargetActivator.front = nil
            f.padTarget.requiresFocus = true
            f.admitCapture(.options, at: retryAt, deviceClass: .iPad)
            check(f.capturePipeline.delivering?.queued == false,
                  "an explicit retry after manual paste starts a new capture when no other images are pending")
            await f.activationTask?.task.value
            check(f.padTarget.focusRecoveries == 1 && f.setupErrors == 0,
                  "the fresh shortcut activates Codex and focuses its composer without a click")
            f.captureWorkers[.iPad]!.finish()
            await f.pasteTask?.value
            check(f.deliveries.count == 1 && f.deliveries[0].1 == "pad-chat" && f.manualDeliveries == [.iPad],
                  "the retry pastes one new screenshot into the recovered composer")
        }
        do {
            let f = fixture()
            let retryAt = ProcessInfo.processInfo.systemUptime - 1
            let queuedAt = retryAt - 1
            f.admitCapture(.options, at: queuedAt - 1, deviceClass: .iPad)
            f.phoneTarget.requiresFocus = true
            f.admitCapture(.shifts, at: queuedAt, deviceClass: .iPhone)
            f.captureWorkers[.iPhone]!.finish()
            f.newDraftInteraction.recordInput(pid: TargetKind.chatGPT.pid, editing: false)
            f.manualDeliveryPaused = true
            f.captureWorkers[.iPad]!.finish()
            await f.pasteTask?.value
            f.startQueuedPress(waited: 1)
            check(f.manualDeliveries == [.iPad] && f.capturePipeline.ready.first?.at == queuedAt,
                  "manual paste leaves an already captured queued image waiting for the next shortcut")

            f.admitCapture(.options, at: retryAt, deviceClass: .iPad)
            await f.activationTask?.task.value
            check(f.deliveries.isEmpty && f.manualDeliveries == [.iPad, .iPhone] && f.phoneTarget.focusRecoveries == 0,
                  "a genuinely queued image without an original binding remains manual when delivery resumes")
        }
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
            f.padTarget.requiresFocus = true; f.padTarget.focusDelay = 80_000_000
            f.selectCapture(.options, at: now)
            try await Task.sleep(nanoseconds: 20_000_000)
            check(f.padTarget.focusRecoveries == 1 && f.transaction == nil, "focus is still settling")
            let requestID = f.activationTask!.id
            f.selectCapture(.options, at: now + 0.1)
            check(f.activationTask?.id == requestID, "retarget during focus retains the original recovery")
            try await settle()
            check(f.transaction?.deviceClass == .iPhone && f.setupErrors == 0,
                  "second tap can select iPhone while composer focus is pending")
            f.captureWorkers[.iPad]!.finish(); f.captureWorkers[.iPhone]!.finish()
            f.handle(f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false))
            try await settle()
            check(f.deliveries.count == 1 && f.deliveries[0].0 == .iPhone, "only the selected phone result delivers")
        }
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
            f.padTarget.requiresFocus = true; f.padTarget.focusDelay = 80_000_000
            f.selectCapture(.options, at: now)
            try await Task.sleep(nanoseconds: 20_000_000)
            f.cancelActivation(); f.enabled = false
            try await settle()
            check(f.transaction == nil && f.deliveries.isEmpty && f.setupErrors == 0,
                  "cancelled focus recovery cannot create a late transaction or paste")
        }
        for chord in [HotkeyChord.options, .shifts] {
          for background in [false, true] {
            for doubleTap in [false, true] {
                let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
                TargetActivator.alwaysReady = false
                TargetActivator.front = background ? nil : (chord == .options ? .chatGPT : .claude)
                TargetActivator.delay = 80_000_000
                let target = chord == .options ? f.padTarget : f.phoneTarget
                target.requiresFocus = true
                f.selectCapture(chord, at: now)
                check(f.activationTask != nil && f.transaction == nil, "background activation starts before capture finishes")
                let requestID = f.activationTask!.id
                if doubleTap {
                    f.selectCapture(chord, at: now + 0.1)
                    check(f.activationTask?.id == requestID, "second tap retains the ongoing background activation")
                }
                try await settle()
                check(f.transaction?.id == requestID && f.transaction?.lease.name == target.lease.name,
                      "background activation and composer recovery reach the original target")
                check(target.focusRecoveries == 1 && TargetActivator.activations == (background ? 1 : 0) && f.setupErrors == 0,
                      "one activation and one focus recovery per logical press")
                let device: DeviceClass = doubleTap ? .iPhone : .iPad
                check(f.transaction?.deviceClass == device, "focus recovery retains the selected device")
                if doubleTap { f.captureWorkers[.iPad]!.finish() }
                f.captureWorkers[device]!.finish()
                f.handle(f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false))
                try await settle()
                check(f.deliveries.count == 1 && f.deliveries[0].0 == device,
                      "recovered background press delivers exactly once from the selected device")
                check(f.captureWorkers[device]!.starts.count == 1, "target recovery never recaptures an accepted image")
            }
          }
        }
        do {
            let f = fixture()
            f.admitCapture(.options, at: ProcessInfo.processInfo.systemUptime - 1, deviceClass: .iPad)
            f.padTarget.lease.draft = "拼音 → 汉字"
            f.padTarget.lease.composerElement.selection = NSRange(location: "拼音 → 汉字".utf16.count, length: 0)
            check(!f.newDraftInteraction.intervened, "AX can reflect IME input before the key-monitor callback")
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            check(f.deliveries.count == 1 && f.manualDeliveries.isEmpty,
                  "late keyboard events cannot disqualify the same focused editor")
        }
        for switchedAway in [false, true] {
            let f = fixture()
            f.admitCapture(.options, at: ProcessInfo.processInfo.systemUptime - 1, deviceClass: .iPad)
            let workspace = NSWorkspace.shared
            if switchedAway {
                workspace.switchFront(to: .claude)
                workspace.switchFront(to: .chatGPT)
            }
            // Reproduce a delayed global event copy with a foreign target PID.
            f.newDraftInteraction.recordInput(pid: TargetKind.claude.pid, editing: true)
            check(workspace.frontmostApplication?.processIdentifier == TargetKind.chatGPT.pid &&
                  f.newDraftInteraction.allowsPaste(to: TargetKind.chatGPT.pid) == !switchedAway,
                  "identical foreground and key callbacks retain the destination's deactivation history")
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            if switchedAway {
                check(f.deliveries.isEmpty && f.manualDeliveries == [.iPad],
                      "leaving and returning to the chat blocks automatic paste after the late key callback")
            } else {
                check(f.deliveries.count == 1 && f.deliveries[0].1 == "pad-chat" && f.manualDeliveries.isEmpty,
                      "an editing key with a foreign event PID delivers once to the continuously focused chat")
            }
        }
        for recipient in [TargetKind.chatGPT, .claude] {
            let f = fixture()
            f.padTarget.requiresFocus = true
            f.padTarget.focusDelay = 80_000_000
            f.admitCapture(.options, at: ProcessInfo.processInfo.systemUptime - 1, deviceClass: .iPad)
            try await Task.sleep(nanoseconds: 20_000_000)
            TargetActivator.front = recipient
            f.newDraftInteraction.recordInput(pid: recipient.pid, editing: true)
            TargetActivator.front = .chatGPT
            f.padTarget.requiresFocus = false // The user focused the editor while typing.
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            if recipient == .chatGPT {
                check(f.deliveries.count == 1 && f.setupErrors == 0,
                      "same-app editing during identification can finish the original press")
            } else {
                check(f.deliveries.isEmpty && f.manualDeliveries == [.iPad],
                      "an edit addressed to another process blocks focus recovery")
            }
        }
        for inside in [true, false] {
            let f = fixture()
            f.admitCapture(.options, at: ProcessInfo.processInfo.systemUptime - 1, deviceClass: .iPad)
            let editor = f.padTarget.lease.composerElement
            editor.frame = CGRect(x: 20, y: 80, width: 500, height: 110)
            let point = CGPoint(x: 100, y: inside ? 120 : 220)
            f.newDraftInteraction.recordClick(pid: TargetKind.chatGPT.pid, at: point)
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            if inside {
                check(f.deliveries.count == 1 && f.manualDeliveries.isEmpty,
                      "clicking the new position of the same multiline editor keeps the screenshot bound")
            } else {
                check(f.deliveries.isEmpty && f.manualDeliveries == [.iPad],
                      "clicking the old editor position now outside its frame requires manual paste")
            }
        }
        do {
            for dy: CGFloat in [-0.125, 0.125] {
                check(AppendInteractionWatch.isVerticalScroll(dx: 0, dy: dy, modifiers: []) &&
                      AppendInteractionWatch.isVerticalScroll(dx: 0, dy: dy, modifiers: .option),
                      "precise vertical scrolling in either direction also works while releasing Option")
            }
            for flag: NSEvent.ModifierFlags in [.command, .control, .shift] {
                check(!AppendInteractionWatch.isVerticalScroll(dx: 0, dy: 1, modifiers: flag),
                      "a modified scroll can be a zoom or navigation command")
            }
            check(!AppendInteractionWatch.isVerticalScroll(dx: 0, dy: 0, modifiers: []) &&
                  !AppendInteractionWatch.isVerticalScroll(dx: 0.125, dy: 0, modifiers: []) &&
                  !AppendInteractionWatch.isVerticalScroll(dx: 0.125, dy: 1, modifiers: []),
                  "no movement, sideways scrolling and diagonal gestures are not plain vertical scroll")
        }
        for scenario in ["vertical", "other app", "other chat", "horizontal", "diagonal", "control-scroll"] {
            let f = fixture()
            let editor = f.padTarget.lease.composerElement
            editor.frame = CGRect(x: 572, y: 790, width: 997, height: 169)
            let draft = ["A", "B", "C", "D", "E", "F"].map { "TOSSQA line " + $0 }.joined(separator: "\n")
            f.padTarget.lease.draft = draft
            f.admitCapture(.options, at: ProcessInfo.processInfo.systemUptime - 1, deviceClass: .iPad)
            let workspace = NSWorkspace.shared
            if scenario == "other app" { workspace.switchFront(to: .claude) }
            let receivingApp = workspace.frontmostApplication!.processIdentifier
            f.newDraftInteraction.recordScroll(pid: receivingApp, at: CGPoint(x: 520, y: 700),
                                               dx: ["horizontal", "diagonal"].contains(scenario) ? 4 : 0,
                                               dy: scenario == "horizontal" ? 0 : -9,
                                               flags: scenario == "control-scroll" ? .maskControl : [])
            if scenario == "other app" { workspace.switchFront(to: .chatGPT) }
            if scenario == "other chat" { f.padTarget.changeChat(to: "different-chat") }
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            if scenario == "vertical" {
                check(f.deliveries.count == 1 && f.deliveries[0].1 == "pad-chat" && f.manualDeliveries.isEmpty &&
                      f.padTarget.lease.draft == draft && editor.selection == NSRange(location: 0, length: 0),
                      "scrolling vertically outside the six-line focused composer preserves its text and delivers once")
            } else {
                check(f.deliveries.isEmpty && f.manualDeliveries == [.iPad],
                      "a scroll outside the editor cannot authorize paste after navigation or a change of target: \(scenario)")
            }
        }
        for scenario in ["caret", "range", "delayed range", "ignored range write", "missing selection", "missing frame"] {
            let f = fixture()
            f.admitCapture(.options, at: ProcessInfo.processInfo.systemUptime - 1, deviceClass: .iPad)
            let draft = "a🌏中文"
            f.padTarget.lease.draft = draft
            let editor = f.padTarget.lease.composerElement
            let selected = NSRange(location: 1, length: "🌏中".utf16.count)
            editor.selection = scenario == "caret" ? NSRange(location: 3, length: 0) : selected
            if scenario == "ignored range write" { editor.reflectsRangeWrite = false }
            if scenario == "delayed range" { editor.readbackDelay = 0.085 }
            if scenario == "missing selection" { editor.selection = nil }
            if scenario == "missing frame" { editor.frame = nil }
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            await f.pasteTask?.value
            switch scenario {
            case "caret":
                check(f.deliveries.count == 1 && editor.selection == NSRange(location: 3, length: 0) && editor.rangeWrites == 0,
                      "an existing insertion point is used without writing the range")
            case "range", "delayed range":
                check(f.deliveries.count == 1 && editor.selection == NSRange(location: NSMaxRange(selected), length: 0) &&
                      editor.rangeWrites == 1 && f.padTarget.lease.draft == draft,
                      "one range write collapses the UTF-16 selection after its AX readback becomes visible: \(scenario)")
            default:
                check(f.deliveries.isEmpty && f.manualDeliveries == [.iPad],
                      "unverified range or frame prevents paste: \(scenario)")
                if scenario == "ignored range write" {
                    check(editor.rangeWrites == 1, "a timed-out AX write is never repeated")
                }
            }
        }
        for change in ["draft edit", "caret move", "new selection", "other chat"] {
            let target = fixture().padTarget
            let editor = target.lease.composerElement
            target.lease.draft = "TOSSQA[KEEP]RIGHT"
            editor.selection = NSRange(location: 7, length: 4)
            editor.readbackDelay = 0.085
            let lease = try target.locateLease()
            target.onFirstReadAfterRangeWrite = {
                switch change {
                case "draft edit":
                    target.lease.draft = "TOSSQA[typed]RIGHT"
                    editor.selection = NSRange(location: 12, length: 0)
                case "caret move": editor.selection = NSRange(location: 2, length: 0)
                case "new selection": editor.selection = NSRange(location: 1, length: 3)
                default: target.changeChat(to: "different-chat")
                }
            }
            var didRequestCollapse = false
            do {
                try await target.prepareSelectionForPaste(lease, didRequestCollapse: &didRequestCollapse)
                preconditionFailure("a changed editor state must interrupt the previous preflight")
            } catch TargetFailure.targetChanged {
                check(change == "other chat", "a replacement chat must fail destination verification immediately")
            } catch TossError.keysStillPressed {
                check(change != "other chat", "the original chat can wait for its user's new insertion point")
                if change == "new selection" {
                    do {
                        try await target.prepareSelectionForPaste(lease, didRequestCollapse: &didRequestCollapse)
                        preconditionFailure("a new selection must not be collapsed a second time")
                    } catch TargetFailure.selectedText {
                        check(editor.selection == NSRange(location: 1, length: 3), "the user's new selection is preserved")
                    }
                } else {
                    let caret = editor.selection, draft = target.lease.draft
                    try await target.prepareSelectionForPaste(lease, didRequestCollapse: &didRequestCollapse)
                    check(editor.selection == caret && target.lease.draft == draft,
                          "the next preflight uses the user's changed text and insertion point")
                }
            }
            check(didRequestCollapse && editor.rangeWrites == 1, "one attempted paste issues only one selection write")
        }
        for navigated in [false, true] {
            let f = fixture()
            let first = ProcessInfo.processInfo.systemUptime - 1
            let second = first + 0.1
            f.admitCapture(.options, at: first, deviceClass: .iPad)
            f.admitCapture(.shifts, at: second, deviceClass: .iPhone)
            guard let binding = f.queuedBindings[second] else { preconditionFailure("queued press must bind") }
            check(binding.interaction.isObserving && binding.interaction !== f.newDraftInteraction,
                  "each queued press has a running monitor before its delivery starts")
            f.phoneTarget.lease.composerElement.frame = CGRect(x: 10, y: 450, width: 300, height: 90)
            let previousFront = TargetActivator.front
            TargetActivator.front = .claude
            binding.interaction.recordClick(pid: binding.lease.pid, at: CGPoint(x: 20, y: 500))
            check(binding.interaction.allowsPaste(to: binding.lease.pid),
                  "the queued monitor reads the bound editor's live frame before the current job finishes")
            if navigated { binding.interaction.recordInput(pid: binding.lease.pid, editing: false) }
            f.phoneTarget.lease.draft = "你好"
            f.phoneTarget.lease.composerElement.selection = NSRange(location: 2, length: 0)
            binding.interaction.recordInput(pid: binding.lease.pid, editing: true)
            TargetActivator.front = previousFront
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            check(f.transaction?.kind == .claude && f.newDraftInteraction === binding.interaction,
                  "delivery adopts the original monitor with its full queue history")
            f.captureWorkers[.iPhone]!.finish()
            try await settle()
            let phonePastes = f.deliveries.filter { $0.0 == .iPhone }
            if navigated {
                check(phonePastes.isEmpty && f.manualDeliveries == [.iPhone],
                      "typing after navigation cannot clear the pre-delivery intervention")
            } else {
                check(phonePastes.count == 1 && phonePastes[0].1 == "phone-chat" && f.manualDeliveries.isEmpty,
                      "queued typing permits one attachment in the originally focused chat")
            }
        }
        do {
            let f = fixture()
            let firstTap = ProcessInfo.processInfo.systemUptime
            for index in 0..<4 {
                f.admitCapture(.options, at: firstTap - 2 + Double(index) / 10, deviceClass: .iPad)
            }
            f.selectCapture(.shifts, at: firstTap)
            check(f.deferredDeviceSelection?.lease?.name == "phone-chat", "rejected lane remembers first-tap chat")
            for _ in 0..<4 {
                f.captureWorkers[.iPad]!.finish()
                await f.pasteTask?.value
                f.startQueuedPress(waited: 1)
            }
            check(!f.capturePipeline.isBusy, "the busy lane has fully drained before the second tap")
            f.phoneTarget.changeChat(to: "other-chat")
            f.selectCapture(.shifts, at: firstTap + 0.1)
            check(f.capturePipeline.delivering?.queued == true && f.deliveryBindingMissing,
                  "re-admission to an empty lane retains the original binding requirement")
            f.captureWorkers[.iPhone]!.finish()
            try await settle()
            check(f.setupErrors == 1 && f.manualDeliveries == [.iPhone] && !f.deliveries.contains { $0.0 == .iPhone },
                  "the expired first-tap binding never pastes the image into the replacement chat")
        }
        for locked in DeviceClass.allCases {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.captureWorkers[locked]!.deviceLocked = true
            f.captureWorkers[locked]!.connectionStatus.state = .failed
            f.selectCapture(.options, at: now)
            check(f.capturePipeline.press(at: now)?.deviceClass == locked.other, "single press takes the connected device")
            f.selectCapture(.options, at: now + 0.1)
            check(f.capturePipeline.press(at: now)?.deviceClass == locked.other, "double press stays on the connected device")
            check(f.captureWorkers[locked]!.starts.isEmpty, "known locked device never starts when its sibling is available")
        }
        do {
            // The disconnected iPad cannot report lock state. One press should still use the iPhone.
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
            f.captureWorkers[.iPad]!.connectionStatus.state = .failed
            f.devicePressRouting.observe(.iPad, unavailable: true, at: now - 7)
            f.selectCapture(.options, at: now)
            check(f.captureWorkers[.iPad]!.starts.isEmpty && f.captureWorkers[.iPhone]!.starts.count == 1,
                  "a single press skips the long offline iPad and starts iPhone immediately")
            f.captureWorkers[.iPhone]!.finish()
            f.handle(f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false))
            try await settle()
            check(f.deliveries.count == 1 && f.deliveries[0].0 == .iPhone && f.failures.isEmpty,
                  "one press delivers one iPhone screenshot")
        }
        for secondTap in [false, true] {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.captureWorkers[.iPad]!.connectionStatus.state = .failed
            f.devicePressRouting.observe(.iPad, unavailable: true, at: now - 7)
            f.captureWorkers[.iPhone]!.deviceLocked = true
            f.selectCapture(.options, at: now)
            check(f.captureWorkers[.iPad]!.starts.isEmpty && f.failureReasons.isEmpty,
                  "wait for device selection instead of starting a transfer to the offline iPad")
            if secondTap {
                f.selectCapture(.options, at: now + 0.1)
                check(f.captureWorkers[.iPhone]!.starts.count == 1, "a quick second tap still starts the iPhone capture")
                f.captureWorkers[.iPhone]!.finish()
                f.handle(f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false))
            }
            try await Task.sleep(nanoseconds: 600_000_000)
            if secondTap {
                check(f.deliveries.count == 1 && f.deliveries[0].0 == .iPhone && f.failureReasons.isEmpty,
                      "the superseded single tap cannot show a late unlock notice")
            } else {
                check(f.failureReasons == ["alternate_device_locked"] && f.captureWorkers.values.allSatisfy { $0.starts.isEmpty },
                      "one tap reports the known lock without waiting for a screenshot attempt")
            }
        }
        for cancelled in [false, true] {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.captureWorkers[.iPad]!.connectionStatus.state = .failed
            f.devicePressRouting.observe(.iPad, unavailable: true, at: now - 7)
            f.captureWorkers[.iPhone]!.deviceLocked = true
            f.selectCapture(.options, at: now)
            if cancelled {
                f.transaction = nil
                _ = f.core.reset(keepQueue: true)
                f.startQueuedPress(waited: 1)
            }
            f.captureWorkers[.iPad]!.connectionStatus.state = .ready
            f.devicePressRouting.observe(.iPad, unavailable: false, at: now + 0.1)
            try await Task.sleep(nanoseconds: 600_000_000)
            if cancelled {
                check(f.captureWorkers[.iPad]!.starts.isEmpty && f.capturePipeline.running.isEmpty && f.failureReasons.isEmpty,
                      "a cancelled press cannot start a transfer after the device reconnects")
            } else {
                check(f.captureWorkers[.iPad]!.starts.count == 1 && f.failureReasons.isEmpty,
                      "a device that reconnects during selection still takes its original shortcut")
            }
        }
        do {
            // The phone still reports locked, but the iPad is offline with no lock reading.
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.captureWorkers[.iPad]!.connectionStatus.state = .failed
            f.captureWorkers[.iPhone]!.deviceLocked = true
            f.selectCapture(.options, at: now)
            f.selectCapture(.options, at: now + 0.1)
            check(f.capturePipeline.delivering?.deviceClass == .iPhone, "double press keeps iPhone when iPad cannot take the press")
            f.captureWorkers[.iPad]!.finish(reason: "timeout")
            f.captureWorkers[.iPhone]!.finish()
            f.handle(f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false))
            try await settle()
            check(f.deliveries.count == 1 && f.deliveries[0].0 == .iPhone && f.failures.isEmpty,
                  "only the phone screenshot delivers, even if the superseded iPad request times out")
        }
        do {
            // A black iPad frame hands the press to the iPhone, once; two black frames fail normally.
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
            f.selectCapture(.options, at: now)
            f.captureWorkers[.iPad]!.finish(reason: "black_frame_rejected")
            check(f.capturePipeline.press(at: now)?.deviceClass == .iPhone && f.captureWorkers[.iPhone]!.starts.count == 1, "black iPad moves to iPhone")
            f.captureWorkers[.iPhone]!.finish(reason: "black_frame_rejected")
            check(f.captureWorkers[.iPad]!.starts.count == 1, "only one fallback per press")
        }
        do {
            // The other device is off too: no fallback, the black frame is reported as before.
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
            f.captureWorkers[.iPhone]!.connectionStatus.state = .failed
            f.selectCapture(.options, at: now)
            f.captureWorkers[.iPad]!.finish(reason: "black_frame_rejected")
            check(f.captureWorkers[.iPhone]!.starts.isEmpty, "no fallback to a disconnected device")
        }
        do {
            // The other device is closed: a black frame stays on the chosen device.
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
            f.captureWorkers[.iPhone]!.deviceLocked = true
            f.selectCapture(.options, at: now)
            f.captureWorkers[.iPad]!.finish(reason: "black_frame_rejected")
            check(f.captureWorkers[.iPhone]!.starts.isEmpty, "no fallback to a closed device")
        }
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime - 1
            f.admitCapture(.options, at: now, deviceClass: .iPad)
            check(f.targetings.count == 1 && f.targetings[0].2, "single targeting starts while worker is still in flight")
            for i in 1...3 { f.admitCapture(.options, at: now + Double(i) / 10, deviceClass: .iPad) }
            f.admitCapture(.options, at: now + 0.4, deviceClass: .iPad)
            check(f.capturePipeline.waitingCount == 3 && f.captureWorkers[.iPad]!.starts.count == 1, "one transmission and three waiters")
            f.admitCapture(.shifts, at: now + 0.5, deviceClass: .iPhone)
            check(f.captureWorkers[.iPhone]!.starts.count == 1, "full pad cannot block phone worker")
            f.phoneTarget.changeChat(to: "changed-phone-chat")
            f.captureWorkers[.iPhone]!.finish()
            check(f.deliveries.isEmpty, "UI delivery remains serial")
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            check(f.deliveries.count == 1 && f.manualDeliveries == [.iPhone], "changed queued chat falls back to manual paste once")
            check(f.deliveries[0].0 == .iPad && f.deliveries[0].1 == "pad-chat", "pad stays in its chat")
            check(f.captureWorkers[.iPad]!.starts.count == 2, "same-device next starts only after prior completion")
            f.captureWorkers[.iPad]!.finish(reason: "timeout")
            try await settle()
            check(f.captureWorkers[.iPad]!.starts.count == 3 && f.capturePipeline.waitingCount == 1, "one timeout leaves later same-device presses")
            f.captureWorkers[.iPad]!.finish(); try await settle()
            f.captureWorkers[.iPad]!.finish(); try await settle()
            check(f.deliveries.count == 3 && f.manualDeliveries == [.iPhone] && f.failures == [.iPad], "each accepted result has one outcome")
        }
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            for i in 0..<4 { f.admitCapture(.options, at: now - 2 + Double(i) / 10, deviceClass: .iPad) }
            f.selectCapture(.shifts, at: now)
            check(f.capturePipeline.waitingCount == 3, "speculative rejected iPad selection occupies no slot")
            f.phoneTarget.changeChat(to: "changed-after-first-tap")
            f.selectCapture(.shifts, at: now + 0.1)
            check(f.captureWorkers[.iPhone]!.starts.count == 1, "full iPad must not prevent actual double-tap iPhone selection")
            f.captureWorkers[.iPhone]!.finish()
            f.captureWorkers[.iPad]!.finish(); try await settle()
            check(f.deliveryBindingMissing && f.setupErrors == 1 && f.manualDeliveries == [.iPhone] && !f.deliveries.contains { $0.0 == .iPhone },
                  "a changed first-tap chat cannot rebind the deferred phone image")
        }
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            for i in 0..<4 { f.admitCapture(.options, at: now - 2 + Double(i) / 10, deviceClass: .iPad) }
            f.phoneTarget.unavailable = true
            f.selectCapture(.shifts, at: now)
            f.phoneTarget.unavailable = false
            f.selectCapture(.shifts, at: now + 0.1)
            check(f.queuedBindings[now] == nil, "missing first-tap binding cannot be replaced with second-tap chat")
            f.captureWorkers[.iPhone]!.finish()
            f.captureWorkers[.iPad]!.finish()
            // The real beginCapture adapter uses this flag for the manual-paste path.
            await f.pasteTask?.value
            f.startQueuedPress(waited: 1)
            check(f.deliveryBindingMissing, "unprovable first-tap chat requires manual delivery")
        }
        for chord in [HotkeyChord.options, .shifts] {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.selectCapture(chord, at: now)
            check(f.targetings.count == 1 && f.captureWorkers[.iPad]!.isBusy, "first gesture begins immediately")
            f.captureWorkers[.iPad]!.finish()
            check(f.deliveries.isEmpty, "fast speculative result waits for device choice")
            f.selectCapture(chord, at: now + 0.1)
            check(f.captureWorkers[.iPhone]!.starts.count == 1 && f.capturePipeline.delivering?.deviceClass == .iPhone, "second gesture moves only this press")
            f.captureWorkers[.iPhone]!.finish()
            check(f.deliveries.isEmpty, "second chord must be released before paste")
            f.handle(f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false))
            try await Task.sleep(nanoseconds: 530_000_000)
            check(f.deliveries.count == 1 && f.deliveries[0].0 == .iPhone, "delayed old pad callback cannot paste")
            check(f.deliveries[0].1 == (chord == .options ? "pad-chat" : "phone-chat"), "retarget retains original app/chat")
        }
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.selectCapture(.options, at: now)
            f.selectCapture(.options, at: now + 0.1)
            f.captureWorkers[.iPad]!.finish(reason: "disconnected")
            check(f.captureWorkers[.iPhone]!.isBusy && f.failures.isEmpty, "late abandoned pad failure cannot fail phone")
            f.captureWorkers[.iPhone]!.finish()
            f.handle(f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false))
            try await settle()
            check(f.deliveries.count == 1 && f.deliveries[0].0 == .iPhone, "in-flight retarget delivers phone exactly once")
        }
        do {
            // Keep an original activation task even when the phone lane is occupied.
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.admitCapture(.shifts, at: now - 1, deviceClass: .iPhone)
            f.admitCapture(.options, at: now, deviceClass: .iPad)
            f.captureWorkers[.iPhone]!.finish(); try await settle()
            check(f.transaction?.deviceClass == .iPad, "pad targeting reserved")
            // Another phone RPC is already transferring while pad owns the UI.
            f.admitCapture(.shifts, at: now + 0.01, deviceClass: .iPhone)
            let originalID = f.transaction!.id
            let originalLease = f.transaction!.lease.name
            f.retargetPipelineCapture(at: now)
            check(f.transaction?.id == originalID && f.transaction?.lease.name == originalLease, "busy phone retarget retains original lease and UI request")
            check(f.captureWorkers[.iPhone]!.starts.count == 2, "retarget waits for busy phone rather than overlapping")
            f.captureWorkers[.iPad]!.finish()
            f.captureWorkers[.iPhone]!.finish()
            check(f.captureWorkers[.iPhone]!.starts.count == 3, "reserved retarget begins after earlier phone transfer")
            f.captureWorkers[.iPhone]!.finish()
            f.handle(f.core.observe(ModifierSnapshot(), at: ProcessInfo.processInfo.systemUptime, allowNewCapture: false))
            try await settle()
            check(f.deliveries.count == 3 && f.deliveries[1].0 == .iPhone && f.deliveries[1].1 == originalLease, "reserved phone result joins original target exactly once")
        }
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.selectCapture(.options, at: now)
            let tx = f.transaction!
            f.transaction = nil
            f.earlyCapture = .init(id: tx.id, uuid: tx.uuid, image: tx.image, deviceClass: tx.deviceClass)
            f.activationTask = (tx.id, Task { try? await Task.sleep(nanoseconds: 10_000_000_000) })
            f.retargetPipelineCapture(at: now)
            check(f.activationTask?.id == tx.id && f.earlyCapture?.deviceClass == .iPhone, "original in-flight targeting survives retarget")
            f.activationTask?.task.cancel()
        }
        do {
            let f = fixture(); let now = ProcessInfo.processInfo.systemUptime
            f.selectCapture(.options, at: now)
            let tx = f.transaction!
            f.transaction = nil
            f.earlyCapture = .init(id: tx.id, uuid: tx.uuid, image: tx.image, deviceClass: tx.deviceClass)
            f.earlyTargetFailure = true
            f.retargetPipelineCapture(at: now)
            check(f.earlyTargetFailure == true && f.targetlessFinishes == 1, "failed early targeting still gets manual recovery after retarget")
        }
        do {
            let f = fixture()
            f.selectCapture(.options, at: ProcessInfo.processInfo.systemUptime)
            f.uninstalling = true
            f.enabled = false
            f.captureWorkers[.iPad]!.finish()
            try await settle()
            check(f.deliveries.isEmpty, "Late worker result cannot deliver during uninstall")
        }
        print("Actual device scheduling adapter: \(checks) checks passed; workers and UI effects are synthetic.")
    }
}
