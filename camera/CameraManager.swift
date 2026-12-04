import SwiftUI
import AVFoundation
import Combine
import Photos

class CameraManager: NSObject, ObservableObject {
    @Published var session = AVCaptureSession()
    @Published var isAuthorized = false
    @Published var latestLibraryImage: UIImage?
    
    @Published var isFlashOn = false
    @Published var isLivePhotoOn = false
    @Published var currentZoom: CGFloat = 1.0
    
    // Video Recording State
    @Published var isRecording = false
    @Published var recordingTime: TimeInterval = 0.0
    private var recordingTimer: Timer?
    
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private var videoDeviceInput: AVCaptureDeviceInput?
    private var audioDeviceInput: AVCaptureDeviceInput?
    private var currentCameraPosition: AVCaptureDevice.Position = .back
    
    // Live Photo Variables
    private var livePhotoCompanionMovieURL: URL?
    private var livePhotoPhotoData: Data? // Holds the photo while video saves
    
    override init() {
        super.init()
        checkPermissions()
        fetchLatestPhoto()
    }
    
    func checkPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            setupCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    self.isAuthorized = granted
                    if granted { self.setupCamera() }
                }
            }
        default:
            isAuthorized = false
        }
    }
    
    func setupCamera() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        
        if let currentInput = videoDeviceInput {
            session.removeInput(currentInput)
        }
        
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: currentCameraPosition) {
            do {
                let input = try AVCaptureDeviceInput(device: device)
                if session.canAddInput(input) {
                    session.addInput(input)
                    videoDeviceInput = input
                }
            } catch { print("Error video input: \(error)") }
        }
        
        if audioDeviceInput == nil {
            if let audioDevice = AVCaptureDevice.default(for: .audio) {
                do {
                    let audioInput = try AVCaptureDeviceInput(device: audioDevice)
                    if session.canAddInput(audioInput) {
                        session.addInput(audioInput)
                        audioDeviceInput = audioInput
                    }
                } catch { print("Error audio input: \(error)") }
            }
        }
        
        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }
        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }
        
        session.commitConfiguration()
        
        DispatchQueue.global(qos: .background).async {
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }
    
    // MARK: - Video Recording
    func startRecording() {
        if movieOutput.isRecording { return }
        
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
        movieOutput.startRecording(to: tempURL, recordingDelegate: self)
        
        isRecording = true
        recordingTime = 0.0
        
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            DispatchQueue.main.async {
                self.recordingTime += 1.0
            }
        }
    }
    
    func stopRecording() {
        if !movieOutput.isRecording { return }
        movieOutput.stopRecording()
        
        isRecording = false
        recordingTimer?.invalidate()
        recordingTimer = nil
    }
    
    // MARK: - Camera Controls
    func toggleCamera() {
        currentCameraPosition = (currentCameraPosition == .back) ? .front : .back
        currentZoom = 1.0
        setupCamera()
    }
    
    func toggleFlash() {
        guard let device = videoDeviceInput?.device, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            isFlashOn.toggle()
            device.torchMode = isFlashOn ? .on : .off
            device.unlockForConfiguration()
        } catch { print("Flash error") }
    }
    
    func setZoom(_ factor: CGFloat) {
        guard let device = videoDeviceInput?.device else { return }
        do {
            try device.lockForConfiguration()
            let newZoom = max(1.0, min(factor, device.activeFormat.videoMaxZoomFactor, 10.0))
            device.videoZoomFactor = newZoom
            device.unlockForConfiguration()
            DispatchQueue.main.async { self.currentZoom = newZoom }
        } catch { print("Zoom error") }
    }
    
    func takePhoto() {
        let settings = AVCapturePhotoSettings()
        
        if let device = videoDeviceInput?.device, device.hasFlash {
            settings.flashMode = isFlashOn ? .on : .off
        }
        
        // 👈 SAFETY CHECK: Only attempt Live Photo if the camera supports it (Selfie cam usually doesn't)
        if isLivePhotoOn && photoOutput.isLivePhotoCaptureSupported {
            let movieURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
            settings.livePhotoMovieFileURL = movieURL
            self.livePhotoCompanionMovieURL = movieURL
        } else {
            // If it doesn't support Live Photo, just take a normal photo
            self.livePhotoCompanionMovieURL = nil
        }
        
        photoOutput.capturePhoto(with: settings, delegate: self)
    }
    
    func fetchLatestPhoto() {
        let status = PHPhotoLibrary.authorizationStatus()
        guard status == .authorized || status == .limited else {
            PHPhotoLibrary.requestAuthorization { _ in }
            return
        }
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        fetchOptions.fetchLimit = 1
        let assets = PHAsset.fetchAssets(with: .image, options: fetchOptions)
        
        if let lastAsset = assets.firstObject {
            PHImageManager.default().requestImage(for: lastAsset, targetSize: CGSize(width: 100, height: 100), contentMode: .aspectFill, options: nil) { image, _ in
                DispatchQueue.main.async { self.latestLibraryImage = image }
            }
        }
    }
    
    // Helper to save to gallery safely
    private func saveToLibrary(photoData: Data, videoURL: URL?) {
        PHPhotoLibrary.shared().performChanges({
            let creationRequest = PHAssetCreationRequest.forAsset()
            creationRequest.addResource(with: .photo, data: photoData, options: nil)
            
            if let movieURL = videoURL {
                let options = PHAssetResourceCreationOptions()
                creationRequest.addResource(with: .pairedVideo, fileURL: movieURL, options: options)
            }
        }) { success, error in
            if success {
                DispatchQueue.main.async { self.fetchLatestPhoto() }
            } else if let error = error {
                print("Save error: \(error)")
            }
        }
    }
}

// MARK: - Delegates
extension CameraManager: AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate {
    
    // 1. Photo Finished Processing
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation() else { return }
        
        // If we are taking a Live Photo, hold the image data and wait for the video to finish
        if isLivePhotoOn && self.livePhotoCompanionMovieURL != nil {
            self.livePhotoPhotoData = data
        } else {
            // Normal photo save
            saveToLibrary(photoData: data, videoURL: nil)
        }
    }
    
    // 2. Live Photo Video Finished Processing
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL, duration: CMTime, photoDisplayTime: CMTime, resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        guard error == nil, let photoData = self.livePhotoPhotoData else { return }
        
        // Now we have BOTH the photo and video, save them together!
        saveToLibrary(photoData: photoData, videoURL: outputFileURL)
        
        // Clean up
        self.livePhotoPhotoData = nil
        self.livePhotoCompanionMovieURL = nil
    }
    
    // 3. Video Recording Finished (for Video/Slo-Mo modes)
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        guard error == nil else { return }
        
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputFileURL)
        }) { success, _ in
            if success {
                try? FileManager.default.removeItem(at: outputFileURL)
                DispatchQueue.main.async { self.fetchLatestPhoto() }
            }
        }
    }
}
