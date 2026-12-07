import SwiftUI
import Kingfisher

// MARK: - ViewablePhoto Protocol

/// Shared protocol for any photo type that can be viewed in galleries and lists.
protocol ViewablePhoto: Identifiable, Hashable {
    var id: UUID { get }
    var thumbnailUrl: String { get }
    var originalUrl: String { get }
}

// Conformances
extension Photo: ViewablePhoto {
    var thumbnailUrl: String { fullThumbnailUrl }
    var originalUrl: String { fullOriginalUrl }
}

extension ExpensePhoto: ViewablePhoto {}

// MARK: - Photo Horizontal List (Generic)

struct PhotoHorizontalList<P: ViewablePhoto>: View {
    let photos: [P]
    let onPhotoSelected: ((P) -> Void)?
    let onPhotoDeleted: ((P) -> Void)?
    var isUploading: Bool = false
    var size: CGFloat = 80
    
    init(photos: [P], isUploading: Bool = false, size: CGFloat = 80,
         onPhotoSelected: ((P) -> Void)? = nil, onPhotoDeleted: ((P) -> Void)? = nil) {
        self.photos = photos
        self.isUploading = isUploading
        self.size = size
        self.onPhotoSelected = onPhotoSelected
        self.onPhotoDeleted = onPhotoDeleted
    }
    
    var body: some View {
        if photos.isEmpty && !isUploading {
            Text("Nessuna foto")
                .font(.caption)
                .foregroundStyle(.secondary)
                .italic()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if isUploading {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.gray.opacity(0.1))
                                .frame(width: size, height: size)
                            ProgressView()
                        }
                    }
                    
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        ZStack(alignment: .topTrailing) {
                            Button {
                                Haptics.play(.light)
                                onPhotoSelected?(photo)
                            } label: {
                                KFImage(URL(string: photo.thumbnailUrl))
                                    .placeholder {
                                        ProgressView()
                                            .frame(width: size, height: size)
                                    }
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: size, height: size)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Foto \(index + 1) di \(photos.count)")
                            .accessibilityHint("Tocca per aprire a schermo intero")
                            
                            if let onPhotoDeleted {
                                Button {
                                    Haptics.play(.medium)
                                    onPhotoDeleted(photo)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.white, .red)
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Elimina foto \(index + 1)")
                                .offset(x: 10, y: -10)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }
}

// MARK: - Fullscreen Photo Viewer (Generic)

struct FullscreenPhotoViewer<P: ViewablePhoto>: View {
    let photos: [P]
    let title: String
    var onDelete: ((P) -> Void)? = nil
    
    @State private var selection: P
    @State private var showingDeleteConfirm = false
    @Environment(\.dismiss) private var dismiss
    
    init(photos: [P], initialPhoto: P, title: String = "Galleria", onDelete: ((P) -> Void)? = nil) {
        self.photos = photos
        self.title = title
        self.onDelete = onDelete
        self._selection = State(initialValue: initialPhoto)
    }
    
    private var currentIndex: Int {
        photos.firstIndex(of: selection) ?? 0
    }
    
    private var counterTitle: String {
        guard !photos.isEmpty else { return title }
        return "\(title) (\(currentIndex + 1) / \(photos.count))"
    }
    
    private var currentPhotoURL: URL? {
        URL(string: selection.originalUrl)
    }
    
