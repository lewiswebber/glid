//
//  ImportPhraseView.swift
//  Glid
//

import SwiftUI

/// Entering the recovery phrase of the wallet to import. Each word typed or pasted becomes a numbered pill, which a cross
/// takes out again. While typing, the words it could be are offered above the keyboard: tapping one, or pressing space
/// or return, adds it. A pasted phrase goes in as pills at once. Once the words make a valid phrase of 12 or 24 words (the
/// last word carries a checksum, so a mistyped one is caught), Import wallet takes the place of the suggestions, until the
/// next word is started. Advanced is for the passphrase some wallets add to their phrase.
///
/// Importing looks for where the wallet's money is, on the network, which takes a moment: the flow puts a loading screen over
/// this one meanwhile (`OnboardingView.importPhrase`), and what went wrong (no connection, a wallet that is already here) is
/// shown under the words.
struct ImportPhraseView: View {
    /// How many words are in the phrase, for the Clear all button in the top bar, which isn't part of this screen.
    @Binding var wordCount: Int
    /// Counts the times Clear all has been tapped there.
    let clearRequests: Int
    /// Imports the words, with the passphrase if one was entered. It says itself (on a toast) when it goes wrong.
    let onImport: ([String], String?) async -> Void

    /// A word in the phrase. Its own id, since a phrase can have the same word twice and a word moves up as those before
    /// it are removed.
    private struct Entry: Identifiable {
        let id = UUID()
        let word: String
    }

    @State private var entries: [Entry] = []
    @State private var text = ""
    @FocusState private var isFocused: Bool
    @Environment(\.isShortScreen) private var isShort
    /// Whether the person has scrolled away from the end by hand. While they have, typing doesn't pull the screen back
    /// down to the field.
    @State private var isBrowsing = false
    @State private var isAtEnd = true
    @State private var isDragging = false
    /// The optional passphrase, under Advanced.
    @State private var passphrase = ""
    @State private var showsAdvanced = false
    @State private var showsPassphrase = false
    @State private var isPassphraseFocused = false
    /// True while the network is being asked where the wallet's money is.
    @State private var isChecking = false
    /// What went wrong with the last import, until something changes.

    /// The most words a phrase has: the field closes there.
    private let phraseLength = RecoveryPhrase.validLengths.max() ?? 24
    /// How tall the soft edges are where the words scroll away, at the top and above the suggestions.
    private let edgeFadeHeight = UISettings.spacingXL
    private let endID = "end of words"
    /// How many suggestions are offered. One letter can start over a hundred words.
    private let maxSuggestions = 20

    private var isComplete: Bool { entries.count == phraseLength }
    /// TEMPORARY: with `DevSettings.acceptsAnyRecoveryPhrase` on, and the sample wallets in use, the words only have to be on
    /// the list (they always are, see `resolve`) and a right number, with no checksum. A real wallet always checks it.
    private var isValidPhrase: Bool {
        if DevSettings.acceptsAnyRecoveryPhrase && DevSettings.dataSource == .mock {
            return RecoveryPhrase.validLengths.contains(entries.count)
        }
        return RecoveryPhrase.isValid(entries.map(\.word))
    }

    /// The words in the field, lowercased and without the numbers and punctuation a pasted phrase may have.
    private var typedWords: [String] {
        text.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map { $0.filter(\.isLetter) }
            .filter { !$0.isEmpty }
    }

    /// The words the one being typed could be.
    private var suggestions: [String] {
        guard typedWords.count == 1, let prefix = typedWords.first else { return [] }
        return BIP39Wordlist.words(withPrefix: prefix, limit: maxSuggestions)
    }

    /// A typed or pasted word that isn't on the list, if there is one.
    private var unknownWord: String? {
        if typedWords.count == 1 { return suggestions.isEmpty ? typedWords.first : nil }
        return typedWords.first { BIP39Wordlist.indices[$0] == nil }
    }

