import SwiftUI
import PDFKit

@MainActor
final class Reading: ObservableObject {
    @Published var book: Volume
    @Published var focus = false
    @Published var notice = ""
    @Published var backStack: [Int] = []
    @Published var jumpVisible = false
    @Published var number = ""
    @Published var fitID = 0
    @Published var selection: PDFSelection?
    let file: Opened
    let save: (Volume) -> Void
    var doc: PDFDocument { file.document }
    var lastQuery = ""
    private var task: Task<Void,Never>?
    init(_ book:Volume,file:Opened,save:@escaping (Volume)->Void) {
        self.book = book
        self.file = file
        self.save = save
    }
    func toast(_ text:String) {
        task?.cancel()
        notice = text
        task=Task { [weak self] in
            try? await Task.sleep(nanoseconds:1_080_000_000)
            if !Task.isCancelled { self?.notice = "" }
        }
    }
    func go(_ n:Int, facing:Bool, record:Bool=true) {
        guard n>=1, n<=book.total else { return }
        if record && !book.spread(facing).contains(n) {
            backStack = Array((backStack+[book.page]).suffix(64))
        }
        book.page=n
        selection=nil
        fitID += 1
        save(book)
        let range=book.spread(facing)
        if record {
            let side = range.count==2 ? (n==range.lowerBound ? " · 左页" : " · 右页") : ""
            toast("第 \(n) 页"+side)
        } else if focus { toast("第 \(n) 页") }
        else { notice="" }
    }
    func turn(_ step:Int, facing:Bool) {
        let span=book.spread(facing)
        if step>0 {
            guard span.upperBound<book.total else { toast("已经是最后一页"); return }
            go(span.upperBound+1,facing:facing,record:false)
        } else {
            guard span.lowerBound>1 else { toast("已经是第一页"); return }
            go(book.spread(facing,at:span.lowerBound-1).lowerBound,facing:facing,record:false)
        }
    }
    func back(_ facing:Bool) {
        while let n=backStack.popLast() {
            if !book.spread(facing).contains(n) { go(n,facing:facing,record:false); return }
        }
    }
    func mark(_ facing:Bool) {
        if let i=book.marks.firstIndex(where:book.spread(facing).contains) {
            let n=book.marks.remove(at:i)
            toast("已移除第 \(n) 页书签")
        } else {
            book.marks.append(book.page)
            book.marks.sort()
            toast("已收藏第 \(book.page) 页")
        }
        save(book)
    }
    func showJump(_ prefix: String="") { number=prefix; jumpVisible=true }
    func changeMode(_ mode: LayoutChoice) { book.mode=mode; fitID+=1; save(book) }
    func cover() { book.cover.toggle(); save(book); fitID+=1 }
    func find(_ text:String,backwards:Bool,facing:Bool) {
        let q=text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let options:NSString.CompareOptions=backwards ? [.backwards,.caseInsensitive] : [.caseInsensitive]
        let last = lastQuery==q ? selection : nil
        lastQuery=q
        var result=doc.findString(q,fromSelection:last,withOptions:options)
        if result==nil && last != nil { result=doc.findString(q,fromSelection:nil,withOptions:options) }
        guard let result,let p=result.pages.first else { toast("没有找到，扫描版可能不支持搜索"); return }
        go(doc.index(for:p)+1,facing:facing)
        result.color = .systemYellow.withAlphaComponent(0.55)
        selection=result
    }
}

struct PageDisplay: UIViewRepresentable {
    @ObservedObject var model: Reading
    let facing:Bool
    func makeUIView(context:Context) -> SpreadCanvas { SpreadCanvas(model) }
    func updateUIView(_ view:SpreadCanvas,context:Context) {
        view.configure(facing:facing)
    }
    static func dismantleUIView(_ view:SpreadCanvas,coordinator:()) { view.pdf.document=nil }
}

