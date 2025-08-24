import SwiftUI
import UIKit
import PencilKit
import UniformTypeIdentifiers
import ZIPFoundation   // Add via SPM: File > Add Package Dependencies…

/* ============================================================
   MODELS
   ============================================================ */

struct Book: Identifiable, Codable, Equatable {
    var id: UUID = .init()
    var title: String
    var author: String
    var coverPNGBase64: String? = nil
    var rtfBase64: String            // attributed content in RTF
    var createdAt: Date = .init()
    var purchased: Bool = false
    var wordsRead: Int = 0
}

/* ============================================================
   LIBRARY STORE (simple JSON persistence)
   ============================================================ */

@MainActor
final class LibraryStore: ObservableObject {
    @Published var books: [Book] = []
    private let url: URL

    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        url = dir.appendingPathComponent("Library.json")
        load()
        if books.isEmpty { addSample() }
    }

    func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        if let loaded = try? JSONDecoder().decode([Book].self, from: data) {
            self.books = loaded
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(books) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func add(_ book: Book) {
        books.insert(book, at: 0)
        save()
    }

    func update(_ book: Book) {
        if let idx = books.firstIndex(where: { $0.id == book.id }) {
            books[idx] = book
            save()
        }
    }

    func delete(_ offsets: IndexSet) {
        books.remove(atOffsets: offsets)
        save()
    }

    // Sample content (plain attributed string so launch is clean)
    func addSample() {
        let m = NSMutableAttributedString(
            string:
            "Sample Chapter\n\n" +
            "This is a short sample so you can try inline images, stickers, drawings and AI prompts."
        )
        let full = NSRange(location: 0, length: m.length)
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.2
        p.paragraphSpacing = 8
        m.addAttributes(
            [.font: UIFont.preferredFont(forTextStyle: .body),
             .paragraphStyle: p],
            range: full
        )

        let rtf = (try? m.data(from: full, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])) ?? Data()
        let cover = CoverGenerator.solid(title: "Sample", subtitle: "Demo", color: UIColor.systemBlue)
        let b64 = cover.pngData()?.base64EncodedString()
        let book = Book(title: "Sample Book",
                        author: "Epilogue",
                        coverPNGBase64: b64,
                        rtfBase64: rtf.base64EncodedString(),
                        purchased: true)
        add(book)
    }
}

/* ============================================================
   Helpers for attributed <-> RTF and HTML
   ============================================================ */

extension NSAttributedString {

    /// HTML -> Attributed string, resolving relative URLs by injecting a <base> tag.
    static func fromHTML(_ html: String, baseURL: URL?) -> NSAttributedString? {
        var htmlWithBase = html

        if let baseURL {
            let baseTag = "<base href=\"\(baseURL.absoluteString)\">"
            if let headOpenRange = htmlWithBase.range(of: "(?i)<head[^>]*>", options: .regularExpression) {
                let opening = String(htmlWithBase[headOpenRange])
                let replaced = opening + baseTag
                htmlWithBase.replaceSubrange(headOpenRange, with: replaced)
            } else {
                htmlWithBase = "<head>\(baseTag)</head>" + htmlWithBase
            }
        }

        let data = Data(htmlWithBase.utf8)
        let opts: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html,
            .characterEncoding: String.Encoding.utf8.rawValue
        ]
        return try? NSAttributedString(data: data, options: opts, documentAttributes: nil)
    }

    /// Convenience without baseURL
    static func fromHTML(_ html: String) -> NSAttributedString? {
        fromHTML(html, baseURL: nil)
    }

    static func fromRTF(_ data: Data) -> NSAttributedString? {
        try? NSAttributedString(
            data: data,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        )
    }

    func toRTF() -> Data? {
        let full = NSRange(location: 0, length: length)
        return try? data(from: full, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }
}

/* ============================================================
   Cover generator (simple placeholder)
   ============================================================ */

