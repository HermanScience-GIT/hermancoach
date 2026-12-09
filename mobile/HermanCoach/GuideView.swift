import SwiftUI

struct GuideView: View {
    @EnvironmentObject private var store: CoachStore
    @FocusState private var editing: Bool
    @State private var previewOpen = false
    @State private var startOver = false

    private var step: Int { min(max(store.guide.step, 0), 4) }
    private var field: GuideField { GuideField.allCases[min(step, 3)] }
    private var answer: Binding<String> {
        Binding(get: { store.guide[field] }, set: { value in
            var next = store.guide
            next[field] = value
            if next.compiled.count <= 2000 { store.guide = next }
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    editing = false
                    store.applyGuide()
                } label: {
                    Label("Coach", systemImage: "chevron.left").font(.subheadline.weight(.medium))
                }.frame(minHeight: 44).accessibilityIdentifier("guide-return")
                Spacer()
                Label("Guide Me", systemImage: "sparkles").font(Brand.heading(16))
                Spacer()
                Button { startOver = true } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44)
                }.accessibilityLabel("Start Guide Me over")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 4)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        progress.id("top")
                        if step < 4 { question } else { review }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: step) { _, _ in
                    editing = false
                    withAnimation { proxy.scrollTo("top", anchor: .top) }
                }
            }
        }
        .background(.white)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .confirmationDialog("Start Guide Me over?", isPresented: $startOver, titleVisibility: .visible) {
            Button("Start over", role: .destructive) { store.resetGuide(); previewOpen = false }
            Button("Keep my draft", role: .cancel) { }
        } message: { Text("This clears your Guide Me answers. Your regular coaching draft and saved prompts stay as they are.") }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Eyebrow(text: step == 4 ? "Your prompt, built together" : "Let’s build your prompt")
                Spacer()
                Text(step == 4 ? "Review" : "\(step + 1) of 4")
                    .font(.caption).foregroundStyle(Brand.muted)
            }
            HStack(spacing: 8) {
                ForEach(Array(GuideField.allCases.enumerated()), id: \.offset) { index, field in
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(index <= step ? Brand.cyan : Brand.line).frame(height: 4)
                        HStack(spacing: 4) {
                            if index < step { Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)) }
                            Text(field.title).font(.system(size: 10, weight: index == step ? .bold : .medium))
                        }.foregroundStyle(index <= step ? Brand.link : Brand.muted)
                    }
                }
            }
        }
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 13) {
                Image(systemName: field.icon)
                    .font(.system(size: 23, weight: .light))
                    .frame(width: 48, height: 48)
                    .background(Brand.pale, in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(Brand.link)
                Text(field.question).font(Brand.title(29)).tracking(-0.8)
                    .fixedSize(horizontal: false, vertical: true)
                Text(field.help).font(.subheadline).foregroundStyle(Brand.muted).lineSpacing(2)
            }
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topLeading) {
                    if answer.wrappedValue.isEmpty {
                        Text(field.placeholder).foregroundStyle(Brand.muted.opacity(0.8))
                            .padding(.horizontal, 5).padding(.top, 8).allowsHitTesting(false)
                    }
                    TextEditor(text: answer)
                        .font(.system(size: 16)).scrollContentBackground(.hidden)
                        .frame(minHeight: 125).focused($editing)
                        .accessibilityLabel(field.title)
                        .accessibilityIdentifier("guide-answer")
                }
                .padding(12)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(editing ? Brand.link : Brand.line))
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                Text("\(store.guide.compiled.count)/2,000 characters in your prompt")
                    .font(.system(size: 10)).foregroundStyle(Brand.muted)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("A little inspiration", systemImage: "lightbulb").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button("Use example") { answer.wrappedValue = field.example; editing = false }
                        .font(.system(size: 12, weight: .semibold)).frame(minHeight: 32)
                        .accessibilityIdentifier("guide-example")
                }
                Text(field.example).font(.subheadline).foregroundStyle(Brand.muted).lineSpacing(2)
            }.coachCard(Brand.pale)
            if !store.guide.compiled.isEmpty {
                DisclosureGroup(isExpanded: $previewOpen) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(store.guide.compiled).font(.subheadline).foregroundStyle(Brand.muted).textSelection(.enabled)
                        CopyButton(text: store.guide.compiled)
                    }.padding(.top, 12)
                } label: {
                    Text("Your prompt so far").font(Brand.heading(14))
                }.tint(Brand.link)
            }
        }
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 22) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 43, weight: .light)).foregroundStyle(Brand.link)
            VStack(alignment: .leading, spacing: 12) {
                Text("An idea.\nNow a clear prompt.").font(Brand.title(30)).tracking(-0.8)
                Text("Copy it for your favorite AI, or bring it into Coach to score and refine it.")
                    .font(.subheadline).foregroundStyle(Brand.muted).lineSpacing(3)
            }
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Your new prompt").font(Brand.heading(16))
                    Spacer()
                    CopyButton(text: store.guide.compiled)
                }
                ForEach([GuideField.who, .task, .context, .output], id: \.self) { field in
                    VStack(alignment: .leading, spacing: 6) {
                        Eyebrow(text: field.title)
                        Text(store.guide[field]).font(.subheadline).lineSpacing(3).textSelection(.enabled)
                    }
                }
            }.coachCard(Brand.pale).accessibilityIdentifier("guide-review")
            Text("Your words stay yours. You can edit every part of this prompt in Coach.")
                .font(.caption).foregroundStyle(Brand.muted)
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                editing = false
                if step < 4 { Task { await store.changeGuideStep(1) } } else { store.applyGuide() }
            } label: {
                HStack {
                    Text(step == 4 ? "Use in Coach" : step == 3 ? "Build my prompt" : "Continue")
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(CyanButton())
            .disabled(step < 4 && answer.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("guide-next")
            if step > 0 {
                Button("Previous step") { Task { await store.changeGuideStep(-1) } }
                    .font(.subheadline).frame(minHeight: 32).accessibilityIdentifier("guide-previous")
            } else {
                Text("Four small steps. One useful prompt.")
                    .font(.caption).foregroundStyle(Brand.muted)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background(.white)
        .overlay(alignment: .top) { Brand.line.frame(height: 0.5) }
    }
}
