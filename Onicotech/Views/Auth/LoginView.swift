import SwiftUI
internal import LocalAuthentication

struct LoginView: View {
    @EnvironmentObject var authManager: AuthenticationManager
    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showForgotPasswordAlert = false
    @State private var forgotPasswordEmail = ""
    @State private var forgotPasswordNotice: String? = nil
    @State private var showNoticeAlert = false
    @FocusState private var focusedField: Field?
    
    private enum Field: Hashable {
        case email, password
    }
    
    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !password.isEmpty &&
        !isLoading
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 40)
                    
                    // Logo & Title
                    VStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 56))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                        Text("Onicotech")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        Text("Gestione salone e appuntamenti")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 20)
                    
                    // Form
                    VStack(spacing: 16) {
                        TextField("Email", text: $email)
                            .textFieldStyle(.roundedBorder)
                            .textContentType(.emailAddress)
                            .emailKeyboard()
                            .submitLabel(.next)
                            .focused($focusedField, equals: .email)
                            .onSubmit {
                                focusedField = .password
                            }
                        
                        SecureField("Password", text: $password)
                            .textFieldStyle(.roundedBorder)
                            .textContentType(.password)
                            .submitLabel(.go)
                            .focused($focusedField, equals: .password)
                            .onSubmit {
                                if canSubmit {
                                    Task { await login() }
                                }
                            }
                        
                        HStack {
                            Spacer()
                            Button("Password dimenticata?") {
                                forgotPasswordEmail = email
                                showForgotPasswordAlert = true
                            }
                            .font(.footnote)
                            .foregroundStyle(Color.accentColor)
                        }
                    }
                    
                    // Error
                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                    }
                    
                    // Login Button
                    Button {
                        Task {
                            await login()
                        }
                    } label: {
                        Group {
                            if isLoading {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Accedi")
                                    .fontWeight(.semibold)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(canSubmit ? Color.accentColor : Color.secondary.opacity(0.3))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSubmit)
                    
                    // Biometrics
                    if authManager.canUseBiometrics {
                        Button {
                            Task {
                                await loginWithBiometrics()
                            }
                        } label: {
                            HStack {
                                Image(systemName: authManager.biometricsIconName)
                                Text("Accedi con \(authManager.biometricsName)")
                            }
                            .fontWeight(.medium)
                            .foregroundStyle(Color.accentColor)
                            .frame(minHeight: 44)
                        }
                        .disabled(isLoading)
                    }
                    
                    // Register Link
                    NavigationLink(destination: RegisterView()) {
                        Text("Non hai un account? Registrati")
                            .foregroundStyle(Color.accentColor)
                            .frame(minHeight: 44)
                    }
                    .padding(.top, 4)
                    
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .alert("Recupero Password", isPresented: $showForgotPasswordAlert) {
                TextField("Email del tuo account", text: $forgotPasswordEmail)
                    .emailKeyboard()
                Button("Invia Link") {
                    Task {
                        await sendForgotPassword()
                    }
                }
                Button("Annulla", role: .cancel) { }
            } message: {
                Text("Inserisci la tua email. Ti invieremo un link per reimpostare la tua password.")
            }
            .alert("Recupero Password", isPresented: $showNoticeAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(forgotPasswordNotice ?? "")
            }
        }
    }
    
    private func sendForgotPassword() async {
        let cleanEmail = forgotPasswordEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEmail.isEmpty else { return }
        do {
            let msg = try await APIClient.shared.forgotPassword(email: cleanEmail)
            forgotPasswordNotice = msg
            showNoticeAlert = true
            Haptics.play(.success)
        } catch {
            forgotPasswordNotice = "Se l'indirizzo email inserito è registrato, riceverai a breve un link per reimpostare la tua password."
            showNoticeAlert = true
            Haptics.play(.light)
        }
    }
    
    private func login() async {
        isLoading = true
        errorMessage = nil
        do {
            try await authManager.login(
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            Haptics.play(.success)
        } catch {
            errorMessage = "Credenziali non valide o errore di connessione."
            Haptics.play(.error)
        }
        isLoading = false
    }
    
    private func loginWithBiometrics() async {
        isLoading = true
        errorMessage = nil
        do {
            try await authManager.loginWithBiometrics()
            Haptics.play(.success)
        } catch AuthError.biometricsCancelled {
            // User cancelled biometrics, do not show error
        } catch let error as AuthError {
            errorMessage = error.localizedDescription
            Haptics.play(.error)
        } catch {
            errorMessage = "Autenticazione con \(authManager.biometricsName) non riuscita."
            Haptics.play(.error)
        }
        isLoading = false
    }
}

#Preview {
    LoginView()
        .environmentObject(AuthenticationManager())
}