enum CoverGenerator {
    static func solid(title: String, subtitle: String, color: UIColor) -> UIImage {
        let size = CGSize(width: 240, height: 320)
        let r = UIGraphicsImageRenderer(size: size)
        return r.image { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let p = NSMutableParagraphStyle()
            p.alignment = .center

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 28, weight: .bold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: p
            ]
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.85),
                .paragraphStyle: p
            ]

            (title as NSString).draw(
                in: CGRect(x: 12, y: 110, width: size.width - 24, height: 40),
                withAttributes: titleAttrs
            )
            (subtitle as NSString).draw(
                in: CGRect(x: 12, y: 160, width: size.width - 24, height: 24),
                withAttributes: subAttrs
            )
        }
    }
}

/* ============================================================
   Reader settings
   ============================================================ */

enum ReaderTheme: String, CaseIterable, Identifiable { case system, paper, night, sepia, contrast; var id: String { rawValue }
    var background: UIColor {
        switch self { case .system: return .systemBackground; case .paper: return UIColor(red: 0.98, green: 0.97, blue: 0.93, alpha: 1)
        case .night: return UIColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1); case .sepia: return UIColor(red: 0.95, green: 0.90, blue: 0.82, alpha: 1); case .contrast: return .black }
    }
    var text: UIColor { switch self { case .system: return .label; case .paper: return UIColor(white: 0.12, alpha: 1); case .night: return .white; case .sepia: return UIColor(white: 0.15, alpha: 1); case .contrast: return .white } }
}
enum ReaderTypeface: String, CaseIterable, Identifiable { case serif, sans; var id: String { rawValue } }
enum ReaderInteraction: String, CaseIterable, Identifiable { case scroll, slide, curl, fade; var id: String { rawValue } }

struct ReaderSettings: Equatable {
    var theme: ReaderTheme = .system
    var typeface: ReaderTypeface = .serif
    var sizeMultiplier: CGFloat = 1.0
    var lineHeight: CGFloat = 1.2
    var margins: CGFloat = 16
    var interaction: ReaderInteraction = .scroll
}

/* ============================================================
   iOS 17–safe onChange wrapper
   ============================================================ */

extension View {
    @ViewBuilder
    func onChangeCompat<T: Equatable>(of value: T, perform: @escaping (T) -> Void) -> some View {
        if #available(iOS 17, *) {
            self.onChange(of: value) { _, newValue in perform(newValue) }
        } else {
            self.onChange(of: value, perform: perform)
        }
    }
}

/* ============================================================
   RichTextEditor (UITextView bridge)
   ============================================================ */

struct RichTextEditor: UIViewRepresentable {
    @Binding var attributedText: NSAttributedString
    var settings: ReaderSettings
    var onSelectionChange: ((NSRange) -> Void)?

