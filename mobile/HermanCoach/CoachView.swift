import SwiftUI

struct CoachView: View {
    @EnvironmentObject private var store: CoachStore
    @FocusState private var editing: Bool
    @State private var confirmNew = false
    @State private var confirmRefresh = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 9) {
                        Eyebrow(text: "Prompt structure coach")
                        Text("A stronger prompt.\nA clearer answer.")
                            .font(Brand.title(29)).tracking(-0.7)
                    }
                    Button { editing = false; store.screen = .guide } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles").font(.system(size: 23)).foregroundStyle(Brand.link)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Start with Guide Me").font(Brand.heading(15))
                                Text("An idea is all you need.").font(.caption).foregroundStyle(Brand.muted)
                            }
                            Spacer()
                            Image(systemName: "arrow.right").font(.subheadline)
                        }.padding(16).background(Brand.pale, in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain).accessibilityIdentifier("open-guide")

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Your working prompt").font(Brand.heading(16))
                            Spacer()
                            CopyButton(text: store.prompt)
                        }
                        ZStack(alignment: .topLeading) {
                            if store.prompt.isEmpty {
                                Text("Type or paste a prompt here. Or let Guide Me help you build one.")
                                    .foregroundStyle(Brand.muted.opacity(0.8))
                                    .padding(.horizontal, 5).padding(.top, 8)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: Binding(get: { store.prompt }, set: { store.prompt = String($0.prefix(2000)) }))
                                .scrollContentBackground(.hidden)
                                .font(.system(size: 16))
                                .frame(minHeight: 174)
                                .focused($editing)
                                .accessibilityIdentifier("coach-draft")
                        }
                        .padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.line))
                        HStack {
                            if store.draftCameFromGuide {
                                Label("Brought over from Guide Me", systemImage: "checkmark.circle")
                                    .foregroundStyle(Brand.link).accessibilityIdentifier("guide-handoff")
                            } else {
                                Text(store.dirty ? "Unsaved changes on this iPhone" : "Saved to your account")
                                    .foregroundStyle(Brand.muted)
                            }
                            Spacer(minLength: 4)
                            Text("\(store.prompt.count)/2,000").foregroundStyle(Brand.muted).monospacedDigit()
                        }.font(.system(size: 10))
                        if !store.isDemo {
                            Button("Save draft", systemImage: "checkmark.icloud") { editing = false; Task { await store.saveDraft() } }
                                .buttonStyle(OutlineButton()).disabled(!store.dirty)
                                .accessibilityIdentifier("save-draft")
                        }
                        Button {
                            editing = false
                            Task { await store.scoreDraft() }
                        } label: {
                            HStack(spacing: 9) {
                                if store.scoring { ProgressView().tint(Brand.ink) }
                                Text(store.scoring ? "Scoring your prompt…" : "Score my prompt")
                                if !store.scoring { Image(systemName: "arrow.up.right") }
                            }
                        }
                        .buttonStyle(CyanButton())
                        .disabled(store.prompt.trimmingCharacters(in: .whitespacesAndNewlines).count < 20 || store.scoring)
                        .accessibilityIdentifier("score-prompt")
                        if !store.prompt.isEmpty && store.prompt.trimmingCharacters(in: .whitespacesAndNewlines).count < 20 {
                            Text("Add a little more detail. Prompts need at least 20 characters.")
                                .font(.caption).foregroundStyle(Brand.muted)
                        }
                    }

                    if let score = store.account?.score {
                        VStack(alignment: .leading, spacing: 16) {
                            ScoreCard(score: score, current: store.scoreIsCurrent)
                            VStack(alignment: .leading, spacing: 11) {
                                if score.dimensions.allSatisfy({ $0.1 >= 95 }) {
                                    Eyebrow(text: "Put your prompt to work")
                                    Text("A strong foundation.").font(Brand.heading(18))
                                    Text("Your prompt covers all four areas. Try it with your preferred AI, then refine it based on the answer you get.")
                                        .font(.subheadline).foregroundStyle(Brand.muted)
                                } else {
                                    Eyebrow(text: "Your next improvement")
                                    Text(score.coachingSuggestion.title).font(Brand.heading(18))
                                    Text(score.coachingSuggestion.body).font(.subheadline).foregroundStyle(Brand.muted)
                                    Text(score.coachingSuggestion.example)
                                        .font(.subheadline).foregroundStyle(Brand.link)
                                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Brand.pale, in: RoundedRectangle(cornerRadius: 12))
                                }
                            }.coachCard()
                        }.id("scores")
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            Eyebrow(text: "Four things make a difference")
                            HStack(spacing: 0) {
                                ForEach(["Who", "Task", "Context", "Output"], id: \.self) { title in
                                    Text(title).font(.system(size: 12, weight: .medium))
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            Text("Score your prompt to see what’s working and what could be clearer.")
                                .font(.caption).foregroundStyle(Brand.muted)
                        }.coachCard()
                    }

                    HStack {
                        Button("New prompt", systemImage: "square.and.pencil") { confirmNew = true }
                            .font(.subheadline).frame(minHeight: 44)
                        Spacer()
                        if !store.prompt.isEmpty {
                            ShareLink(item: store.prompt) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
                                .accessibilityLabel("Share prompt")
                        }
                    }
                    if !store.isDemo {
                        Button("Refresh from account", systemImage: "arrow.clockwise") {
                            if store.dirty { confirmRefresh = true }
                            else { Task { await store.refresh(replaceDraft: true) } }
                        }.font(.subheadline).frame(minHeight: 44).accessibilityIdentifier("refresh-account")
                    }
                    Text("Same scoring rubric as the web coach. Scores describe prompt structure, not the quality of an AI answer.")
                        .font(.caption2).foregroundStyle(Brand.muted).lineSpacing(2)
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.scoring) { previous, scoring in
                if previous && !scoring && store.scoreIsCurrent {
                    withAnimation { proxy.scrollTo("scores", anchor: .top) }
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false } }
            }
        }
        .confirmationDialog("Load the latest account draft?", isPresented: $confirmRefresh, titleVisibility: .visible) {
            Button("Load saved account draft") { Task { await store.refresh(replaceDraft: true) } }
            Button("Keep my changes", role: .cancel) { }
        } message: { Text("Unsaved changes on this iPhone will be replaced. Copy your draft first if you want to keep them.") }
        .confirmationDialog("Start a new prompt?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Start new prompt") {
                store.prompt = ""
                store.draftCameFromGuide = false
            }
            Button("Cancel", role: .cancel) { }
        } message: { Text("Scored versions stay in My prompts. Any unscored changes to this draft will be cleared.") }
    }
}