    var body: some View {
        // What the person can do next rides on top of the keyboard, under the words, which scroll away at both edges
        // with a soft fade.
        VStack(spacing: 0) {
            ScrollViewReader { scroll in
                ScrollView {
                    content
                }
                .scrollBounceBehavior(.basedOnSize)
                // No scroll bar: when it showed, with a full phrase, it took room from the content and moved it sideways.
                .scrollIndicators(.hidden)
                .mask { edgeFade }
                .onScrollGeometryChange(for: Bool.self) { scroll in
                    // At the end, give or take a few points.
                    scroll.contentOffset.y >= scroll.contentSize.height + scroll.contentInsets.bottom
                        - scroll.containerSize.height - 8
                } action: { _, atEnd in
                    isAtEnd = atEnd
                }
                .onScrollPhaseChange { _, phase in
                    // Dragging by hand, as opposed to the scrolling done here, which is animated.
                    if phase == .interacting { isDragging = true }
                    if phase == .idle {
                        if isDragging { isBrowsing = !isAtEnd }
                        isDragging = false
                    }
                }
                // Follows the field as words are added, and as it grows while typing, so it is never behind the
                // suggestions. A new word counts as typing again, after browsing.
                .onChange(of: entries.count) {
                    isBrowsing = false
                    scrollToEnd(scroll)
                }
                .onChange(of: text) {
                    if !isBrowsing { scrollToEnd(scroll) }
                }
            }

            bottomBar
                .stepContent()
                .padding(.bottom, StepLayout.keyboardGap(isShort: isShort))
        }
        .onChange(of: text) { process() }
        .onChange(of: entries.count) { wordCount = entries.count }
        .onChange(of: clearRequests) { clearAll() }
        .onDisappear { wordCount = 0 }
        .sensoryFeedback(.selection, trigger: entries.count)
        .task { await focusField() }
    }

