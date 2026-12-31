import Foundation

enum AppTab: String, CaseIterable, Identifiable {
    case onboarding
    case settings
    case stats
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onboarding: "Onboarding"
        case .settings: "Settings"
        case .stats:    "Stats"
        case .about:    "About"
        }
    }

    var icon: String {
        switch self {
        case .onboarding: "sparkles"
        case .settings: "gearshape"
        case .stats:    "chart.bar.fill"
        case .about:    "info.circle"
        }
    }
}
