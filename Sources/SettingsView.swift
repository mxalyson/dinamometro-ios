import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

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
    @ObservedObject var store: TrialStore
    @ObservedObject var logo = LogoStore.shared
    @AppStorage(ProfileKeys.clinic) private var clinic = ""
    @AppStorage(ProfileKeys.pro) private var pro = "Alyson Tavares"
    @AppStorage(ProfileKeys.crefito) private var crefito = ""
    @AppStorage(ProfileKeys.insta) private var insta = "@alysontavaresfisio"
    @AppStorage(ProfileKeys.phone) private var phone = ""
    @AppStorage("soundCues") private var soundCues = true
    @State private var pick: PhotosPickerItem?

    @State private var backupURL: URL?
    @State private var showShareBackup = false
    @State private var showImporter = false
    @State private var replaceOnImport = false
    @State private var backupAlertMessage: String?
    @State private var showGuide = false

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Dados salvos")
                    Spacer()
                    Text("\(store.allPatients.count) pacientes · \(store.trials.count) tentativas")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    if let url = store.exportBackupFile() {
                        backupURL = url
                        showShareBackup = true
                    } else {
                        backupAlertMessage = "Não foi possível gerar o arquivo de backup."
                    }
                } label: {
                    Label("Fazer backup (arquivo JSON)", systemImage: "arrow.up.doc")
                }
                Button {
                    replaceOnImport = false
                    showImporter = true
                } label: {
                    Label("Restaurar backup (mesclar dados)", systemImage: "arrow.down.doc")
                }
                Button(role: .destructive) {
                    replaceOnImport = true
                    showImporter = true
                } label: {
                    Label("Restaurar backup (substituir tudo)", systemImage: "arrow.counterclockwise")
                }
            } header: {
                Text("Backup e restauração")
            } footer: {
                Text("Salve o arquivo no iCloud Drive ou Arquivos antes de reinstalar o app ou trocar de iPhone. \"Mesclar\" adiciona os dados do backup sem apagar o que já está no aparelho.")
            }

            Section("Guia de avaliação") {
                Button {
                    showGuide = true
                } label: {
                    Label("Abrir guia ilustrado dos 13 testes", systemImage: "book")
                }
            }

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
        .sheet(isPresented: $showShareBackup) {
            if let url = backupURL { ActivityView(items: [url]) }
        }
        .sheet(isPresented: $showGuide) {
            TestGuideSheet(selectedTest: testOptions[0])
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                do {
                    let res = try store.importBackup(from: url, replace: replaceOnImport)
                    let mode = replaceOnImport ? "substituídos" : "mesclados"
                    backupAlertMessage = "Backup restaurado (\(mode)): \(res.patients) pacientes e \(res.trials) tentativas importadas."
                } catch {
                    backupAlertMessage = "Arquivo inválido ou incompatível: \(error.localizedDescription)"
                }
            case .failure(let err):
                backupAlertMessage = "Não foi possível abrir o arquivo: \(err.localizedDescription)"
            }
        }
        .alert("Backup", isPresented: Binding(
            get: { backupAlertMessage != nil },
            set: { if !$0 { backupAlertMessage = nil } }
        )) {
            Button("OK", role: .cancel) { backupAlertMessage = nil }
        } message: {
            Text(backupAlertMessage ?? "")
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
