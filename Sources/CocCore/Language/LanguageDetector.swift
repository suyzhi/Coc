import Foundation
import NaturalLanguage

public enum LanguageDetector {
    /// 本地快速检测语言；中文短文本时 NLLanguageRecognizer 偶有误判，这里加一个 CJK 字符比例兜底。
    public static func detect(_ text: String) -> Language {
        let sample = String(text.prefix(500))
        let scalars = sample.unicodeScalars
        let han = scalars.filter { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }.count
        let kana = scalars.filter { (0x3040...0x30FF).contains($0.value) }.count
        let hangul = scalars.filter { (0xAC00...0xD7AF).contains($0.value) }.count
        let letters = scalars.filter { CharacterSet.letters.contains($0) }.count
        if kana > 0 && kana * 5 >= letters { return .ja }
        if hangul > 0 && hangul * 3 >= letters { return .ko }

        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [
            .simplifiedChinese, .traditionalChinese, .english, .japanese, .korean,
            .french, .german, .spanish, .russian, .italian, .portuguese, .arabic,
            .thai, .vietnamese, .indonesian, .turkish, .dutch, .polish, .ukrainian,
        ]
        recognizer.processString(sample)
        if let dominant = recognizer.dominantLanguage, let lang = Language.from(nl: dominant) {
            if han > 0 && han * 3 >= letters && lang != .zhHant && lang != .ja { return .zhHans }
            return lang
        }
        if han > 0 { return .zhHans }
        return .en
    }
}
