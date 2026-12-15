import AudioToolbox
import SwiftUI
import UIKit

/// Sinais sonoros e táteis para conduzir a avaliação sem tirar os olhos do paciente.
enum CueFeedback {
    static var enabled: Bool {
        if UserDefaults.standard.object(forKey: "soundCues") == nil { return true }
        return UserDefaults.standard.bool(forKey: "soundCues")
    }

    static func countdownTick() {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.impactOccurred()
        if enabled { AudioServicesPlaySystemSound(1104) }
    }

    static func pullStart() {
        let g = UIImpactFeedbackGenerator(style: .heavy)
        g.impactOccurred()
        if enabled { AudioServicesPlaySystemSound(1113) }
    }

    static func releaseCue() {
        let g = UIImpactFeedbackGenerator(style: .medium)
        g.impactOccurred()
        if enabled { AudioServicesPlaySystemSound(1114) }
    }

    static func finish() {
        let g = UINotificationFeedbackGenerator()
        g.notificationOccurred(.success)
        if enabled { AudioServicesPlaySystemSound(1025) }
    }

    static func restDone() {
        let g = UINotificationFeedbackGenerator()
        g.notificationOccurred(.warning)
        if enabled { AudioServicesPlaySystemSound(1057) }
    }
}

/// Sugestões padrão de posicionamento / ângulo articular para padronização clínica.
enum TestProtocol {
    static let defaultPositions: [String: String] = [
        "Abdução quadril": "Decúbito lateral, quadril 0°, cinta 5 cm acima do maléolo",
        "Adução quadril": "Decúbito dorsal, quadril neutro, cinta no maléolo medial",
        "Extensão quadril": "Decúbito ventral, joelho 90° ou estendido, cinta distal na coxa",
        "Flexão quadril": "Sentado, quadril 90°, cinta distal na coxa",
        "RE quadril": "Sentado, quadril e joelho 90°, cinta acima do maléolo medial",
        "RI quadril": "Sentado, quadril e joelho 90°, cinta acima do maléolo lateral",
        "Extensão joelho": "Sentado, joelho 60°, cinta 5 cm acima do maléolo",
        "Flexão joelho": "Sentado ou ventral, joelho 60°, cinta 5 cm acima do maléolo",
        "RE ombro": "Ombro 0° abdução, cotovelo 90°, cinta no punho",
        "RI ombro": "Ombro 0° abdução, cotovelo 90°, cinta no punho",
        "Abdução ombro": "Em pé ou sentado, ombro 30°–45° plano escapular",
        "Flexão plantar": "Decúbito dorsal ou sentado, tornozelo neutro (0°)",
        "Preensão palmar": "Sentado, ombro aduzido, cotovelo 90°, antebraço neutro"
    ]

    static func painColor(_ eva: Int) -> Color {
        if eva == 0 { return Theme.good }
        if eva <= 3 { return Theme.brand }
        if eva <= 6 { return Theme.warn }
        return Theme.bad
    }

    static func lsiColor(_ lsi: Double) -> Color {
        if lsi >= 90 { return Theme.good }
        if lsi >= 80 { return Theme.warn }
        return Theme.bad
    }
}
