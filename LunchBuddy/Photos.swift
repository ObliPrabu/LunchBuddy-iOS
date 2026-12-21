import PhotosUI
import SwiftUI

/// One photo per dish, kept on this device only (not synced, so it can't fill up
/// anyone's online storage). Deleted along with everything else by "Delete my data".
enum PhotoStore {
    private static var folder: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("photos")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A name for the file that stays the same between launches (unlike Swift's hashValue).
    private static func file(_ dish: String) -> URL {
        let hash = dish.utf8.reduce(5381 as UInt32) { ($0 &* 33) &+ UInt32($1) }
        return folder.appendingPathComponent("\(hash).jpg")
    }

    /// Saves a picture turned upright and shrunk so it stays small.
    static func save(_ picture: UIImage, dish: String) {
        let scale = min(1, 900 / max(picture.size.width, picture.size.height))
        let size = CGSize(width: picture.size.width * scale, height: picture.size.height * scale)
        let upright = UIGraphicsImageRenderer(size: size).image { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
        try? upright.jpegData(compressionQuality: 0.85)?.write(to: file(dish))
    }

    static func load(_ dish: String) -> UIImage? { UIImage(contentsOfFile: file(dish).path) }

    static func exists(_ dish: String) -> Bool { FileManager.default.fileExists(atPath: file(dish).path) }

    static func deleteAll() { try? FileManager.default.removeItem(at: folder) }
}

/// The camera, where the device has one.
struct CameraView: UIViewControllerRepresentable {
    let taken: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ parent: CameraView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let picture = info[.originalImage] as? UIImage { parent.taken(picture) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// The "add a photo" buttons for one dish.
struct PhotoButton: View {
    @EnvironmentObject private var profile: Profile
    let dish: String
    @State private var asking = false
    @State private var camera = false
    @State private var library = false
    @State private var chosen: PhotosPickerItem?

    var body: some View {
        Button { asking = true } label: {
            Label(PhotoStore.exists(dish) ? "Change the photo" : "Add a photo", systemImage: "camera")
        }
        .buttonStyle(.bordered)
        .confirmationDialog("Photo of \(dish)", isPresented: $asking) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Take a photo") { camera = true } }
            Button("Choose from my photos") { library = true }
        }
        .photosPicker(isPresented: $library, selection: $chosen, matching: .images)
        .fullScreenCover(isPresented: $camera) { CameraView { saved($0) }.ignoresSafeArea() }
        .onChange(of: chosen) { item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let picture = UIImage(data: data) { saved(picture) }
                chosen = nil
            }
        }
    }

    private func saved(_ picture: UIImage) {
        PhotoStore.save(picture, dish: dish)
        profile.photoVersion += 1
    }
}