    class Coordinator: NSObject, UITextViewDelegate {
        var parent: RichTextEditor; var suppressOnce = false
        init(_ parent: RichTextEditor) { self.parent = parent }
        func textViewDidChange(_ textView: UITextView) {
            if suppressOnce { suppressOnce = false; return }
            parent.attributedText = textView.attributedText
        }
        func textViewDidChangeSelection(_ textView: UITextView) { parent.onSelectionChange?(textView.selectedRange) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = true; tv.isScrollEnabled = true; tv.delegate = context.coordinator
        tv.backgroundColor = .clear; tv.adjustsFontForContentSizeCategory = true; tv.allowsEditingTextAttributes = true
        tv.textContainer.lineFragmentPadding = 0
        tv.textContainerInset = UIEdgeInsets(top: settings.margins, left: settings.margins, bottom: settings.margins, right: settings.margins)
        tv.typingAttributes = [.font: UIFont.preferredFont(forTextStyle: .body)]
        tv.attributedText = attributedText
        applySettings(to: tv, coordinator: context.coordinator)
        return tv
    }
    func updateUIView(_ uiView: UITextView, context: Context) {
        if !uiView.attributedText.isEqual(to: attributedText) { uiView.attributedText = attributedText }
        applySettings(to: uiView, coordinator: context.coordinator)
    }
    private func applySettings(to tv: UITextView, coordinator: Coordinator) {
        tv.backgroundColor = settings.theme.background; tv.textColor = settings.theme.text; tv.tintColor = settings.theme.text
        tv.textContainerInset = UIEdgeInsets(top: settings.margins, left: settings.margins, bottom: settings.margins, right: settings.margins)
        tv.isPagingEnabled = (settings.interaction == .slide)
        let m = NSMutableAttributedString(attributedString: tv.attributedText); let full = NSRange(location: 0, length: m.length)
        m.enumerateAttribute(.font, in: full) { value, range, _ in
            let old = (value as? UIFont) ?? UIFont.preferredFont(forTextStyle: .body)
            let design: UIFontDescriptor.SystemDesign = (settings.typeface == .serif) ? .serif : .default
            let desc = old.fontDescriptor.withDesign(design) ?? old.fontDescriptor
            let newFont = UIFont(descriptor: desc, size: max(10, old.pointSize * settings.sizeMultiplier))
            m.addAttribute(.font, value: newFont, range: range)
            m.addAttribute(.foregroundColor, value: settings.theme.text, range: range)
        }
        m.enumerateAttribute(.paragraphStyle, in: full) { value, range, _ in
            let p: NSMutableParagraphStyle
            if let existing = value as? NSMutableParagraphStyle { p = existing }
            else if let e = value as? NSParagraphStyle { p = e.mutableCopy() as! NSMutableParagraphStyle }
            else { p = NSMutableParagraphStyle() }
            p.lineHeightMultiple = settings.lineHeight; p.paragraphSpacing = 8
            m.addAttribute(.paragraphStyle, value: p, range: range)
        }
        coordinator.suppressOnce = true
        let sel = tv.selectedRange
        tv.attributedText = m
        tv.selectedRange = sel
        tv.keyboardAppearance = (settings.theme == .night || settings.theme == .contrast) ? .dark : .default
    }
}

/* ============================================================
   Attributed utils
   ============================================================ */

extension NSAttributedString {
    static func withImageAttachment(_ image: UIImage, size: CGSize? = nil) -> NSAttributedString {
        let att = NSTextAttachment(); att.image = image
        if let size = size { att.bounds = CGRect(origin: .zero, size: size) }
        return NSAttributedString(attachment: att)
    }
    func inserting(_ other: NSAttributedString, at location: Int) -> NSAttributedString {
        let m = NSMutableAttributedString(attributedString: self)
        m.insert(other, at: max(0, min(location, length)))
        return m
    }
}

/* ============================================================
   Annotation toolbar
   ============================================================ */

struct AnnotationToolbar: View {
    var addImage: () -> Void; var addSticker: () -> Void; var addDrawing: () -> Void; var addAIImage: () -> Void
    var body: some View {
        HStack(spacing: 16) {
            Button("Image", action: addImage); Button("Sticker", action: addSticker)
            Button("Drawing", action: addDrawing); Button("AI Img", action: addAIImage)
        }
        .padding(8).background(.ultraThinMaterial).clipShape(Capsule())
    }
}

/* ============================================================
   Settings sheet
   ============================================================ */

struct ReaderSettingsSheet: View {
    @Binding var settings: ReaderSettings
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Theme")) {
                    Picker("Theme", selection: $settings.theme) { ForEach(ReaderTheme.allCases) { Text($0.rawValue.capitalized).tag($0) } }
                    Picker("Typeface", selection: $settings.typeface) { ForEach(ReaderTypeface.allCases) { Text($0.rawValue.capitalized).tag($0) } }
                }
                Section(header: Text("Typography")) {
                    HStack { Text("Font size"); Slider(value: $settings.sizeMultiplier, in: 0.8...1.6, step: 0.05); Text("\(Int(settings.sizeMultiplier*100))%").frame(width: 56, alignment: .trailing) }
                    HStack { Text("Line spacing"); Slider(value: $settings.lineHeight, in: 1.0...1.8, step: 0.05); Text(String(format: "%.2f×", settings.lineHeight)).frame(width: 56, alignment: .trailing) }
                }
                Section(header: Text("Layout")) {
                    HStack { Text("Margins"); Slider(value: $settings.margins, in: 8...32, step: 1); Text("\(Int(settings.margins)) pt").frame(width: 56, alignment: .trailing) }
                }
                Section(header: Text("Interaction")) {
                    Picker("Turn style", selection: $settings.interaction) { ForEach(ReaderInteraction.allCases) { Text($0.rawValue.capitalized).tag($0) } }
                    Text("Scroll and Slide apply now. Curl and Fade will be used once we add a page engine.")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }.navigationTitle("Reader Settings")
        }
    }
}

