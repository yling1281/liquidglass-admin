import SwiftUI

// 黑白两色打底，只用灰阶做层级。没有渐变、没有投影。
// 所有颜色都是动态色：跟随系统深浅色自动切换，App 内也能强制指定。
enum Ink {
    static let black = dyn("#0A0A0A", "#F2F2F2")      // 正文字色
    static let paper = dyn("#FFFFFF", "#0A0A0A")     // 页面底色
    static let surface = dyn("#FBFAF8", "#151515")   // 卡片浮层
    static let line = dyn("#E4E4E1", "#2C2C2C")
    static let lineStrong = dyn("#C9C9C6", "#3D3D3D")
    static let dim = dyn("#8A8A87", "#8C8C8C")
    static let faint = dyn("#B6B6B2", "#5E5E5E")
    static let fill = dyn("#F2F1EE", "#1E1E1E")

    static func dyn(_ light: String, _ dark: String) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

extension UIColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(
            red: CGFloat((v & 0xFF0000) >> 16) / 255,
            green: CGFloat((v & 0x00FF00) >> 8) / 255,
            blue: CGFloat(v & 0x0000FF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    init(hex: String) {
        self.init(UIColor(hex: hex))
    }
}

// 1px 细线，不随屏幕缩放变粗
struct Hairline: View {
    var color: Color = Ink.line
    var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: 0.5)
    }
}

struct VHairline: View {
    var color: Color = Ink.line
    var body: some View {
        Rectangle()
            .fill(color)
            .frame(width: 0.5)
    }
}

// 小号等宽标签
struct Eyebrow: View {
    var text: String
    var color: Color = Ink.dim
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .tracking(1.6)
            .foregroundColor(color)
    }
}

struct IconButton: View {
    var system: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Ink.black)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Ink.line, lineWidth: 1)
                )
        }
        .buttonStyle(PressableStyle())
    }
}

// 按下轻微回弹，跟 iOS 手感一致
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
