import SwiftUI

struct RegisterView: View {
    @EnvironmentObject var authManager: AuthenticationManager
    @Environment(\.dismiss) var dismiss
    
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    
    @State private var isLoading = false
    @State private var errorMessage: String?
    @FocusState private var focusedField: Field?
    
    private enum Field: Hashable {
        case firstName, lastName, email, password, confirmPassword
    }
    
    private var hasMinimumLength: Bool {
        password.count >= 6
    }
    
    private var passwordsMatch: Bool {
        !confirmPassword.isEmpty && password == confirmPassword
    }
    
    private var isValid: Bool {
        !firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        hasMinimumLength &&
        passwordsMatch
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 8) {
                    Text("Crea Account")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    Text("Inizia a gestire il tuo salone")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 24)
                
                // Form
                VStack(spacing: 14) {
                    TextField("Nome", text: $firstName)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.givenName)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .firstName)
                        .onSubmit { focusedField = .lastName }
                    
                    TextField("Cognome", text: $lastName)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.familyName)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .lastName)
                        .onSubmit { focusedField = .email }
                    
                    TextField("Email", text: $email)
                        .textFieldStyle(.roundedBorder)
                        .emailKeyboard()
                        .textContentType(.emailAddress)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .email)
                        .onSubmit { focusedField = .password }
                    
                    SecureField("Password", text: $password)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.newPassword)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .password)
                        .onSubmit { focusedField = .confirmPassword }
                    
                    SecureField("Conferma Password", text: $confirmPassword)
                        .textFieldStyle(.roundedBorder)
                        .textContentType(.newPassword)
                        .submitLabel(.go)
                        .focused($focusedField, equals: .confirmPassword)
                        .onSubmit {
                            if isValid && !isLoading {
                                Task { await register() }
                            }
                        }
                    
                    // Inline password requirement hints
                    VStack(alignment: .leading, spacing: 6) {
                        passwordHintRow(
                            met: hasMinimumLength,
                            text: "Almeno 6 caratteri"
                        )
                        passwordHintRow(
                            met: passwordsMatch,
                            text: "Le password coincidono"
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
                }
                
                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                }
                
                Button {
                    Task {
                        await register()
                    }
                } label: {
                    Group {
                        if isLoading {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Text("Registrati")
                                .fontWeight(.semibold)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(isValid && !isLoading ? Color.accentColor : Color.secondary.opacity(0.3))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(!isValid || isLoading)
                
                Button("Hai già un account? Accedi") {
                    dismiss()
                }
                .foregroundStyle(Color.accentColor)
                .frame(minHeight: 44)
            }
            .padding(.horizontal, 24)
            .padding(.vertical)
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }
    
    private func passwordHintRow(met: Bool, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .font(.caption)
                .foregroundStyle(met ? .green : .secondary)
            Text(text)
                .font(.caption)
                .foregroundStyle(met ? .green : .secondary)
        }
    }
    
    private func register() async {
        isLoading = true
        errorMessage = nil
        do {
            try await authManager.register(
                firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            Haptics.play(.success)
        } catch {
            Haptics.play(.error)
            errorMessage = "Errore durante la registrazione. Riprova."
        }
        isLoading = false
    }
}

#Preview {
    RegisterView()
        .environmentObject(AuthenticationManager())
}
