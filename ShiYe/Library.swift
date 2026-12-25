import Foundation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

enum LayoutChoice: String, Codable, CaseIterable {
    case auto = "自动", single = "单页", pair = "双页"
    func facing(_ size: CGSize) -> Bool {
        switch self {
        case .auto: return size.width >= 680 && size.width > size.height * 1.08
        case .single: return false
        case .pair: return true
        }
    }
}

struct Volume: Identifiable, Codable {
    var id = UUID()
    var title: String
    var path: String
    var access: Data
    var total: Int
    var page = 1
    var started = false
    var mode = LayoutChoice.auto
    var cover = false
    var marks: [Int] = []

    func spread(_ facing: Bool, at requested: Int? = nil) -> ClosedRange<Int> {
        let n = max(1, min(requested ?? page, max(1, total)))
        if !facing || (cover && n == 1) { return n...n }
        let a = n - (n - (cover ? 2 : 1)) % 2
        return a...min(a+1, max(1,total))
    }
    func resolve() throws -> URL {
        var stale = false
        return try URL(resolvingBookmarkData: access, options: [.withoutUI],
                       relativeTo: nil, bookmarkDataIsStale: &stale)
    }
}

// Hold the permission for as long as PDFKit may still need to read the file.
final class FileAccess {
    let url: URL
    private let active: Bool
    init(_ url: URL) {
        self.url = url
        active = url.startAccessingSecurityScopedResource()
    }
    deinit { if active { url.stopAccessingSecurityScopedResource() } }
    func data() throws -> Data {
        try url.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
    }
    func document() -> PDFDocument? {
        var result: PDFDocument?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [.withoutChanges], error: &error) { target in
            result = PDFDocument(url: target)
        }
        return result
    }
}

final class Opened {
    let access: FileAccess
    let document: PDFDocument
    let volume: Volume
    init?(_ item: Volume) {
        guard let url = try? item.resolve() else { return nil }
        let scope = FileAccess(url)
        guard let d = scope.document(), d.isLocked || d.pageCount > 0 else { return nil }
        access = scope
        document = d
        volume = item
    }
}

struct Note: Identifiable {
    let id = UUID()
    let message: String
    init(_ message: String) { self.message = message }
}

@MainActor
final class Library: ObservableObject {
    @Published var books: [Volume] = []
    @Published var session: Reading?
    @Published var busy = false
    @Published var note: Note?
    @Published var picker = false
    @Published var replace: Volume?
    @Published var missing: Volume?
    @Published var passwordPrompt = false
    @Published var passwordHint = "请输入文档密码"
    private var locked: Opened?
    private let indexURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        indexURL = base.appendingPathComponent("books.json")
        do {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: indexURL.path) {
                books = try JSONDecoder().decode([Volume].self, from: Data(contentsOf: indexURL))
            }
        } catch { note = Note("读取书架记录失败，请检查设备的可用空间。") }
    }
    func save() {
        do {
            try JSONEncoder().encode(books).write(to: indexURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { note = Note("书架保存失败，请检查设备的可用空间。") }
    }
    func update(_ item: Volume) {
        if let i = books.firstIndex(where: { $0.id == item.id }) { books[i] = item }
        save()
    }
    func choose(_ old: Volume? = nil) { replace = old; picker = true }
    func remove(_ item: Volume) {
        books.removeAll { $0.id == item.id }
        save()
    }
    func add(_ urls: [URL], replacing old: Volume? = nil) {
        guard !busy, !urls.isEmpty else { return }
        busy = true
        Task {
            let imported = await Task.detached(priority: .userInitiated) {
                urls.compactMap { url -> Volume? in
                    autoreleasepool {
                        let scope = FileAccess(url)
                        guard let d = scope.document(), d.isLocked || d.pageCount > 0,
                              let key = try? scope.data() else { return nil }
                        return Volume(title:url.deletingPathExtension().lastPathComponent,
                                      path:url.standardizedFileURL.path, access:key, total:d.isLocked ? 0 : d.pageCount)
                    }
                }
            }.value
            busy = false
            guard !imported.isEmpty else {
                note = Note("无法打开所选文件。请先在「文件」中确认 PDF 已下载且能正常打开，再重新选择。")
                return
            }
            if var old, let new = imported.first {
                guard !books.contains(where: { $0.id != old.id && $0.path == new.path }) else {
                    note = Note("这本书已在书架中，请重新选择原文件。")
                    return
                }
                old.path = new.path
                old.access = new.access
                old.title = new.title
                old.total = new.total
                update(old)
                open(old)
                return
            }
            var additions: [Volume] = []
            for file in imported {
                if let i = books.firstIndex(where: { $0.path == file.path }) {
                    books[i].access = file.access
                    books[i].total = file.total
                } else if !additions.contains(where: { $0.path == file.path }) {
                    additions.append(file)
                }
            }
            books.insert(contentsOf: additions, at: 0)
            save()
            if urls.count == 1, let item = books.first(where: { $0.path == imported[0].path }) { open(item) }
            if urls.count > imported.count { note = Note("有 \(urls.count-imported.count) 个文件无法读取，其他书已加入书架。") }
        }
    }
    func open(_ item: Volume) {
        guard !busy else { return }
        busy = true
        Task {
            let file = await Task.detached(priority:.userInitiated) { Opened(item) }.value
            busy = false
            guard let file else { missing = item; return }
            if file.document.isLocked {
                locked = file
                passwordHint = "请输入文档密码"
                passwordPrompt = true
            } else { start(file) }
        }
    }
    func unlock(_ password: String) {
        guard let file = locked else { return }
        if file.document.unlock(withPassword: password) {
            locked = nil
            start(file)
        } else {
            passwordHint = "密码有误，请重试"
            Task { try? await Task.sleep(nanoseconds:300_000_000); passwordPrompt = true }
        }
    }
    func dismissPassword() { locked = nil }
    private func start(_ file: Opened) {
        guard file.document.pageCount > 0 else { note = Note("这本 PDF 没有可阅读的页面。"); return }
        var v = file.volume
        v.total = file.document.pageCount
        v.started = true
        v.page = min(max(1,v.page),v.total)
        v.marks.removeAll { $0 < 1 || $0 > v.total }
        v.path = file.access.url.standardizedFileURL.path
        if let key = try? file.access.data() { v.access = key }
        books.removeAll { $0.id == v.id }
        books.insert(v,at:0)
        save()
        session = Reading(v,file:file) { [weak self] in self?.update($0) }
    }
}

// The document picker opens the original URL. It does not make a copy in the app.
struct ChoosePDF: UIViewControllerRepresentable {
    let multiple: Bool
    let finish: ([URL]) -> Void
    class Handler: NSObject, UIDocumentPickerDelegate {
        let finish: ([URL]) -> Void
        init(_ finish: @escaping ([URL])-> Void) { self.finish = finish }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish([]) }
    }
    func makeCoordinator() -> Handler { Handler(finish) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes:[.pdf],asCopy:false)
        picker.allowsMultipleSelection = multiple
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
}
