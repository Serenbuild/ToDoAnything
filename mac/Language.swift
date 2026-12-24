import Foundation

// Two interface languages. A saved choice wins, otherwise follow the system.
// Foundation only: the update tests compile this file without the board.
enum Language:String, CaseIterable {
    case chinese="zh-Hans", english="en"
    var title:String {self == .chinese ? "中文":"English"}
    static func resolve(saved:String?,preferred:[String])->Language {
        if let saved=saved,let choice=Language(rawValue:saved) {return choice}
        return preferred.first?.hasPrefix("zh")==true ? .chinese : .english
    }
    static func launch()->Language {
        // Measurement runs use fixed data, so they never read this Mac's preferences.
        if CommandLine.arguments.contains("--measure") {
            return CommandLine.arguments.contains("--english") ? .english : .chinese
        }
        return resolve(saved:UserDefaults.standard.string(forKey:"language"),preferred:Locale.preferredLanguages)
    }
}
var language=Language.launch()
func tr(_ chinese:String,_ english:String)->String {language == .chinese ? chinese : english}
