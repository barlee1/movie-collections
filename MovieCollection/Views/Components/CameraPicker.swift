//
//  CameraPicker.swift
//  MovieCollection
//
//  Purpose: The system's photo picker for one image, from the camera or the
//  photo library, optionally with iOS's standard move-and-scale square crop
//  (the one Contacts and Settings use for profile photos). SwiftUI's
//  PhotosPicker has no crop step and SwiftUI has no camera view, so this
//  wraps UIImagePickerController. Also the profile photo button built on it.
//  Used in: TitleDetailView (poster photos), EditProfileSheet and SignInView
//  (profile photos).
//

import SwiftUI
import UIKit

struct SystemImagePicker: UIViewControllerRepresentable {
    enum Source {
        case camera
        case library

        var uiKitSource: UIImagePickerController.SourceType { self == .camera ? .camera : .photoLibrary }
    }

    let source: Source
    /// Shows iOS's square crop after picking, for profile photos.
    var allowsCropping = false
    /// Called with the photo (cropped, if cropping was on) as JPEG data, or nil if canceled.
    let onFinish: (Data?) -> Void

    /// Whether this device has a camera (the Simulator doesn't).
    static var isCameraAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = source.uiKitSource
        picker.mediaTypes = ["public.image"]
        picker.allowsEditing = allowsCropping
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (Data?) -> Void

        init(onFinish: @escaping (Data?) -> Void) {
            self.onFinish = onFinish
        }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            // The cropped image when cropping was on, otherwise the photo as taken.
            let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage
            onFinish(image?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}

/// "Add a photo" / "Change photo" for a profile: take or choose a photo, then
/// crop it the standard iOS way.
struct ProfilePhotoButton: View {
    let hasPhoto: Bool
    /// The cropped photo, already shrunk for saving.
    let onPick: (Data) -> Void

    @State private var source: SystemImagePicker.Source?
    @State private var couldNotUse = false

    var body: some View {
        Menu {
            if SystemImagePicker.isCameraAvailable {
                Button("Take a photo", systemImage: "camera") { source = .camera }
            }
            Button("Choose a photo", systemImage: "photo") { source = .library }
        } label: {
            PillMenuLabel(text: hasPhoto ? "Change photo" : "Add a photo", systemImage: "camera", height: 38)
        }
        .fullScreenCover(
            isPresented: Binding(get: { source != nil }, set: { if !$0 { source = nil } })
        ) {
            if let source {
                SystemImagePicker(source: source, allowsCropping: true) { data in
                    self.source = nil
                    guard let data else { return }
                    if let prepared = ProfilePhoto.prepared(from: data) {
                        onPick(prepared)
                    } else {
                        couldNotUse = true
                    }
                }
                .ignoresSafeArea()
            }
        }
        .alert("Couldn't use that photo", isPresented: $couldNotUse) {
            Button("OK", role: .cancel) {}
        }
    }
}
