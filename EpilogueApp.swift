import SwiftUI
import UIKit
import PencilKit

// MARK: - RichTextEditor

struct RichTextEditor: UIViewRepresentable {
    @Binding var attributedText: NSAttributedString
    var onSelectionChange: ((NSRange) -> Void)?

    class Coordinator: NSObject, UITextViewDelegate {
        var parent: RichTextEditor
        init(_ parent: RichTextEditor) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            parent.attributedText = textView.attributedText
        }
        func textViewDidChangeSelection(_ textView: UITextView) {
            parent.onSelectionChange?(textView.selectedRange)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = true
        tv.isScrollEnabled = true
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear
        tv.adjustsFontForContentSizeCategory = true
        tv.allowsEditingTextAttributes = true
        tv.typingAttributes = [.font: UIFont.preferredFont(forTextStyle: .body)]
        tv.attributedText = attributedText
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if !uiView.attributedText.isEqual(to: attributedText) {
            uiView.attributedText = attributedText
        }
    }
}

// MARK: - NSAttributedString helpers

extension NSAttributedString {
    static func withImageAttachment(_ image: UIImage, size: CGSize? = nil) -> NSAttributedString {
        let att = NSTextAttachment()
        att.image = image
        if let size = size { att.bounds = CGRect(origin: .zero, size: size) }
        return NSAttributedString(attachment: att)
    }

    func inserting(_ other: NSAttributedString, at location: Int) -> NSAttributedString {
        let m = NSMutableAttributedString(attributedString: self)
        m.insert(other, at: max(0, min(location, length)))
        return m
    }
}

// MARK: - Toolbar

struct AnnotationToolbar: View {
    var addImage: () -> Void
    var addSticker: () -> Void
    var addDrawing: () -> Void
    var addAIImage: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button("Image", action: addImage)
            Button("Sticker", action: addSticker)
            Button("Drawing", action: addDrawing)
            Button("AI Img", action: addAIImage)
        }
        .padding(8)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
    }
}

// MARK: - Main Editor View

struct ChapterEditorView: View {
    @State var chapter: Chapter

    @State private var attributed: NSAttributedString = {
        let s = NSMutableAttributedString(string: "Double-tap anywhere to add media. This is a prototype showing real inline image attachments. Text will wrap around them naturally.")
        s.addAttribute(.font, value: UIFont.preferredFont(forTextStyle: .body), range: NSRange(location: 0, length: s.length))
        return s
    }()

    @State private var selection: NSRange = .init(location: 0, length: 0)
    @State private var showImagePicker = false

    // Drawing
    @State private var showDrawingSheet = false
    @State private var canvasDrawing = PKDrawing()

    // AI
    @State private var showAIPromptSheet = false
    @State private var aiPrompt: String = ""

    var body: some View {
        VStack(spacing: 0) {
            RichTextEditor(attributedText: $attributed, onSelectionChange: { selection = $0 })
                .padding()
                .background(Color(UIColor.systemBackground))
                .onTapGesture(count: 2) { showImagePicker = true }

            AnnotationToolbar(
                addImage: { showImagePicker = true },
                addSticker: { insertSticker("📌") },
                addDrawing: { showDrawingSheet = true },   // ✅ opens PencilKit sheet
                addAIImage: { showAIPromptSheet = true }
            )
            .padding()
        }
        .sheet(isPresented: $showImagePicker) {
            ImagePicker { image in insertImage(image) }
        }
        .sheet(isPresented: $showDrawingSheet) {
            DrawingSheet(drawing: $canvasDrawing) { saved in insertPencilDrawing(saved) }
        }
        .sheet(isPresented: $showAIPromptSheet) {
            AIPromptSheet(prompt: $aiPrompt) { finalPrompt in
                // Placeholder render; replace with real API later
                let img = renderPromptImage(finalPrompt)
                insertImage(img)
            }
        }
        .navigationTitle(chapter.title)
    }

