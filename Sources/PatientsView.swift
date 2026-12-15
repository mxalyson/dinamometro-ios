import SwiftUI

/// Lista e gerenciamento de pacientes cadastrados para seleção rápida e reavaliações.
struct PatientsView: View {
    @ObservedObject var store: TrialStore
    @Binding var selectedPatient: String
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var showNew = false
    @State private var editingPatient: String?
    @State private var pendingDelete: String?

    private var filtered: [String] {
        let all = store.allPatients
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter { $0.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if filtered.isEmpty {
                    VStack(spacing: 8) {
                        Text(store.allPatients.isEmpty
                             ? "Nenhum paciente cadastrado ainda."
                             : "Nenhum paciente encontrado.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button {
                            showNew = true
                        } label: {
                            Label("Cadastrar paciente", systemImage: "person.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.brand)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(filtered, id: \.self) { name in
                        let info = store.info(name)
                        let days = store.sessionDays(for: name)
                        let bw = store.resolvedBodyWeight(for: name)
                        let isSelected = name == selectedPatient

                        Button {
                            onSelect(name)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(Theme.brand)
                                                .font(.subheadline)
                                        }
                                    }
                                    let meta = patientMeta(info: info, weight: bw)
                                    if !meta.isEmpty {
                                        Text(meta)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(sessionSubtitle(days: days, trialCount: store.trials(for: name).count))
                                        .font(.caption2)
                                        .foregroundStyle(days.isEmpty ? Color.secondary : Theme.brand)
                                }
                                Spacer()
                                Button {
                                    editingPatient = name
                                } label: {
                                    Image(systemName: "pencil.circle")
                                        .font(.title3)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 2)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingDelete = name
                            } label: {
                                Label("Apagar", systemImage: "trash")
                            }
                            Button {
                                editingPatient = name
                            } label: {
                                Label("Editar", systemImage: "pencil")
                            }
                            .tint(Theme.brand)
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Buscar paciente")
            .navigationTitle("Pacientes cadastrados")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Fechar") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showNew = true
                    } label: {
                        Label("Novo", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showNew) {
                PatientEditorSheet(store: store, originalName: nil) { savedName in
                    onSelect(savedName)
                    dismiss()
                }
            }
            .sheet(isPresented: Binding(
                get: { editingPatient != nil },
                set: { if !$0 { editingPatient = nil } }
            )) {
                if let name = editingPatient {
                    PatientEditorSheet(store: store, originalName: name) { savedName in
                        if selectedPatient == name {
                            onSelect(savedName)
                        }
                        editingPatient = nil
                    }
                }
            }
            .confirmationDialog(
                "Apagar \(pendingDelete ?? "") e todas as suas medições?",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Apagar paciente e medições", role: .destructive) {
                    if let name = pendingDelete {
                        store.deletePatient(name)
                        if selectedPatient == name {
                            let next = store.allPatients.first ?? ""
                            onSelect(next)
                        }
                    }
                    pendingDelete = nil
                }
            }
        }
        .tint(Theme.brand)
    }

    private func patientMeta(info: PatientInfo, weight: Double?) -> String {
        var parts: [String] = []
        if let w = weight { parts.append(String(format: "%.1f kg", w)) }
        if !info.age.isEmpty { parts.append("\(info.age) anos") }
        if !info.injuredSide.isEmpty { parts.append("Acometido: \(info.injuredSide)") }
        return parts.joined(separator: " · ")
    }

    private func sessionSubtitle(days: [Date], trialCount: Int) -> String {
        guard let last = days.first else { return "Cadastrado · sem medições ainda" }
        let s = days.count == 1 ? "1 sessão" : "\(days.count) sessões"
        let t = trialCount == 1 ? "1 tentativa" : "\(trialCount) tentativas"
        return "\(s) (\(t)) · última em \(Fmt.date.string(from: last))"
    }
}

/// Formulário para cadastrar um novo paciente ou editar dados de um paciente existente.
struct PatientEditorSheet: View {
    @ObservedObject var store: TrialStore
    let originalName: String?
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var info = PatientInfo()

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Identificação") {
                    labeledField("Nome completo", placeholder: "Ex.: Maria Silva", text: $name)
                    labeledField("Peso corporal (kg)", placeholder: "Ex.: 62,5", text: $info.bodyWeight, keyboard: .decimalPad)
                    labeledField("Idade (anos)", placeholder: "Ex.: 34", text: $info.age, keyboard: .numberPad)
                    Picker("Sexo", selection: $info.sex) {
                        Text("Não informado").tag("")
                        Text("Feminino").tag("Feminino")
                        Text("Masculino").tag("Masculino")
                    }
                }
                Section("Dados clínicos") {
                    Picker("Membro dominante", selection: $info.dominance) {
                        Text("Não informado").tag("")
                        Text("Direito").tag("Direito")
                        Text("Esquerdo").tag("Esquerdo")
                    }
                    Picker("Lado acometido / lesionado", selection: $info.injuredSide) {
                        Text("Nenhum / bilateral saudável").tag("")
                        Text("Direito").tag("Direito")
                        Text("Esquerdo").tag("Esquerdo")
                        Text("Bilateral").tag("Bilateral")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Diagnóstico / queixa principal")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("Ex.: Pós-op LCA joelho esquerdo", text: $info.diagnosis, axis: .vertical)
                            .lineLimit(2...5)
                    }
                }
            }
            .navigationTitle(originalName == nil ? "Novo paciente" : "Editar paciente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Salvar") {
                        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let orig = originalName, orig != clean {
                            store.renamePatient(from: orig, to: clean)
                        }
                        store.registerPatient(clean, info: info)
                        onSave(clean)
                        dismiss()
                    }
                    .bold()
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if let orig = originalName {
                    name = orig
                    info = store.info(orig)
                    if info.bodyWeight.isEmpty, let bw = store.resolvedBodyWeight(for: orig) {
                        info.bodyWeight = String(format: "%.1f", bw)
                    }
                }
            }
        }
        .tint(Theme.brand)
    }

    private func labeledField(_ label: String,
                              placeholder: String,
                              text: Binding<String>,
                              keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
        }
    }
}
