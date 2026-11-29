import Foundation
import ActivityKit

/// 阅读实时活动：正在读的时候把书放进灵动岛 / 锁屏，退到后台点一下就回到原位置。
/// 只在阅读页出现，退出阅读就撤掉；网络、账号一概不涉及。
final class LiveReading {
    static let shared = LiveReading()

    private var activity: Activity<ReadingActivityAttributes>?
    private var lastSignature = ""

    private init() {
        // 上次没来得及结束的活动，直接接管，别再多挂一条
        activity = Activity<ReadingActivityAttributes>.activities.first
    }

    private var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// 有就更新，没有就开一条。
    func show(bookID: UUID, title: String, chapter: String, progress: Double, chapterIndex: Int, chapterCount: Int) {
        guard allowed else { return }

        let state = ReadingActivityAttributes.ContentState(
            title: title,
            chapter: chapter,
            progress: min(max(progress, 0), 1),
            chapterIndex: max(chapterIndex, 1),
            chapterCount: max(chapterCount, 1)
        )

        if let current = activity {
            let sig = signature(state)
            guard sig != lastSignature else { return }
            lastSignature = sig
            Task { await current.update(using: state) }
            return
        }

        do {
            activity = try Activity.request(
                attributes: ReadingActivityAttributes(bookID: bookID.uuidString),
                contentState: state,
                pushType: nil
            )
            lastSignature = signature(state)
        } catch {
            activity = nil
        }
    }

    func end() {
        guard let current = activity else { return }
        activity = nil
        lastSignature = ""
        Task { await current.end(dismissalPolicy: .immediate) }
    }

    private func signature(_ state: ReadingActivityAttributes.ContentState) -> String {
        "\(state.chapterIndex)/\(state.chapterCount)|\(Int(state.progress * 200))|\(state.title)|\(state.chapter)"
    }
}