struct ScoreCard: View {
    let score: PromptScore
    let current: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: current ? "Your prompt score" : "Previous score")
                    Text(current ? "See your structure." : "Ready for another look.")
                        .font(Brand.heading(18))
                }
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(score.overallScore)").font(Brand.title(38)).tracking(-2)
                    Text("/100").font(.caption).foregroundStyle(Brand.muted)
                }.accessibilityIdentifier("overall-score")
            }
            VStack(spacing: 15) {
                ForEach(score.dimensions, id: \.0) { title, value in
                    HStack(spacing: 12) {
                        Text(title).font(.system(size: 13, weight: .medium)).frame(width: 57, alignment: .leading)
                        GeometryReader { geometry in
                            Capsule().fill(Brand.line.opacity(0.8))
                            Capsule().fill(Brand.cyan).frame(width: geometry.size.width * CGFloat(value) / 100)
                        }.frame(height: 7)
                        Text("\(value)").font(.system(size: 13, weight: .semibold)).monospacedDigit().frame(width: 27, alignment: .trailing)
                    }.accessibilityElement(children: .ignore).accessibilityLabel("\(title), \(value) out of 100")
                }
            }
            Text(current ? score.feedbackSummary : "You’ve edited your prompt. Rescore it to update these results.")
                .font(.subheadline).foregroundStyle(Brand.muted).lineSpacing(2)
        }
        .coachCard()
        .accessibilityIdentifier("score-card")
    }
}

struct LibraryView: View {
    @EnvironmentObject private var store: CoachStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow(text: "Your coaching history")
                Text("Small changes.\nVisible progress.").font(Brand.title(30)).tracking(-0.7)
                Text("Every scored version is saved here so you can pick up where you left off.")
                    .font(.subheadline).foregroundStyle(Brand.muted)
                if store.account?.history.isEmpty != false {
                    VStack(alignment: .leading, spacing: 18) {
                        Image(systemName: "square.stack").font(.system(size: 35, weight: .light)).foregroundStyle(Brand.link)
                        Text("Your first prompt is a beginning.").font(Brand.heading(20))
                        Text("Score a prompt in Coach. Your draft and feedback will appear here.")
                            .font(.subheadline).foregroundStyle(Brand.muted)
                        Button("Open Coach") { store.screen = .coach }.buttonStyle(CyanButton())
                    }.coachCard(Brand.pale)
                }
                ForEach(store.account?.history ?? []) { prompt in
                    Button { store.open(prompt) } label: {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text(prompt.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(Brand.muted)
                                Spacer()
                                Text("\(prompt.score.overallScore)/100")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 11).padding(.vertical, 7)
                                    .background(Brand.pale, in: Capsule())
                            }
                            Text(prompt.title).font(Brand.heading(16)).lineLimit(3).multilineTextAlignment(.leading)
                            Label("Open this version", systemImage: "arrow.up.right")
                                .font(.caption.weight(.medium)).foregroundStyle(Brand.link)
                        }.coachCard()
                    }.buttonStyle(.plain)
                }
                Text(store.isDemo ? "Preview history is saved on this simulator." : "Saved to your account. Pull down to refresh work from another device.")
                    .font(.caption2).foregroundStyle(Brand.muted)
            }.padding(24)
        }
        .refreshable { await store.refresh() }
    }
}
