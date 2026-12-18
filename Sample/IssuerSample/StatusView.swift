import IssuerProvisioning
import SwiftUI

struct StatusView: View {
    @State private var model = StatusModel()
    @FocusState private var isEditingDigits: Bool

    var body: some View {
        NavigationStack {
            Form {
                inputSection
                Section {
                    Button("Get status") { model.getStatus() }
                        .buttonStyle(.borderless)
                        .disabled(model.isWorking)
                    if model.isWorking {
                        ProgressView()
                    }
                }
                if let status = model.status {
                    resultSection(status)
                }
            }
            // A tap outside the text field, or a scroll, hides the keyboard. The tap gesture is
            // simultaneous so that the button and the toggle still receive their taps.
            .simultaneousGesture(TapGesture().onEnded { isEditingDigits = false })
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Issuer sample")
        }
    }

    private var inputSection: some View {
        Section {
            TextField("Last digits", text: $model.lastDigits, prompt: Text("1234, 5678"))
                .keyboardType(.numbersAndPunctuation)
                .focused($isEditingDigits)
                .onSubmit { model.getStatus() }
            Toggle("Requires authentication", isOn: $model.requiresAuthentication)
        } header: {
            Text("Issuer's cards")
        } footer: {
            Text("The last digits of each card, separated by commas.")
        }
    }

    private func resultSection(_ status: ProvisioningStatus) -> some View {
        Section {
            row("Card to add on this device", "passEntriesAvailable", status.passEntriesAvailable)
            row("Card to add on Apple Watch", "remotePassEntriesAvailable", status.remotePassEntriesAvailable)
            row("Login required", "requiresAuthentication", status.requiresAuthentication)
        } header: {
            Text("Status for Wallet")
        } footer: {
            Text("""
            Without Apple's entitlement, PassKit does not show any card to this app. Valid digits \
            therefore always count as a card to add, and the Watch is never checked.

            Digits the framework cannot use are ignored. The Xcode console shows why, and each step.
            """)
        }
    }

    private func row(_ title: String, _ property: String, _ value: Bool) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title)
                Text(property).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Text(value ? "Yes" : "No").bold()
        }
        .accessibilityElement(children: .combine)
    }
}
