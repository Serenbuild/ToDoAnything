import AppKit
import AudioToolbox

enum Chime:String, CaseIterable {
    case dew = "Dew", wood = "Wood", orbit = "Orbit", silent = "Silent"
    var title:String {
        switch self {case .dew:return tr("露珠","Dew");case .wood:return tr("木语","Wood");case .orbit:return tr("星轨","Orbit");case .silent:return tr("静音","Silent")}
    }
    var detail:String {
        switch self {case .dew:return tr("清亮双音","Bright pair");case .wood:return tr("轻敲木琴","Soft mallet");case .orbit:return tr("三音上行","Rising triad");case .silent:return tr("关闭声音","No sound")}
    }
}

// Load only the currently played sound. No player, timers or audio engine at startup.
final class Feedback {
    private var loaded:Chime?
    private var sound:SystemSoundID = 0
    private(set) var plays=0
    var selection:Chime = measuring ? .dew : Chime(rawValue:UserDefaults.standard.string(forKey:"completionChime") ?? "") ?? .dew
    func clear() {
        if loaded != nil {AudioServicesDisposeSystemSoundID(sound)}
        loaded=nil
        sound=0
    }
    deinit {clear()}
    func select(_ tone:Chime) {
        if tone != loaded {clear()}
        selection=tone
        if !measuring {UserDefaults.standard.set(tone.rawValue,forKey:"completionChime")}
    }
    @discardableResult func play(_ tone:Chime)->Bool {
        if tone == .silent {return true}
        if loaded != tone {
            clear()
            guard let url=Bundle.main.url(forResource:tone.rawValue,withExtension:"wav"),
                  AudioServicesCreateSystemSoundID(url as CFURL,&sound)==kAudioServicesNoError else {return false}
            loaded=tone
        }
        plays+=1
        AudioServicesPlaySystemSound(sound)
        return true
    }
}

