import SwiftUI

enum CameraMode: String, CaseIterable {
    case timeLapse = "TIME-LAPSE"
    case sloMo = "SLO-MO"
    case video = "VIDEO"
    case photo = "PHOTO"
    case portrait = "PORTRAIT"
    case pano = "PANO"
}

struct ContentView: View {
    @StateObject private var cameraManager = CameraManager()
    @State private var selectedMode: CameraMode = .photo
    @State private var showExtendedToolbar = false
    
    // Zoom State
    @State private var zoomFactor: CGFloat = 1.0
    @State private var isZoomExpanded = false // 👈 Controls showing the slider
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if cameraManager.isAuthorized {
                CameraPreview(cameraManager: cameraManager)
                    .ignoresSafeArea()
                    .gesture(
                        MagnificationGesture()
                            .onChanged { val in
                                let newZoom = zoomFactor * val
                                cameraManager.setZoom(newZoom)
                            }
                            .onEnded { _ in
                                zoomFactor = cameraManager.currentZoom
                            }
                    )
            } else {
                Text("Camera Access Denied").foregroundColor(.white)
            }
            
            // MARK: - PORTRAIT UI OVERLAY
            if selectedMode == .portrait {
                VStack {
                    Text("Move farther away.")
                        .font(.caption).padding(8)
                        .background(Color.black.opacity(0.6))
                        .foregroundColor(.white).cornerRadius(8)
                        .padding(.top, 50)
                    Spacer()
                    Text("NATURAL LIGHT")
                        .font(.caption2).foregroundColor(.white.opacity(0.8))
                        .padding(.bottom, 20)
                }
            }
            
