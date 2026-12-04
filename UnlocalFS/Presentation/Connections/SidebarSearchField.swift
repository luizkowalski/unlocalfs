import SwiftUI
import UnlocalFSPresentation

struct SidebarSearchField: View {
    @Environment(AppViewModel.self) private var model
    @FocusState private var isFocused: Bool
    var listFocused: FocusState<Bool>.Binding

    var body: some View {
        @Bindable var model = model
        TextField("Search drives", text: $model.searchQuery)
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .overlay(alignment: .trailing) {
                if !model.searchQuery.isEmpty {
                    Button(action: clear) {
                        Label("Clear search", systemImage: "xmark.circle.fill")
                            .labelStyle(.iconOnly)
                            .frame(width: 20, height: 20)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .pointerStyle(.link)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 2)
                }
            }
            .onSubmit(submit)
            .onChange(of: isFocused) { if !isFocused { model.closeSearchIfEmpty() } }
            .focusedValue(\.isEditingSearch, true)
            .task(id: model.searchFocusRequest) { isFocused = true }
            .padding([.horizontal, .top])
    }

    private func clear() {
        model.searchQuery = ""
        isFocused = true
    }

    private func submit() {
        model.submitSearch()
        if !model.visibleConnections.isEmpty { listFocused.wrappedValue = true }
    }
}

extension FocusedValues {
    @Entry var isEditingSearch: Bool?
}