    private func insertImage(_ image: UIImage) {
        let maxWidth: CGFloat = 240
        let scale = min(1, maxWidth / max(image.size.width, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let attach = NSAttributedString.withImageAttachment(image, size: size)
        let spacer = NSAttributedString(string: "\n")
        let combined = spacer.mutableCopy() as! NSMutableAttributedString
        combined.append(attach)
        combined.append(NSAttributedString(string: "\n"))
        attributed = attributed.inserting(combined, at: selection.location)
    }

    private func insertSticker(_ text: String) {
        let sticker = NSAttributedString(string: " " + text + " ", attributes: [.font: UIFont.systemFont(ofSize: 28)])
        attributed = attributed.inserting(sticker, at: selection.location)
    }

    private func insertPencilDrawing(_ drawing: PKDrawing) {
        // 1) Get a safe rect for the drawing
        var rect = drawing.bounds
        if rect.isEmpty { rect = CGRect(x: 0, y: 0, width: 300, height: 200) }

        // 2) Decide the final displayed width inside the text
        let maxWidth: CGFloat = 240
        let scaleDown = min(1, maxWidth / max(rect.width, 1))
        let targetSize = CGSize(width: rect.width * scaleDown, height: rect.height * scaleDown)

        // 3) Render onto an opaque background so it is visible in UITextView
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = UIScreen.main.scale

        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let image = renderer.image { ctx in
            // Background
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: targetSize))

            // Draw the PKDrawing image into our target rect
            let fullImg = drawing.image(from: rect, scale: UIScreen.main.scale)
            fullImg.draw(in: CGRect(origin: .zero, size: targetSize))
        }

        // 4) Insert as an attachment with explicit bounds
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = CGRect(origin: .zero, size: targetSize)

        let m = NSMutableAttributedString(attributedString: attributed)
        let insertAt = max(0, min(selection.location, m.length))
        m.insert(NSAttributedString(string: "\n"), at: insertAt)
        m.insert(NSAttributedString(attachment: attachment), at: insertAt + 1)
        m.insert(NSAttributedString(string: "\n"), at: insertAt + 2)
        attributed = m
    }



    private func renderPromptImage(_ text: String) -> UIImage {
        let size = CGSize(width: 300, height: 180)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor.systemGray5.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16, weight: .medium),
                .foregroundColor: UIColor.label,
                .paragraphStyle: paragraph
            ]
            let inset = CGRect(x: 12, y: 12, width: size.width - 24, height: size.height - 24)
            let title = "AI image"
            (title as NSString).draw(in: inset.offsetBy(dx: 0, dy: 8), withAttributes: [
                .font: UIFont.systemFont(ofSize: 14, weight: .semibold),
                .foregroundColor: UIColor.secondaryLabel,
                .paragraphStyle: paragraph
            ])
            (text as NSString).draw(in: inset.offsetBy(dx: 0, dy: 40), withAttributes: attrs)
        }
    }
}

// MARK: - Image Picker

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

// MARK: - Drawing Sheet + PencilCanvas

struct DrawingSheet: View {
    @Binding var drawing: PKDrawing
    var onDone: (PKDrawing) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var toolPicker = PKToolPicker()
    @State private var localDrawing = PKDrawing()

    var body: some View {
        NavigationView {
            VStack {
                PencilCanvasView(drawing: $localDrawing, toolPicker: toolPicker)
                    .background(Color(UIColor.secondarySystemBackground))
            }
            .navigationTitle("Drawing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        drawing = localDrawing
                        onDone(localDrawing)   // 👈 make sure this line exists
                        dismiss()
                    }
                }
            }
        }
        .onAppear { localDrawing = drawing }
    }
}


struct PencilCanvasView: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    var toolPicker: PKToolPicker

    // Coordinator pushes live strokes back into the @Binding
    class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: PencilCanvasView
        init(_ parent: PencilCanvasView) { self.parent = parent }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            parent.drawing = canvasView.drawing
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.delegate = context.coordinator
        canvas.drawing = drawing
        canvas.alwaysBounceVertical = false
        canvas.backgroundColor = .white
        canvas.isOpaque = true
        canvas.becomeFirstResponder()

        toolPicker.setVisible(true, forFirstResponder: canvas)
        toolPicker.addObserver(canvas)
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        if canvas.drawing != drawing {
            canvas.drawing = drawing
        }
        // keep the tool picker visible after updates
        toolPicker.setVisible(true, forFirstResponder: canvas)
    }
}


// MARK: - AI Prompt Sheet

struct AIPromptSheet: View {
    @Binding var prompt: String
    var onGenerate: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                TextField("Describe the image you want", text: $prompt, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .padding()
                    .focused($focused)
                Spacer()
            }
            .navigationTitle("AI Image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Generate") {
                        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                        onGenerate(trimmed.isEmpty ? "Untitled prompt" : trimmed)
                        dismiss()
                    }
                }
            }
        }
        .onAppear { focused = true }
    }
}

// MARK: - Models

struct Chapter: Identifiable, Codable {
    var id: UUID = .init()
    var title: String
    var attributedRTF: Data = Data()
}

// MARK: - App

struct ContentView: View {
    @State private var chapter = Chapter(title: "Chapter 1")
    var body: some View {
        NavigationView {
            ChapterEditorView(chapter: chapter)
        }
    }
}

@main
struct AnnotatedBooksApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

extension UIImage {
    static func renderer(size: CGSize, _ draw: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let r = UIGraphicsImageRenderer(size: size)
        return r.image(actions: draw)
    }
}
