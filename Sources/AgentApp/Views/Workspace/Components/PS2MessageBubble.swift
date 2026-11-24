import SwiftUI
import AgentCore

public struct PS2MessageBubble: View {
    public let message: ChatMessage
    @Environment(\.zoomState) private var zoomState
    @Environment(\.themeState) private var themeState

    public init(message: ChatMessage) {
        self.message = message
    }

    private var formattedContent: AttributedString {
        formatMessageContent(message.content)
    }

    private func formatMessageContent(_ text: String) -> AttributedString {
        var raw = text
        // Expand escaped newlines if text contains literal \n without actual newlines
        if !raw.contains("\n") && raw.contains("\\n") {
            raw = raw.replacingOccurrences(of: "\\n", with: "\n")
        }

        var finalAttr = AttributedString()
        let parts = raw.components(separatedBy: "```")

        for (index, part) in parts.enumerated() {
            if index % 2 == 1 {
                // Inside fenced code block
                var codeText = part
                if let firstNewline = part.firstIndex(of: "\n") {
                    codeText = String(part[part.index(after: firstNewline)...])
                }
                let cleanCode = codeText.hasSuffix("\n") ? String(codeText.dropLast()) : codeText
                var codeAttr = AttributedString(cleanCode)
                codeAttr.inlinePresentationIntent = .code
                codeAttr.foregroundColor = Color(red: 0.88, green: 0.94, blue: 1.0)
                finalAttr.append(codeAttr)
                if index < parts.count - 1 {
                    finalAttr.append(AttributedString("\n"))
                }
            } else {
                // Prose text: inlineOnlyPreservingWhitespace guarantees 100% preservation of all newlines!
                var options = AttributedString.MarkdownParsingOptions()
                options.interpretedSyntax = .inlineOnlyPreservingWhitespace
                if let attr = try? AttributedString(markdown: part, options: options) {
                    finalAttr.append(attr)
                } else {
                    finalAttr.append(AttributedString(part))
                }
            }
        }
        return finalAttr
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(message.role.rawValue.uppercased())
                    .font(.system(size: zoomState.fontSize(9), design: .monospaced).bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(roleColor.opacity(0.2))
                    .foregroundColor(roleColor)
                    .cornerRadius(4)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(roleColor.opacity(0.5), lineWidth: 0.8)
                    )
                Spacer()
            }

            Text(formattedContent)
                .font(.system(size: zoomState.fontSize(13), design: message.role == .tool ? .monospaced : .default))
                .foregroundColor(roleTextColor)
                .tint(Color(hex: themeState.tokens.accentGlowHex))
                .textSelection(.enabled)

            if let tool = message.toolInvocation {
                HStack(spacing: 6) {
                    Image(systemName: "wrench.and.screwdriver.fill")
                        .font(.system(size: zoomState.fontSize(10)))
                    Text("Tool invoked: \(tool.name)")
                        .font(.system(size: zoomState.fontSize(11), design: .monospaced).bold())
                }
                .foregroundColor(Color(hex: themeState.tokens.accentGlowHex))
                .padding(.top, 4)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(hex: themeState.tokens.cardBackgroundHex).opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(message.role == .assistant ? Color(hex: themeState.tokens.accentGlowHex).opacity(0.4) : PS2Theme.cardBorder, lineWidth: 1)
        )
        .shadow(color: message.role == .assistant ? Color(hex: themeState.tokens.accentGlowHex).opacity(0.15) : Color.clear, radius: 8)
    }

    private var roleTextColor: Color {
        switch message.role {
        case .user: return Color(hex: themeState.tokens.userMessageTextHex)
        case .assistant: return Color(hex: themeState.tokens.agentMessageTextHex)
        case .tool: return Color(hex: themeState.tokens.toolOutputTextHex)
        case .system: return Color(hex: themeState.tokens.primaryTextHex)
        }
    }

    private var roleColor: Color {
        switch message.role {
        case .user: return PS2Theme.royalBlue
        case .assistant: return Color(hex: themeState.tokens.accentGlowHex)
        case .tool: return Color(hex: themeState.tokens.toolOutputTextHex)
        case .system: return Color(hex: themeState.tokens.primaryTextHex).opacity(0.6)
        }
    }
}
