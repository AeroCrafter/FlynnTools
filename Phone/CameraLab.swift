#if os(iOS)
import AVFoundation
import SwiftUI
import CoreImage
import Photos
import CoreMotion

private final class PreviewSurface:UIView {
    override class var layerClass:AnyClass { AVCaptureVideoPreviewLayer.self }
}
private struct LivePreview:UIViewRepresentable {
    let session:AVCaptureSession
    func makeUIView(context:Context)->PreviewSurface {
        let view = PreviewSurface()
        if let layer = view.layer as? AVCaptureVideoPreviewLayer {
            layer.session = session
            layer.videoGravity = .resizeAspect
        }
        return view
    }
    func updateUIView(_ uiView:PreviewSurface,context:Context){}
}
private final class CameraEngine:NSObject,ObservableObject,AVCapturePhotoCaptureDelegate,AVCaptureFileOutputRecordingDelegate,AVCaptureDepthDataOutputDelegate {
    let session = AVCaptureSession()
    let cameras = AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInTrueDepthCamera,.builtInWideAngleCamera,.builtInUltraWideCamera,.builtInTelephotoCamera],mediaType:.video,position:.unspecified).devices
    @Published var status = "Select a camera to request access."
    @Published var depthImage:UIImage?
    @Published var recording = false
    @Published var ready = false
    private let queue = DispatchQueue(label:"flynn.capture")
    private let photo = AVCapturePhotoOutput()
    private let video = AVCaptureMovieFileOutput()
    private let depth = AVCaptureDepthDataOutput()
    @Published var comparison = ""
    private let motion = CMMotionManager()
    private let ci = CIContext()
    private var generation = UUID()
    private var last = CMTime.invalid
    private func message(_ value:String) { DispatchQueue.main.async { self.status = value } }
    func stop() {
        generation = UUID(); motion.stopDeviceMotionUpdates(); comparison = ""; ready = false; depthImage = nil
        queue.async {
            if self.video.isRecording {self.video.stopRecording()}
            self.session.stopRunning()
            self.depth.setDelegate(nil,callbackQueue:nil)
        }
    }
    func start(_ device:AVCaptureDevice,depthOnly:Bool) {
        stop()
        let token = generation
        status = "Opening "+device.localizedName
        AVCaptureDevice.requestAccess(for:.video) { granted in
            DispatchQueue.main.async {
                guard self.generation == token else {return}
                guard granted else {self.status = "Camera permission denied. Check Settings.";return}
                self.queue.async {
                    do {
                        let input = try AVCaptureDeviceInput(device:device)
                        let s = self.session
                        s.beginConfiguration()
                        s.inputs.forEach{s.removeInput($0)}
                        s.outputs.forEach{s.removeOutput($0)}
                        s.sessionPreset = depthOnly ? .photo : .high
                        guard s.canAddInput(input) else {s.commitConfiguration();self.message("Camera unavailable");return}
                        s.addInput(input)
                        if depthOnly {
                            guard s.canAddOutput(self.depth) else {s.commitConfiguration();self.message("No compatible depth stream");return}
                            s.addOutput(self.depth)
                            self.last = .invalid
                            self.depth.setDelegate(self,callbackQueue:self.queue)
                            self.depth.connection(with:.depthData)?.isEnabled = true
                        } else {
                            if s.canAddOutput(self.photo) { s.addOutput(self.photo) }
                            if s.canAddOutput(self.video) { s.addOutput(self.video) }
                        }
                        for out in s.outputs {
                            if let c = out.connection(with:.video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
                        }
                        s.commitConfiguration()
                        s.startRunning()
                        let running = s.isRunning
                        DispatchQueue.main.async {
                            guard self.generation == token else {return}
                            if running && depthOnly { self.motion.deviceMotionUpdateInterval = 0.04; self.motion.startDeviceMotionUpdates() }
                            self.ready = running && !depthOnly
                            self.status = running ? (depthOnly ? "Waiting for depth samples" : device.localizedName+" • video without audio") : "Capture could not start"
                        }
                    } catch {self.message(error.localizedDescription)}
                }
            }
        }
    }
    func depthDataOutput(_ output:AVCaptureDepthDataOutput,didOutput data:AVDepthData,timestamp:CMTime,connection:AVCaptureConnection) {
        guard session.isRunning, !last.isValid || abs(timestamp.seconds-last.seconds)>0.12 else {return}
        last = timestamp
        let map = data.converting(toDepthDataType:kCVPixelFormatType_DepthFloat32).depthDataMap
        let w = CVPixelBufferGetWidth(map), h = CVPixelBufferGetHeight(map)
        guard CVPixelBufferLockBaseAddress(map,.readOnly)==kCVReturnSuccess else {return}
        defer {CVPixelBufferUnlockBaseAddress(map,.readOnly)}
        guard let base = CVPixelBufferGetBaseAddress(map) else {return}
        var pixels = [UInt8](repeating:0,count:w*h)
        var values = [Float]()
        for y in 0..<h {
            let row = base.advanced(by:y*CVPixelBufferGetBytesPerRow(map)).assumingMemoryBound(to:Float.self)
            for x in 0..<w {
                let d = row[x]
                if d.isFinite && d > 0 {
                    pixels[y*w+x] = UInt8(max(1,min(255,255-d*150)))
                    if abs(x-w/2)<5 && abs(y-h/2)<5 {values.append(d)}
                }
            }
        }
        let field = CIImage(bitmapData:Data(pixels),bytesPerRow:w,size:CGSize(width:w,height:h),format:.L8,colorSpace:CGColorSpaceCreateDeviceGray()).oriented(.right)
        guard let cg = ci.createCGImage(field,from:field.extent) else {return}
        let estimate = WallCheck.read(data,map:map,motion:motion.deviceMotion,frameTime:timestamp)
        let label = values.count >= 24 ? String(format:"Centre median %.1f cm",values.sorted()[values.count/2]*100) : "Insufficient centre samples"
        DispatchQueue.main.async {
            guard self.session.isRunning else {return}
            self.comparison = estimate
            self.depthImage = UIImage(cgImage:cg); self.status = label+" • white is nearer"
        }
    }
    func snap() {
        queue.async {
            guard self.session.isRunning, self.photo.connection(with:.video)?.isActive == true else {self.message("Photo output unavailable");return}
            self.photo.capturePhoto(with:AVCapturePhotoSettings(),delegate:self)
        }
    }
    func photoOutput(_ output:AVCapturePhotoOutput,didFinishProcessingPhoto photo:AVCapturePhoto,error:Error?) {
        guard error == nil,let data = photo.fileDataRepresentation() else {message(error?.localizedDescription ?? "No photo");return}
        save(data,nil)
    }
    func toggle() {
        queue.async {
            if self.video.isRecording { self.video.stopRecording();return }
            guard self.session.isRunning,self.video.connection(with:.video)?.isActive == true else {self.message("Video unavailable");return}
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mov")
            self.video.maxRecordedDuration = CMTime(seconds:60,preferredTimescale:600)
            self.video.startRecording(to:url,recordingDelegate:self)
        }
    }
    func fileOutput(_ output:AVCaptureFileOutput,didStartRecordingTo url:URL,from connections:[AVCaptureConnection]) {
        DispatchQueue.main.async {self.recording = true;self.status = "Recording • silent • 60 s maximum"}
    }
    func fileOutput(_ output:AVCaptureFileOutput,didFinishRecordingTo url:URL,from connections:[AVCaptureConnection],error:Error?) {
        DispatchQueue.main.async {self.recording = false}
        if let e = error as NSError?, (e.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) != true {
            message(e.localizedDescription);try? FileManager.default.removeItem(at:url);return
        }
        save(nil,url)
    }
    private func save(_ data:Data?,_ url:URL?) {
        PHPhotoLibrary.requestAuthorization(for:.addOnly) { access in
            guard access == .authorized || access == .limited else {
                self.message("Photos permission denied. Capture discarded.")
                if let url {try? FileManager.default.removeItem(at:url)}
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let item = PHAssetCreationRequest.forAsset()
                if let data {item.addResource(with:.photo,data:data,options:nil)}
                if let url {item.addResource(with:.video,fileURL:url,options:nil)}
            },completionHandler:{ok,e in
                self.message(ok ? "Saved to Photos" : e?.localizedDescription ?? "Save failed")
                if let url {try? FileManager.default.removeItem(at:url)}
            })
        }
    }
}
struct CameraLab:View {
    @StateObject private var engine = CameraEngine()
    @Environment(\.scenePhase) private var phase
    @State private var depth = false
    var body:some View {
        VStack(spacing:14) {
            Menu("Select camera") {
                ForEach(engine.cameras,id:\.uniqueID) { c in
                    Button(c.localizedName) {depth = false;engine.start(c,depthOnly:false)}
                    if c.deviceType == .builtInTrueDepthCamera { Button("TrueDepth • distance map"){depth = true;engine.start(c,depthOnly:true)} }
                }
            }.disabled(engine.recording)
            ZStack {
                Color.black
                if depth {
                    if let im = engine.depthImage {Image(uiImage:im).resizable().scaledToFit()}
                } else { LivePreview(session:engine.session) }
                if engine.ready || engine.depthImage != nil {Image(systemName:"plus").foregroundStyle(.white)}
            }.clipShape(RoundedRectangle(cornerRadius:22))
            if depth {
                Text(engine.comparison).font(.caption.monospacedDigit())
                Text("Experimental • hold upright facing a flat vertical wall. Compare absolute tilt only. A gap can come from wall angle or timing. Repeat before seeking inspection. No fault verdict.").font(.caption)
            }
            Text(engine.status).font(.callout.monospacedDigit())
            HStack {
                Button("Photo"){engine.snap()}.disabled(!engine.ready || engine.recording)
                Button(engine.recording ? "Stop video" : "Record"){engine.toggle()}.tint(.red).disabled(!engine.ready)
                Button("Close"){engine.stop();engine.status = "Camera closed"}
            }.buttonStyle(.bordered)
            Text("Captures save to Photos. Depth is a distance estimate, not a Face ID test.").font(.caption)
        }.padding().onDisappear{engine.stop()}.onChange(of:phase){ _,value in if value == .background {engine.stop(); engine.status = "Select camera to resume"} }
    }
}
#endif
