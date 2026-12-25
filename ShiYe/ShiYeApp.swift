import SwiftUI
import PDFKit

@main
struct ShiYeApp: App {
    @StateObject private var library = Library()
    @State private var password = ""
    var body: some Scene {
        WindowGroup {
            ZStack {
                if let reading = library.session {
                    ReaderView(model:reading) { library.session = nil }.id(reading.book.id)
                } else {
                    Bookshelf()
                }
                if library.busy {
                    Color.black.opacity(0.1).ignoresSafeArea()
                    ProgressView("正在打开").padding(24).background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))
                }
            }
            .environmentObject(library)
            .tint(Palette.pine)
            .preferredColorScheme(.light)
            .sheet(isPresented:$library.picker) {
                ChoosePDF(multiple:library.replace == nil) { urls in
                    library.picker = false
                    let old = library.replace
                    library.replace = nil
                    library.add(urls,replacing:old)
                }.ignoresSafeArea()
            }
            .alert(item:$library.note) { item in
                Alert(title:Text("拾页"),message:Text(item.message),dismissButton:.default(Text("知道了")))
            }
            .alert("重新定位 PDF",isPresented:Binding(get:{ library.missing != nil },set:{ if !$0 { library.missing = nil } }),presenting:library.missing) { lost in
                Button("重新选择") { library.choose(lost) }
                Button("取消",role:.cancel) {}
            } message: { lost in
                Text("无法访问《\(lost.title)》。请重新选择原文件，进度和书签会保留。")
            }
            .alert(library.passwordHint,isPresented:$library.passwordPrompt) {
                SecureField("密码",text:$password)
                Button("打开") { library.unlock(password); password = "" }
                Button("取消",role:.cancel) { password = ""; library.dismissPassword() }
            }
            .onOpenURL { url in
                if url.isFileURL { library.session = nil; library.add([url]) }
            }
        }
    }
}
