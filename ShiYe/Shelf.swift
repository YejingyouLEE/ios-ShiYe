import SwiftUI
import PDFKit

enum Palette {
    static let pine = Color(red:0.07,green:0.35,blue:0.31)
    static let ink = Color(red:0.1,green:0.22,blue:0.21)
    static let paper = Color(red:0.98,green:0.977,blue:0.96)
    static let mist = Color(red:0.89,green:0.93,blue:0.90)
    static let desk = Color(red:0.89,green:0.90,blue:0.88)
    static let subtle = Color(red:0.37,green:0.44,blue:0.42)
    static let colors = [mist,Color(red:0.96,green:0.92,blue:0.85),Color(red:0.89,green:0.92,blue:0.94),
                         Color(red:0.93,green:0.90,blue:0.87),Color(red:0.91,green:0.92,blue:0.86)]
}
struct Bookshelf: View {
    @EnvironmentObject var library: Library
    @State private var query = ""
    @State private var removal: Volume?
    @State private var showTips = false
    var result: [Volume] {
        let s=query.trimmingCharacters(in:.whitespacesAndNewlines)
        return library.books.filter { s.isEmpty || $0.title.localizedCaseInsensitiveContains(s) }
    }
    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 610
            let pad: CGFloat = compact ? 20 : 42
            ZStack {
                Palette.paper.ignoresSafeArea()
                if library.books.isEmpty {
                    empty(proxy.size)
                } else {
                    VStack(spacing:0) {
                        HStack(spacing:10) {
                            if !compact { Image("Book").resizable().scaledToFit().frame(width:82) }
                            Text("我的书架").font(.system(size:compact ? 25 : 30,weight:.bold,design:.serif))
                            Text("\(library.books.count) 本").font(.subheadline).foregroundStyle(Palette.subtle)
                            Spacer(minLength:2)
                            Button { library.choose() } label: {
                                Label("添加 PDF",systemImage:"plus").font(.subheadline.weight(.semibold))
                                    .padding(.horizontal,15).frame(height:44).background(Palette.pine,in:Capsule()).foregroundStyle(.white)
                            }
                        }.padding(.top,16)
                        HStack {
                            Image(systemName:"magnifyingglass")
                            TextField("搜索书名",text:$query).foregroundStyle(Palette.ink).submitLabel(.search)
                            if !query.isEmpty { Button { query="" } label: { Image(systemName:"xmark.circle.fill") } }
                        }
                        .foregroundStyle(Palette.subtle).padding(.horizontal,15).frame(height:43)
                        .background(Palette.ink.opacity(0.055),in:RoundedRectangle(cornerRadius:13)).padding(.vertical,18)
                        if result.isEmpty { Spacer(); Text("没有匹配的书名").foregroundStyle(Palette.subtle); Spacer() }
                        else {
                            ScrollView {
                                let gap: CGFloat = compact ? 16 : 24
                                LazyVGrid(columns:[GridItem(.adaptive(minimum:compact ? (proxy.size.width < 375 ? 122:145) : 175),spacing:gap,alignment:.top)],spacing:24) {
                                    ForEach(result) { item in
                                        Cover(item:item, remove:{ removal=item })
                                    }
                                }.padding(.vertical,6)
                            }.scrollDismissesKeyboard(.immediately)
                        }
                    }
                    .padding(.horizontal,pad)
                }
            }
            .foregroundStyle(Palette.ink)
        }
        .alert("从书架移除？",isPresented:Binding(get:{removal != nil},set:{if !$0 {removal=nil}}),presenting:removal) { item in
            Button("移除",role:.destructive) { library.remove(item) }
            Button("取消",role:.cancel) {}
        } message: { item in Text("移除《\(item.title)》会清除它的进度和书签，原 PDF 仍会保留。") }
        .sheet(isPresented:$showTips) { Tips() }
    }
    @ViewBuilder func empty(_ size:CGSize) -> some View {
        let short = size.height<490
        VStack(spacing:0) {
            Spacer(minLength:5)
            Image("Book").resizable().scaledToFit()
                .frame(width:min(short ? 180 : 365,size.width*0.72,size.height*0.5)).accessibilityHidden(true)
            Text("拾页").font(.custom("SongtiSC-Bold",size:short ? 30 : 42)).tracking(6).padding(.top,short ? 0:10)
            Button { library.choose() } label: {
                Label("打开 PDF",systemImage:"folder").font(.headline)
                    .frame(width:210,height:52).background(Palette.pine,in:RoundedRectangle(cornerRadius:15)).foregroundStyle(.white)
            }.padding(.top,short ? 16:34)
            Text("可多选，保留原文件位置").font(.subheadline).foregroundStyle(Palette.subtle).padding(.top,12)
            Spacer(minLength:8)
            Button { showTips=true } label: { Label("阅读手势",systemImage:"hand.tap").font(.subheadline).frame(height:44) }
                .padding(.bottom,short ? 0 : 14)
        }.frame(maxWidth:.infinity)
    }
}