/* ============================================================
   Drawing (PencilKit) sheet
   ============================================================ */

struct DrawingSheet: View {
    @Binding var drawing: PKDrawing; var onDone: (PKDrawing) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var toolPicker = PKToolPicker(); @State private var localDrawing = PKDrawing()
    var body: some View {
        NavigationView {
            VStack { PencilCanvasView(drawing: $localDrawing, toolPicker: toolPicker).background(Color(UIColor.secondarySystemBackground)) }
            .navigationTitle("Drawing").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { drawing = localDrawing; onDone(localDrawing); dismiss() } }
            }
        }.onAppear { localDrawing = drawing }
    }
}

struct PencilCanvasView: UIViewRepresentable {
    @Binding var drawing: PKDrawing; var toolPicker: PKToolPicker
    class Coordinator: NSObject, PKCanvasViewDelegate { var parent: PencilCanvasView; init(_ p: PencilCanvasView) { parent = p }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { parent.drawing = canvasView.drawing } }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> PKCanvasView {
        let c = PKCanvasView(); c.delegate = context.coordinator; c.drawing = drawing
        c.backgroundColor = .white; c.isOpaque = true; c.becomeFirstResponder()
        toolPicker.setVisible(true, forFirstResponder: c); toolPicker.addObserver(c); return c
    }
    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        if canvas.drawing != drawing { canvas.drawing = drawing }
        toolPicker.setVisible(true, forFirstResponder: canvas)
    }
}

/* ============================================================
   AI Prompt sheet (placeholder)
   ============================================================ */

struct AIPromptSheet: View {
    @Binding var prompt: String; var onGenerate: (String) -> Void
    @Environment(\.dismiss) private var dismiss; @FocusState private var focused: Bool
    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                TextField("Describe the image you want", text: $prompt, axis: .vertical)
                    .textFieldStyle(.roundedBorder).padding().focused($focused)
                Spacer()
            }
            .navigationTitle("AI Image").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Generate") {
                    let t = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                    onGenerate(t.isEmpty ? "Untitled prompt" : t); dismiss()
                } }
            }
        }.onAppear { focused = true }
    }
}

/* ============================================================
   Share helpers
   ============================================================ */

struct ShareDoc: Identifiable { let id = UUID(); let url: URL }
struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: activityItems, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/* ============================================================
   Reader (annotated) view
   ============================================================ */

struct ChapterEditorView: View {
    @State var chapterTitle: String
    @State private var attributed: NSAttributedString
    var onUpdate: ((NSAttributedString) -> Void)? = nil

    init(title: String, initial: NSAttributedString, onUpdate: ((NSAttributedString)->Void)? = nil) {
        _chapterTitle = State(initialValue: title)
        _attributed = State(initialValue: initial)
        self.onUpdate = onUpdate
    }

    @State private var selection: NSRange = .init(location: 0, length: 0)
    @State private var showImagePicker = false
    @State private var showDrawingSheet = false
    @State private var canvasDrawing = PKDrawing()
    @State private var showAIPromptSheet = false
    @State private var aiPrompt: String = ""
    @State private var showReaderSettings = false
    @State private var readerSettings = ReaderSettings()
    @State private var shareDoc: ShareDoc?

