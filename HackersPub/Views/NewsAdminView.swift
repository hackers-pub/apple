import SwiftUI

struct NewsAdminView: View {
    @State private var model: NewsAdminModel

    init(onDidUpdate: @escaping () -> Void) {
        _model = State(initialValue: NewsAdminModel(onDidUpdate: onDidUpdate))
    }

    var body: some View {
        SheetNavigation {
            NewsAdminContent(model: model)
        }
    }
}

private struct NewsAdminContent: View {
    let model: NewsAdminModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            let loadState = model.loadState
            if loadState.isLoading && !loadState.hasLoadedInitial {
                ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
            } else if let message = loadState.initialErrorMessage, loadState.showsInitialFailure {
                LoadFailureView(message: message, retry: load)
            } else {
                NewsAdminList(model: model, load: load)
            }
        }
        .navigationTitle(NSLocalizedString("news.admin.title", comment: "News admin title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(NSLocalizedString("common.done", comment: "Done button"), action: close)
            }
        }
        .task {
            await model.loadIfNeeded()
        }
        .alert(
            NSLocalizedString("news.admin.actionError.title", comment: "News admin action error title"),
            isPresented: Binding(
                get: { model.loadState.actionErrorMessage != nil },
                set: { isPresented in
                    if !isPresented {
                        model.clearActionError()
                    }
                }
            )
        ) {
            Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {}
        } message: {
            Text(model.loadState.actionErrorMessage ?? "")
        }
    }

    private func load() {
        Task {
            await model.load()
        }
    }

    private func close() {
        dismiss()
    }
}
