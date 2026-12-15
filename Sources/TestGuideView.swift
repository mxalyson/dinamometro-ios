import SwiftUI
import UIKit

/// Bateria pronta de avaliação (sequência de testes agrupados por região/posição).
struct EvaluationBattery: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let icon: String
    let tests: [String]

    static let presets: [EvaluationBattery] = [
        EvaluationBattery(
            id: "lca",
            name: "Joelho / LCA",
            subtitle: "4 testes · quadríceps, IQT e estabilidade de quadril",
            icon: "figure.run",
            tests: ["Extensão joelho", "Flexão joelho", "Abdução quadril", "Extensão quadril"]
        ),
        EvaluationBattery(
            id: "runner",
            name: "Quadril / Corredor",
            subtitle: "7 testes · pelve, quadril e panturrilha",
            icon: "figure.walk",
            tests: ["Flexão quadril", "RE quadril", "RI quadril", "Abdução quadril", "Adução quadril", "Extensão quadril", "Flexão plantar"]
        ),
        EvaluationBattery(
            id: "shoulder",
            name: "Ombro",
            subtitle: "3 testes · manguito rotador (RE/RI) e abdução",
            icon: "figure.arms.open",
            tests: ["RE ombro", "RI ombro", "Abdução ombro"]
        ),
        EvaluationBattery(
            id: "lower_full",
            name: "Membro Inferior Completo",
            subtitle: "9 testes · organizado por posição (sentado → lateral → ventral/dorsal)",
            icon: "figure.strengthtraining.traditional",
            tests: ["Extensão joelho", "Flexão joelho", "Flexão quadril", "RE quadril", "RI quadril",
                    "Abdução quadril", "Extensão quadril", "Adução quadril", "Flexão plantar"]
        ),
        EvaluationBattery(
            id: "upper_full",
            name: "Membro Superior + Preensão",
            subtitle: "4 testes · ombro e força de preensão palmar",
            icon: "hand.raised.fill",
            tests: ["RE ombro", "RI ombro", "Abdução ombro", "Preensão palmar"]
        )
    ]
}

/// Guia clínico ilustrado de cada teste do aplicativo.
struct TestGuideItem: Identifiable {
    var id: String { test }
    let test: String
    let region: String
    let imageName: String
    let position: String
    let angle: String
    let strap: String
    let leverArm: String
    let compensations: String
}

