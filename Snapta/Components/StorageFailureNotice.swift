import SwiftUI

struct StorageFailureNotice: View {
    @ObservedObject var flow: LearningFlow
    var body: some View {
        if let error = flow.storageError {
            Text(error).font(.body).foregroundStyle(SnaptaTheme.vermilion)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }
}