extension Board {
    var settingsRect:R {R(x:13,y:h-55,width:side-26,height:39)}
    var backRect:R {R(x:w-109,y:78,width:79,height:34)}
    func languageRect(_ i:Int)->R {
        R(x:backRect.minX-12-CGFloat(Language.allCases.count-i)*68,y:backRect.minY,width:68,height:backRect.height)
    }
    func tile(_ i:Int,of n:Int,y:CGFloat,height:CGFloat)->R {
        let gap:CGFloat=10
        let width=(w-side-60-gap*CGFloat(n-1))/CGFloat(n)
        return R(x:side+30+CGFloat(i)*(width+gap),y:y,width:width,height:height)
    }
    func themeRect(_ i:Int)->R {tile(i,of:Skin.allCases.count,y:174,height:112)}
    func toneRect(_ i:Int)->R {tile(i,of:4,y:350,height:89)}
    func previewRect(_ i:Int)->R {
        let r=toneRect(i)
        return R(x:r.maxX-38,y:r.minY+4,width:34,height:34)
    }
    func useSkin(_ value:Skin) {
        skin=value
        ink=value.palette
        window?.appearance=NSAppearance(named:value == .monochrome ? .darkAqua:.aqua)
        for field in fields {field.textColor=ink.text}
        if mode=="quick" {styleQuickField()}
        if !measuring {UserDefaults.standard.set(value.rawValue,forKey:"skin")}
        needsDisplay=true
    }
    @objc func showSettings() {
        popup?.close()
        dismissColors()
        if settingsOpen {return}
        focusIndex=fields.firstIndex(where:{$0.currentEditor() != nil})
        window?.makeFirstResponder(self)
        fields.forEach {$0.isHidden=true}
        settingsOpen=true
        soundError=false
        needsDisplay=true
    }
    func leaveSettings() {
        if updateOpen && updates.installing {return}
        updateOpen=false
        settingsOpen=false
        fields.forEach {$0.isHidden=false}
        if let i=focusIndex,fields.indices.contains(i){window?.makeFirstResponder(fields[i])}
        reclaim_pages()
        needsDisplay=true
    }
    func settingsClick(_ p:P) {
        if updateOpen {updateClick(p);return}
        if upgradeRow.contains(p) {updateOpen=true;needsDisplay=true;return}
        if backRect.contains(p) || settingsRect.contains(p) {leaveSettings();return}
        for (i,item) in Language.allCases.enumerated() where languageRect(i).contains(p) {
            useLanguage(item);return
        }
        for (i,item) in Skin.allCases.enumerated() where themeRect(i).contains(p) {
            useSkin(item);return
        }
        for (i,item) in Chime.allCases.enumerated() where toneRect(i).contains(p) {
            if item == .silent || !previewRect(i).contains(p) {feedback.select(item)}
            soundError = !feedback.play(item)
            needsDisplay=true
            return
        }
        if p.x<side && mode != "edit" && (mode=="quick" || fields.allSatisfy({$0.stringValue.isEmpty})) {
            for i in scopes.indices where navRect(i).contains(p) {leaveSettings();choose(scopes[i]);return}
            for (i,f) in sidebarLists.enumerated() where folderRect(i).contains(p) {
                leaveSettings();choose("list",f.str("name"));return
            }
        }
    }
    func paintPreferences(_ c:Ink) {
        if updateOpen {paintUpdates(c);return}
        let x=side+30
        pageTitle(tr("设置","Settings"),x,94,c)
        let switcher=languageRect(0).union(languageRect(Language.allCases.count-1))
        box(switcher,c.side,9);box(switcher,c.rule,9,stroke:1)
        for (i,value) in Language.allCases.enumerated() {
            let r=languageRect(i), active=value==language
            if active {box(r.insetBy(dx:3,dy:3),c.tint,7)}
            centered(value.title,r.midX,r.midY,12,active ? c.accent:c.quiet,.semibold)
        }
        box(backRect,c.accent,9)
        centered(tr("完成","Done"),backRect.midX,backRect.midY,13,c.onAccent,.semibold)
        label(tr("外观","Appearance"),x,149,15,c.text,.semibold)
        label(tr("切换后立即生效","Applies immediately"),w-30,149,11,c.quiet,.regular,155,right:true)
        for (i,value) in Skin.allCases.enumerated() {
            let r=themeRect(i), k=value.palette, active=value==skin
            box(r,c.side,13)
            box(r,active ? c.accent:c.rule,13,stroke:active ? 1.8:1)
            let inner=r.insetBy(dx:10,dy:10), a=inner.minX, b=inner.minY
            box(R(x:a,y:b,width:inner.width,height:58),k.bg,7)
            box(R(x:a,y:b,width:inner.width,height:58),k.rule,7,stroke:0.8)
            let split=a+inner.width*0.32
            box(R(x:a+5,y:b+6,width:split-a-10,height:46),k.side,4)
            box(R(x:a+8,y:b+11,width:split-a-16,height:7),k.accent,2)
            for j in 0..<3 {
                let y=b+CGFloat(j)*11+24
                box(R(x:a+8,y:y,width:split-a-16,height:4),k.soft,2)
            }
            box(R(x:split+4,y:b+9,width:min(inner.width*0.29,inner.maxX-split-35),height:5),k.text,2)
            box(R(x:inner.maxX-27,y:b+8,width:20,height:7),k.accent,3)
            for j in 0..<2 {
                let y=b+CGFloat(j)*16+21
                box(R(x:split+4,y:y,width:inner.maxX-split-11,height:12),k.side,3)
                box(R(x:split+8,y:y+4,width:4,height:4),k.accent,2)
                box(R(x:split+16,y:y+5,width:inner.width*0.29,height:2),k.quiet,1)
            }
            label(value.title,a+3,r.maxY-21,language == .english ? 12:13,c.text,.medium,r.width-(active ? 42:22))
            if active {glyph("check",r.maxX-21,r.maxY-21,c.accent)}
        }
        let chimeTitle=tr("完成提示音","Completion sound")
        label(chimeTitle,x,325,15,c.text,.semibold)
        if !soundError {label(tr("点播放键试听，点卡片选择","Play to preview, click to select"),w-30,325,11,c.quiet,.regular,200,right:true)}
        for (i,value) in Chime.allCases.enumerated() {
            let r=toneRect(i),active=value==feedback.selection
            box(r,active ? c.tint:c.side,12)
            box(r,active ? c.accent:c.rule,12,stroke:active ? 1.6:1)
            if active {glyph("check",r.minX+20,r.minY+21,c.accent)}
            else {box(R(x:r.minX+14,y:r.minY+15,width:12,height:12),c.rule,6,stroke:1.4)}
            if value != .silent {
                let p=previewRect(i)
                box(p.insetBy(dx:5,dy:5),c.soft,12)
                glyph("play",p.midX,p.midY,c.accent)
            }
            label(value.title,r.minX+13,r.minY+47,14,c.text,.semibold)
            label(value.detail,r.minX+13,r.minY+68,11,c.quiet)
        }
        paintUpdateRow(c)
        if soundError {label(tr("声音未能加载，请检查应用资源。","The sound could not load."),x+max(108,measure(chimeTitle,15,.semibold)+16),325,11,c.coral)}
    }
}
