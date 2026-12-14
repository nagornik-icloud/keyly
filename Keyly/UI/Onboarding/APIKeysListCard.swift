import SwiftUI

/// The key list of "AI keys": the privacy note, the keys grouped by provider and — right after a key
/// is added here — a line saying where it is picked.
///
/// A view of its own because that line needs state, and the window's state lives in `OnboardingView`;
/// the line concerns only this card and is forgotten when the section is left.
struct APIKeysListCard<Row: View>: View {
    let keys: [APIKeyEntry]
    /// The Keychain read hasn't finished: an empty list is not "no keys" yet.
    let keysLoading: Bool
    /// The list could not be read (Keychain refused, unreadable data): empty means "unknown".
    let keysUnknown: Bool
    @ViewBuilder let row: (APIKeyEntry) -> Row
    /// Screens where a key can be picked, and opening one of them by index.
    let pickPlaces: (APIKeyEntry) -> [String]
    let onOpenPickPlace: (APIKeyEntry, Int) -> Void
    /// QA capture: a still mark instead of the spinner (`ImageRenderer` draws `ProgressView` as a yellow box).
    var snapshot = false

    /// Keys present when the card appeared or last changed: a new id is a key just added.
    @State private var knownIds: Set<UUID>?
    @State private var addedKeyId: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            privacyNote
            if let added = keys.first(where: { $0.id == addedKeyId }) {
                APIKeyLinksLine(prefix: "keys.added".loc(added.name), names: pickPlaces(added),
                                identifier: "keyly.keys.added.pick",
                                open: { onOpenPickPlace(added, $0) })
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("keyly.keys.added")
            }
            list
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .keylyCard()
        .onAppear {
            if !keysLoading { knownIds = Set(keys.map(\.id)) }
        }
        // The read finishing fills the list too — those keys are not "just added". Until it has
        // finished there is nothing to compare with.
        .onChange(of: keys) { _, now in
            if let knownIds, !keysLoading, let added = now.last(where: { !knownIds.contains($0.id) }) {
                addedKeyId = added.id
            }
            if !keysLoading { knownIds = Set(now.map(\.id)) }
        }
    }

    /// Privacy is a QUIET note (lime only on the shield icon), not a loud banner.
    private var privacyNote: some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            Image(systemName: "lock.shield")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Colors.accent)
            Text("keys.section.privacy".loc)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.fgMuted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.bottom, Theme.Space.xs)
    }

    @ViewBuilder private var list: some View {
        if keys.isEmpty && keysLoading {
            // Not "no keys": the Keychain hasn't answered yet — when macOS asks for the password,
            // until that is answered.
            HStack(alignment: .top, spacing: Theme.Space.s) {
                if snapshot {
                    Image(systemName: "circle.dotted")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.fgMuted)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text("keys.loading".loc)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("keyly.keys.loading")
        } else if keys.isEmpty && keysUnknown {
            Text("keys.unreadable".loc)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.warning)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("keyly.keys.unreadable")
        } else if keys.isEmpty {
            Text("keys.empty".loc)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.fgDim)
        } else {
            // One heading for the screen (its header); providers are plain-text group titles, not a
            // second row of small dim labels under an "API KEYS" / "SAVED KEYS" pair.
            ForEach(APIProvider.allCases.filter { provider in keys.contains { $0.provider == provider } },
                    id: \.self) { provider in
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text(provider.title)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.fgMuted)
                    ForEach(keys.filter { $0.provider == provider }) { key in
                        row(key)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}