            // MARK: - PANO UI OVERLAY
            if selectedMode == .pano {
                VStack {
                    Spacer()
                    HStack {
                        Image(systemName: "arrow.right").font(.largeTitle).foregroundColor(.white)
                        Rectangle().fill(Color.yellow).frame(height: 2)
                    }
                    .padding(.horizontal, 20)
                    
                    Text("Move iPhone continuously when taking a Panorama.")
                        .font(.caption).foregroundColor(.white)
                        .padding().background(Color.black.opacity(0.6)).cornerRadius(8)
                        .padding(.bottom, 50)
                }
            }
        }
        // TOP BAR
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                if cameraManager.isRecording {
                    let minutes = Int(cameraManager.recordingTime) / 60
                    let seconds = Int(cameraManager.recordingTime) % 60
                    Text(String(format: "%02d:%02d", minutes, seconds))
                        .font(.system(size: 16, weight: .bold)).foregroundColor(.red)
                } else {
                    Button(action: { cameraManager.toggleFlash() }) {
                        Image(systemName: cameraManager.isFlashOn ? "bolt.fill" : "bolt.slash.fill")
                            .font(.system(size: 20))
                            .foregroundColor(cameraManager.isFlashOn ? .yellow : .white)
                    }
                }
                
                Spacer()
                
                if selectedMode == .video { Text("4K · 60").font(.caption).foregroundColor(.white) }
                if selectedMode == .sloMo { Text("HD · 240").font(.caption).foregroundColor(.white) }
                
                Spacer()
                
                Button(action: { cameraManager.isLivePhotoOn.toggle() }) {
                    Image(systemName: cameraManager.isLivePhotoOn ? "livephoto" : "livephoto.slash")
                        .font(.system(size: 20))
                        .foregroundColor(cameraManager.isLivePhotoOn ? .yellow : .white)
                }
            }
            .padding(.horizontal, 25).padding(.vertical, 10)
            .background(Color.black)
        }
        // BOTTOM BAR
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                
                // 👈 THE FIX: Constrained Zoom UI
                if selectedMode == .photo {
                    if isZoomExpanded {
                        // Slider Mode
                        VStack(spacing: 8) {
                            HStack {
                                Text("1x").font(.system(size: 10, weight: .bold)).foregroundColor(.white)
                                Spacer()
                                Text(String(format: "%.1fx", zoomFactor)).font(.system(size: 12, weight: .bold)).foregroundColor(.yellow)
                                Spacer()
                                Text("10x").font(.system(size: 10, weight: .bold)).foregroundColor(.white)
                            }
                            .padding(.horizontal, 40)
                            
                            Slider(value: $zoomFactor, in: 1.0...10.0, onEditingChanged: { _ in
                                cameraManager.setZoom(zoomFactor)
                            })
                            .tint(.yellow)
                            .padding(.horizontal, 30)
                            
                            // Hide button
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                                .onTapGesture { withAnimation { isZoomExpanded = false } }
                                .padding(.top, 5)
                        }
                        .frame(height: 90) // 👈 HARD LIMIT so it doesn't take over the screen
                        .background(Color.black.opacity(0.8))
                        .cornerRadius(15)
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        // Compact Pill Mode
                        Text(String(format: "%.1fx", zoomFactor))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.yellow)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background(Color.black.opacity(0.6))
                            .clipShape(Capsule())
                            .onTapGesture { withAnimation { isZoomExpanded = true } }
                    }
                }
                
                // Extended Tools
                if showExtendedToolbar && selectedMode == .photo {
                    HStack(spacing: 40) {
                        Image(systemName: cameraManager.isFlashOn ? "bolt.fill" : "bolt.slash")
                            .foregroundColor(cameraManager.isFlashOn ? .yellow : .white)
                            .onTapGesture { cameraManager.toggleFlash() }
                        
                        Image(systemName: cameraManager.isLivePhotoOn ? "livephoto" : "livephoto.slash")
                            .foregroundColor(cameraManager.isLivePhotoOn ? .yellow : .white)
                            .onTapGesture { cameraManager.isLivePhotoOn.toggle() }
                        
                        Text("4:3").font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                        Image(systemName: "timer").foregroundColor(.white)
                        Image(systemName: "camera.filters").foregroundColor(.white)
                    }
                    .padding(.vertical, 10).frame(maxWidth: .infinity).background(Color.black)
                }
                
                // Mode Selector
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 20) {
                        ForEach(CameraMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(selectedMode == mode ? .yellow : .white)
                                .onTapGesture {
                                    withAnimation {
                                        selectedMode = mode
                                        if mode != .photo { showExtendedToolbar = false }
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 20)
                }.frame(height: 20)
                
                // Main Controls
                HStack {
                    if let img = cameraManager.latestLibraryImage {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(width: 45, height: 45).cornerRadius(8).clipped()
                    } else {
                        RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.5)).frame(width: 45, height: 45)
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        if selectedMode == .photo || selectedMode == .portrait || selectedMode == .pano {
                            cameraManager.takePhoto()
                        } else {
                            if cameraManager.isRecording { cameraManager.stopRecording() }
                            else { cameraManager.startRecording() }
                        }
                    }) {
                        ZStack {
                            Circle().stroke(Color.white, lineWidth: 4).frame(width: 70, height: 70)
                            
                            if selectedMode == .video || selectedMode == .sloMo || selectedMode == .timeLapse {
                                if cameraManager.isRecording {
                                    RoundedRectangle(cornerRadius: 8).fill(Color.red).frame(width: 30, height: 30)
                                } else {
                                    Circle().fill(Color.red).frame(width: 55, height: 55)
                                }
                            } else {
                                Circle().fill(Color.white).frame(width: 55, height: 55)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    Button(action: {
                        cameraManager.toggleCamera()
                        zoomFactor = 1.0
                    }) {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 26)).foregroundColor(.white)
                            .frame(width: 45, height: 45).background(Color.black.opacity(0.5)).clipShape(Circle())
                    }
                }
                .padding(.horizontal, 25).padding(.bottom, 10)
            }
            .padding(.top, 10)
            .background(Color.black)
        }
    }
}
