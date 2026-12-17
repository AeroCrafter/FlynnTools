#if os(iOS)
import SwiftUI
import AVFoundation

/// Ephemeral voice sample. Only the user can judge recognisability and distortion.
final class SoundSession:NSObject,ObservableObject,AVAudioRecorderDelegate,AVAudioPlayerDelegate {
    @Published var message = "Record ten seconds in a quiet room. Listen back at a comfortable volume."
    @Published var levels = [Float]()
    @Published var playing = false
    @Published var recording = false
    @Published var hasSample = false
    @Published var route = ""
    private let system = AVAudioSession.sharedInstance()
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".caf")
    private var recorder:AVAudioRecorder?
    private var player:AVAudioPlayer?
    private var token = UUID()
    func request(){
        clear()
        let id = token
        AVAudioApplication.requestRecordPermission { allowed in
            DispatchQueue.main.async {
                guard self.token == id else {return}
                guard allowed else {self.message = "Microphone permission denied. No measurement.";return}
                do {
                    try self.system.setCategory(.playAndRecord,mode:.measurement,options:[.defaultToSpeaker])
                    try self.system.setActive(true)
                    let settings:[String:Any] = [AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:44100.0,AVNumberOfChannelsKey:1,AVLinearPCMBitDepthKey:16]
                    let mic = try AVAudioRecorder(url:self.file,settings:settings)
                    mic.isMeteringEnabled = true
                    mic.delegate = self
                    self.recorder = mic
                    self.route = self.system.currentRoute.inputs.map{$0.portType.rawValue}.joined(separator:" • ")
                    self.recording = mic.record(forDuration:10)
                    self.message = self.recording ? "Recording • say a sentence, then pause." : "Could not start recording."
                } catch {self.message = error.localizedDescription}
            }
        }
    }
    func sample() {
        guard recording, let recorder, recorder.isRecording else {return}
        recorder.updateMeters()
        levels.append(recorder.peakPower(forChannel:0))
    }
    func stop(){recorder?.stop();player?.stop();playing = false}
    func audioRecorderDidFinishRecording(_ recorder:AVAudioRecorder,successfully flag:Bool) {
        guard recorder === self.recorder else {return}
        recording = false
        hasSample = flag && !levels.isEmpty
        message = hasSample ? "Listen for gaps, distortion or muffling. Digital peaks do not measure sound pressure." : "No usable recording. Try again."
    }
    func play() {
        do {
            let speaker = try AVAudioPlayer(contentsOf:file)
            speaker.delegate = self; player = speaker
            speaker.volume = 0.45
            playing = speaker.play()
            if !playing {message = "Playback unavailable"}
        } catch {message = error.localizedDescription}
    }
    func audioPlayerDidFinishPlaying(_ player:AVAudioPlayer,successfully flag:Bool){playing = false}
    func clear(){
        token = UUID()
        recorder?.delegate = nil; player?.delegate = nil
        stop(); recorder = nil; player = nil; recording = false; hasSample = false
        levels = []; route = ""
        try? FileManager.default.removeItem(at:file)
        try? system.setActive(false,options:.notifyOthersOnDeactivation)
        message = "Sample cleared. Record a short phrase in a quiet room."
    }
}
struct SoundCheck:View {
    @StateObject private var sound = SoundSession()
    @Environment(\.scenePhase) private var phase
    var body:some View {
        NavigationStack {
            VStack(alignment:.leading,spacing:18) {
                Text(sound.message).font(.headline)
                Text(sound.route).font(.caption.monospaced())
                Canvas { ctx,size in
                    for (i,level) in sound.levels.enumerated() {
                        let x = CGFloat(i)*size.width/200
                        let h = max(1,min(1,(CGFloat(level)+80)/80)*size.height)
                        ctx.fill(Path(CGRect(x:x,y:(size.height-h)/2,width:max(1,size.width/200-0.5),height:h)),with:.color(level > -1 ? .orange:.cyan))
                    }
                }.frame(height:170).background(Color.black,in:RoundedRectangle(cornerRadius:14))
                if let peak = sound.levels.max() {
                    Text(String(format:"Peak %.1f dBFS",peak)).monospacedDigit()
                    if peak > -1 { Text("Near full scale. Speak farther from the microphone and compare.").foregroundStyle(.orange) }
                }
                HStack {
                    if sound.recording || sound.playing {Button("Stop"){sound.stop()}}
                    else {
                        Button("Record"){sound.request()}.buttonStyle(.borderedProminent)
                        Button("Listen"){sound.play()}.disabled(!sound.hasSample)
                    }
                    Spacer()
                    Button("Clear"){sound.clear()}
                }.buttonStyle(.bordered)
                Text("Local temporary audio • cleared when leaving this tab.").font(.caption)
                Spacer()
            }.padding().navigationTitle("Sound check")
        }
        .onReceive(Timer.publish(every:0.05,on:.main,in:.common).autoconnect()){_ in sound.sample()}
        .onDisappear{sound.clear()}.onChange(of:phase){_,p in if p == .background {sound.clear()}}
    }
}
#endif