    var body: some View {
        VStack(spacing: 0) {
            RichTextEditor(attributedText: $attributed, settings: readerSettings, onSelectionChange: { selection = $0 })
                .background(Color(readerSettings.theme.background))
            AnnotationToolbar(
                addImage: { showImagePicker = true },
                addSticker: { insertSticker("📌") },
                addDrawing: { showDrawingSheet = true },
                addAIImage: { showAIPromptSheet = true }
            )
            .padding()
        }
        .sheet(isPresented: $showImagePicker) { ImagePicker { image in insertImage(image) } }
        .sheet(isPresented: $showDrawingSheet) { DrawingSheet(drawing: $canvasDrawing) { saved in insertPencilDrawing(saved) } }
        .sheet(isPresented: $showAIPromptSheet) { AIPromptSheet(prompt: $aiPrompt) { final in insertImage(renderPromptImage(final)) } }
        .sheet(isPresented: $showReaderSettings) { ReaderSettingsSheet(settings: $readerSettings) }
        .sheet(item: $shareDoc) { doc in ActivityView(activityItems: [doc.url]) }
        .navigationTitle(chapterTitle)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button("Aa") { showReaderSettings = true }
                Button("Share") { shareEdition() }
            }
        }
        .onChangeCompat(of: attributed) { onUpdate?($0) }
    }

    private func insertImage(_ image: UIImage) {
        let maxWidth: CGFloat = 240
        let scale = min(1, maxWidth / max(image.size.width, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let attach = NSAttributedString.withImageAttachment(image, size: size)
        let spacer = NSAttributedString(string: "\n")
        let combined = spacer.mutableCopy() as! NSMutableAttributedString
        combined.append(attach); combined.append(NSAttributedString(string: "\n"))
        attributed = attributed.inserting(combined, at: selection.location)
    }
    private func insertSticker(_ text: String) {
        let sticker = NSAttributedString(string: " " + text + " ",
                                         attributes: [.font: UIFont.systemFont(ofSize: 28),
                                                      .foregroundColor: readerSettings.theme.text])
        attributed = attributed.inserting(sticker, at: selection.location)
    }
    private func insertPencilDrawing(_ drawing: PKDrawing) {
        var rect = drawing.bounds; if rect.isEmpty { rect = CGRect(x: 0, y: 0, width: 300, height: 200) }
        let maxWidth: CGFloat = 240; let scaleDown = min(1, maxWidth / max(rect.width, 1))
        let target = CGSize(width: rect.width * scaleDown, height: rect.height * scaleDown)
        let fmt = UIGraphicsImageRendererFormat(); fmt.opaque = true; fmt.scale = UIScreen.main.scale
        let img = UIGraphicsImageRenderer(size: target, format: fmt).image { ctx in
            readerSettings.theme.background.setFill(); ctx.fill(CGRect(origin: .zero, size: target))
            drawing.image(from: rect, scale: UIScreen.main.scale).draw(in: CGRect(origin: .zero, size: target))
        }
        insertImage(img)
    }
    private func renderPromptImage(_ text: String) -> UIImage {
        let size = CGSize(width: 300, height: 180)
        let r = UIGraphicsImageRenderer(size: size)
        return r.image { ctx in
            UIColor.systemGray5.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            let p = NSMutableParagraphStyle(); p.alignment = .center
            ("AI image" as NSString).draw(in: CGRect(x: 12, y: 12, width: size.width-24, height: 24),
                                          withAttributes: [.font: UIFont.systemFont(ofSize: 14, weight: .semibold),
                                                           .foregroundColor: UIColor.secondaryLabel,
                                                           .paragraphStyle: p])
            (text as NSString).draw(in: CGRect(x: 12, y: 44, width: size.width-24, height: size.height-56),
                                    withAttributes: [.font: UIFont.systemFont(ofSize: 16, weight: .medium),
                                                     .foregroundColor: UIColor.label,
                                                     .paragraphStyle: p])
        }
    }
    private func shareEdition() {
        guard let data = attributed.toRTF() else { return }
        let filename = "Chapter-\(chapterTitle.replacingOccurrences(of: " ", with: "_")).rtf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        try? data.write(to: url, options: .atomic)
        shareDoc = ShareDoc(url: url)
    }
}

/* ============================================================
   Image picker
   ============================================================ */

struct ImagePicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let vc = UIImagePickerController()
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }
    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var onPick: (UIImage) -> Void
        init(onPick: @escaping (UIImage) -> Void) { self.onPick = onPick }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            if let img = info[.originalImage] as? UIImage { onPick(img) }
            picker.dismiss(animated: true)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { picker.dismiss(animated: true) }
    }
}