    /// The words fade out over a short distance at the top and at the bottom, where the suggestions are, instead of
    /// being cut off.
    private var edgeFade: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: edgeFadeHeight)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: edgeFadeHeight)
        }
    }

    // MARK: Content

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepHeading(
                title: "Enter your recovery phrase",
                message: "Type or paste your 12 or 24 words, separated by spaces."
            )

            FlowLayout(spacing: UISettings.spacingXS) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    PhrasePill(word: entry.word, number: index + 1, onRemove: { remove(entry) })
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
            .padding(.top, StepLayout.headingGap(isShort: isShort))

            if !isComplete {
                ClearableTextField(
                    "Recovery phrase word",
                    text: $text,
                    prompt: entries.isEmpty ? "Type or paste" : "Next word",
                    // A field that may grow takes Return as a new line, which is read as a space below: the keyboard
                    // stays up, and the word is added.
                    lineLimit: 1...3,
                    isFocused: $isFocused
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.top, entries.isEmpty ? 0 : UISettings.spacingMedium)
            }

            problem

            advanced

            // The end of the words, with room for the soft edge above the suggestions: the field is scrolled to just
            // above it.
            Color.clear
                .frame(height: edgeFadeHeight)
                .id(endID)
        }
        .stepContent()
    }

    /// What is wrong, if anything: a word that isn't on the list, or a full phrase that doesn't check out.
    @ViewBuilder
    private var problem: some View {
        if let unknownWord {
            Text("“\(unknownWord)” isn't a recovery phrase word.")
                .appFont(.tiny)
                .foregroundStyle(.red)
        } else if isComplete && !isValidPhrase {
            Text("This isn't a valid recovery phrase. Check the words and their order.")
                .appFont(.tiny)
                .foregroundStyle(.red)
                // The field, which gives the other message its room, is gone: the pills are right above.
                .padding(.top, UISettings.spacingLarge)
        } else if entries.count == 12 && !isValidPhrase && text.isEmpty {
            // A 24-word phrase passes through 12 words on its way, so this isn't an error yet.
            Text("These 12 words don't make a valid phrase. Check them, or keep going if you have 24 words.")
                .appFont(.tiny)
                .stepText(0.5)
                .padding(.top, UISettings.spacingLarge)
        }
    }

    /// The passphrase, hidden behind Advanced: only some wallets use one. Without the right one the wallet that opens is a
    /// different, empty one, which is why it is here at all.
    @ViewBuilder
    private var advanced: some View {
        if isValidPhrase && DevSettings.showsImportPassphrase {
            if showsAdvanced {
                VStack(alignment: .leading, spacing: UISettings.spacingMedium) {
                    Text("Only if you added a passphrase to this wallet. Without the right one, an empty wallet opens instead.")
                        .appFont(.tiny)
                        .stepText(0.5)
                    PasswordTextField(
                        title: "Passphrase (optional)",
                        text: $passphrase,
                        isRevealed: showsPassphrase,
                        isFocused: $isPassphraseFocused,
                        returnKey: .done,
                        onSubmit: { isPassphraseFocused = false }
                    )
                    .padding(.trailing, PasswordVisibilityButton.width)
                    .overlay(alignment: .trailing) { PasswordVisibilityButton(isShown: $showsPassphrase) }
                }
                .padding(.top, UISettings.spacingLarge)
            } else {
                TextButton("Advanced", size: .small) {
                    withAnimation(StepTiming.step) { showsAdvanced = true }
                    isFocused = false
                    Task { isPassphraseFocused = true }
                }
                .padding(.top, UISettings.spacingMedium)
            }
        }
    }

    // MARK: Bottom

    @ViewBuilder
    private var bottomBar: some View {
        if isComplete || (isValidPhrase && text.isEmpty) {
            PillButton("Import wallet", style: .black, size: .large, action: startImport)
                .disabled(!isValidPhrase || isChecking)
                .opacity(isValidPhrase && !isChecking ? 1 : 0.5)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: isValidPhrase)
        } else {
            suggestionStrip
        }
    }

    /// The words the one being typed could be, to tap. Always as tall as a pill, so the screen doesn't jump as it fills.
    private var suggestionStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: UISettings.spacingXS) {
                ForEach(suggestions, id: \.self) { word in
                    Button { add([word]) } label: {
                        PhrasePill(word: word)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add \(word)")
                }
            }
        }
        .scrollIndicators(.hidden)
        // Scrolls from edge to edge of the screen the content is inset in, and is cut off there, instead of the pills running on
        // past the sides of a sheet.
        .contentMargins(.horizontal, StepLayout.contentInset, for: .scrollContent)
        .padding(.horizontal, -StepLayout.contentInset)
        .frame(height: UISettings.sizeMedium)
        .overlay(alignment: .leading) {
            // Only the first time, while the phrase is empty: with words in, it would be space taken for nothing.
            if text.isEmpty && entries.isEmpty {
                Text("Suggestions appear as you type.")
                    .appFont(.tiny)
                    .stepText(0.5)
                    // The strip reaches out over the content's inset.
                    .padding(.leading, StepLayout.contentInset)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: Importing

    private func startImport() {
        guard isValidPhrase, !isChecking else { return }
        isChecking = true
        isFocused = false
        isPassphraseFocused = false
        let words = entries.map(\.word)
        let phrasePassphrase = passphrase.isEmpty ? nil : passphrase
        Task {
            await onImport(words, phrasePassphrase)
            isChecking = false
        }
    }

    // MARK: Adding and removing words

    /// Turns the words in the field that are finished into pills. A word is finished once a space or Return follows it,
    /// and all words of a pasted phrase are. What is left, the word still being typed or one that isn't on the list,
    /// stays in the field.
    private func process() {
        let words = typedWords
        guard !words.isEmpty else {
            if !text.isEmpty { text = "" }
            return
        }
        let endsWithSpace = text.last?.isWhitespace == true
        let isPaste = words.count > 1
        let finishedCount = (endsWithSpace || isPaste) ? words.count : words.count - 1
        guard finishedCount > 0 else { return }

        var added: [String] = []
        for word in words[..<finishedCount] {
            // A typed word can be finished with the one word it could only be; a pasted one has to be spelled out.
            guard let resolved = resolve(word, allowsCompletion: !isPaste) else { break }
            added.append(resolved)
        }
        add(added)
        // What wasn't turned into a word stays in the field.
        let remaining = words[added.count...].joined(separator: " ")
        if text != remaining { text = remaining }
    }

    private func resolve(_ word: String, allowsCompletion: Bool) -> String? {
        if BIP39Wordlist.indices[word] != nil { return word }
        guard allowsCompletion else { return nil }
        // Two are enough to tell whether there is only one.
        let candidates = BIP39Wordlist.words(withPrefix: word, limit: 2)
        return candidates.count == 1 ? candidates[0] : nil
    }

    /// Adds words to the phrase, up to its length, and clears what was typed to make them.
    private func add(_ words: [String]) {
        let room = phraseLength - entries.count
        guard room > 0, !words.isEmpty else { return }
        // With the last word the field goes, and the keyboard with it. Told to go down here, in the same update as the
        // Import wallet button comes in, the two move together; left to follow the field's removal it went a moment
        // later, after the button had already moved.
        if words.count >= room { isFocused = false }
        withAnimation(StepTiming.step) {
            entries.append(contentsOf: words.prefix(room).map { Entry(word: $0) })
        }
        if words.count == 1 && typedWords.count == 1 { text = "" }
    }

    private func remove(_ entry: Entry) {
        withAnimation(StepTiming.step) {
            entries.removeAll { $0.id == entry.id }
        }
        // The field comes back when the phrase was full, and the keyboard with it.
        Task { isFocused = true }
    }

    /// Takes all the words out, and what is being typed, to start again.
    private func clearAll() {
        withAnimation(StepTiming.step) {
            entries.removeAll()
        }
        text = ""
        Task { isFocused = true }
    }

    private func scrollToEnd(_ scroll: ScrollViewProxy) {
        withAnimation(StepTiming.step) { scroll.scrollTo(endID, anchor: .bottom) }
    }

    /// Brings the keyboard up once the field is on screen, as `WalletNameView` does: asked for as the screen is inserted,
    /// the request can be lost, so it waits a moment, and asks again if the field still hasn't taken focus.
    private func focusField() async {
        for _ in 0..<3 {
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            isFocused = true
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            if isFocused { return }
        }
    }
}
