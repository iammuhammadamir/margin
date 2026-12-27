import SwiftUI

struct ShortcutGuide: View {
    @ObservedObject var model: Model

    var body: some View {
        GeometryReader { area in
            ZStack {
                Color.black.opacity(0.09)
                    .onTapGesture { model.closeGuide() }
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    HStack {
                        Label("Keyboard shortcuts", systemImage: "keyboard")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Button { model.closeGuide() } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 17)).foregroundStyle(.secondary)
                        }.buttonStyle(.plain).help("Close   Esc").accessibilityLabel("Close shortcuts")
                    }.padding(.horizontal, 22).frame(height: 54)
                    Divider()
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .top, spacing: 36) {
                                    navigation.frame(width: 260)
                                    editing.frame(width: 238)
                                }
                                VStack(spacing: 22) { navigation; editing }
                            }
                            Divider()
                            symbols
                        }
                        .padding(.horizontal, 24).padding(.vertical, 14)
                    }.scrollBounceBehavior(.basedOnSize)
                }
                .frame(width: min(590, area.size.width - 36), height: min(680, area.size.height - 28))
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.quaternary))
                .shadow(color: .black.opacity(0.12), radius: 18, y: 6)
            }
        }
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Margin")
            row("Show or hide Margin", model.shortcut.label)
            row("Back or hide", "Esc")
            row("Change shortcut", "⌘,")
            row("Hide window", "⌘W")
            row("Quit Margin", "⌘Q")
            row("Create section", "/toggle Space")
            row("Fold or expand", "⌥⌘T")
            heading("Pads and library").padding(.top, 6)
            row("New pad", "⌘N")
            row("Park current pad", "⌘P")
            row("Switch pads", "⌘1–9")
            row("Keep selection or page", "⌘Return")
            row("Search library", "⌘K")
            row("Open first result", "Return")
        }
    }

    private var symbols: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(model.smartSymbols ? "Smart Symbols" : "Smart Symbols (off)")
            Text("Press Space or Return to convert. Backspace immediately to revert.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                ForEach(SmartSymbols.arrows + SmartSymbols.status, id: \.0) { pair in
                    HStack(spacing: 6) {
                        Text(pair.0).font(.system(size: 12, design: .monospaced))
                            .frame(width: 36, height: 22)
                            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                        Text(pair.1).font(.system(size: 15))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var editing: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Formatting")
            ForEach(Format.allCases, id: \.self) { format in
                row(format.rawValue, format.keys)
            }
            row("Indent / outdent list", "Tab / ⇧Tab")
            heading("Editing").padding(.top, 6)
            row("Undo", "⌘Z")
            row("Redo", "⇧⌘Z")
            row("Select all", "⌘A")
            row("Cut", "⌘X")
            row("Copy", "⌘C")
            row("Paste", "⌘V")
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            .frame(height: 19).accessibilityAddTraits(.isHeader)
    }

    private func row(_ action: String, _ keys: String) -> some View {
        HStack(spacing: 10) {
            Text(action).font(.system(size: 13))
            Spacer(minLength: 0)
            Text(keys).font(.system(size: 12, weight: .medium, design: .rounded))
                .padding(.horizontal, 7).frame(minWidth: 32, minHeight: 21)
                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
        }.frame(minHeight: 23).accessibilityElement(children: .combine)
    }
}