/* ============================================================
   EPUB importer
   ============================================================ */

struct ImportedEpub {
    var title: String
    var author: String
    var attributed: NSAttributedString
    var cover: UIImage?
}

final class EpubImporter: NSObject {

    func importBook(from epubURL: URL) throws -> ImportedEpub {
        // 1) Unzip to a fresh temp folder
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("epub-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.removeItem(at: work)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        try FileManager.default.unzipItem(at: epubURL, to: work)

        // 2) Find OPF via container.xml
        let containerURL = work.appendingPathComponent("META-INF/container.xml")
        guard let containerData = try? Data(contentsOf: containerURL) else { throw NSError(domain: "EPUB", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing container.xml"]) }
        let rootPath = try parseContainer(containerData) // e.g., "OEBPS/content.opf"
        let opfURL = work.appendingPathComponent(rootPath)
        let opfDir = opfURL.deletingLastPathComponent()

        // 3) Parse OPF for metadata/manifest/spine
        guard let opfData = try? Data(contentsOf: opfURL) else { throw NSError(domain: "EPUB", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing OPF"]) }
        let opf = try parseOPF(opfData: opfData)

        // 4) Build attributed content by walking the spine
        let combined = NSMutableAttributedString()
        for idref in opf.spine {
            guard let href = opf.manifest[idref] else { continue }
            let htmlURL = opfDir.appendingPathComponent(href)
            guard let html = try? String(contentsOf: htmlURL, encoding: .utf8) else { continue }
            if let page = NSAttributedString.fromHTML(html, baseURL: htmlURL.deletingLastPathComponent()) {
                if combined.length > 0 { combined.append(NSAttributedString(string: "\n\n")) }
                combined.append(page)
            }
        }

        // 5) Cover (if any)
        var coverImage: UIImage? = nil
        if let coverHref = opf.coverHref {
            let coverURL = opfDir.appendingPathComponent(coverHref)
            if let data = try? Data(contentsOf: coverURL), let ui = UIImage(data: data) {
                coverImage = ui
            }
        }

        // 6) Metadata fallbacks
        let title = opf.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? opf.title! : epubURL.deletingPathExtension().lastPathComponent
        let author = opf.creator ?? "Unknown"

        return ImportedEpub(title: title, author: author, attributed: combined.length > 0 ? combined : NSAttributedString(string: title), cover: coverImage)
    }

    // MARK: - container.xml (OPF path)

    private func parseContainer(_ data: Data) throws -> String {
        final class ContainerDelegate: NSObject, XMLParserDelegate {
            var rootPath: String?
            func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String : String]) {
                if name.lowercased() == "rootfile", let fp = attributes["full-path"] {
                    rootPath = fp
                }
            }
        }
        let del = ContainerDelegate()
        let p = XMLParser(data: data)
        p.delegate = del
        guard p.parse(), let path = del.rootPath else {
            throw NSError(domain: "EPUB", code: 3, userInfo: [NSLocalizedDescriptionKey: "Invalid container.xml"])
        }
        return path
    }

    // MARK: - content.opf (metadata, manifest, spine)

    private struct OPF {
        var title: String?
        var creator: String?
        var manifest: [String: String] = [:]   // id -> href
        var spine: [String] = []               // ordered idrefs
        var coverHref: String? = nil
    }

    private func parseOPF(opfData: Data) throws -> OPF {
        final class OPFDelegate: NSObject, XMLParserDelegate {
            var opf = OPF()
            private var currentElement: String = ""
            private var currentValue: String = ""
            private var metaCoverItemID: String?

            func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String : String]) {
                currentElement = name.lowercased()
                currentValue = ""

                switch currentElement {
                case "item":
                    if let id = attributes["id"], let href = attributes["href"] {
                        opf.manifest[id] = href
                        if let props = attributes["properties"], props.contains("cover-image") {
                            opf.coverHref = href
                        }
                    }
                case "itemref":
                    if let idref = attributes["idref"] { opf.spine.append(idref) }
                case "meta":
                    if attributes["name"] == "cover", let cid = attributes["content"] {
                        metaCoverItemID = cid
                    }
                default: break
                }
            }

            func parser(_ parser: XMLParser, foundCharacters string: String) {
                currentValue.append(string)
            }

            func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName qName: String?) {
                let n = name.lowercased()
                if n.hasSuffix("title") { opf.title = (opf.title ?? "") + currentValue }
                if n.hasSuffix("creator") { opf.creator = (opf.creator ?? "") + currentValue }
                currentValue = ""
            }

            func parserDidEndDocument(_ parser: XMLParser) {
                if let id = metaCoverItemID, opf.coverHref == nil {
                    opf.coverHref = opf.manifest[id]
                }
            }
        }

        let del = OPFDelegate()
        let p = XMLParser(data: opfData)
        p.delegate = del
        guard p.parse() else {
            throw NSError(domain: "EPUB", code: 4, userInfo: [NSLocalizedDescriptionKey: "Invalid OPF"])
        }
        return del.opf
    }
}

