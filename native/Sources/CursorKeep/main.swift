import AppKit
import SwiftUI
import CryptoKit
import KeepCore

func argument(_ name: String) -> String? { let a = CommandLine.arguments; guard let i = a.firstIndex(of:name), i+1 < a.count else { return nil }; return a[i+1] }
@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var panel: KeepPanel!; var model: Model!; var tray: NSStatusItem!; var monitor: Any?; var quitting = false; var reopened = false; var backdrop: NSWindow?
    let fixture = CommandLine.arguments.contains("--fixture")
    var captureTimer: Timer?
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool { if model != nil && panel?.isVisible != true { toggle() }; return true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            guard !fixture || argument("--root") != nil else { throw KeepError.invalidData }
            let loginLaunch = fixture ? CommandLine.arguments.contains("--simulate-login") : LaunchContext.isLogin(NSAppleEventManager.shared().currentAppleEvent)
            let support = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Cursor Notes")
            let root = argument("--root").map { URL(fileURLWithPath:$0) } ?? support.appendingPathComponent("native-v1")
            if fixture { guard FixtureRootPolicy.allows(root.resolvingSymlinksInPath().path,protectedPath:support.deletingLastPathComponent().resolvingSymlinksInPath().path) else { throw KeepError.invalidData } }
            let exists = FileManager.default.fileExists(atPath:root.appendingPathComponent("archive.v1.encrypted").path)
            let key = fixture ? SymmetricKey(data:Data(repeating:42,count:32)) : try NativeKey.load(create:!exists)
            let store = try EncryptedStore(root:root,key:key,writer:{ bytes,url in
                if self.fixture && FileManager.default.fileExists(atPath:root.appendingPathComponent("fail-save").path) { throw KeepError.unavailable }
                try EncryptedStore.atomicWrite(bytes,to:url)
            })
            model = try Model(store:store,legacy:fixture ? root:support,fixture:fixture)
            if fixture && CommandLine.arguments.contains("--check-existing") { guard exists else { throw KeepError.invalidData }; try EncryptedStore.atomicWrite(Data(try archiveDigest(model.data).utf8),to:root.appendingPathComponent("restart-digest")); quitting = true; NSApp.terminate(nil); return }
            if fixture && !exists { model.data.edit(CommandLine.arguments.contains("--benchmark") ? "Project notes\nReview the prototype." : "A thought, captured.\n\nNo save button. Just keep writing."); model.data.shortcut = "CommandOrControl+Control+Alt+Shift+0"; _ = model.flush() }
            panel = KeepPanel(contentRect:NSRect(x:0,y:0,width:350,height:390),styleMask:[.borderless],backing:.buffered,defer:false); panel.isReleasedWhenClosed = false; panel.level = .floating; panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]; panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true; panel.delegate = self; panel.contentView = NSHostingView(rootView:KeepView(model:model)); panel.escape = { [weak self] in self?.escape() }
            model.hotkey.fired = { [weak self] in self?.toggle() }; model.changed = { [weak self] in self?.menu() }
            model.editorRequested = { [weak self] in guard let self, self.panel.isVisible else { return }; self.panel.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true); self.focus() }
            tray = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength); tray.button?.title = "✎";tray.button?.image=legacyStatusImage();tray.button?.imagePosition = .imageLeft; menu()
            if !fixture && !exists && !FileManager.default.fileExists(atPath:support.appendingPathComponent("configured").path) && !FileManager.default.fileExists(atPath:support.appendingPathComponent("notes.encrypted").path) { model.setLogin(true) }
            if !model.hotkey.register(model.data.shortcut) { model.error = "Shortcut is in use. Open from the menu bar to change it." }
            monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
                guard let self, self.panel.isVisible, self.panel.isKeyWindow else { return event }
                if self.model.recording { if event.keyCode == 53 { self.model.cancelRecording(); return nil }; return event }
                if event.modifierFlags.contains(.command) { if event.keyCode == 45 { self.model.newNote(); self.focus(); return nil }; if event.keyCode == 1 { _ = self.model.flush(); return nil } }
                if event.keyCode == 53 { self.escape(); return nil }; return event
            }
            if let transfer = argument("--transfer") {
                guard fixture else { throw KeepError.invalidData }; try model.activate(JSONDecoder().decode(Model.Transfer.self,from:Data(contentsOf:URL(fileURLWithPath:transfer))))
            }
            if !loginLaunch { toggle() }
            if fixture && CommandLine.arguments.contains("--launch-check") { try EncryptedStore.atomicWrite(JSONSerialization.data(withJSONObject:["visible":panel.isVisible]),to:root.appendingPathComponent("launch.json")); quitting = true; NSApp.terminate(nil); return }
            if fixture && CommandLine.arguments.contains("--capture") { captureTimer = startFixtureCapture(root:root) { [weak self] in self?.panel?.contentView } }
            if CommandLine.arguments.contains("--self-check") { Task { @MainActor in do { try await self.selfCheck(root); NSApp.terminate(nil) } catch { fputs("Fixture failed\n",stderr); exit(1) } } }
            if fixture { try EncryptedStore.atomicWrite(Data("ready".utf8),to:root.appendingPathComponent("ready")) }
        } catch { let alert = NSAlert(); alert.messageText = "Cursor Keep couldn’t open"; alert.informativeText = "Saved notes remain preserved. Check Keychain access and reopen the app."; if fixture { fputs("Fixture failed\n",stderr); exit(1) }; alert.runModal(); quitting = true; NSApp.terminate(nil) }
    }
    func focus() { DispatchQueue.main.async { [weak self] in guard let self, self.model.view == "editor", self.panel.isKeyWindow, let content = self.panel.contentView else { return }; func find(_ v:NSView)->NSTextView? { if let t = v as? NSTextView { return t }; for child in v.subviews { if let t = find(child) { return t } }; return nil }; if let text = find(content) { self.panel.makeFirstResponder(text) } } }
    func toggle() { guard !model.busy else { return }; if panel.isVisible { hide(); return }; model.cancelRecording(); model.data.reopened(); guard model.flush() else { panel.makeKeyAndOrderFront(nil); return }; model.view = "editor"
        let point = NSEvent.mouseLocation; let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main!; let area = screen.visibleFrame
        let size = NSSize(width:min(350,area.width),height:min(390,area.height)); let x = max(area.minX,min(point.x+12,area.maxX-size.width)); let y = max(area.minY,min(point.y-16-size.height,area.maxY-size.height)); panel.setFrame(NSRect(origin:NSPoint(x:x,y:y),size:size),display:true)
        if fixture, let style = argument("--backdrop"), ["light","dark"].contains(style) { if backdrop == nil { backdrop = NSWindow(contentRect:panel.frame.insetBy(dx:-80,dy:-80),styleMask:.borderless,backing:.buffered,defer:false); backdrop?.isReleasedWhenClosed = false }; backdrop?.backgroundColor = style == "light" ? .white:.black; backdrop?.orderFront(nil) }
        panel.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true); focus()
    }
    func hide() { guard !model.busy else { return }; model.cancelRecording(); if model.flush() { panel.orderOut(nil) } else { panel.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true) } }
    func escape() { if model.recording { model.cancelRecording() } else if model.view != "editor" { model.view = "editor"; focus() } else { hide() } }
    func windowDidResignKey(_ notification: Notification) { if !fixture { hide() } }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply { if quitting { return .terminateNow }; guard model != nil, !model.busy, model.flush() else { panel?.makeKeyAndOrderFront(nil); return .terminateCancel }; return .terminateNow }
    func applicationWillTerminate(_ notification: Notification) { if let monitor { NSEvent.removeMonitor(monitor) } }
    @objc func openNotes() { toggle() }; @objc func login() { model.setLogin(!model.loginEnabled) }; @objc func quit() { NSApp.terminate(nil) }
    @objc func migrateLegacy() { model.bridge(false) }; @objc func exportRecovery() { model.bridge(true) }
    func menu() { let menu = NSMenu(); let open = NSMenuItem(title:"Open notes   " + (Shortcut(model.data.shortcut)?.label ?? ""),action:#selector(openNotes),keyEquivalent:""); open.target = self; menu.addItem(open); let login = NSMenuItem(title:"Start at login",action:#selector(login),keyEquivalent:""); login.target = self; login.state = model.loginEnabled ? .on:.off; menu.addItem(login); menu.addItem(.separator()); for (title,action) in [("Migrate legacy notes…",#selector(migrateLegacy)),("Export encrypted recovery…",#selector(exportRecovery))] { let item=NSMenuItem(title:title,action:action,keyEquivalent:"");item.target=self;menu.addItem(item) }; menu.addItem(.separator()); let quit = NSMenuItem(title:"Quit Cursor Keep",action:#selector(quit),keyEquivalent:"q"); quit.target = self; menu.addItem(quit); tray.menu = menu; tray.button?.toolTip = "Cursor Keep · " + (Shortcut(model.data.shortcut)?.label ?? "")
        let bar = NSMenu(); let app = NSMenuItem(); bar.addItem(app); app.submenu = menu.copy() as? NSMenu; let edit = NSMenuItem(); edit.title = "Edit"; let em = NSMenu(title:"Edit"); for (title,sel,key) in [("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] { em.addItem(withTitle:title,action:Selector(sel),keyEquivalent:key) }; edit.submenu = em; bar.addItem(edit); NSApp.mainMenu = bar
    }
    func selfCheck(_ root: URL) async throws {
        func stage(_ text:String) { let url = root.appendingPathComponent("steps.log"); let old = (try? String(contentsOf:url,encoding:.utf8)) ?? ""; try? EncryptedStore.atomicWrite(Data((old+text+"\n").utf8),to:url) }
        stage("start")
        var checks:[String:Bool] = [:]
        if let helper = argument("--helper") {
            let helperURL = URL(fileURLWithPath:helper)
            let source = try Data(contentsOf:root.appendingPathComponent("notes.encrypted"))
            let output = try LegacyBridge.run(using:helperURL,root:root,mode:"export",synthetic:true)
            let transfer = try JSONDecoder().decode(Model.Transfer.self,from:output)
            // Synthetic startup data and complete note/trash metadata must survive activation.
            let previousShortcut = model.data.shortcut
            model.data = Archive(); model.data.shortcut = previousShortcut; try model.store.save(model.data)
            let migrationBlocker = GlobalShortcut()
            guard migrationBlocker.register(transfer.archive.shortcut) else { throw KeepError.invalidData }
            try model.activate(transfer)
            checks["importedShortcutConflictRetainsOld"] = model.hotkey.registered(previousShortcut) && !model.hotkey.registered(transfer.archive.shortcut) && model.data.shortcut == transfer.archive.shortcut
            try Data().write(to:root.appendingPathComponent("fail-save"))
            model.changeShortcut(previousShortcut)
            checks["failedSaveRetainsEffectiveShortcut"] = model.hotkey.registered(previousShortcut) && model.data.shortcut == transfer.archive.shortcut
            try FileManager.default.removeItem(at:root.appendingPathComponent("fail-save"))
            model.beginRecording(); model.cancelRecording()
            checks["importedConflictRecorderRetainsOld"] = model.hotkey.registered(previousShortcut) && !model.hotkey.suspended && !model.recording
            model.beginRecording()
            migrationBlocker.unregister(transfer.archive.shortcut)
            model.cancelRecording()
            checks["importedConflictRecorderReconciled"] = model.hotkey.registered(transfer.archive.shortcut) && !model.hotkey.registered(previousShortcut) && !model.hotkey.suspended && !model.recording
            try model.activate(transfer)
            checks["importedShortcutReconciled"] = model.hotkey.registered(transfer.archive.shortcut) && !model.hotkey.registered(previousShortcut)
            checks["migrationFields"] = model.data.notes == transfer.archive.notes && model.data.trash == transfer.archive.trash && model.data.active == transfer.archive.active && model.data.reopen == transfer.archive.reopen && model.data.shortcut == transfer.archive.shortcut && model.data.login
            checks["importedShortcut"] = model.hotkey.registered(model.data.shortcut)
            model.edit("New native note survives recovery"); _ = model.flush(); let newer = model.data; try model.activate(transfer); checks["retryRetainsNewer"] = model.data == newer
            checks["sourcePreserved"] = try Data(contentsOf:root.appendingPathComponent("notes.encrypted")) == source
        }
        checks["dimensions"] = panel.frame.size == NSSize(width:350,height:390)
        checks["shortcut"] = model.hotkey.registered(model.data.shortcut)
        stage("imported")
        guard let chord = Shortcut(model.data.shortcut), chord.modifiers == Set(["CommandOrControl","Control","Alt","Shift"]), let code = GlobalShortcut.codes[chord.key] else { throw KeepError.invalidData }
        // Only the disposable fixture's own registered chord can be posted.
        hide(); let flags:CGEventFlags = [.maskCommand,.maskControl,.maskAlternate,.maskShift]
        for down in [true,false] { let event = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(code),keyDown:down); event?.flags = flags; event?.post(tap:.cghidEventTap) }
        let deadline = Date().addingTimeInterval(2); while !panel.isVisible && Date() < deadline { try await Task.sleep(nanoseconds:20_000_000) }; checks["globalShortcutOpensPopup"] = panel.isVisible
        stage("hotkey-tested")
        let oldReopen = model.data.reopen
        model.view = "settings"; try await Task.sleep(nanoseconds:100_000_000)
        model.beginRecording(); try await Task.sleep(nanoseconds:150_000_000)
        let recorderFocused = panel.firstResponder is ShortcutRecorder
        let previousRecordedShortcut = model.data.shortcut
        if let invalid=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,characters:"a",charactersIgnoringModifiers:"a",isARepeat:false,keyCode:0) { NSApp.sendEvent(invalid) }
        checks["invalidShortcutFeedback"] = model.recording && model.data.shortcut == previousRecordedShortcut && model.shortcutError == "Use ⌘, ⌃ or ⌥ with another key."
        try await Task.sleep(nanoseconds:100_000_000)
        if let view=panel.contentView,let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds) { view.layoutSubtreeIfNeeded();view.cacheDisplay(in:view.bounds,to:rep);try rep.representation(using:.png,properties:[:])?.write(to:root.appendingPathComponent("invalid-shortcut.png")) }
        model.cancelRecording();model.beginRecording()
        checks["invalidShortcutFeedbackClears"] = model.shortcutError.isEmpty
        if let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,characters:"\u{1b}",charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53) { NSApp.sendEvent(event) }
        checks["recorderEscapeDismisses"] = recorderFocused && !model.recording
        model.cancelRecording()
        func findChoice(_ view:NSView)->ReopenButton? { if let choice = view as? ReopenButton { return choice }; for child in view.subviews { if let choice = findChoice(child) { return choice } }; return nil }
        if let choice = panel.contentView.flatMap(findChoice) { let rect = choice.convert(choice.bounds,to:panel.contentView); checks["reopenControlGeometry"] = abs(rect.minX-17) < 0.1 && abs(rect.width-316) < 0.1 && abs(rect.height-33) < 0.1; choice.selectItem(at:1); _ = choice.sendAction(choice.action,to:choice.target); checks["reopenControlUpdatesPreference"] = model.data.reopen == "new" } else { checks["reopenControlUpdatesPreference"] = false; checks["reopenControlGeometry"] = false }
        model.newNote(); try await Task.sleep(nanoseconds:100_000_000)
        checks["toolbarNewNoteFocus"] = panel.firstResponder is FocusedNoteView
        if let text = panel.firstResponder as? NSTextView { checks["newNoteTypingStyle"] = (text.typingAttributes[.font] as? NSFont)?.pointSize == 14 && (text.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.minimumLineHeight == 22 } else { checks["newNoteTypingStyle"] = false }
        model.edit("Reopen preference fixture"); _ = model.flush(); let selectedBeforeReopen = model.data.active; hide(); toggle(); checks["startNewReopen"] = model.data.current.text.isEmpty && model.data.active != selectedBeforeReopen && model.data.notes.contains(where:{$0.id == selectedBeforeReopen}); model.data.reopen = oldReopen; _ = model.flush()
        model.edit("Autosave fixture"); try await Task.sleep(nanoseconds:350_000_000); checks["autosave"] = try model.store.load().current.text == "Autosave fixture"
        model.edit("Dismissal fixture"); hide(); checks["dismissalSavesLatest"] = try model.store.load().current.text == "Dismissal fixture"; toggle()
        model.edit("Quit fixture"); let quitDecision = applicationShouldTerminate(NSApp); let quitText = try model.store.load().current.text; checks["quitSavesLatest"] = quitDecision == .terminateNow && quitText == "Quit fixture"
        let prior = try Data(contentsOf:model.store.file)
        try Data().write(to:root.appendingPathComponent("fail-save")); model.edit("Unsaved text retained")
        checks["saveFailure"] = !model.flush() && model.data.current.text == "Unsaved text retained" && !model.error.isEmpty
        checks["failedSavePreservesCiphertext"] = try Data(contentsOf:model.store.file) == prior
        hide(); checks["failedSavePreventsDismissal"] = panel.isVisible
        checks["failedSavePreventsQuit"] = applicationShouldTerminate(NSApp) == .terminateCancel
        try FileManager.default.removeItem(at:root.appendingPathComponent("fail-save")); let retrySaved = model.flush(); let reloadedText = try model.store.load().current.text; checks["saveRetry"] = retrySaved && reloadedText == "Unsaved text retained"
        let id = model.data.active; model.edit("Immediate first keystrokes"); checks["save"] = model.flush(); checks["restart"] = try model.store.load().current.text == "Immediate first keystrokes"
        stage("failure-retry-tested")
        model.newNote(); model.edit("second note"); _ = model.flush(); model.delete(id); checks["delete"] = !model.data.notes.contains { $0.id == id }; checks["trashPersisted"] = try model.store.load().trash.contains { $0.id == id }; model.undo(); checks["undo"] = model.data.current.id == id
        let old = model.data.shortcut; let blocker = GlobalShortcut(); let conflict = "CommandOrControl+Control+Alt+Shift+9"; guard blocker.register(conflict) else { throw KeepError.locked }; model.changeShortcut(conflict); checks["conflictRetainsOld"] = model.hotkey.registered(old) && model.data.shortcut == old
        if let helper = argument("--helper") {
            stage("recovery-start")
            let output = try LegacyBridge.run(using:URL(fileURLWithPath:helper),root:root,mode:"rollback",input:JSONEncoder().encode(model.data),synthetic:true)
            struct Reply: Decodable { let encryptedSource:String }; let reply = try JSONDecoder().decode(Reply.self,from:output); guard let encrypted = Data(base64Encoded:reply.encryptedSource) else { throw KeepError.invalidData }
            let recovery = root.appendingPathComponent("recovery"); try FileManager.default.createDirectory(at:recovery,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700]); try EncryptedStore.atomicWrite(encrypted,to:recovery.appendingPathComponent("notes.encrypted"))
            let verified = try LegacyBridge.run(using:URL(fileURLWithPath:helper),root:recovery,mode:"verify",synthetic:true)
            let decoded = try JSONDecoder().decode(Archive.self,from:verified)
            checks["encryptedRecovery"] = decoded.notes == model.data.notes && decoded.trash == model.data.trash && decoded.active == model.data.active && decoded.reopen == model.data.reopen && decoded.shortcut == model.data.shortcut
            struct Expected: Encodable { struct Record:Encodable {let id:String;let updated:Double}; let version:Int;let notes:[Record];let trash:[Record];let active:String;let reopen:String;let shortcut:String }
            let expected = Expected(version:1,notes:model.data.notes.map { .init(id:$0.id,updated:$0.updated) },trash:model.data.trash.map { .init(id:$0.id,updated:$0.updated) },active:model.data.active,reopen:model.data.reopen,shortcut:model.data.shortcut)
            try EncryptedStore.atomicWrite(JSONEncoder().encode(expected),to:root.appendingPathComponent("recovery-expected.json"))
        }
        stage("complete")
        panel.displayIfNeeded(); try await Task.sleep(nanoseconds:100_000_000)
        if let view = panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) { view.cacheDisplay(in:view.bounds,to:rep); let corners = [(0,0),(rep.pixelsWide-1,0),(0,rep.pixelsHigh-1),(rep.pixelsWide-1,rep.pixelsHigh-1)]; checks["transparentRoundedCorners"] = corners.allSatisfy { (rep.colorAt(x:$0.0,y:$0.1)?.alphaComponent ?? 1) < 0.01 }; checks["opaqueInterior"] = (rep.colorAt(x:rep.pixelsWide/2,y:rep.pixelsHigh/2)?.alphaComponent ?? 0) > 0.99; checks["frameBorderInsideBounds"] = frameBorderIsInset(rep,points:view.bounds.width); checks["fontSmoothingMatchesReference"] = UserDefaults.standard.integer(forKey:"AppleFontSmoothing")==0 }
        func crashFixtureEditor(_ view: NSView?) -> FocusedNoteView? {
            guard let view else { return nil }
            if let text = view as? FocusedNoteView { return text }
            for child in view.subviews {
                if let text = crashFixtureEditor(child) { return text }
            }
            return nil
        }
        model.view = "editor"
        if !panel.isVisible { toggle() }
        model.edit("Saved note 👩‍💻")
        try await Task.sleep(nanoseconds:150_000_000)
        panel.contentView?.layoutSubtreeIfNeeded()
        if let editor = crashFixtureEditor(panel.contentView) {
            checks["unicodeNoteReopens"] = editor.string == "Saved note 👩‍💻"
            editor.setSelectedRange(NSRange(location: editor.string.utf16.count,length:0))
            editor.setMarkedText("漢字", selectedRange:NSRange(location:2,length:0), replacementRange:NSRange(location:NSNotFound,length:0))
            model.edit("External update while typing")
            try await Task.sleep(nanoseconds:120_000_000)
            panel.contentView?.layoutSubtreeIfNeeded()
            checks["doesNotReplaceMarkedText"] = editor.hasMarkedText() && editor.string.contains("漢字")
            editor.unmarkText()
            let original = model.data.active
            model.newNote()
            try await Task.sleep(nanoseconds:120_000_000)
            checks["freshEditorAfterNoteSwitch"] = crashFixtureEditor(panel.contentView).map { $0 !== editor && $0.string.isEmpty } ?? false
            model.select(original)
            try await Task.sleep(nanoseconds:120_000_000)
            checks["oldNoteReopensAfterSwitch"] = crashFixtureEditor(panel.contentView)?.string == model.data.current.text
        } else {
            checks["editorRegressionWindowAvailable"] = false
        }
        try EncryptedStore.atomicWrite(Data(try archiveDigest(model.data).utf8),to:root.appendingPathComponent("expected-restart-digest"))
        try EncryptedStore.atomicWrite(JSONEncoder().encode(checks),to:root.appendingPathComponent("results.json")); guard checks.values.allSatisfy({$0}) else { throw KeepError.invalidData }
    }
    func archiveDigest(_ archive:Archive) throws -> String { let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; return Migration.digest(try encoder.encode(archive)) }
}
let fixtureOnly = Bundle.main.object(forInfoDictionaryKey:"NativeMigrationFixtureOnly") as? Bool == true || Bundle.main.resourceURL.map { FileManager.default.fileExists(atPath:$0.appendingPathComponent("native-migration-fixture-only").path) } == true
if fixtureOnly {
    func rejectFixtureLaunch() -> Never { fputs("CURSOR_KEEP_FIXTURE_GUARD_REJECT\n",stderr); exit(78) }
    guard CommandLine.arguments.contains("--fixture"), let path=argument("--root") else { rejectFixtureLaunch() }
    let isolatedPath=URL(fileURLWithPath:path).resolvingSymlinksInPath().path
    guard isolatedPath.hasPrefix("/private/tmp/keep-") || isolatedPath.hasPrefix("/tmp/keep-") else { rejectFixtureLaunch() }
    if CommandLine.arguments.contains("--fixture-guard-check") { exit(0) }
}
guard FixtureArguments.valid(CommandLine.arguments) else { fputs("Synthetic commands require --fixture and an explicit isolated root.\n",stderr); exit(2) }

