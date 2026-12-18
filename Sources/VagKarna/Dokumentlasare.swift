import Foundation
import AppKit
import PDFKit

/// Läser text ur de vanligaste dokumentformaten. Allt sker på datorn.
public enum Dokumentläsare {
    public static let filändelser = ["pdf", "docx", "doc", "rtf", "rtfd", "odt", "txt", "md", "markdown", "html", "htm", "csv"]

    public enum Fel: LocalizedError {
        case okäntFormat(String)
        case tomt(String)
        case gickInteAttLäsa(String)

        public var errorDescription: String? {
            switch self {
            case .okäntFormat(let ä): "Formatet .\(ä) kan inte läsas. Spara dokumentet som PDF, Word eller text."
            case .tomt(let n): "Det fanns ingen text att läsa i «\(n)». Är det en inskannad PDF behöver den först göras sökbar."
            case .gickInteAttLäsa(let n): "«\(n)» gick inte att läsa."
            }
        }
    }

    public static func läs(_ url: URL) throws -> Dokument {
        let namn = url.deletingPathExtension().lastPathComponent
        let ändelse = url.pathExtension.lowercased()
        let text: String
        switch ändelse {
        case "pdf":
            guard let pdf = PDFDocument(url: url) else { throw Fel.gickInteAttLäsa(namn) }
            var sidor: [String] = []
            for i in 0..<pdf.pageCount {
                if let s = pdf.page(at: i)?.string { sidor.append(s) }
            }
            text = sidor.joined(separator: "\n\n")
        case "txt", "md", "markdown", "csv":
            if let s = try? String(contentsOf: url, encoding: .utf8) {
                text = s
            } else if let s = try? String(contentsOf: url, encoding: .isoLatin1) {
                text = s
            } else {
                throw Fel.gickInteAttLäsa(namn)
            }
        case "docx", "doc", "rtf", "rtfd", "odt", "html", "htm":
            let typ: NSAttributedString.DocumentType = switch ändelse {
            case "docx": .officeOpenXML
            case "doc": .docFormat
            case "rtf": .rtf
            case "rtfd": .rtfd
            case "odt": .openDocument
            default: .html
            }
            do {
                text = try NSAttributedString(url: url, options: [.documentType: typ], documentAttributes: nil).string
            } catch {
                throw Fel.gickInteAttLäsa(namn)
            }
        default:
            throw Fel.okäntFormat(ändelse)
        }
        let ren = städa(text)
        guard !ren.isEmpty else { throw Fel.tomt(namn) }
        return Dokument(namn: namn, text: ren)
    }

    /// Tar bort tomrader i mängd och skräptecken som PDF-läsningen ibland ger.
    static func städa(_ s: String) -> String {
        let rader = s.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var ut: [String] = []
        var tomma = 0
        for r in rader {
            if r.isEmpty {
                tomma += 1
                if tomma <= 1 { ut.append(r) }
            } else {
                tomma = 0
                ut.append(r)
            }
        }
        return ut.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
