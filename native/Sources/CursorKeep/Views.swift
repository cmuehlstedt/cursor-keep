import AppKit
import SwiftUI
import KeepCore

enum Palette { static let canvas = Color(red:23/255,green:25/255,blue:31/255); static let control = Color(red:34/255,green:37/255,blue:46/255); static let hover = Color(red:37/255,green:42/255,blue:53/255); static let text = Color(red:242/255,green:243/255,blue:245/255); static let muted = Color(red:168/255,green:173/255,blue:187/255); static let accent = Color(red:183/255,green:197/255,blue:1) }
func noteTimestamp(_ milliseconds:Double)->String { let day = DateFormatter(), time = DateFormatter(); day.setLocalizedDateFormatFromTemplate("MMMd"); time.setLocalizedDateFormatFromTemplate("jm"); let date = Date(timeIntervalSince1970:milliseconds/1000); return day.string(from:date) + ", " + time.string(from:date) }
// Match the reference's normal CSS line boxes, rounded once from font metrics.
func referenceLineHeight(_ size:CGFloat)->CGFloat { let font=NSFont.systemFont(ofSize:size);return (font.ascender-font.descender+font.leading).rounded() }
final class FocusedNoteView: NSTextView {
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); DispatchQueue.main.async { [weak self] in guard let self, self.window?.isVisible == true, self.window?.isKeyWindow == true else { return }; self.window?.makeFirstResponder(self) } }
}
struct NoteEditor: NSViewRepresentable {
    @ObservedObject var model: Model
    final class Coordinator: NSObject, NSTextViewDelegate {
        let model: Model; let id: String
        var applyingModelText = false
        init(_ m: Model) { model = m; id = m.data.active }
        func textDidChange(_ notification: Notification) { if model.data.active == id, !applyingModelText, let t = notification.object as? NSTextView, t.string != model.data.current.text { model.edit(t.string) } }
    }
    func makeCoordinator() -> Coordinator { Coordinator(model) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.drawsBackground = false; scroll.borderType = .noBorder
        let text = FocusedNoteView(); text.isRichText = false; text.isAutomaticQuoteSubstitutionEnabled = false; text.isAutomaticDashSubstitutionEnabled = false; text.isAutomaticSpellingCorrectionEnabled = true; text.isContinuousSpellCheckingEnabled = true; text.allowsUndo = true; text.font = .systemFont(ofSize:14); text.textColor = NSColor(Palette.text); text.insertionPointColor = NSColor(Palette.text); text.drawsBackground = false; text.textContainerInset = NSSize(width:12,height:13); text.textContainer?.lineFragmentPadding = 4
        let p = NSMutableParagraphStyle(); p.minimumLineHeight = 22; p.maximumLineHeight = 22; text.defaultParagraphStyle = p; text.typingAttributes = Self.attributes
        text.isVerticallyResizable = true; text.isHorizontallyResizable = false; text.autoresizingMask = [.width]; text.textContainer?.widthTracksTextView = true; let initial = model.data.current.text
        text.textStorage?.setAttributedString(NSAttributedString(string: initial, attributes: Self.attributes))
        text.typingAttributes = Self.attributes
        text.setSelectedRange(NSRange(location: initial.utf16.count,length:0))
        text.delegate = context.coordinator; text.setAccessibilityLabel("Note")
        scroll.documentView = text; return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let text = scroll.documentView as? NSTextView else { return }
        let coordinator = context.coordinator
        guard coordinator.id == model.data.active, text.string != model.data.current.text else { return }
        // Restore text outside SwiftUI layout, and never replace marked input.
        DispatchQueue.main.async { [weak text, weak coordinator] in
            guard let text, let coordinator, coordinator.id == coordinator.model.data.active,
                  !text.hasMarkedText(), let storage = text.textStorage else { return }
            let next = coordinator.model.data.current.text
            guard text.string != next else { return }
            let selection = text.selectedRange()
            coordinator.applyingModelText = true
            defer { coordinator.applyingModelText = false }
            storage.setAttributedString(NSAttributedString(string: next, attributes: Self.attributes))
            text.typingAttributes = Self.attributes
            let length = next.utf16.count
            let location = min(selection.location, length)
            text.setSelectedRange(NSRange(location: location,length:min(selection.length,length-location)))
        }
    }

    static var attributes: [NSAttributedString.Key:Any] { let p = NSMutableParagraphStyle(); p.minimumLineHeight = 22; p.maximumLineHeight = 22; return [.font:NSFont.systemFont(ofSize:14),.foregroundColor:NSColor(Palette.text),.paragraphStyle:p] }
}

