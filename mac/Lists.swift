import AppKit

let inboxName = "收件箱"

func listName(_ name:String)->String {name.isEmpty ? inboxName : name}
// inboxName is the stored key. Only its on-screen label follows the language.
func displayName(_ stored:String)->String {listName(stored)==inboxName ? tr(inboxName,"Inbox") : stored}

// Colors belong to the list, never to a row index or the active theme.
enum TagColor:Int, CaseIterable {
    case red, orange, yellow, green, blue, purple, gray
    var color:NSColor {
        rgb([0xf25a58,0xf58b31,0xe5b424,0x38b67b,0x458af2,0xa16de2,0x94949b][rawValue])
    }
    var title:String {
        language == .chinese ? ["红色","橙色","黄色","绿色","蓝色","紫色","灰色"][rawValue]
            : ["Red","Orange","Yellow","Green","Blue","Purple","Gray"][rawValue]
    }
    static func automatic(_ name:String)->TagColor {
        if name==inboxName {return .blue}
        let seed=name.utf8.reduce(0){($0*31+Int($1)) % allCases.count}
        return allCases[seed]
    }
}

extension Board {
    var targetName:String {scope=="list" ? list : (quickTarget ?? inboxName)}
    // The editor shows a label; turn it back into the stored key without renaming real lists.
    func storedList(_ text:String,original:String)->String {
        if !original.isEmpty && text==displayName(original) {return listName(original)}
        if text=="Inbox" && language == .english {
            let names=call(["cmd":"listNames"])["names"] as? [String] ?? []
            if !names.contains(text) {return inboxName}
        }
        return text
    }
    var sidebarLists:[Dict] {
        [["name":inboxName,"count":inboxCount]] + Array(lists.prefix(folderRows))
    }
    func tag(_ name:String)->TagColor {
        if let id=listColors[name],let c=TagColor(rawValue:id){return c}
        return .automatic(name)
    }
    func setTag(_ value:TagColor?, for name:String) {
        listColors[name]=value?.rawValue
        if !measuring {UserDefaults.standard.set(listColors,forKey:"listColors")}
        needsDisplay=true
    }
    func openColors(_ i:Int) {
        let entries=sidebarLists
        guard entries.indices.contains(i),mode != "edit",!settingsOpen else {return}
        colorList=entries[i].str("name")
        colorRow=i
        window?.makeFirstResponder(self)
        needsDisplay=true
    }
    func dismissColors() {
        guard colorList != nil else {return}
        colorList=nil
        if !settingsOpen,let field=fields.first,field.currentEditor()==nil {window?.makeFirstResponder(field)}
        needsDisplay=true
    }
    var paletteRect:R {
        let anchor=folderRect(colorRow)
        let y=anchor.maxY+72<h-62 ? anchor.maxY+2 : anchor.minY-70
        return R(x:10,y:y,width:side-21,height:68)
    }
    func swatch(_ tone:TagColor)->R {
        let r=paletteRect
        return R(x:r.minX+8+CGFloat(tone.rawValue)*23,y:r.minY+31,width:23,height:29)
    }
    func pickColor(_ p:P) {
        guard let name=colorList else {return}
        if paletteRect.contains(p) {
            if let tone=TagColor.allCases.first(where:{swatch($0).contains(p)}) {
                setTag(tone,for:name)
            } else if p.x>paletteRect.maxX-50 && p.y<paletteRect.minY+30 {
                setTag(nil,for:name)
            } else {return}
        }
        dismissColors()
    }
    func paintColors(_ c:Ink) {
        guard let name=colorList else {return}
        let r=paletteRect
        box(r.offsetBy(dx:0,dy:2),NSColor.black.withAlphaComponent(0.06),12)
        box(r,c.side,12)
        box(r,c.rule,12,stroke:1)
        let hot=TagColor.allCases.first(where:{swatch($0).contains(hover)})
        label(hot?.title ?? displayName(name),r.minX+13,r.minY+17,12,c.text,.medium,r.width-66)
        label(tr("自动","Auto"),r.maxX-12,r.minY+17,11,c.accent,.medium,36,right:true)
        for tone in TagColor.allCases {
            let rect=swatch(tone), x=rect.midX, y=rect.midY
            box(R(x:x-8,y:y-8,width:16,height:16),tone.color,8)
            if hot==tone || tag(name)==tone {
                box(R(x:x-10,y:y-10,width:20,height:20),tone.color,10,stroke:1.4)
            }
            if tag(name)==tone {
                line([P(x:x-3.5,y:y),P(x:x-1,y:y+2.5),P(x:x+3.5,y:y-2.5)],.white,1.7)
            }
        }
    }
}
