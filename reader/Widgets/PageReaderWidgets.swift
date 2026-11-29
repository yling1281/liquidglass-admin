import WidgetKit
import SwiftUI
import ActivityKit

@main
struct PageReaderWidgetBundle: WidgetBundle {
    var body: some Widget {
        ReadingLiveActivity()
    }
}

// 和 App 一样只有黑白两色
private enum WInk {
    static let paper = Color(red: 0.04, green: 0.04, blue: 0.04)
    static let text = Color.white
    static let dim = Color.white.opacity(0.58)
    static let faint = Color.white.opacity(0.34)
    static let track = Color.white.opacity(0.18)
}

private let deepLink = URL(string: "pagereader://continue")!

struct ReadingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReadingActivityAttributes.self) { context in
            lockScreen(context)
                .activityBackgroundTint(WInk.paper)
                .activitySystemActionForegroundColor(WInk.text)
                .widgetURL(deepLink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                        Image(systemName: "book.closed.fill")
                            .font(.system(size: 15, weight: .regular))
                            .foregroundColor(WInk.text)
                    }
                    .frame(width: 38, height: 38)
                    .padding(.leading, 2)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(self.percent(context.state))%")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(WInk.text)
                        Text("\(context.state.chapterIndex)/\(max(context.state.chapterCount, 1)) 章")
                            .font(.system(size: 9, weight: .regular, design: .monospaced))
                            .foregroundColor(WInk.faint)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.title)
                            .font(.system(size: 13, weight: .semibold, design: .serif))
                            .foregroundColor(WInk.text)
                            .lineLimit(1)
                        Text(context.state.chapter)
                            .font(.system(size: 10))
                            .foregroundColor(WInk.dim)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 7) {
                        Capsule()
                            .fill(WInk.track)
                            .frame(height: 2)
                            .overlay(alignment: .leading) {
                                GeometryReader { geo in
                                    Capsule()
                                        .fill(WInk.text)
                                        .frame(width: max(2, geo.size.width * context.state.progress))
                                }
                                .frame(height: 2)
                            }
                        HStack(spacing: 5) {
                            Text("接着看")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Color.white.opacity(0.9))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 7, weight: .bold))
                                .foregroundColor(WInk.faint)
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 11))
                    .foregroundColor(WInk.text)
            } compactTrailing: {
                Text("\(self.percent(context.state))%")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(WInk.text)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "book.fill")
                    .font(.system(size: 11))
                    .foregroundColor(WInk.text)
            }
            .widgetURL(deepLink)
            .keylineTint(WInk.text)
        }
    }

    private func percent(_ state: ReadingActivityAttributes.ContentState) -> Int {
        Int((state.progress * 100).rounded())
    }

    // MARK: 锁屏卡片

    @ViewBuilder
    private func lockScreen(_ context: ActivityViewContext<ReadingActivityAttributes>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.5)
                VStack(spacing: 3) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 13))
                        .foregroundColor(WInk.text)
                    Text("页")
                        .font(.system(size: 8, design: .serif))
                        .foregroundColor(WInk.faint)
                }
            }
            .frame(width: 42, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text("READING · 页")
                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                    .foregroundColor(WInk.faint)
                    .tracking(1.2)
                Text(context.state.title)
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundColor(WInk.text)
                    .lineLimit(1)
                Text(context.state.chapter)
                    .font(.system(size: 10.5))
                    .foregroundColor(WInk.dim)
                    .lineLimit(1)
                Capsule()
                    .fill(WInk.track)
                    .frame(height: 2)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Capsule()
                                .fill(WInk.text)
                                .frame(width: max(2, geo.size.width * context.state.progress))
                        }
                        .frame(height: 2)
                    }
                    .padding(.top, 2)
            }

            Text("\(self.percent(context.state))%")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(WInk.text)
                .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
