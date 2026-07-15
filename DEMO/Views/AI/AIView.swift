import SwiftUI

struct AIView: View {

    @StateObject private var viewModel: AIViewModel
    @State private var question = ""

    init(viewModel: AIViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {

        VStack(spacing: 20) {

            TextField(
                "Question",
                text: $question
            )
            .textFieldStyle(.roundedBorder)

            Button("Ask") {
                Task {
                    await viewModel.ask(question)
                }
            }

            ScrollView {
                Text(viewModel.answer)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
    }
}
