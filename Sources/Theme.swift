import SwiftUI

enum Theme {
    static let brand = Color(red: 0.05, green: 0.64, blue: 0.72)      // azul-petróleo
    static let brandSoft = Color(red: 0.05, green: 0.64, blue: 0.72).opacity(0.12)
    static let good = Color(red: 0.17, green: 0.71, blue: 0.45)
    static let warn = Color(red: 0.96, green: 0.65, blue: 0.14)
    static let bad = Color(red: 0.90, green: 0.28, blue: 0.30)
    static let leftColor = Color(red: 0.95, green: 0.55, blue: 0.20)
    static let figure = Color(white: 0.80)
    static let figureLine = Color(white: 0.68)

    /// Cor pela assimetria: ≤10% verde, 10–15% amarelo, >15% vermelho.
    static func severity(_ pct: Double?) -> Color {
        guard let p = pct else { return brand }
        if p > 15 { return bad }
        if p > 10 { return warn }
        return good
    }
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
}

enum Fmt {
    static func kg(_ v: Double) -> String { String(format: "%.1f", v) }
    static let date: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateStyle = .long
        return f
    }()
    static let dateTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()
}
