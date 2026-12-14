// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

/// Settings-only, typed-confirmation factory reset for KFN Droid's local sandbox.
/// Delayed until the next cold launch so QEMU and native games have closed.
struct KFNFactoryResetSettings: View {
    @State private var confirmReset = false
    @State private var typedConfirmation = ""
    @State private var resetPending = KFNFactoryReset.isRequested()
    @State private var errorMessage: String?

    var body: some View {
        HuskForm {
            Section {
                Button(role: .destructive) {
                    typedConfirmation = ""
                    errorMessage = nil
                    confirmReset = true
                } label: {
                    Label("Erase All KFN Droid Data", systemImage: "trash.fill")
                }
                .disabled(resetPending)

                if resetPending {
                    Text("Reset scheduled. Fully close KFN Droid from the app switcher, then reopen it to erase its data.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Factory Reset")
            } footer: {
                Text("Deletes KFN Droid's local Android images, snapshots, downloaded APKs, games, save data, logs, preferences and caches. Cannot be undone. Does not erase iOS data, other applications, shared Keychain items or online accounts.")
            }
        }
        .huskForm()
        .navigationTitle("Factory Reset")
        .onAppear { resetPending = KFNFactoryReset.isRequested() }
        .alert("Permanently erase all KFN Droid data?", isPresented: $confirmReset) {
            TextField("Type RESET", text: $typedConfirmation)
                .textInputAutocapitalization(.characters)
            Button("Erase on Next Launch", role: .destructive) {
                guard typedConfirmation == "RESET" else { return }
                do {
                    try KFNFactoryReset.request()
                    resetPending = true
                } catch {
                    errorMessage = "Unable to schedule reset. Your data has not been erased."
                }
            }
            .disabled(typedConfirmation != "RESET")
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Type RESET to confirm. Then fully close and reopen KFN Droid. All local app data and installed Android files will be deleted before the app starts. This cannot be undone.")
        }
    }
}
