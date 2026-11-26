import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

@main
struct AniTVApp: App {
    var body: some Scene {
        WindowGroup {
            AniTVHome()
        }
    }
}

private struct AniTVHome: View {
    @State private var selectedHelp: HelpTopic?
    @State private var helpMenuExpanded = false
    private let context = CIContext()

    private var regionCode: String {
        Locale.current.region?.identifier.uppercased() ?? ""
    }

    private var siteHost: String {
        switch regionCode {
        case "US": "ani.pm"
        case "NZ": "ani.nz"
        case "VG": "ani.vg"
        case "PK": "anipm.pk"
        default: "anipm.pk"
        }
    }

    private var siteURL: String { "https://\(siteHost)/" }

    private var qrCode: UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(siteURL.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let transform = CGAffineTransform(scaleX: 12, y: 12)
        let scaled = output.transformed(by: transform)
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                .frame(width: 920, height: 920)
                .offset(x: 800, y: -500)
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                header
                Spacer(minLength: 44)

                HStack(alignment: .center, spacing: 92) {
                    VStack(alignment: .leading, spacing: 24) {
                        Text("WATCH ANI\nON YOUR TV")
                            .font(.system(size: 62, weight: .black, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("Open Ani on your phone, then send the video to this Apple TV.")
                            .font(.system(size: 27, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 620, alignment: .leading)

                        helpMenu

                        if let selectedHelp {
                            helpCard(for: selectedHelp)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .frame(maxWidth: 680, alignment: .leading)

                    Spacer(minLength: 22)

                    qrCard
                }

                Spacer(minLength: 44)

                HStack(spacing: 10) {
                    Image(systemName: "location.circle")
                        .font(.system(size: 16, weight: .medium))
                    Text("REGION LINK  ·  \(siteHost)")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .tracking(1.5)
                    Spacer()
                    Text("SCAN WITH YOUR PHONE CAMERA")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .tracking(1.3)
                }
                .foregroundStyle(Color.white.opacity(0.48))
            }
            .padding(.horizontal, 92)
            .padding(.vertical, 62)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 16) {
            Text("ANI")
                .font(.system(size: 24, weight: .black, design: .rounded))
                .tracking(2.5)
                .foregroundStyle(.white)
            Rectangle()
                .fill(Color.white.opacity(0.28))
                .frame(width: 1, height: 22)
            Text("APPLE TV COMPANION")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(2.4)
                .foregroundStyle(Color.black.opacity(0.55))
            Spacer()
            Text(regionCode.isEmpty ? "YOUR REGION" : regionCode)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(1.5)
                .foregroundStyle(Color.black.opacity(0.55))
        }
    }

    private var qrCard: some View {
        VStack(spacing: 18) {
            Text("OPEN ANI ON YOUR PHONE")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(Color.black.opacity(0.68))

            if let qrCode {
                Image(uiImage: qrCode)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 286, height: 286)
                    .accessibilityLabel("QR code for \(siteHost)")
            }

            Text(siteHost)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
        }
        .padding(28)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white, lineWidth: 2)
        }
        .shadow(color: .white.opacity(0.12), radius: 34, y: 12)
    }

    private var helpMenu: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { helpMenuExpanded.toggle() }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "airplayvideo")
                        .font(.system(size: 20, weight: .semibold))
                    Text("AIRPLAY HELP")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .tracking(1.5)
                    Spacer(minLength: 18)
                    Image(systemName: helpMenuExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.55))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(maxWidth: 430)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if helpMenuExpanded {
                VStack(alignment: .leading, spacing: 4) {
                    helpOption("Why use AirPlay?", symbol: "questionmark.circle", topic: .why)
                    helpOption("How to connect", symbol: "list.number", topic: .steps)
                    helpOption("Ani app or website?", symbol: "iphone.and.arrow.right.inward", topic: .appOrWebsite)
                }
                .padding(10)
                .frame(maxWidth: 430, alignment: .leading)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .accessibilityLabel("AirPlay help menu")
    }

    private func helpOption(_ title: String, symbol: String, topic: HelpTopic) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { selectedHelp = topic }
        } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    @ViewBuilder
    private func helpCard(for topic: HelpTopic) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: topic.symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(topic.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)

            ForEach(Array(topic.lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.76))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(maxWidth: 620, alignment: .leading)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        }
    }
}

private enum HelpTopic {
    case why
    case steps
    case appOrWebsite

    var title: String {
        switch self {
        case .why: "Why use AirPlay?"
        case .steps: "Connect your phone to this TV"
        case .appOrWebsite: "Use the app or website"
        }
    }

    var symbol: String {
        switch self {
        case .why: "info.circle"
        case .steps: "list.number"
        case .appOrWebsite: "iphone.and.arrow.right.inward"
        }
    }

    var lines: [String] {
        switch self {
        case .why:
            [
                "Ani is a website. Apple TV doesn’t have the web browser that Ani needs, so your phone opens Ani and sends the picture and sound to the TV with AirPlay."
            ]
        case .steps:
            [
                "1. Connect your phone and Apple TV to the same Wi-Fi.",
                "2. Point your phone’s Camera at the QR code and tap the link that appears.",
                "3. Play a video. Tap AirPlay in the video controls and choose this Apple TV.",
                "If there is no AirPlay button, open Control Center on your phone, tap Screen Mirroring, then choose this Apple TV."
            ]
        case .appOrWebsite:
            [
                "If you have Ani installed on your phone, open Ani there first. If you don’t, scan the code to visit the website.",
                "This TV can’t check which apps are installed on your phone. Automatically opening an app from a website link also needs Ani.pm’s website to be connected to that app."
            ]
        }
    }
}