/* ============================================================
   Library UI
   ============================================================ */

struct LibraryView: View {
    @EnvironmentObject var store: LibraryStore
    @State private var showImporter = false
    @State private var importError: String? = nil

    var body: some View {
        NavigationView {
            List {
                if store.books.isEmpty {
                    VStack(alignment: .center, spacing: 8) {
                        Image(systemName: "books.vertical").font(.largeTitle)
                        Text("Your library is empty").font(.headline)
                        Text("Tap Import or get a sample from Home.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 40)
                }
                ForEach(store.books) { book in
                    NavigationLink(destination: ReaderScreen(book: book)) {
                        HStack(spacing: 12) {
                            cover(for: book)
                                .resizable()
                                .frame(width: 48, height: 64)
                                .cornerRadius(6)
                                .shadow(radius: 1)
                            VStack(alignment: .leading) {
                                Text(book.title).font(.headline)
                                Text(book.author).font(.subheadline).foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .onDelete(perform: store.delete)
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Import") { showImporter = true }
                }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: importTypes,
                          allowsMultipleSelection: false) { result in
                handleImport(result)
            }
            .alert("Import failed",
                   isPresented: Binding(get: { importError != nil }, set: { _ in importError = nil })) {
                Button("OK", role: .cancel) {}
            } message: { Text(importError ?? "") }
        }
    }

    private var importTypes: [UTType] {
        var types: [UTType] = [.plainText, .rtf, .html]
        if let epub = UTType(filenameExtension: "epub") { types.append(epub) }
        return types
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let err):
            importError = err.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let ext = url.pathExtension.lowercased()
                var attributed: NSAttributedString?
                var title = url.deletingPathExtension().lastPathComponent
                var author = "Unknown"
                var cover: UIImage?

                if ext == "rtf" {
                    let data = try Data(contentsOf: url)
                    attributed = .fromRTF(data)
                } else if ext == "txt" {
                    let str = try String(contentsOf: url, encoding: .utf8)
                    let m = NSMutableAttributedString(string: str)
                    m.addAttribute(.font, value: UIFont.preferredFont(forTextStyle: .body),
                                   range: NSRange(location: 0, length: m.length))
                    attributed = m
                } else if ext == "html" || ext == "htm" {
                    let str = try String(contentsOf: url, encoding: .utf8)
                    attributed = .fromHTML(str, baseURL: url.deletingLastPathComponent())
                } else if ext == "epub" {
                    let imported = try EpubImporter().importBook(from: url)
                    attributed = imported.attributed
                    title = imported.title
                    author = imported.author
                    cover = imported.cover
                } else {
                    importError = "Unsupported type."
                    return
                }

                let attr = attributed ?? NSAttributedString(string: "Empty")
                let rtf = attr.toRTF() ?? Data()

                let coverImage = cover ?? CoverGenerator.solid(title: title, subtitle: "Imported", color: UIColor.systemTeal)
                let b64 = coverImage.pngData()?.base64EncodedString()

                let book = Book(title: title, author: author,
                                coverPNGBase64: b64,
                                rtfBase64: rtf.base64EncodedString(),
                                purchased: true)
                store.add(book)
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    private func cover(for book: Book) -> Image {
        if let b64 = book.coverPNGBase64,
           let data = Data(base64Encoded: b64),
           let ui = UIImage(data: data) {
            return Image(uiImage: ui)
        }
        return Image(systemName: "book.fill")
    }
}

/* ============================================================
   Reader screen wrapper
   ============================================================ */

struct ReaderScreen: View {
    @EnvironmentObject var store: LibraryStore
    var book: Book

    var body: some View {
        let attr = NSAttributedString.fromRTF(
            Data(base64Encoded: book.rtfBase64) ?? Data()
        ) ?? NSAttributedString(string: "")

        ChapterEditorView(title: book.title, initial: attr) { updated in
            var new = book
            new.rtfBase64 = (updated.toRTF() ?? Data()).base64EncodedString()
            store.update(new)
        }
    }
}

/* ============================================================
   Home (mock shop)
   ============================================================ */

struct HomeView: View {
    @EnvironmentObject var store: LibraryStore
    private let samples: [(String,String,UIColor)] = [
        ("Leaves of Grass", "Walt Whitman", UIColor.systemGreen),
        ("The Odyssey", "Homer", UIColor.systemOrange),
        ("Pride and Prejudice", "Jane Austen", UIColor.systemPurple)
    ]
    var body: some View {
        NavigationView {
            List {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, item in
                    let (title, author, color) = item
                    HStack {
                        Image(uiImage: CoverGenerator.solid(title: title, subtitle: author, color: color))
                            .resizable().frame(width: 48, height: 64).cornerRadius(6)
                        VStack(alignment: .leading) {
                            Text(title).font(.headline)
                            Text(author).font(.subheadline).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Get") { add(title: title, author: author, color: color) }
                            .buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("Bookshop")
        }
    }
    private func add(title: String, author: String, color: UIColor) {
        let html = "<h2>\(title)</h2><p>Thanks for trying the prototype. Replace this with real store content.</p>"
        let attr = NSAttributedString.fromHTML(html) ?? NSAttributedString(string: title)
        let rtf = attr.toRTF() ?? Data()
        let cover = CoverGenerator.solid(title: title, subtitle: author, color: color)
        let b64 = cover.pngData()?.base64EncodedString()
        let book = Book(title: title, author: author, coverPNGBase64: b64, rtfBase64: rtf.base64EncodedString(), purchased: true)
        store.add(book)
    }
}

/* ============================================================
   Profile
   ============================================================ */

struct ProfileView: View {
    @EnvironmentObject var store: LibraryStore
    var body: some View {
        NavigationView {
            List {
                Label("Books in library: \(store.books.count)", systemImage: "books.vertical")
                Label("Total words read: \(store.books.map{$0.wordsRead}.reduce(0,+))", systemImage: "chart.bar.xaxis")
                Label("Annotations ready: inline media supported", systemImage: "pencil.and.outline")
            }.navigationTitle("Profile")
        }
    }
}

/* ============================================================
   App
   ============================================================ */

struct ContentView: View {
    @StateObject var store = LibraryStore()
    var body: some View {
        TabView {
            HomeView().tabItem { Label("Home", systemImage: "house") }
            LibraryView().tabItem { Label("Library", systemImage: "books.vertical") }
            ProfileView().tabItem { Label("Profile", systemImage: "person") }
        }
        .environmentObject(store)
    }
}

@main
struct AnnotatedBooksApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}
