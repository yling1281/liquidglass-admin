import Foundation

/// 版本号以**编译进二进制的常量**为准。
///
/// 不能用 Info.plist 里的 CFBundleVersion 做强制更新的判断依据：
/// 这个包是未签名的，靠全能签一类的工具重签安装，那些工具在重签时
/// 可以直接改 plist 里的版本号 —— 把 build 改成 999，服务器就永远
/// 判不出「你该更新了」，强制更新等于白做。
///
/// 常量在编译期被内联进可执行文件，改 plist 改不动它。
/// 打包流程（.github/workflows/reader-ipa.yml）会在编译前把这个文件
/// 整个重写成当次的 run number，本地手改只在本地 Xcode 构建时有效。
enum AppVersion {
    static let marketing = "1.0.10"
    static let build = 10
}