enum TestGuideCatalog {
    static let all: [TestGuideItem] = [
        TestGuideItem(
            test: "Abdução quadril",
            region: "Membro Inferior · Quadril",
            imageName: "abducao_quadril",
            position: "Decúbito lateral (lado avaliado para cima). Perna de baixo levemente fletida para estabilidade; tronco e pelve alinhados.",
            angle: "Quadril em 0° (neutro) e joelho estendido.",
            strap: "5 cm acima do maléolo lateral, ancorada abaixo formando 90° com a perna.",
            leverArm: "Do trocânter maior (ponto vermelho) até o centro da cinta (~75–90 cm).",
            compensations: "Flexão do quadril, rotação posterior da pelve ou inclinação lateral do tronco."
        ),
        TestGuideItem(
            test: "Adução quadril",
            region: "Membro Inferior · Quadril",
            imageName: "aducao_quadril",
            position: "Decúbito dorsal na maca, pernas estendidas e pelve neutra.",
            angle: "Quadril em 0° (neutro) e joelho estendido.",
            strap: "5 cm acima do maléolo medial, ancorada lateralmente a 90° da perna.",
            leverArm: "Do trocânter maior (ponto vermelho) até o centro da cinta (~75–90 cm).",
            compensations: "Rotação do tronco/pelve, flexão de quadril ou puxar com a outra perna."
        ),
        TestGuideItem(
            test: "Extensão quadril",
            region: "Membro Inferior · Quadril",
            imageName: "extensao_quadril",
            position: "Decúbito ventral (barriga para baixo) na maca, pelve estabilizada.",
            angle: "Quadril em 0° e joelho fletido a 90° (isola mais o glúteo máximo).",
            strap: "Face posterior da coxa distal (logo acima da fossa poplítea), ancorada abaixo da maca.",
            leverArm: "Do trocânter maior (ponto vermelho) até o centro da cinta na coxa (~35–45 cm).",
            compensations: "Hiperextensão lombar (tirar a pelve da maca) ou rodar o quadril."
        ),
        TestGuideItem(
            test: "Flexão quadril",
            region: "Membro Inferior · Quadril",
            imageName: "flexao_quadril",
            position: "Sentado na borda da maca, tronco ereto, mãos segurando a borda da maca.",
            angle: "Quadril a 90° e joelho a 90°.",
            strap: "Face anterior da coxa distal (2–5 cm acima da patela), ancorada no chão/maca.",
            leverArm: "Do trocânter maior (ponto vermelho) até o centro da cinta na coxa (~35–45 cm).",
            compensations: "Inclinar o tronco para trás (usar peso do corpo) ou elevar o quadril contralateral."
        ),
        TestGuideItem(
            test: "RE quadril",
            region: "Membro Inferior · Quadril",
            imageName: "re_quadril",
            position: "Sentado na borda da maca, tronco ereto, coxas apoiadas.",
            angle: "Quadril a 90° e joelho a 90°.",
            strap: "5 cm acima do maléolo medial, ancorada lateralmente; empurra o pé para dentro.",
            leverArm: "Da linha articular/centro do joelho (ponto vermelho) até o centro da cinta (~35–42 cm).",
            compensations: "Aduzir ou levantar a coxa da maca, ou inclinar o tronco lateralmente."
        ),
        TestGuideItem(
            test: "RI quadril",
            region: "Membro Inferior · Quadril",
            imageName: "ri_quadril",
            position: "Sentado na borda da maca, tronco ereto, coxas apoiadas.",
            angle: "Quadril a 90° e joelho a 90°.",
            strap: "5 cm acima do maléolo lateral, ancorada medialmente; empurra o pé para fora.",
            leverArm: "Da linha articular/centro do joelho (ponto vermelho) até o centro da cinta (~35–42 cm).",
            compensations: "Abduzir o joelho ou elevar o glúteo contralateral da maca."
        ),
        TestGuideItem(
            test: "Extensão joelho",
            region: "Membro Inferior · Joelho",
            imageName: "extensao_joelho",
            position: "Sentado na borda da maca, tronco ereto, mãos segurando a borda da maca.",
            angle: "Quadril a 90° e joelho a 60° de flexão (pico de torque do quadríceps).",
            strap: "Face anterior da tíbia, 5 cm acima do maléolo, ancorada atrás formando 90°.",
            leverArm: "Do epicôndilo lateral do fêmur (ponto vermelho) até o centro da cinta (~35–42 cm).",
            compensations: "Inclinar o tronco para trás, levantar o quadril da maca ou estender o quadril."
        ),
        TestGuideItem(
            test: "Flexão joelho",
            region: "Membro Inferior · Joelho",
            imageName: "flexao_joelho",
            position: "Sentado na borda da maca OU em decúbito ventral (DV) com pelve estabilizada. Use sempre a mesma posição nas reavaliações.",
            angle: "Sentado: joelho a 60° · Em DV: joelho a 30° ou 60°.",
            strap: "Face posterior da perna, 5 cm acima do maléolo, ancorada à frente a 90° da tíbia.",
            leverArm: "Do epicôndilo lateral do fêmur (ponto vermelho) até o centro da cinta (~35–42 cm).",
            compensations: "Inclinar o tronco à frente (sentado) ou levantar a pelve da maca (em DV). Ref. I/Q ≈ 0,60."
        ),
        TestGuideItem(
            test: "Flexão plantar",
            region: "Membro Inferior · Tornozelo",
            imageName: "flexao_plantar",
            position: "Decúbito dorsal com joelho estendido (gastrocnêmio) ou sentado a 90° (sóleo).",
            angle: "Tornozelo em posição neutra (0°).",
            strap: "Sob a cabeça dos metatarsos (antepé), ancorada no sentido cranial.",
            leverArm: "Do maléolo lateral (ponto vermelho) até a cabeça do 5º metatarso (opcional).",
            compensations: "Deslizar o corpo para cima na maca ou fletir o joelho no teste em extensão."
        ),
        TestGuideItem(
            test: "RE ombro",
            region: "Membro Superior · Ombro",
            imageName: "re_ombro",
            position: "Em pé ou sentado, coluna ereta, toalha dobrada entre o cotovelo e o tronco.",
            angle: "Ombro em 0° de abdução, cotovelo a 90°, antebraço neutro (polegar para cima).",
            strap: "No punho, ancorada medialmente a 90° do antebraço; gira o antebraço para fora.",
            leverArm: "Do olécrano (ponta do cotovelo, ponto vermelho) até o centro da cinta (~24–30 cm).",
            compensations: "Abduzir o cotovelo (deixar a toalha cair), rodar o tronco ou estender o punho."
        ),
        TestGuideItem(
            test: "RI ombro",
            region: "Membro Superior · Ombro",
            imageName: "ri_ombro",
            position: "Em pé ou sentado, coluna ereta, toalha dobrada entre o cotovelo e o tronco.",
            angle: "Ombro em 0° de abdução, cotovelo a 90°, antebraço neutro (polegar para cima).",
            strap: "No punho, ancorada lateralmente a 90° do antebraço; gira o antebraço para dentro.",
            leverArm: "Do olécrano (ponta do cotovelo, ponto vermelho) até o centro da cinta (~24–30 cm).",
            compensations: "Aduzir/flexionar o ombro ou rodar o tronco. Ref. RE/RI ≈ 0,65–0,75."
        ),
        TestGuideItem(
            test: "Abdução ombro",
            region: "Membro Superior · Ombro",
            imageName: "abducao_ombro",
            position: "Sentado ou em pé, tronco ereto e estável sem inclinação lateral.",
            angle: "Ombro a 30°–45° no plano escapular, cotovelo estendido, polegar para cima.",
            strap: "No punho, ancorada no chão/ponto fixo inferior a 90° do braço.",
            leverArm: "Do acrômio lateral (ponto vermelho) até o centro da cinta no punho (~50–60 cm).",
            compensations: "Elevar o ombro (trapézio superior) ou inclinar o tronco para o lado oposto."
        ),
        TestGuideItem(
            test: "Preensão palmar",
            region: "Membro Superior · Mão",
            imageName: "preensao_palmar",
            position: "Sentado sem encostar o braço no apoio (padrão ASHT), ombro aduzido junto ao tronco.",
            angle: "Cotovelo a 90°, antebraço neutro e punho entre 0° e 30° de extensão.",
            strap: "Adaptador de preensão acoplado à célula de carga, sem apoiar o antebraço.",
            leverArm: "Não se aplica — avaliação direta em kgf, N e N/kg.",
            compensations: "Estender o cotovelo, elevar o ombro ou apoiar o antebraço na coxa/mesa."
        )
    ]

