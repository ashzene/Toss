import AppKit

enum InstallerCopy {
    static let language = AppLanguage.resolve(choice: .system, preferred: AppLanguage.systemLanguages)

    static func text(_ english: String, _ chinese: String, language: AppLanguage = language) -> String {
        language == .chinese ? chinese : Translations.text(english, language: language)
    }

    static func guideFilename(language: AppLanguage = language) -> String {
        language == .chinese ? "User Guide.zh-Hans.txt" : "User Guide.txt"
    }

    static func prepareAppLanguage(replacingExisting: Bool, qa: Bool, defaults: () -> UserDefaults?) {
        guard !qa, !replacingExisting, let defaults = defaults() else { return }
        defaults.removeObject(forKey: AppLanguage.key)
        defaults.synchronize()
    }
}

@MainActor final class InstallSource: NSImageView {
    var source: URL!
    weak var destinationView: NSView?
    var onDrop: (() -> Void)?
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard let window, let host = superview else { return }
        let ghost=NSImageView(frame:frame);ghost.image=image;ghost.imageScaling=imageScaling
        ghost.alphaValue=0.7;host.addSubview(ghost)
        defer { ghost.removeFromSuperview() }
        var moved=false
        while let next=window.nextEvent(matching:[.leftMouseDragged,.leftMouseUp]) {
            let point=host.convert(next.locationInWindow,from:nil)
            if next.type == .leftMouseDragged {
                moved=true
                ghost.setFrameOrigin(NSPoint(x:point.x-frame.width/2,y:point.y-frame.height/2))
            } else {
                if moved, let destinationView,
                   destinationView.bounds.contains(destinationView.convert(next.locationInWindow,from:nil)) {
                    onDrop?()
                }
                break
            }
        }
    }
}
@MainActor final class InstallDestination:NSImageView {
    var source:URL!
    var onDrop:(()->Void)?
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        guard let paths=sender.draggingPasteboard.readObjects(forClasses:[NSURL.self]) as? [URL],
              paths.count==1,paths[0].standardizedFileURL==source.standardizedFileURL else {return []}
        return .copy
    }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        guard draggingEntered(sender) == .copy else{return false}
        onDrop?();return true
    }
}
@MainActor final class Installer:NSObject, NSApplicationDelegate {
    var window:NSWindow!
    let note=NSTextField(wrappingLabelWithString:"")
    let sourceView=InstallSource()
    let destinationView=InstallDestination()
    var busy=false
    #if INSTALLER_QA
    let qa = true
    #else
    let qa = false
    #endif
    var source:URL { Bundle.main.resourceURL!.appendingPathComponent("Toss.app") }
    var destination:URL {
        qa ? Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("QA-Installed/Toss.app") : URL(fileURLWithPath:"/Applications/Toss.app")
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:720,height:440),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let tag = Bundle.main.object(forInfoDictionaryKey: "TossReleaseTag") as? String
        window.title = "Toss \(tag ?? "Build \(build)")"
        window.isReleasedWhenClosed = false
        window.backgroundColor=NSColor(srgbRed:0.98,green:0.976,blue:0.961,alpha:1)
        window.isMovableByWindowBackground=true
        let root=window.contentView!
        // The packaged artwork also contains fixed text. Draw just its illustration.
        if let artwork = NSImage(contentsOf: Bundle.main.resourceURL!.appendingPathComponent("background.tiff")) {
            let illustration = NSRect(x: 0, y: 270, width: 720, height: 112)
            let background = NSImageView(frame: illustration.offsetBy(dx: 0, dy: -20))
            background.image = NSImage(size: illustration.size, flipped: false) { frame in
                artwork.draw(in: frame, from: illustration, operation: .sourceOver, fraction: 1)
                return true
            }
            root.addSubview(background)
        }
        let headline = NSTextField(labelWithString: InstallerCopy.text("Drag Toss into Applications", "把 Toss 拖进应用程序"))
        headline.frame = NSRect(x: 40, y: 386, width: 640, height: 32)
        let titleFont = NSFont.systemFont(ofSize: 24, weight: .semibold)
        headline.font = titleFont.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: 24) } ?? titleFont
        headline.textColor = .black
        headline.alignment = .center
        root.addSubview(headline)
        let divider = NSBox(frame: NSRect(x: 44, y: 67, width: 520, height: 1))
        divider.boxType = .separator
        root.addSubview(divider)
        let footer = NSTextField(wrappingLabelWithString: InstallerCopy.text(
            "Blocked on first open? System Settings → Privacy & Security → Open Anyway",
            "第一次打开被拦住？系统设置 → 隐私与安全性 → 仍要打开"))
        footer.frame = NSRect(x: 44, y: 24, width: 520, height: 35)
        footer.font = .systemFont(ofSize: 12)
        footer.textColor = NSColor(white: 0.35, alpha: 1)
        root.addSubview(footer)
        func label(_ text:String,_ x:CGFloat,_ y:CGFloat) {
            let v=NSTextField(labelWithString:text);v.font = .systemFont(ofSize:13)
            v.textColor = .black;v.alignment = .center
            v.frame=NSRect(x:x-90,y:440-y-92,width:180,height:22);root.addSubview(v)
        }
        sourceView.image=NSImage(contentsOf:Bundle.main.resourceURL!.appendingPathComponent("Toss.icns"))
        sourceView.imageScaling = .scaleProportionallyUpOrDown
        sourceView.frame=NSRect(x:122,y:130,width:128,height:128);sourceView.source=source
        sourceView.setAccessibilityLabel(InstallerCopy.text("Toss — drag to install", "Toss — 拖动安装"));root.addSubview(sourceView)
        destinationView.image=NSWorkspace.shared.icon(forFile:"/Applications")
        destinationView.imageScaling = .scaleProportionallyUpOrDown
        destinationView.frame=NSRect(x:470,y:130,width:128,height:128);destinationView.source=source
        destinationView.registerForDraggedTypes([.fileURL]);destinationView.onDrop={ [weak self] in self?.install() }
        destinationView.setAccessibilityLabel(InstallerCopy.text("Applications — drop here", "应用程序 — 拖到这里"));root.addSubview(destinationView)
        sourceView.destinationView=destinationView;sourceView.onDrop={ [weak self] in self?.install() }
        label("Toss",186,246);label(InstallerCopy.text("Applications", "应用程序"),534,246)
        let guide=NSButton(frame:NSRect(x:578,y:44,width:128,height:128))
        guide.image=NSImage(contentsOf:Bundle.main.resourceURL!.appendingPathComponent("Guide.icns"))
        guide.imagePosition = .imageOnly;guide.imageScaling = .scaleProportionallyUpOrDown
        guide.isBordered=false;guide.target=self;guide.action=#selector(showGuide)
        let guideTitle = InstallerCopy.text("User Guide", "使用指南")
        guide.setAccessibilityLabel(guideTitle);root.addSubview(guide);label(guideTitle,642,332)
        note.stringValue="";note.frame=NSRect(x:260,y:130,width:200,height:48)
        note.alignment = .center;note.font = .systemFont(ofSize:13);note.textColor = .black;root.addSubview(note)
        window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
    }
    var guideWindow:NSWindow?
    @objc func showGuide(){
        let win=NSWindow(contentRect:NSRect(x:0,y:0,width:620,height:480),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        win.title=InstallerCopy.text("User Guide", "使用指南");win.isReleasedWhenClosed=false
        let scroll=NSScrollView(frame:win.contentView!.bounds);scroll.autoresizingMask=[.width,.height];scroll.hasVerticalScroller=true
        let text=NSTextView(frame:scroll.bounds);text.isEditable=false;text.isVerticallyResizable=true;text.autoresizingMask=[.width]
        text.textContainer?.widthTracksTextView=true
        text.string=(try? String(contentsOf:Bundle.main.resourceURL!.appendingPathComponent(InstallerCopy.guideFilename()),encoding:.utf8)) ?? ""
        scroll.documentView=text;win.contentView!.addSubview(scroll);guideWindow=win;win.center();win.makeKeyAndOrderFront(nil)
    }
    var payloadID: String { Bundle.main.object(forInfoDictionaryKey: "TossPayloadIdentifier") as! String }
    var payloadHash: String { Bundle.main.object(forInfoDictionaryKey: "TossPayloadHash") as! String }
    func install() {
        guard !busy else { return }; busy = true
        window.standardWindowButton(.closeButton)?.isEnabled = false
        note.stringValue = InstallerCopy.text("Installing…", "正在安装…")
        Task {
            let fm = FileManager.default
            let source = self.source, destination = self.destination
            let identifier = payloadID, hash = payloadHash
            let stage = destination.deletingLastPathComponent().appendingPathComponent(".Toss-install-" + UUID().uuidString + ".app")
            defer { try? fm.removeItem(at: stage) }
            do {
                if qa { try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true) }
                try await Task.detached {
                    try InstallFiles.verify(source, identifier: identifier, hash: hash)
                    try FileManager.default.copyItem(at: source, to: stage)
                    try InstallFiles.verify(stage, identifier: identifier, hash: hash)
                }.value
                if fm.fileExists(atPath: destination.path), Bundle(url: destination)?.bundleIdentifier != identifier {
                    throw InstallFailure(message: InstallerCopy.text("A different file exists at the destination.", "应用程序里已有另一个同名文件。"))
                }
                let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                for app in running { app.terminate() }
                for _ in 0..<50 {
                    if running.allSatisfy(\.isTerminated) { break }
                    try await Task.sleep(nanoseconds: 100_000_000)
                }
                guard running.allSatisfy(\.isTerminated) else {
                    throw InstallFailure(message: InstallerCopy.text("Quit Toss and drag again.", "请先退出正在运行的 Toss，再拖一次。"))
                }
                let personalInstall = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Toss.app")
                let replacingExisting = fm.fileExists(atPath: destination.path) || Bundle(url: personalInstall)?.bundleIdentifier == identifier
                try InstallFiles.commit(stage: stage, destination: destination)
                InstallerCopy.prepareAppLanguage(replacingExisting: replacingExisting, qa: qa) {
                    UserDefaults(suiteName: identifier)
                }
                let legacy = destination.deletingLastPathComponent().appendingPathComponent("Tossuspended.app")
                if !qa, Bundle(url: legacy)?.bundleIdentifier == identifier {
                    _ = try fm.trashItem(at: legacy, resultingItemURL: nil)
                }
                note.stringValue = InstallerCopy.text("Opening setup…", "安装完成，正在打开设置…")
                let launch = NSWorkspace.OpenConfiguration(); launch.arguments = ["--show-setup"]
                _ = try await NSWorkspace.shared.openApplication(at: destination, configuration: launch)
                busy = false
                NSApp.terminate(nil)
            } catch {
                note.stringValue = InstallerCopy.text("Installation failed: \(error.localizedDescription)", "安装未完成：\(error.localizedDescription)"); busy = false
                window.standardWindowButton(.closeButton)?.isEnabled = true
            }
        }
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply { busy ? .terminateCancel : .terminateNow }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {!busy}
}
#if !INSTALLER_TESTS
@main enum Main {
    @MainActor static func main(){let app=NSApplication.shared;app.setActivationPolicy(.regular);let delegate=Installer();app.delegate=delegate;withExtendedLifetime(delegate){app.run()}}
}

#endif