final class ReopenButton: NSPopUpButton {
    var model: Model!
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }
    override func draw(_ dirtyRect:NSRect) {
        let shape = NSBezierPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),xRadius:6,yRadius:6); NSColor(Palette.control).setFill(); shape.fill(); NSColor(red:66/255,green:70/255,blue:81/255,alpha:1).setStroke(); shape.lineWidth = 1; shape.stroke()
        let text = model.data.reopen == "resume" ? "Resume last note":"Start new note"
        let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:13),.foregroundColor:NSColor(Palette.text)]; let size = (text as NSString).size(withAttributes:attrs); (text as NSString).draw(at:NSPoint(x:13,y:(bounds.height-size.height)/2),withAttributes:attrs)
        let arrow = NSBezierPath(); let trailing:CGFloat=2.5; arrow.move(to:NSPoint(x:bounds.width-trailing-8,y:bounds.midY-2)); arrow.line(to:NSPoint(x:bounds.width-trailing-4,y:bounds.midY+2)); arrow.line(to:NSPoint(x:bounds.width-trailing,y:bounds.midY-2)); arrow.lineWidth = 1; NSColor(Palette.text).setStroke(); arrow.stroke()
    }
    @objc func selectionChanged() { model.setReopen(indexOfSelectedItem == 0 ? "resume":"new"); needsDisplay = true }

}
struct ReopenChoice: NSViewRepresentable {
    @ObservedObject var model:Model
    func makeNSView(context:Context)->ReopenButton { let b = ReopenButton(frame:.zero,pullsDown:false); b.model = model; b.addItems(withTitles:["Resume last note","Start new note"]); b.isBordered = false; b.target = b; b.action = #selector(ReopenButton.selectionChanged); b.setAccessibilityLabel("When reopening"); return b }
    func updateNSView(_ b:ReopenButton,context:Context) { b.model = model; b.selectItem(at:model.data.reopen == "resume" ? 0:1); b.needsDisplay = true }
}

struct Glyph: Shape {
    let kind: String
    func path(in rect: CGRect) -> Path {
        var p = Path(); let scale = rect.width / 24
        func line(_ points: [(CGFloat,CGFloat)]) { guard let a = points.first else { return }; p.move(to:CGPoint(x:a.0*scale,y:a.1*scale)); for a in points.dropFirst() { p.addLine(to:CGPoint(x:a.0*scale,y:a.1*scale)) } }
        switch kind {
        case "notes": for y: CGFloat in [6,12,18] { line([(8,y),(20,y)]); line([(3,y),(3.01,y)]) }
        case "new": line([(12,5),(12,19)]); line([(5,12),(19,12)])
        case "delete": line([(3,6),(21,6)]); line([(9,6),(9,3),(15,3),(15,6)]); line([(5,6),(6,21),(18,21),(19,6)]); line([(10,10),(10,17)]); line([(14,10),(14,17)])
        case "undo": line([(4,10),(14,10)]); p.addCurve(to:CGPoint(x:14*scale,y:22*scale),control1:CGPoint(x:22*scale,y:10*scale),control2:CGPoint(x:22*scale,y:22*scale)); line([(4,10),(9,5)]); line([(4,10),(9,15)])
        default: line([(9,3),(15,3),(16,7),(20,8),(20,16),(16,17),(15,21),(9,21),(8,17),(4,16),(4,8),(8,7),(9,3)]); p.addEllipse(in:CGRect(x:9*scale,y:9*scale,width:6*scale,height:6*scale))
        }; return p
    }
}
struct IconButton: View {
    let name: String; let label: String; var active = false; let action: () -> Void
    @State private var hover = false
    var body: some View { Button(action:action) { Glyph(kind:name).stroke(style:StrokeStyle(lineWidth:1.1,lineCap:.round,lineJoin:.round)).frame(width:16,height:16).frame(width:28,height:28).background(active ? Palette.accent.opacity(0.12) : hover ? (name == "delete" ? Color(red:91/255,green:42/255,blue:52/255):Palette.hover) : .clear).cornerRadius(5) }.buttonStyle(.plain).foregroundColor(active ? Palette.accent : name == "delete" && hover ? Color(red:1,green:184/255,blue:198/255):Palette.muted).onHover { hover = $0 }.accessibilityLabel(label).help(label) }
}
struct Recorder: NSViewRepresentable {
    let model: Model
    func makeNSView(context: Context) -> ShortcutRecorder { let v = ShortcutRecorder(); v.recorded = model.changeShortcut; v.invalid = { model.shortcutError = "Use ⌘, ⌃ or ⌥ with another key." }; return v }
    func updateNSView(_ v: ShortcutRecorder, context: Context) { DispatchQueue.main.async { if v.window?.isKeyWindow == true { v.window?.makeFirstResponder(v) } } }
}
struct KeepView: View {
    @ObservedObject var model: Model
    var body: some View {
        VStack(spacing:0) {
            if model.view == "editor" { NoteEditor(model:model).id(model.data.active).overlay(alignment:.topLeading) { if model.data.current.text.isEmpty { Text("Write…").font(.system(size:14)).foregroundColor(Palette.muted.opacity(0.5)).padding(.leading,16).padding(.top,17).allowsHitTesting(false) } } }
            else if model.view == "list" {
                ScrollView { LazyVStack(spacing:0) { ForEach(model.data.notes.sorted { $0.updated > $1.updated }) { note in HStack(spacing:4) {
                    Button { model.select(note.id) } label: { VStack(alignment:.leading,spacing:5) { Text(note.text.trimmingCharacters(in:.whitespacesAndNewlines).split(separator:"\n").first.map(String.init) ?? "Untitled").font(.system(size:13)).foregroundColor(note.id == model.data.active ? Palette.accent:Palette.text).lineLimit(1).frame(height:referenceLineHeight(13),alignment:.top); Text(noteTimestamp(note.updated)).font(.system(size:11)).foregroundColor(Palette.muted).frame(height:referenceLineHeight(11),alignment:.top) }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,11).padding(.horizontal,8).background(note.id == model.data.active ? Palette.accent.opacity(0.12):.clear).cornerRadius(5) }.buttonStyle(.plain).accessibilityElement(children:.combine)
                    IconButton(name:"delete",label:"Delete note") { model.delete(note.id) }
                }.overlay(alignment:.bottom) { Rectangle().fill(Color.white.opacity(0.04)).frame(height:1) } } }.padding(8) }
            } else {
                VStack(alignment:.leading,spacing:9) {
                    Text("When reopening").font(.system(size:12)).foregroundColor(Palette.muted)
                    ReopenChoice(model:model).frame(height:33)
                    Text("Open shortcut").font(.system(size:12)).foregroundColor(Palette.muted).padding(.top,13)
                    Button { model.beginRecording() } label: { Text(model.recording ? "Press shortcut…" : (Shortcut(model.data.shortcut)?.label ?? model.data.shortcut)).font(.system(size:13)).frame(maxWidth:.infinity,alignment:.leading).padding(8).frame(minHeight:36).background(Palette.control).cornerRadius(6).overlay(RoundedRectangle(cornerRadius:6).stroke(Color(red:66/255,green:70/255,blue:81/255),lineWidth:1)) }.buttonStyle(.plain).accessibilityLabel(model.recording ? "Press shortcut" : "Change open shortcut").background { if model.recording { Recorder(model:model).frame(width:0,height:0) } }
                    if !model.shortcutError.isEmpty { Text(model.shortcutError).font(.system(size:11)).foregroundColor(Color(red:1,green:184/255,blue:198/255)).lineSpacing(3).padding(.top,-1).accessibilityLabel(model.shortcutError) }
                    Spacer(minLength:0)
                }.padding(16)
            }
            if !model.error.isEmpty { HStack { Text(model.error).font(.system(size:11)).foregroundColor(Color(red:1,green:0.72,blue:0.78)); Button("Retry") { _ = model.flush() }.buttonStyle(.plain).foregroundColor(Palette.accent) }.padding(.horizontal,14).padding(.bottom,6) }
            HStack(spacing:3) {
                IconButton(name:"notes",label:"Notes",active:model.view == "list") { model.cancelRecording(); model.view = model.view == "list" ? "editor":"list" }
                IconButton(name:"new",label:"New note · ⌘N") { model.newNote() }
                if !model.data.trash.isEmpty { IconButton(name:"undo",label:"Undo delete") { model.undo() } }
                Spacer()
                IconButton(name:"settings",label:"Settings",active:model.view == "settings") { model.cancelRecording(); model.view = model.view == "settings" ? "editor":"settings" }
            }.padding(.horizontal,8).padding(.top,2).padding(.bottom,6).frame(height:36)
        }.padding(1).foregroundColor(Palette.text).background(Palette.canvas).clipShape(RoundedRectangle(cornerRadius:12)).overlay(RoundedRectangle(cornerRadius:12).strokeBorder(Color.white.opacity(0.08),lineWidth:1)).disabled(model.busy).preferredColorScheme(.dark)
    }
}
