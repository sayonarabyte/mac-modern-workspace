import SwiftUI
import AgentCore

public struct WorkshopView: View {
    @Bindable var viewModel: WorkshopViewModel
    public var onBack: (() -> Void)?
    @FocusState private var focusedField: WorkshopField?

    enum WorkshopField {
        case name, description, instructions
    }

    public init(viewModel: WorkshopViewModel, onBack: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            // Cosmic smoky background
            PS2CosmicBackgroundView()

            HSplitView {
                // Left pane: Skill library
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        if let onBack = onBack {
                            Button(action: onBack) {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                    Text("DECK")
                                }
                            }
                            .buttonStyle(PS2ButtonStyle(isProminent: false))
                        }

                        Image(systemName: "square.grid.3x3.fill")
                            .foregroundColor(PS2Theme.cyanGlow)
                        Text("SKILL WORKSHOP")
                            .font(.system(.headline, design: .monospaced).bold())
                            .foregroundColor(.white)
                        Spacer()
                        Button("+ New Skill") {
                            viewModel.createNewSkillTemplate()
                        }
                        .buttonStyle(PS2ButtonStyle(isProminent: false))
                    }
                    .padding(.bottom, 6)

                    List(viewModel.availableSkills, selection: $viewModel.selectedSkill) { skill in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(skill.name)
                                    .font(.system(.body, design: .monospaced).bold())
                                    .foregroundColor(.white)
                                Spacer()
                                Text("SKILL.MD")
                                    .font(.system(size: 8, design: .monospaced))
                                    .foregroundColor(PS2Theme.cyanGlow)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(PS2Theme.royalBlue.opacity(0.3))
                                    .cornerRadius(2)
                            }
                            if !skill.description.isEmpty {
                                Text(skill.description)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.6))
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 6)
                        .onTapGesture {
                            viewModel.selectSkill(skill)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
                .padding(20)
                .frame(minWidth: 280, maxWidth: 380)
                .background(PS2Theme.glassBackground)

                // Right pane: Manifest Editor
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("MANIFEST CUSTOMIZER")
                            .font(.system(size: 12, design: .monospaced).bold())
                            .foregroundColor(PS2Theme.cyanGlow)
                        Spacer()
                        if !viewModel.statusMessage.isEmpty {
                            Text(viewModel.statusMessage)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(PS2Theme.amber)
                        }
                        Button("SAVE TO WORKSPACE") {
                            viewModel.saveSkill()
                        }
                        .buttonStyle(PS2ButtonStyle(isProminent: true))
                    }

                    Divider().background(PS2Theme.cardBorder)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("SKILL NAME")
                            .font(.system(size: 10, design: .monospaced).bold())
                            .foregroundColor(.white.opacity(0.6))
                        TextField(
                            "",
                            text: $viewModel.editName,
                            prompt: Text("skill-name").foregroundColor(.white.opacity(0.45))
                        )
                        .focused($focusedField, equals: .name)
                        .textFieldStyle(.plain)
                        .font(.system(.body, design: .monospaced))
                        .foregroundColor(.white)
                        .tint(PS2Theme.cyanGlow)
                        .padding(10)
                        .background(Color.black.opacity(0.45))
                        .cornerRadius(6)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(focusedField == .name ? PS2Theme.cyanGlow : PS2Theme.cardBorder, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("DESCRIPTION")
                            .font(.system(size: 10, design: .monospaced).bold())
                            .foregroundColor(.white.opacity(0.6))
                        TextField(
                            "",
                            text: $viewModel.editDescription,
                            prompt: Text("What this skill provides...").foregroundColor(.white.opacity(0.45))
                        )
                        .focused($focusedField, equals: .description)
                        .textFieldStyle(.plain)
                        .font(.system(.body, design: .monospaced))
                        .foregroundColor(.white)
                        .tint(PS2Theme.cyanGlow)
                        .padding(10)
                        .background(Color.black.opacity(0.45))
                        .cornerRadius(6)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(focusedField == .description ? PS2Theme.cyanGlow : PS2Theme.cardBorder, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("INSTRUCTIONS (MARKDOWN PROMPT)")
                            .font(.system(size: 10, design: .monospaced).bold())
                            .foregroundColor(.white.opacity(0.6))
                        TextEditor(text: $viewModel.editInstructions)
                            .focused($focusedField, equals: .instructions)
                            .font(.system(.body, design: .monospaced))
                            .foregroundColor(.white)
                            .tint(PS2Theme.cyanGlow)
                            .scrollContentBackground(.hidden)
                            .padding(10)
                            .background(Color.black.opacity(0.45))
                            .cornerRadius(6)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(focusedField == .instructions ? PS2Theme.cyanGlow : PS2Theme.cardBorder, lineWidth: 1))
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PS2Theme.glassBackground)
            }
        }
        .onAppear {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
