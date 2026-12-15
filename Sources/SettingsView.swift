import SwiftUI
import PhotosUI

/// Logo do profissional, salva em Documents/logo.png.
final class LogoStore: ObservableObject {
    static let shared = LogoStore()
    @Published var image: UIImage?

    private let url = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("logo.png")

    init() {
        if let d = try? Data(contentsOf: url) { image = UIImage(data: d) }
    }

    func save(_ img: UIImage) {
        // Reduz para no máximo 800 px de largura
        let maxW: CGFloat = 800
        let scale = min(1, maxW / img.size.width)
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let r = UIGraphicsImageRenderer(size: size)
        let small = r.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        if let d = small.pngData() { try? d.write(to: url, options: .atomic) }
        image = small
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
        image = nil
    }
}

enum ProfileKeys {
    static let clinic = "clinicName"
    static let pro = "professionalName"
    static let crefito = "crefito"
    static let insta = "instagram"
    static let phone = "phone"
}

struct SettingsView: View {
    @ObservedObject var logo = LogoStore.shared
    @AppStorage(ProfileKeys.clinic) private var clinic = ""
    @AppStorage(ProfileKeys.pro) private var pro = "Alyson Tavares"
    @AppStorage(ProfileKeys.crefito) private var crefito = ""
    @AppStorage(ProfileKeys.insta) private var insta = "@alysontavaresfisio"
    @AppStorage(ProfileKeys.phone) private var phone = ""
    @AppStorage("soundCues") private var soundCues = true
    @State private var pick: PhotosPickerItem?

    var body: some View {
        Form {
            Section("Logo do relatório") {
                HStack {
                    Spacer()
                    if let img = logo.image {
                        Image(uiImage: img).resizable().scaledToFit().frame(height: 90)
                    } else {
                        Text("Nenhuma logo escolhida").foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 6)
                PhotosPicker(selection: $pick, matching: .images) {
                    Label(logo.image == nil ? "Escolher logo nas Fotos" : "Trocar logo",
                          systemImage: "photo")
                }
                if logo.image != nil {
                    Button("Remover logo", role: .destructive) { logo.remove() }
                }
            }
            Section("Dados no cabeçalho") {
                TextField("Nome da clínica / estúdio", text: $clinic)
                TextField("Profissional", text: $pro)
                TextField("CREFITO", text: $crefito)
                TextField("Instagram", text: $insta)
                TextField("Telefone / WhatsApp", text: $phone)
                    .keyboardType(.phonePad)
            }
            Section {
                ForEach(TrialStore.ratioPairs, id: \.0) { pair in
                    RefField(name: pair.0)
                }
            } header: {
                Text("Referências das razões")
            } footer: {
                Text("Usadas para colorir o mapa de desequilíbrio. Deixe em branco para não usar referência. Ajuste conforme o seu protocolo.")
            }
            Section("Medição") {
                Toggle("Sinais sonoros na contagem e gravação", isOn: $soundCues)
            }
            Section {
                Text("Dica: use a logo em PNG com fundo transparente para ficar mais bonita no relatório.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Créditos") {
                Text("Mapa muscular adaptado de react-body-highlighter © 2020 GV79, licença MIT.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Ajustes")
        .onChange(of: pick) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    await MainActor.run { logo.save(img) }
                }
            }
        }
    }
}

private struct RefField: View {
    let name: String
    @State private var text = ""

    var body: some View {
        HStack {
            Text(name).font(.subheadline)
            Spacer()
            TextField("–", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 70)
                .onChange(of: text) { v in
                    UserDefaults.standard.set(v, forKey: "ref_" + name)
                }
        }
        .onAppear {
            text = UserDefaults.standard.string(forKey: "ref_" + name)
                ?? TrialStore.defaultRefs[name].map { String(format: "%.2f", $0) } ?? ""
        }
    }
}