final class SpreadCanvas: UIView,UIGestureRecognizerDelegate {
    let pdf=PDFView()
    let model: Reading
    var facing=false
    private var revision = -1
    private var previousSize: CGSize = .zero
    private var busy = false
    private var fitted:CGFloat = 1
    private var isMagnified:Bool { pdf.scaleFactor > fitted*1.03 }
    override var canBecomeFirstResponder:Bool { true }
    init(_ model: Reading) {
        self.model=model
        super.init(frame:.zero)
        clipsToBounds=true
        backgroundColor=UIColor(Palette.desk)
        pdf.backgroundColor=backgroundColor!
        pdf.displayBox = .cropBox
        pdf.displayMode = .singlePage
        pdf.displaysPageBreaks=true
        pdf.pageBreakMargins = UIEdgeInsets(top:3,left:3,bottom:3,right:3)
        pdf.interpolationQuality = .high
        addSubview(pdf)
        let tap=UITapGestureRecognizer(target:self,action:#selector(tapped(_:)))
        let twice=UITapGestureRecognizer(target:self,action:#selector(doubleTapped))
        twice.numberOfTapsRequired=2
        tap.require(toFail:twice)
        for g in [tap,twice] { g.delegate=self; g.cancelsTouchesInView=false; addGestureRecognizer(g) }
        for way:UISwipeGestureRecognizer.Direction in [.left,.right] {
            let g=UISwipeGestureRecognizer(target:self,action:#selector(swiped(_:)))
            g.direction=way
            g.delegate=self
            addGestureRecognizer(g)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(changed),name:.PDFViewPageChanged,object:pdf)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() } }
    }
    func configure(facing:Bool) {
        if revision != model.fitID || facing != self.facing {
            self.facing=facing
            revision=model.fitID
            previousSize = .zero
            setNeedsLayout()
        }
        if model.selection == nil && pdf.highlightedSelections != nil { pdf.highlightedSelections=nil }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width>20, bounds.height>20, bounds.size != previousSize, !busy else { return }
        previousSize=bounds.size
        busy=true
        defer { busy=false }
        pdf.frame=bounds
        let mode:PDFDisplayMode=facing ? .twoUp:.singlePage
        if pdf.displayMode != mode { pdf.displayMode=mode }
        if pdf.displaysAsBook != model.book.cover { pdf.displaysAsBook=model.book.cover }
        if pdf.document !== model.doc { pdf.document=model.doc }
        if let p=model.doc.page(at:model.book.page-1) { pdf.go(to:p) }
        pdf.autoScales=true
        pdf.layoutIfNeeded()
        let fit=pdf.scaleFactorForSizeToFit
        if fit>0 && fit.isFinite {
            fitted=fit
            pdf.minScaleFactor=fit
            pdf.maxScaleFactor=fit*6
            pdf.scaleFactor=fit
        }
        if let hit=model.selection { pdf.highlightedSelections=[hit] }
        pdf.layoutIfNeeded()
    }
    @objc private func changed() {
        guard !busy,let page=pdf.currentPage else { return }
        let n=model.doc.index(for:page)+1
        guard n>0, n<=model.book.total, !model.book.spread(facing).contains(n) else { return }
        DispatchQueue.main.async { [weak self, weak page] in
            guard let self,let page,self.pdf.currentPage===page,!self.model.book.spread(self.facing).contains(n) else { return }
            self.model.go(n,facing:self.facing)
        }
    }
    func gestureRecognizer(_ g:UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other:UIGestureRecognizer)->Bool { true }
    override func gestureRecognizerShouldBegin(_ gesture:UIGestureRecognizer)->Bool {
        if gesture is UISwipeGestureRecognizer { return !isMagnified }
        return true
    }
    @objc private func swiped(_ gesture:UISwipeGestureRecognizer) {
        if !isMagnified { model.turn(gesture.direction == .left ? 1 : -1,facing:facing) }
    }
    @objc private func tapped(_ gesture:UITapGestureRecognizer) {
        let point=gesture.location(in:pdf)
        if let page=pdf.page(for:point,nearest:false),
           page.annotation(at:pdf.convert(point,to:page)) != nil { return }
        if let selection=pdf.currentSelection, !(selection.string ?? "").isEmpty { pdf.clearSelection(); return }
        if !isMagnified && point.x < bounds.width*0.27 { model.turn(-1,facing:facing) }
        else if !isMagnified && point.x > bounds.width*0.73 { model.turn(1,facing:facing) }
        else { model.focus.toggle() }
    }
    @objc private func doubleTapped() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.model.fitID+=1
        }
    }
    override var keyCommands:[UIKeyCommand]? {
        let normal = [UIKeyCommand.inputLeftArrow,UIKeyCommand.inputRightArrow,UIKeyCommand.inputUpArrow,UIKeyCommand.inputDownArrow," ","\t"] + (0...9).map(String.init)
        var commands=normal.map { UIKeyCommand(input:$0,modifierFlags:[],action:#selector(key(_:))) }
        for s in ["j","d","0","["] { commands.append(UIKeyCommand(input:s,modifierFlags:.command,action:#selector(key(_:)))) }
        commands.forEach { $0.wantsPriorityOverSystemBehavior=true }
        return commands
    }
    @objc private func key(_ command:UIKeyCommand) {
        guard let s=command.input else { return }
        if command.modifierFlags.contains(.command) {
            switch s {
            case "j": model.showJump()
            case "0": model.fitID+=1
            case "d": model.mark(facing)
            case "[": model.back(facing)
            default:break
            }
        } else {
            switch s {
            case UIKeyCommand.inputLeftArrow,UIKeyCommand.inputUpArrow: model.turn(-1,facing:facing)
            case UIKeyCommand.inputRightArrow,UIKeyCommand.inputDownArrow," ": model.turn(1,facing:facing)
            case "\t": model.focus.toggle()
            default: if Int(s) != nil { model.showJump(s) }
            }
        }
    }
}