    static func item(for test: String) -> TestGuideItem? {
        all.first { $0.test == test }
    }

    static func image(named name: String) -> UIImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg")
            ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Guides"),
           let data = try? Data(contentsOf: url) {
            return UIImage(data: data)
        }
        return UIImage(named: name)
    }
}

/// Sheet de guia ilustrado para o teste atual (com opção de trocar para consultar qualquer teste).
struct TestGuideSheet: View {
    @State var selectedTest: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Teste", selection: $selectedTest) {
                        ForEach(testOptions, id: \.self) { Text($0) }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    if let item = TestGuideCatalog.item(for: selectedTest) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(item.region.uppercased())
                                .font(.caption2.bold())
                                .foregroundStyle(Theme.brand)
                            Text(item.test)
                                .font(.title3.bold())

                            if let ui = TestGuideCatalog.image(named: item.imageName) {
                                Image(uiImage: ui)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: .infinity)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.separator).opacity(0.3)))
                            }

                            HStack(spacing: 12) {
                                legendDot(Color.red, "Eixo articular")
                                legendDot(Color.orange, "Braço de alavanca")
                                legendDot(Theme.brand, "Cinta 90° / força")
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .card()

                        VStack(alignment: .leading, spacing: 10) {
                            guideRow("Posição do paciente", item.position, accent: Theme.brand)
                            guideRow("Ângulo articular", item.angle, accent: Theme.brand)
                            guideRow("Fixação da cinta", item.strap, accent: Theme.brand)
                            guideRow("Braço de alavanca (cm)", item.leverArm, accent: .orange)
                            guideRow("Evitar compensações", item.compensations, accent: Theme.bad)
                        }
                        .card()

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Lembrete rápido")
                                .font(.caption.bold())
                                .foregroundStyle(Theme.brand)
                            Text("O comprimento da corrente até o ponto fixo não muda a leitura. Meça o braço de alavanca apenas no corpo do paciente (do ponto vermelho ao meio da cinta) e mantenha a cinta rígida a 90°.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .card()
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Guia do teste")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fechar") { dismiss() }
                }
            }
        }
        .tint(Theme.brand)
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
        }
    }

    private func guideRow(_ title: String, _ text: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.caption2.bold())
                .foregroundStyle(accent)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}