func frameBorderIsInset(_ rep:NSBitmapImageRep,points:CGFloat)->Bool {
    let scale=max(1,Int((CGFloat(rep.pixelsWide)/points).rounded())),w=rep.pixelsWide,h=rep.pixelsHigh
    let edges=[(0...scale+1).map{(w/2,$0)},(0...scale+1).map{(w/2,h-1-$0)},(0...scale+1).map{($0,h/2)},(0...scale+1).map{(w-1-$0,h/2)}]
    func components(_ p:(Int,Int))->[CGFloat]{guard let c=rep.colorAt(x:p.0,y:p.1)?.usingColorSpace(.sRGB)else{return []};return[c.redComponent,c.greenComponent,c.blueComponent,c.alphaComponent]}
    func equal(_ a:[CGFloat],_ b:[CGFloat])->Bool { a.count==4 && b.count==4 && zip(a,b).allSatisfy{abs($0.0-$0.1)<0.005} }
    return edges.allSatisfy { edge in
        let border=components(edge[0]),canvas=components(edge[scale])
        guard border.count==4,canvas.count==4,border[3]>0.99,canvas[3]>0.99 else{return false}
        return (0..<scale).allSatisfy{equal(components(edge[$0]),border)}
            && equal(canvas,components(edge[scale+1]))
            && zip(border.prefix(3),canvas.prefix(3)).contains{abs($0.0-$0.1)>0.01}
    }
}

UserDefaults.standard.register(defaults:["AppleFontSmoothing":0])
MainActor.assumeIsolated {
    let app = NSApplication.shared; app.setActivationPolicy(.accessory); let delegate = Delegate(); app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
