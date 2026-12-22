import FolioKit
import SwiftUI

/// The signed-in person's profile: who they are, where they are, how they invest, and what they aim for. The same fields as
/// the web app's Profile page, saved to the same account.
struct ProfileScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeProfileService() {
            ProfileContent(model: ProfileViewModel(service: service), service: service)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct ProfileContent: View {
    @State var model: ProfileViewModel
    let service: any ProfileServicing
    @State private var choosingFocus = false

    var body: some View {
        Group {
            if model.profile == nil {
                if let error = model.loadError {
                    ContentUnavailableView {
                        Label("Profile unavailable", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("Retry") { Task { await model.load() } }.buttonStyle(.borderedProminent)
                    }
                } else {
                    ProgressView("Loading your profile…").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                form
            }
        }
        .background(Theme.background)
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.profile == nil { await model.load() } }
        .popup(isPresented: $choosingFocus) { FocusPopup(model: model) }
    }

    private var form: some View {
        Form {
            Section("You") {
                field("First name", "firstName", $model.firstName)
                field("Last name", "lastName", $model.lastName)
                LabeledContent("Email", value: model.profile?.email ?? "—")
                LabeledContent("Date of birth") {
                    TextField("1990-04-02", text: $model.dateOfBirth)
                        .keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                }
                problem("dateOfBirth")
                if let age = model.profile?.age { LabeledContent("Age", value: String(age)) }
            }
            .listRowBackground(Theme.panel)
            Section("Where") {
                Picker("Country", selection: $model.countryCode) {
                    ForEach(model.options.countries) { Text($0.name).tag($0.code) }
                }
                problem("countryCode")
                if !model.states.isEmpty {
                    Picker("State", selection: $model.stateCode) {
                        Text("Choose").tag("")
                        ForEach(model.states) { Text($0.name).tag($0.code) }
                    }
                    problem("stateCode")
                }
                field("City", "city", $model.city)
                field("Address", "address", $model.address)
            }
            .listRowBackground(Theme.panel)
            Section("Work and money") {
                Picker("Profession", selection: $model.professionID) {
                    Text("None").tag(Int?.none)
                    ForEach(model.options.professions) { Text($0.name).tag(Int?.some($0.id)) }
                }
                number("Annual income", "annualIncome", $model.annualIncome)
                scale("Risk tolerance", $model.riskTolerance)
                scale("Risk capacity", $model.riskCapacity)
            }
            .listRowBackground(Theme.panel)
            Section("Goals") {
                number("Retirement target", "retirementTargetAmount", $model.retirementTargetAmount)
                number("Retirement year", "retirementTargetYear", $model.retirementTargetYear, integer: true)
                number("Target for this year", "currentYearTarget", $model.currentYearTarget)
            }
            .listRowBackground(Theme.panel)
            Section {
                Button {
                    choosingFocus = true
                } label: {
                    LabeledContent("Industries I follow", value: model.industryIDs.isEmpty ? "None" : "\(model.industryIDs.count) chosen")
                        .frame(minHeight: 44)
                }
                .tint(Theme.text)
            } header: {
                Text("Investment focus")
            } footer: {
                Text("Used to start your research on the sectors you care about.")
            }
            .listRowBackground(Theme.panel)
            if let error = model.error { Section { Text(error).foregroundStyle(Theme.negative) } }
            if let message = model.message { Section { Text(message).foregroundStyle(Theme.positive) } }
            Section {
                Button(model.isSaving ? "Saving…" : "Save profile") { Task { await model.save() } }.disabled(model.isSaving)
            }
            .listRowBackground(Theme.panel)
            Section {
                NavigationLink("Where I am signed in") { SignInsScreen(service: service) }
                NavigationLink("My recent activity") { MyActivityScreen(service: service) }
            }
            .listRowBackground(Theme.panel)
        }
        .themedScroll()
        .scrollDismissesKeyboard(.interactively)
    }

    private func field(_ title: String, _ key: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            LabeledContent(title) { TextField(title, text: text).multilineTextAlignment(.trailing) }
            problem(key)
        }
    }

    private func number(_ title: String, _ key: String, _ text: Binding<String>, integer: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            LabeledContent(title) {
                TextField("—", text: text).keyboardType(integer ? .numberPad : .decimalPad).multilineTextAlignment(.trailing)
            }
            problem(key)
        }
    }

    private func scale(_ title: String, _ value: Binding<Int?>) -> some View {
        Picker(title, selection: value) {
            Text("Not set").tag(Int?.none)
            ForEach(1...10, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
        }
    }

    @ViewBuilder private func problem(_ key: String) -> some View {
        if let message = model.fieldErrors[key] { Text(message).font(.footnote).foregroundStyle(Theme.negative) }
    }
}

/// The industries the person follows, grouped by sector.
private struct FocusPopup: View {
    @Bindable var model: ProfileViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame("Industries I follow") {
            List {
                ForEach(model.options.sectors) { sector in
                    Section(sector.name) {
                        ForEach(sector.industries) { industry in
                            Button {
                                if model.industryIDs.contains(industry.id) { model.industryIDs.remove(industry.id) } else { model.industryIDs.insert(industry.id) }
                            } label: {
                                HStack {
                                    Text(industry.name)
                                    Spacer()
                                    if model.industryIDs.contains(industry.id) { Image(systemName: "checkmark").accessibilityLabel("Chosen") }
                                }
                                .frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .tint(Theme.text)
                        }
                    }
                    .listRowBackground(Theme.panelRaised)
                }
            }
            .popupScroll()
        } footer: {
            Button("Done") { dismissPopup(dismiss) }.buttonStyle(.popupPrimary)
        }
    }
}
