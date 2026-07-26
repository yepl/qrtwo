import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

struct ScanView: View {

    @EnvironmentObject private var store: RecordStore
    @StateObject private var camera = CameraSession()

    @State private var result: QRRecord?
    @State private var photoItem: PhotosPickerItem?
    @State private var decoding = false
    @State private var toast: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if case .running = camera.status {
                CameraPreview(
                    session: camera.session,
                    onTapToFocus: { camera.focus(at: $0) },
                    onPinch: { camera.setZoom($0) },
                    currentZoomProvider: { camera.currentZoom }
                )
                .ignoresSafeArea()
            }

            viewfinder
            overlay
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { camera.onFound = handleFound; camera.start() }
        .onDisappear { camera.stop() }
        .sheet(item: $result, onDismiss: {
            // 无论点按钮还是手势下滑，结果页真正消失后才恢复接收。
            camera.resumeScanning()
        }) { record in
            ResultSheet(record: record)
        }
    }

    // MARK: - 取景框

    private var viewfinder: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(.white.opacity(0.9), lineWidth: 2)
            .frame(width: 250, height: 250)
            .shadow(color: .black.opacity(0.4), radius: 12)
            .opacity(camera.status == .running ? 1 : 0)
    }

    // MARK: - 覆盖层

    private var overlay: some View {
        VStack {
            topBar
            Spacer()
            statusText
            bottomControls
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
    }

    private var topBar: some View {
        HStack {
            Text("扫一扫")
                .font(.headline)
                .foregroundStyle(.white)
            Spacer()
            PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                Label("相册", systemImage: "photo.on.rectangle")
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
            }
            .liquidGlass(cornerRadius: nil)
        }
        .padding(.top, 8)
        .onChange(of: photoItem) { _, newValue in
            guard let newValue else { return }
            loadFromLibrary(newValue)
        }
    }

    @ViewBuilder
    private var statusText: some View {
        let text: String? = {
            if decoding { return "正在识别…" }
            if let toast { return toast }
            switch camera.status {
            case .running: return "双指缩放，点击对焦"
            case .denied: return "没有相机权限，仍可从相册选图识别"
            case .failed(let m): return m
            case .idle: return "正在启动相机…"
            }
        }()

        if let text {
            Text(text)
                .font(.footnote)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .liquidGlass(cornerRadius: 16)
                .padding(.bottom, 12)
        }
    }

    private var bottomControls: some View {
        GlassGroup(spacing: 20) {
            HStack(spacing: 16) {
                if camera.hasTorch {
                    Button {
                        camera.toggleTorch()
                    } label: {
                        Label(camera.torchOn ? "关闭手电筒" : "打开手电筒",
                              systemImage: camera.torchOn ? "bolt.fill" : "bolt.slash")
                            .labelStyle(.iconOnly)
                            .font(.title2)
                            .frame(width: 56, height: 56)
                    }
                    .liquidGlass(cornerRadius: nil, tint: camera.torchOn ? .yellow : nil, interactive: true)
                }

                if camera.status == .denied {
                    Button("去设置开启相机") { openSettings() }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                        .liquidGlass(cornerRadius: nil, interactive: true)
                }
            }
            .foregroundStyle(.white)
        }
    }

    // MARK: - 行为

    private func handleFound(_ content: String, _ format: String) {
        guard let record = store.add(.scan, content: content, format: format) else {
            camera.resumeScanning()
            return
        }
        DynamicShortcuts.refresh(from: store.records)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        result = record
    }

    private func loadFromLibrary(_ item: PhotosPickerItem) {
        decoding = true
        Task {
            defer { decoding = false; photoItem = nil }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                flash("读取图片失败")
                return
            }
            // Vision 的识别放到后台，别卡住界面
            let hit = await Task.detached(priority: .userInitiated) {
                ImageBarcodeDecoder.decode(image)
            }.value

            guard let hit else {
                flash("这张图里没有识别到条码")
                return
            }
            handleFound(hit.content, hit.format)
        }
    }

    private func flash(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if toast == message { toast = nil }
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
