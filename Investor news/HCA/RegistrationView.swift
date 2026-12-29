import SwiftUI

struct RegistrationView: View {
    let event: VideosyncEvent
    let onRegistered: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var fields: [VideosyncField]
    @State private var privacyAccepted = false
    @State private var isVisible = false
    @State private var isSubmitting = false
    @State private var failed = false

    init(event: VideosyncEvent, onRegistered: @escaping () -> Void) {
        self.event = event
        self.onRegistered = onRegistered
        let fields = (event.registration?.fields ?? []).map { field -> VideosyncField in
            var field = field
            if field.isTextEntry, (field.value ?? "").isEmpty {
                field.value = UserDefaults.standard.string(forKey: "registration." + field.key)
            }
            return field
        }
        _fields = State(initialValue: fields)
    }

    private var privacyText: AttributedString? {
        guard let text = event.registration?.privacyText else { return nil }
        let linked = event.registration?.privacyURL.map { url in
            text.replacingOccurrences(of: #"\[([^\]]+)\]"#, with: "[$1](\(url.absoluteString))", options: .regularExpression)
        } ?? text
        return (try? AttributedString(markdown: linked)) ?? AttributedString(text)
    }

    private var canSubmit: Bool {
        let fieldsValid = fields.allSatisfy { field in
            guard field.required else { return true }
            switch field.type {
            case "checkbox": return field.choices?.contains(where: \.selected) == true
            case "email": return (field.value ?? "").contains("@")
            default: return !(field.value ?? "").trimmingCharacters(in: .whitespaces).isEmpty
            }
        }
        return !fields.isEmpty && fieldsValid && (privacyText == nil || privacyAccepted) && !isSubmitting
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach($fields) { $field in
                        if field.isTextEntry {
                            TextField(field.title, text: Binding(get: { field.value ?? "" }, set: { field.value = $0 }))
                                .textContentType(contentType(for: field))
                                .keyboardType(keyboard(for: field))
                                .textInputAutocapitalization(field.type == "email" ? .never : .words)
                                .autocorrectionDisabled()
                        }
                    }
                }

                ForEach($fields) { $field in
                    if let choices = field.choices, !choices.isEmpty {
                        Section(field.title) {
                            if field.type == "checkbox" {
                                ForEach(choices.indices, id: \.self) { index in
                                    Toggle(choices[index].value, isOn: Binding(
                                        get: { field.choices?[index].selected ?? false },
                                        set: { field.choices?[index].selected = $0 }
                                    ))
                                }
                            } else {
                                Picker(field.title, selection: Binding(
                                    get: { field.value ?? "" },
                                    set: { newValue in
                                        field.value = newValue
                                        field.choices = field.choices?.map { .init(value: $0.value, selected: $0.value == newValue) }
                                    }
                                )) {
                                    ForEach(choices, id: \.value) { choice in
                                        Text(choice.value).tag(choice.value)
                                    }
                                }
                            }
                        }
                    }
                }

                if event.registration?.showsInParticipants == true {
                    Section {
                        Toggle("Show my name to other participants", isOn: $isVisible)
                    }
                }

                if let privacyText {
                    Section {
                        Toggle(isOn: $privacyAccepted) {
                            Text(privacyText)
                        }
                    }
                }

                Section {
                } footer: {
                    VStack(alignment: .leading, spacing: 10) {
                        if event.id.hasPrefix(Demo.samplePrefix) {
                            DemoBadge()
                        }
                        Text("This build never sends a sign-up. Your answers stay on this iPhone.")
                    }
                }

                if failed {
                    Section {
                        Text("Could not sign up. Try again.")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Sign up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSubmitting {
                        ProgressView()
                    } else {
                        Button(role: .confirm) {
                            submit()
                        }
                        .disabled(!canSubmit)
                    }
                }
            }
        }
    }

    private func contentType(for field: VideosyncField) -> UITextContentType? {
        switch field.key {
        case "FNAME": .givenName
        case "LNAME": .familyName
        case "EMAIL": .emailAddress
        case "COMPANY": .organizationName
        case "POSITION": .jobTitle
        default: nil
        }
    }

    private func keyboard(for field: VideosyncField) -> UIKeyboardType {
        switch field.type {
        case "email": .emailAddress
        case "phone", "tel": .phonePad
        default: .default
        }
    }

    private func submit() {
        isSubmitting = true
        failed = false
        Task {
            do {
                try await Videosync.register()
                for field in fields where field.isTextEntry {
                    UserDefaults.standard.set(field.value, forKey: "registration." + field.key)
                }
                RegisteredEvents.insert(event.id)
                onRegistered()
                dismiss()
            } catch {
                failed = true
            }
            isSubmitting = false
        }
    }
}

extension VideosyncField {
    var isTextEntry: Bool {
        if ["text", "email", "tel", "phone", "number", "url", "textarea", "string"].contains(type) {
            return true
        }
        return required && !["checkbox", "radio", "select", "hidden", "paragraph", "html"].contains(type)
    }
}

enum RegistrationAnswers {
    private static let prefix = "registration."

    private static var keys: [String] {
        UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.hasPrefix(prefix) }
    }

    static var isEmpty: Bool {
        keys.isEmpty
    }

    static func forget() {
        for key in keys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

enum RegisteredEvents {
    private static let key = "registeredEvents"

    static func contains(_ id: String) -> Bool {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(id)
    }

    static func insert(_ id: String) {
        var ids = UserDefaults.standard.stringArray(forKey: key) ?? []
        guard !ids.contains(id) else { return }
        ids.append(id)
        UserDefaults.standard.set(ids, forKey: key)
    }
}