    var body: some View {
        NavigationStack {
            #if os(iOS)
            TabView(selection: $selection) {
                ForEach(photos) { photo in
                    ZoomableRemoteImageView(url: URL(string: photo.originalUrl))
                        .tag(photo)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .background(Color.black)
            .navigationTitle(counterTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let url = currentPhotoURL {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Condividi foto")
                    }
                    if onDelete != nil {
                        Button(role: .destructive) {
                            showingDeleteConfirm = true
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("Elimina foto")
                    }
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(Color.black.opacity(0.8), for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #else
            ZStack {
                Color.black.ignoresSafeArea()
                
                KFImage(currentPhotoURL)
                    .placeholder {
                        ProgressView()
                            .tint(.white)
                    }
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                
                if photos.count > 1 {
                    HStack {
                        Button {
                            navigatePhoto(by: -1)
                        } label: {
                            Image(systemName: "chevron.left.circle.fill")
                                .font(.title)
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(currentIndex <= 0)
                        .opacity(currentIndex <= 0 ? 0.3 : 1)
                        .accessibilityLabel("Foto precedente")
                        
                        Spacer()
                        
                        Button {
                            navigatePhoto(by: 1)
                        } label: {
                            Image(systemName: "chevron.right.circle.fill")
                                .font(.title)
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(currentIndex >= photos.count - 1)
                        .opacity(currentIndex >= photos.count - 1 ? 0.3 : 1)
                        .accessibilityLabel("Foto successiva")
                    }
                    .padding(.horizontal, 16)
                }
            }
            .frame(minWidth: 640, minHeight: 480)
            .navigationTitle(counterTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let url = currentPhotoURL {
                        ShareLink(item: url) {
                            Label("Condividi", systemImage: "square.and.arrow.up")
                        }
                    }
                    if onDelete != nil {
                        Button(role: .destructive) {
                            showingDeleteConfirm = true
                        } label: {
                            Label("Elimina", systemImage: "trash")
                        }
                    }
                }
            }
            .onKeyPress(.leftArrow) {
                navigatePhoto(by: -1)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                navigatePhoto(by: 1)
                return .handled
            }
            .onKeyPress(.escape) {
                dismiss()
                return .handled
            }
            #endif
        }
        .preferredColorScheme(.dark)
        .alert("Eliminare questa foto?", isPresented: $showingDeleteConfirm) {
            Button("Annulla", role: .cancel) { }
            Button("Elimina", role: .destructive) {
                let target = selection
                onDelete?(target)
                dismiss()
            }
        } message: {
            Text("La foto verrà eliminata definitivamente.")
        }
    }
    
    private func navigatePhoto(by delta: Int) {
        let nextIndex = currentIndex + delta
        guard photos.indices.contains(nextIndex) else { return }
        selection = photos[nextIndex]
    }
}

#if os(iOS)
struct ZoomableRemoteImageView: UIViewRepresentable {
    let url: URL?
    
    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.maximumZoomScale = 5.0
        scrollView.minimumZoomScale = 1.0
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.backgroundColor = .black
        
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)
        
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.heightAnchor),
            imageView.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor)
        ])
        
        context.coordinator.imageView = imageView
        
        if let url {
            imageView.kf.indicatorType = .activity
            imageView.kf.setImage(with: url)
        }
        
        return scrollView
    }
    
    func updateUIView(_ uiView: UIScrollView, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    class Coordinator: NSObject, UIScrollViewDelegate {
        var imageView: UIImageView?
        
        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            return imageView
        }
    }
}
#endif

// MARK: - Photo Source Picker Modifier

struct PhotoSourcePickerModifier: ViewModifier {
    @Binding var showSourcePicker: Bool
    @Binding var showGallery: Bool
    @Binding var showCamera: Bool
    #if os(iOS)
    @Binding var selectedImage: UIImage?
    #else
    @Binding var selectedImageData: Data?
    #endif
    
    func body(content: Content) -> some View {
        content
            .confirmationDialog("Scegli origine foto", isPresented: $showSourcePicker, titleVisibility: .visible) {
                #if os(iOS)
                Button("Fotocamera") { showCamera = true }
                #endif
                Button("Galleria") { showGallery = true }
                Button("Annulla", role: .cancel) {}
            }
            .sheet(isPresented: $showGallery) {
                #if os(iOS)
                ImagePicker(image: $selectedImage)
                #else
                ImagePicker(imageData: $selectedImageData)
                #endif
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker(image: $selectedImage)
            }
            #endif
    }
}

extension View {
    #if os(iOS)
    func photoSourcePicker(
        showSourcePicker: Binding<Bool>,
        showGallery: Binding<Bool>,
        showCamera: Binding<Bool>,
        selectedImage: Binding<UIImage?>
    ) -> some View {
        modifier(PhotoSourcePickerModifier(
            showSourcePicker: showSourcePicker,
            showGallery: showGallery,
            showCamera: showCamera,
            selectedImage: selectedImage
        ))
    }
    #else
    func photoSourcePicker(
        showSourcePicker: Binding<Bool>,
        showGallery: Binding<Bool>,
        showCamera: Binding<Bool>,
        selectedImageData: Binding<Data?>
    ) -> some View {
        modifier(PhotoSourcePickerModifier(
            showSourcePicker: showSourcePicker,
            showGallery: showGallery,
            showCamera: showCamera,
            selectedImageData: selectedImageData
        ))
    }
    #endif
}
