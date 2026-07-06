import AVKit
import SwiftUI

struct GalleryView: View {
    let media: Media
    let onClose: () -> Void
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            
            VideoPlayer(player: AVPlayer(url: media.url))
                .ignoresSafeArea()
            
            CircleButton {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            } action: {
                onClose()
            }
            .padding()
        }
    }
}
