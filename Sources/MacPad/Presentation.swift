import Combine

@MainActor final class Presentation: ObservableObject {
    @Published var needsAccessibility = false
    var hide: () -> Void = {}
}
