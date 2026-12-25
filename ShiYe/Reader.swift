import SwiftUI
import PDFKit

struct ReaderView: View {
    @ObservedObject var model: Reading
    let close: () -> Void
    @State private var slider: Double?
    @State private var toc = false
    @State private var help = false
    @State private var searching = false
    @State private var phrase = ""
    @FocusState private var queryFocus: Bool
    var body: some View {
        GeometryReader { proxy in
            let facing=model.book.mode.facing(proxy.size)
            let narrow=proxy.size.width < 520
            let short=proxy.size.height < 490
            let span=model.book.spread(facing)
            ZStack {
                Palette.desk.ignoresSafeArea()
                VStack(spacing:0) {
                    if !model.focus {
                        header(facing,narrow:narrow)
                        if searching { searchBar(facing) }
                    }
                    PageDisplay(model:model,facing:facing).frame(maxWidth:.infinity,maxHeight:.infinity)
                        .clipped()
                        .overlay(alignment:.bottom) {
                            if !model.notice.isEmpty && slider == nil {
                                Text(model.notice).font(.subheadline.weight(.medium)).padding(.horizontal,16).padding(.vertical,9)
                                    .foregroundStyle(.white).background(Palette.ink.opacity(0.94),in:Capsule()).padding(.bottom,14)
                                    .allowsHitTesting(false)
                            }
                        }
                    if !model.focus { footer(facing,span:span,short:short) }
                }
                .foregroundStyle(Palette.ink)
            }
            .sheet(isPresented:$model.jumpVisible) {
                Jump(model:model,facing:facing).presentationDetents([.height(226)]).presentationDragIndicator(.visible)
            }
            .sheet(isPresented:$toc) { IndexView(model:model,facing:facing) }
            .sheet(isPresented:$help) { Tips() }
        }.statusBarHidden(model.focus)
    }

    func header(_ facing:Bool,narrow:Bool)->some View {
        HStack(spacing:0) {
            Button(action:close) {
                HStack(spacing:5) {
                    Image(systemName:"chevron.left").font(.body.weight(.semibold))
                    if !narrow { Text("书架").font(.subheadline) }
                }.frame(minWidth:44,minHeight:44)
            }.accessibilityLabel("返回书架")
            Text(model.book.title).lineLimit(1).truncationMode(.middle)
                .font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,alignment:narrow ? .leading : .center).padding(.horizontal,6)
            Button { model.mark(facing) } label: {
                Image(systemName:model.book.marks.contains(where:model.book.spread(facing).contains) ? "bookmark.fill":"bookmark")
                    .frame(width:44,height:44)
            }.accessibilityLabel("书签")
            Menu {
                Picker("版式",selection:Binding(get:{model.book.mode},set:{model.changeMode($0)})) {
                    ForEach(LayoutChoice.allCases,id:\.self) { mode in
                        Label(mode.rawValue,systemImage:mode == .pair ? "book" : mode == .single ? "rectangle.portrait" : "rectangle.2.swap").tag(mode)
                    }
                }
                Toggle(isOn:Binding(get:{model.book.cover},set:{_ in model.cover()})) {
                    Label("封面单独显示",systemImage:"book.closed")
                }
                Divider()
                Button { model.fitID+=1 } label: { Label("恢复整页",systemImage:"arrow.down.right.and.arrow.up.left") }
                Button { toc=true } label: { Label("目录和书签",systemImage:"list.bullet") }
                Button { searching=true; queryFocus=true } label: { Label("查找文字",systemImage:"magnifyingglass") }
                Button { model.focus=true } label: { Label("专注阅读",systemImage:"viewfinder") }
                Button { help=true } label: { Label("阅读手势",systemImage:"hand.tap") }
            } label: { Image(systemName:"ellipsis.circle").font(.title3).frame(width:44,height:44) }
            .accessibilityLabel("阅读设置")
        }
        .padding(.horizontal,narrow ? 4:14)
        .background(Palette.paper)
    }

    func searchBar(_ facing:Bool)->some View {
        HStack(spacing:8) {
            TextField("在书中查找",text:$phrase).textFieldStyle(.roundedBorder).focused($queryFocus)
                .submitLabel(.search).onSubmit { queryFocus=false; model.find(phrase,backwards:false,facing:facing) }
            ForEach([true,false],id:\.self) { backwards in
                Button { queryFocus=false; model.find(phrase,backwards:backwards,facing:facing) } label: {
                    Image(systemName:backwards ? "chevron.up":"chevron.down").frame(width:34,height:44)
                }
            }
            Button("完成") { queryFocus=false; searching=false; model.selection=nil }
        }.padding(.horizontal,12).background(Palette.paper)
    }

    func footer(_ facing:Bool,span:ClosedRange<Int>,short:Bool)->some View {
        let total=model.book.total
        let page=slider.map { String(Int($0)) } ?? (span.count==1 ? "\(span.lowerBound)" : "\(span.lowerBound) – \(span.upperBound)")
        let control = HStack(spacing:0) {
            Button { model.back(facing) } label: { Image(systemName:"arrow.uturn.backward").frame(width:44,height:44) }
                .disabled(model.backStack.isEmpty).opacity(model.backStack.isEmpty ? 0.3:1).accessibilityLabel("返回跳页前的位置")
            Spacer(minLength:0)
            Button { model.turn(-1,facing:facing) } label: { Image(systemName:"chevron.left").frame(width:44,height:44) }
                .disabled(span.lowerBound==1).opacity(span.lowerBound==1 ? 0.3:1).accessibilityLabel("上一屏")
            Button { model.showJump() } label: {
                HStack(spacing:6) {
                    Text(page).fontWeight(.semibold).foregroundStyle(Palette.pine)
                    Text("/ \(total)").foregroundStyle(Palette.subtle)
                }.font(.subheadline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal,14).frame(minWidth:98,minHeight:34)
                    .background(Palette.mist,in:RoundedRectangle(cornerRadius:11)).frame(height:44)
            }.accessibilityLabel("当前第 \(page) 页，共 \(total) 页，点按跳页")
            Button { model.turn(1,facing:facing) } label: { Image(systemName:"chevron.right").frame(width:44,height:44) }
                .disabled(span.upperBound==total).opacity(span.upperBound==total ? 0.3:1).accessibilityLabel("下一屏")
            Spacer(minLength:0)
            Button { model.changeMode(facing ? .single:.pair) } label: {
                Image(systemName:facing ? "book" : "rectangle.portrait").frame(width:44,height:44)
            }.accessibilityLabel(facing ? "切换至单页":"切换至双页")
        }
        let line=Slider(value:Binding(get:{slider ?? Double(model.book.page)},set:{slider=$0}),in:1...Double(max(2,total)),step:1) { editing in
            if !editing,let n=slider { slider=nil; model.go(Int(n),facing:facing) }
        }.disabled(total<=1).accessibilityLabel("阅读进度").padding(.horizontal,14)
        return Group {
            if short { HStack { control.frame(maxWidth:355); line } }
            else { VStack(spacing:0) { line.frame(height:32); control } }
        }
        .padding(.horizontal,9)
        .background(Palette.paper)
    }
}

