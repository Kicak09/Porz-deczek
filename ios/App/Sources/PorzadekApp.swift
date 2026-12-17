import SwiftUI
import PorzadekCore

@main
struct PorzadekApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.42, green: 0.75, blue: 0.62))
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        TabView(selection: $store.tab) {
            NavigationStack { HomeView() }
                .tabItem { Label("Porządek", systemImage: "square.stack.3d.up") }.tag(0)
            NavigationStack { HistoryView() }
                .tabItem { Label("Historia", systemImage: "clock.arrow.circlepath") }.tag(1)
            NavigationStack { SettingsView() }
                .tabItem { Label("Ustawienia", systemImage: "gearshape") }.tag(2)
        }
        .sheet(isPresented: $store.needsOnboarding) { OnboardingView() }
        .sheet(item: $store.incoming) { inc in IncomingSheet(inc: inc) }
        .onOpenURL { store.receive($0) }
        .overlay {
            if let b = store.busy {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 14) {
                        if let p = store.progress {
                            ProgressView(value: p).frame(width: 220)
                            Text("\(Int(p * 100))%").monospacedDigit().foregroundStyle(.secondary)
                        } else { ProgressView() }
                        Text(b).font(.headline)
                        if store.progress != nil {
                            Text("Nie zamykaj aplikacji do końca.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding(28)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
        .alert(item: $store.banner) { b in
            Alert(title: Text(b.title), message: Text(b.text), dismissButton: .default(Text("OK")))
        }
    }
}
