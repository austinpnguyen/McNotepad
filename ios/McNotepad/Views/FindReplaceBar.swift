import SwiftUI

struct FindReplaceState {
    var isPresented: Bool = false
    var showReplace: Bool = false
    var query: String = ""
    var replacement: String = ""
    var caseSensitive: Bool = false
    var wholeWord: Bool = false
    var useRegex: Bool = false
    var matches: [NSRange] = []
    var activeMatchIndex: Int? = nil
    var regexError: String? = nil

    mutating func recomputeMatches(in text: String) {
        guard isPresented, !query.isEmpty else {
            matches = []
            activeMatchIndex = nil
            regexError = nil
            return
        }

        let pattern: String
        if useRegex {
            pattern = wholeWord ? "\\b(?:\(query))\\b" : query
        } else {
            let escaped = NSRegularExpression.escapedPattern(for: query)
            pattern = wholeWord ? "\\b\(escaped)\\b" : escaped
        }

        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if !caseSensitive {
            options.insert(.caseInsensitive)
        }

        do {
            let regex = try NSRegularExpression(pattern: pattern, options: options)
            let fullRange = NSRange(location: 0, length: (text as NSString).length)
            let results = regex.matches(in: text, options: [], range: fullRange)
                .map(\.range)
                .filter { $0.length > 0 }
            matches = results
            regexError = nil
            if results.isEmpty {
                activeMatchIndex = nil
            } else if let idx = activeMatchIndex, idx < results.count {
                activeMatchIndex = idx
            } else {
                activeMatchIndex = 0
            }
        } catch {
            matches = []
            activeMatchIndex = nil
            regexError = "Invalid regex"
        }
    }
}

struct FindReplaceBar: View {
    @Binding var state: FindReplaceState
    let onFindNext: () -> Void
    let onFindPrev: () -> Void
    let onReplaceOne: () -> Void
    let onReplaceAll: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        state.showReplace.toggle()
                    }
                } label: {
                    Image(systemName: state.showReplace ? "chevron.down" : "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 24, height: 28)
                }
                .buttonStyle(.plain)

                TextField("Find", text: $state.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .onSubmit(onFindNext)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 7))

                if !state.query.isEmpty {
                    Text(matchBadge)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(state.matches.isEmpty ? .red : .secondary)
                        .fixedSize()
                }

                Button(action: onFindPrev) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                Button(action: onFindNext) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 26, height: 28)
                }
                .buttonStyle(.plain)
            }

            if state.showReplace {
                HStack(spacing: 6) {
                    Spacer().frame(width: 24)
                    TextField("Replace", text: $state.replacement)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 7))

                    Button("Replace", action: onReplaceOne)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 6))

                    Button("All", action: onReplaceAll)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 6))
                }
            }

            HStack(spacing: 8) {
                Spacer().frame(width: 24)
                pillToggle("Aa", isOn: $state.caseSensitive)
                pillToggle("W", isOn: $state.wholeWord)
                pillToggle(".*", isOn: $state.useRegex)
                Spacer()
                if let err = state.regexError {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private var matchBadge: String {
        if state.regexError != nil { return "Err" }
        if state.matches.isEmpty { return "0/0" }
        let idx = (state.activeMatchIndex ?? 0) + 1
        return "\(idx)/\(state.matches.count)"
    }

    private func pillToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(isOn.wrappedValue ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(isOn.wrappedValue ? Color.accentColor.opacity(0.16) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(isOn.wrappedValue ? Color.accentColor : Color.secondary.opacity(0.35), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
