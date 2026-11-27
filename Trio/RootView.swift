import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject private var session: ShopSession
    @State private var summary: CalibrationDocument?
    @State private var showSavePanel = false

    #if DEBUG || TRIO_LOCAL_TRIAL
    @State private var showDeveloperDetails = false
    #endif

    @ViewBuilder private var shop: some View {
        if let email = session.signedInEmail {
            ShopViews(email: email, onSignOut: session.signOut, authorizeOrder: session.placeOrder,
                      loadDeliveryAddress: session.loadDeliveryAddress, saveDeliveryAddress: session.saveDeliveryAddress,
                      checkoutTrace: session.traceHook(.checkout, email: email))
                .id(email)
        } else {
            AccountView()
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            #if DEBUG || TRIO_LOCAL_TRIAL
            HStack(spacing: 14) {
                Image(systemName: "waveform.path.ecg")
                    .foregroundStyle(session.inspector.isEnabled ? Color.accentColor : .secondary)
                    .accessibilityHidden(true)
                Toggle("Developer Mode", isOn: Binding(
                    get: { session.inspector.isEnabled },
                    set: { session.inspector.setEnabled($0) }
                ))
                .toggleStyle(.switch)
                .fixedSize()
                .accessibilityIdentifier("dev.mode")
                if session.inspector.isEnabled {
                    Text("Recording trial clicks in memory").foregroundStyle(.secondary)
                } else {
                    Text("Show the click graph and verification details").foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(height: 42)
            .background(.bar)
            Divider()
            #endif
            shop
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            #if DEBUG || TRIO_LOCAL_TRIAL
            if session.inspector.isEnabled {
                Divider()
                DeveloperGraphBar(inspector: session.inspector, onShowDetails: { showDeveloperDetails = true })
            }
            #endif
        }
        .frame(minWidth: 850, minHeight: 610)
        #if DEBUG || TRIO_LOCAL_TRIAL
        .sheet(isPresented: $showDeveloperDetails) {
            VStack(spacing: 0) {
                ClickInspectorView(inspector: session.inspector)
                Divider()
                HStack { Spacer(); Button("Done") { showDeveloperDetails = false }.keyboardShortcut(.cancelAction) }
                    .padding(12)
            }
            .frame(width: 720, height: 575)
        }
        #endif
        .sheet(isPresented: Binding(
            get: { session.challenge != nil },
            set: { if !$0 { session.cancelVerification() } }
        )) {
            VerificationView()
                .environmentObject(session)
        }
        .confirmationDialog("Save your calibration summary?", isPresented: $session.showCalibrationConsent) {
            Button("Choose Save Location…") {
                do {
                    if let data = try session.calibrationSummary() {
                        summary = CalibrationDocument(data: data)
                        showSavePanel = true
                    } else {
                        session.operationError = "More verified trackpad presses are needed before a trial summary is available."
                    }
                } catch {
                    session.operationError = error.localizedDescription
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Save a local file for an optional authentication study. It contains a random study ID, a sample count and a summary of pressure variation. A researcher can use it with other participants’ summaries to tune authentication. Your email, click locations and individual presses are excluded.")
        }
        .fileExporter(isPresented: $showSavePanel, document: summary, contentType: .json,
                      defaultFilename: "Form and Field calibration") { result in
            summary = nil
            if case .failure(let error) = result { session.operationError = error.localizedDescription }
        }
        .alert("Couldn’t complete this request", isPresented: Binding(
            get: { session.operationError != nil },
            set: { if !$0 { session.operationError = nil } }
        )) {
            Button("OK") { session.operationError = nil }
        } message: {
            Text(session.operationError ?? "")
        }
    }
}

private struct CalibrationDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct AccountView: View {
    @EnvironmentObject private var session: ShopSession
    @State private var creating = false
    @State private var email = ""
    @State private var password = ""
    @State private var accepted = false
    @State private var showTerms = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?
    private enum Field { case email, password }

    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && !password.isEmpty && (!creating || accepted)
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Label("Form & Field", systemImage: "square.stack.3d.up")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color(red: 0.16, green: 0.19, blue: 0.16))
                    .padding(30)
                Spacer()
                Image("tasklamp")
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel("Sage task lamp from the desk collection")
                Spacer()
                VStack(alignment: .leading, spacing: 5) {
                    Text("The desk collection")
                        .font(.system(size: 27, weight: .medium, design: .serif))
                    Text("Lighting, stationery and desk accessories")
                        .font(.callout)
                }
                .foregroundStyle(Color(red: 0.17, green: 0.20, blue: 0.17))
                .padding(30)
            }
            .frame(minWidth: 320, idealWidth: 370, maxWidth: 440, maxHeight: .infinity)
            .background(Color(red: 0.93, green: 0.92, blue: 0.89))

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(creating ? "Create an account" : "Sign in")
                            .font(.system(size: 31, weight: .semibold))
                        Text(creating ? "Shop the collection and check out on this Mac." : "Sign in to shop the collection.")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text("Email address").font(.headline)
                        TextField("you@example.com", text: $email)
                            .textContentType(.emailAddress)
                            .focused($focus, equals: .email)
                            .onSubmit { focus = .password }
                        Text("Password").font(.headline).padding(.top, 8)
                        SecureField(creating ? "At least 8 characters" : "Enter your password", text: $password)
                            .textContentType(creating ? .newPassword : .password)
                            .focused($focus, equals: .password)
                            .onSubmit {
                                guard canSubmit, session.challenge == nil else { return }
                                session.traceHook(creating ? .signup : .signIn, email: email)?(
                                    ClickTrace(readings: [], duration: nil, trackpad: nil, button: nil,
                                               ambiguous: false, keyboard: true))
                                submit(nil)
                            }
                    }
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)

                    if creating {
                        VStack(alignment: .leading, spacing: 8) {
                            Button("Read Terms and Conditions") { showTerms = true }
                                .buttonStyle(.link)
                            Text(ShopTerms.disclosure)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Toggle("I agree to the Terms and Conditions", isOn: $accepted)
                                .toggleStyle(.checkbox)
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.callout)
                            .accessibilityLabel("Error. " + errorMessage)
                    }

                    TrialClickButton(title: creating ? "Create Account" : "Sign In", enabled: canSubmit,
                                     onTrace: session.traceHook(creating ? .signup : .signIn, email: email)) { sample in
                        submit(sample)
                    }
                    .frame(width: 230, height: 40)

                    HStack(spacing: 5) {
                        Text(creating ? "Already have an account?" : "New here?")
                            .foregroundStyle(.secondary)
                        Button(creating ? "Sign in" : "Create an account") {
                            creating.toggle()
                            password = ""
                            accepted = false
                            errorMessage = nil
                            focus = .email
                        }
                        .buttonStyle(.link)
                    }
                }
                .padding(34)
                .frame(maxWidth: 465, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .sheet(isPresented: $showTerms) { ShopTerms() }
    }

    private func submit(_ sample: TrialSample?) {
        guard canSubmit, session.challenge == nil else { return }
        errorMessage = nil
        do {
            if creating {
                try session.register(email: email, password: password, sample: sample)
            } else {
                try session.signIn(email: email, password: password, sample: sample)
            }
            password = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct VerificationView: View {
    @EnvironmentObject private var session: ShopSession
    @State private var code = ""
    @State private var feedback = ""
    @FocusState private var focused: Bool

    var body: some View {
        if let pending = session.challenge {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 30))
                    .foregroundStyle(.tint)
                Text(pending.sample == nil ? "Verify your identity" : "Suspicious activity")
                    .font(.title.bold())
                Text("Enter the one-time code for " + pending.email + " to " + (pending.operation == .checkout ? "place this order." : "finish signing in."))
                if ShopCode.usesDevelopmentCode {
                    Text("Local development code: 123456").font(.callout).foregroundStyle(.secondary)
                }
                #if DEBUG || TRIO_LOCAL_TRIAL
                if session.inspector.isEnabled, let reason = session.inspector.records.last?.explanation {
                    LabeledContent("Developer Mode") { Text(reason) }
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
                #endif
                TextField("6-digit code", text: $code)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .textContentType(.oneTimeCode)
                    .focused($focused)
                    .onSubmit(verify)
                if !feedback.isEmpty { Text(feedback).font(.callout) }
                Button(ShopCode.usesDevelopmentCode ? "Restart code timer" : "Request a new code") {
                    session.resendCode()
                    code = ""
                    feedback = ShopCode.usesDevelopmentCode ? "The five-minute timer has restarted." : "A new code is ready."
                }
                .buttonStyle(.link)
                Divider()
                HStack {
                    Button("Cancel", action: session.cancelVerification)
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Verify Code", action: verify)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(code.count != 6)
                }
            }
            .padding(28)
            .frame(width: 430)
            .onAppear { focused = true }
        }
    }

    private func verify() {
        guard code.count == 6 else { return }
        do { try session.verify(code) }
        catch { feedback = error.localizedDescription }
    }
}

struct TestMailboxView: View {
    @EnvironmentObject private var session: ShopSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Local test mailbox", systemImage: "tray")
                .font(.title2.bold())
            if let pending = session.challenge {
                Text(pending.email).foregroundStyle(.secondary)
                Text(pending.code.value)
                    .font(.system(size: 32, weight: .medium, design: .monospaced))
                    .textSelection(.enabled)
                    .accessibilityLabel("Verification code " + pending.code.value)
                Text("This code expires in five minutes.")
            } else {
                Text("Codes for active sign-in and checkout requests appear here.")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .frame(minWidth: 360, minHeight: 170, alignment: .leading)
    }
}
