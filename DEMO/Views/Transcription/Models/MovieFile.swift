//
// Copyright © 2026 Pink Tech. All rights reserved.
//

import CoreTransferable
import Foundation
internal import UniformTypeIdentifiers

/// A transferable movie file, used to import videos from the photo library.
///
/// The received file is copied into the temporary directory so it remains
/// readable after the transfer completes.
struct MovieFile: Transferable {
    // MARK: - Properties

    /// The local URL of the imported movie.
    let url: URL

    // MARK: - Transferable

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("uploaded-video-\(UUID().uuidString)")
                .appendingPathExtension(received.file.pathExtension)

            try FileManager.default.copyItem(at: received.file, to: destination)

            return MovieFile(url: destination)
        }
    }
}
