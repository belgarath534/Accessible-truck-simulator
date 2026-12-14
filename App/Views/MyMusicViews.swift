import MediaPlayer
import SwiftUI
import UniformTypeIdentifiers

/// Apple's music library picker, for choosing Apple Music songs for the truck radio.
struct AppleMusicPicker: UIViewControllerRepresentable {
    let onPick: ([MPMediaItem]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> MPMediaPickerController {
        let picker = MPMediaPickerController(mediaTypes: .music)
        picker.allowsPickingMultipleItems = true
        picker.showsCloudItems = true
        picker.prompt = "Pick songs for the truck radio"
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: MPMediaPickerController, context: Context) {}

    final class Coordinator: NSObject, MPMediaPickerControllerDelegate {
        let onPick: ([MPMediaItem]) -> Void
        init(onPick: @escaping ([MPMediaItem]) -> Void) { self.onPick = onPick }

        func mediaPicker(_ picker: MPMediaPickerController, didPickMediaItems collection: MPMediaItemCollection) {
            onPick(collection.items)
            picker.dismiss(animated: true)
        }

        func mediaPickerDidCancel(_ picker: MPMediaPickerController) { picker.dismiss(animated: true) }
    }
}

/// Settings, Truck Radio: where the music comes from, plus picking Apple Music songs or importing files.
struct RadioSourceSection: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var showingPicker = false
    @State private var showingImporter = false
    @State private var files: [URL] = MusicPlayer.shared.myFiles
    @State private var appleTitles: [String] = MusicPlayer.shared.appleMusicTitles
    @State private var message: String?
    /// The self-voice asks before removing a song.
    @State private var confirmRemove: URL?

    var body: some View {
        Section {
            SVPicker("Radio plays", selection: $settings.radioSource, options: RadioSource.allCases.map { ($0, $0.label) })
            switch settings.radioSource {
            case .gameRadio:
                EmptyView()
            case .myFiles:
                SVButton("Add Music Files", hint: "Pick MP3, M4A or WAV files from the Files app, iCloud Drive or other storage. They're copied into the game.") { showingImporter = true }
                ForEach(files, id: \.self) { url in
                    Text(url.deletingPathExtension().lastPathComponent)
                        .svButton(url.deletingPathExtension().lastPathComponent, hint: "Double tap to remove this song from the radio.") { confirmRemove = url }
                        .swipeActions {
                            Button("Remove", role: .destructive) { remove(url) }
                        }
                        .accessibilityAction(named: "Remove") { remove(url) }
                }
            case .appleMusic:
                SVButton(appleTitles.isEmpty ? "Choose Songs from Apple Music" : "Choose Different Songs",
                         hint: "Pick songs from your music library to play on the truck radio.") { chooseAppleMusic() }
                ForEach(Array(appleTitles.enumerated()), id: \.offset) { SVText($0.element) }
            case .otherApp:
                SVButton("Open Spotify", hint: "Start your playlist in Spotify, then come back to the game. It keeps playing while you drive.") {
                    if let url = URL(string: "spotify:") { UIApplication.shared.open(url) }
                }
            }
        } header: {
            SVHeader("Truck radio")
        } footer: {
            switch settings.radioSource {
            case .gameRadio:
                SVText("The game's own songs, with the Big Rig Radio DJ between them.")
            case .myFiles:
                SVText(files.isEmpty ? "No files yet: add some, or the radio stays quiet." :
                        "\(files.count) song\(files.count == 1 ? "" : "s"). Swipe or use the Remove action to take one out. The music gets quieter while the game talks.")
            case .appleMusic:
                SVText("Songs from your library. They need to be downloaded or in your Apple Music subscription. Apple doesn't let games turn this music down, so the game talks over it.")
            case .otherApp:
                SVText("Start a playlist in Spotify, YouTube Music, Pandora or any music app, then come back. It keeps playing under the engine and the game's voice. Change songs and the music volume in that app or with your headphones: Apple doesn't let games control another app's music.")
            }
        }
        .sheet(isPresented: $showingPicker) {
            AppleMusicPicker { items in
                MusicPlayer.shared.setAppleMusicSongs(items)
                appleTitles = MusicPlayer.shared.appleMusicTitles
            }
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result {
                let added = MusicPlayer.shared.importFiles(urls)
                files = MusicPlayer.shared.myFiles
                message = "Added \(added) song\(added == 1 ? "" : "s") to the truck radio."
            }
        }
        .alert("Remove \(confirmRemove?.deletingPathExtension().lastPathComponent ?? "this song") from the radio?",
               isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } })) {
            Button("Remove", role: .destructive) { if let url = confirmRemove { remove(url) } }
            Button("Keep", role: .cancel) {}
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private func remove(_ url: URL) {
        MusicPlayer.shared.removeFile(url)
        files = MusicPlayer.shared.myFiles
    }

    private func chooseAppleMusic() {
        MPMediaLibrary.requestAuthorization { status in
            DispatchQueue.main.async {
                if status == .authorized {
                    showingPicker = true
                } else {
                    message = "The game needs permission to use your music library. Turn it on in the iPhone's Settings, Truck Sim, Media and Apple Music."
                }
            }
        }
    }
}