struct Jump: View {
    @ObservedObject var model: Reading
    let facing: Bool
    @FocusState private var typing: Bool
    var valid:Bool { if let n=Int(model.number) { return (1...model.book.total).contains(n) }; return false }
    func submit() {
        if valid, let n=Int(model.number) { model.jumpVisible=false; model.go(n,facing:facing) }
    }
    var body: some View {
        VStack(spacing:16) {
            HStack {
                Button("取消") { model.jumpVisible=false }
                Spacer()
                Text("跳到指定页").font(.headline)
                Spacer()
                Button("跳转",action:submit).disabled(!valid).fontWeight(.semibold)
            }
            HStack {
                TextField("页码",text:$model.number).focused($typing).multilineTextAlignment(.center)
                    .font(.title2.monospacedDigit()).keyboardType(.numberPad).onSubmit(submit)
                    .frame(width:128,height:51).background(Palette.mist,in:RoundedRectangle(cornerRadius:12))
                Text("/  \(model.book.total) 页").foregroundStyle(Palette.subtle)
            }
            Text(valid || model.number.isEmpty ? "按 PDF 页码跳转，封面算第 1 页" : "请输入 1 到 \(model.book.total) 之间的页码")
                .font(.footnote).foregroundStyle(valid || model.number.isEmpty ? Palette.subtle : Color.red)
        }.padding(24).onAppear { typing=true }
    }
}

struct IndexView: View {
    @ObservedObject var model: Reading
    let facing: Bool
    @Environment(\.dismiss) private var dismiss
    struct Entry: Identifiable {
        let id=UUID()
        let name:String
        let n:Int
        let depth:Int
    }
    @State private var entries:[Entry]=[]
    func load() {
        guard let root=model.doc.outlineRoot else { return }
        var list:[Entry]=[]
        func walk(_ parent:PDFOutline,_ level:Int) {
            guard level<16 else { return }
            for i in 0..<parent.numberOfChildren {
                guard let node=parent.child(at:i), list.count<5000 else { break }
                if let page=(node.destination ?? (node.action as? PDFActionGoTo)?.destination)?.page,
                   page.document === model.doc {
                    list.append(Entry(name:node.label ?? "章节",n:model.doc.index(for:page)+1,depth:level))
                }
                if node.numberOfChildren>0 { walk(node,level+1) }
            }
        }
        walk(root,0)
        entries=list
    }
    var body: some View {
        NavigationStack {
            List {
                Section("我的书签") {
                    if model.book.marks.isEmpty { Text("点阅读界面右上角的书签即可收藏。").foregroundStyle(.secondary) }
                    ForEach(model.book.marks,id:\.self) { n in
                        Button { model.go(n,facing:facing); dismiss() } label: { Label("第 \(n) 页",systemImage:"bookmark.fill") }
                    }
                }
                Section("目录") {
                    if entries.isEmpty { Text("这份 PDF 没有内置目录").foregroundStyle(.secondary) }
                    ForEach(entries) { entry in
                        Button { model.go(entry.n,facing:facing); dismiss() } label: {
                            HStack {
                                Text(entry.name).padding(.leading,CGFloat(min(4,entry.depth))*12)
                                Spacer()
                                Text("\(entry.n)").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }.navigationTitle("目录和书签").navigationBarTitleDisplayMode(.inline).onAppear(perform:load)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
