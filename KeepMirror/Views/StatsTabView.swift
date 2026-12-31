import SwiftUI

struct StatsTabView: View {
    @ObservedObject var controller: MirrorController

    private var stats: UsageStats { controller.stats }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    tile("Day streak", stats.currentStreak(), "flame.fill", KeepMirrorPalette.orange)
                    tile("Best streak", stats.bestStreak, "trophy.fill", .yellow)
                    tile("Mirror opens", stats.opens, "eye.fill", KeepMirrorPalette.blue)
                    tile("Photos", stats.photos, "camera.fill", .purple)
                }

                KeepMirrorPanel {
                    HStack {
                        Text("Achievements")
                            .font(.system(size: 16, weight: .semibold))
                        Spacer()
                        Text("\(unlockedCount) of \(Achievement.allCases.count)")
                            .font(.system(size: 12))
                            .foregroundStyle(KeepMirrorPalette.mutedInk)
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 10)], spacing: 10) {
                        ForEach(Achievement.allCases) { badge($0) }
                    }
                }

                Text("Stats stay on this Mac. KeepMirror never sends them anywhere.")
                    .font(.system(size: 11))
                    .foregroundStyle(KeepMirrorPalette.mutedInk)
            }
            .padding(.vertical, 8)
        }
    }

    private var unlockedCount: Int {
        Achievement.allCases.filter { $0.isUnlocked(in: stats) }.count
    }

    private func tile(_ label: String, _ value: Int, _ symbol: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(color)
            Text("\(value)")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(KeepMirrorPalette.mutedInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(KeepMirrorPalette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func badge(_ achievement: Achievement) -> some View {
        let progress = achievement.progress(in: stats)
        let unlocked = achievement.isUnlocked(in: stats)

        return HStack(spacing: 10) {
            Image(systemName: unlocked ? achievement.symbol : "lock.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(unlocked ? KeepMirrorPalette.orange : KeepMirrorPalette.mutedInk)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(achievement.title).font(.system(size: 13, weight: .semibold))
                Text(achievement.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(KeepMirrorPalette.mutedInk)
                if !unlocked {
                    ProgressView(value: Double(min(progress.value, progress.goal)), total: Double(progress.goal))
                        .controlSize(.small)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(KeepMirrorPalette.windowBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .opacity(unlocked ? 1 : 0.75)
        .accessibilityElement(children: .combine)
        .accessibilityValue(unlocked ? "Unlocked" : "\(progress.value) of \(progress.goal)")
    }
}
