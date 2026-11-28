import SwiftUI

struct ContentView: View {
    @State private var taps = 0

    private var buildInfo: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(version) (build \(build))"
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "hammer.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("Built in the cloud")
                .font(.largeTitle.bold())
            Text("Edit ContentView.swift, push, and install the new build from your install page.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                taps += 1
            } label: {
                Text(taps == 0 ? "Tap me" : "Tapped \(taps) time\(taps == 1 ? "" : "s")")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Spacer()
            Text(buildInfo)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(32)
    }
}

#Preview {
    ContentView()
}