struct Cover: View {
    let item: Volume
    let remove: ()->Void
    @EnvironmentObject var library: Library
    @State private var image: UIImage?
    @State private var unavailable=false
    var body: some View {
        VStack(spacing:0) {
            Button { library.open(item) } label: {
                RoundedRectangle(cornerRadius:15).fill(Palette.colors[Int(item.id.uuid.0)%Palette.colors.count])
                    .aspectRatio(0.91,contentMode:.fit)
                    .overlay {
                        if let image {
                            Image(uiImage:image).resizable().scaledToFit().background(Color.white)
                                .shadow(color:.black.opacity(0.19),radius:5,y:3).padding(15)
                        } else {
                            Image(systemName:unavailable ? "folder.badge.questionmark" : (item.total == 0 ? "lock" : "book.closed"))
                                .font(.title).foregroundStyle(Palette.pine)
                        }
                    }
            }.buttonStyle(.plain).accessibilityLabel("打开\(item.title)")
            HStack(spacing:1) {
                Button { library.open(item) } label: {
                    Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle).frame(maxWidth:.infinity,alignment:.leading)
                }.buttonStyle(.plain)
                Menu {
                    Button { library.open(item) } label: { Label("打开阅读",systemImage:"book") }
                    Button { library.choose(item) } label: { Label("重新定位 PDF",systemImage:"folder") }
                    Button(role:.destructive,action:remove) { Label("从书架移除",systemImage:"minus.circle") }
                } label: { Image(systemName:"ellipsis").frame(width:34,height:40).contentShape(Rectangle()) }
            }
            Text(unavailable ? "请重新定位文件" : item.total == 0 ? "需要密码" : item.started ? "第 \(item.page) 页 / 共 \(item.total) 页" : "未读 · 共 \(item.total) 页")
                .lineLimit(1).font(.caption).foregroundStyle(Palette.subtle).frame(maxWidth:.infinity,alignment:.leading)
            ProgressView(value:item.started ? min(1,Double(item.page)/Double(max(1,item.total))):0)
                .tint(Palette.pine).padding(.top,8)
        }
        .task(id:item.path) {
            let v=item
            let result = await Task.detached(priority:.utility) { ()->UIImage? in
                autoreleasepool {
                    guard let url=try? v.resolve() else { return nil }
                    let scope=FileAccess(url)
                    defer { withExtendedLifetime(scope) {} }
                    guard let d=scope.document(), !d.isLocked else { return nil }
                    return d.page(at:0)?.thumbnail(of:CGSize(width:185,height:224),for:.cropBox)
                }
            }.value
            guard !Task.isCancelled else { return }
            image=result
            unavailable = result == nil && v.total>0
        }
    }
}

struct Tips: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("翻页和缩放") {
                    Label("左右轻扫，或轻点页面两侧翻页。",systemImage:"hand.draw")
                    Label("轻点中间，收起或显示工具栏。",systemImage:"hand.tap")
                    Label("双指缩放，双击恢复整页。",systemImage:"arrow.up.left.and.arrow.down.right")
                }
                Section("跳页和双页") {
                    Label("点底部页码输入数字，或拖动进度条。",systemImage:"number")
                    Label("自动模式下，宽屏显示两页。封面错位时，在右上角菜单里打开「封面单独显示」。",systemImage:"book")
                    Label("外接键盘支持方向键、数字加回车和 ⌘J。",systemImage:"keyboard")
                }
                Section("管理书架") {
                    Text("先把书保存到「文件」，再从这里选取。书架只记录文件位置，进度和书签保存在当前设备。换了位置可通过书名旁的菜单重新定位。")
                }
            }.navigationTitle("阅读手势").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { dismiss() } } }
        }.tint(Palette.pine)
    }
}
