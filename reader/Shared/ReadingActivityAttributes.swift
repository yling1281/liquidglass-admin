import Foundation
import ActivityKit

/// 灵动岛 / 锁屏卡片的实时活动数据。
/// 这份文件同时编进 App 和 Widget 扩展，两边必须用完全相同的定义。
struct ReadingActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String        // 书名
        var chapter: String      // 章节名
        var progress: Double     // 全书进度 0…1
        var chapterIndex: Int    // 1 起
        var chapterCount: Int
    }

    var bookID: String
}
