#if os(iOS)
import AVFoundation
import CoreMotion
import Foundation

/// Exploratory comparison only. Hold a portrait handset square to a plumb, flat wall.
/// Along the vertical image axis, reciprocal axial distance varies linearly with ray slope.
/// The absolute angle avoids assigning a direction to a mirrored depth image.
enum WallCheck {
    static func read(_ data:AVDepthData, map:CVPixelBuffer, motion:CMDeviceMotion?,frameTime:CMTime)->String {
        guard let motion,let calibration = data.cameraCalibrationData else {return "Awaiting calibration and motion"}
        let rate = motion.rotationRate
        guard abs(motion.gravity.x)<0.06, motion.gravity.y < -0.80,
              hypot(hypot(rate.x,rate.y),rate.z)<0.04,
              abs(ProcessInfo.processInfo.systemUptime-motion.timestamp)<0.3,
              abs(CMClockGetTime(CMClockGetHostTimeClock()).seconds-frameTime.seconds)<0.35
        else {return "Hold upright and still • check frame timing"}
        let w = CVPixelBufferGetWidth(map), h = CVPixelBufferGetHeight(map)
        guard w > h, h > 60, let base = CVPixelBufferGetBaseAddress(map) else {return "Unsupported depth orientation"}
        let scale = Double(w)/Double(calibration.intrinsicMatrixReferenceDimensions.width)
        let f = Double(calibration.intrinsicMatrix.columns.0.x)*scale
        let cx = Double(calibration.intrinsicMatrix.columns.2.x)*scale
        guard f.isFinite, f>0, cx.isFinite else {return "Missing intrinsics"}
        func patch(_ x:Int,_ y:Int)->Double? {
            var values = [Double]()
            for j in (y-3)...(y+3) {
                let row = base.advanced(by:j*CVPixelBufferGetBytesPerRow(map)).assumingMemoryBound(to:Float.self)
                for i in (x-3)...(x+3) where row[i].isFinite && row[i]>0 { values.append(Double(row[i])) }
            }
            guard values.count>=38 else {return nil}
            values.sort()
            return values[values.count/2]
        }
        let a = w/4,b = 3*w/4
        var angles = [Double]()
        for y in [h/3,h/2,2*h/3] {
            guard let left = patch(a,y),let right = patch(b,y),let centre = patch(w/2,y) else {return "Depth coverage too low"}
            let slope = (1/right - 1/left)*f/Double(b-a)
            let intercept = 1/left-slope*(Double(a)-cx)/f
            guard intercept>0, abs(centre*(intercept+slope*(Double(w/2)-cx)/f)-1)<0.025 else {return "Use a clear, flat wall"}
            angles.append(atan(abs(slope/intercept))*180 / .pi)
        }
        angles.sort()
        guard angles[2]-angles[0]<1.5 else {return "Inconsistent surface • square up and retry"}
        let tilt = asin(min(1,abs(motion.gravity.z)))*180 / .pi
        return String(format:"Depth tilt %.1f° • phone %.1f° • gap %.1f°",angles[1],tilt,abs(angles[1]-tilt))
    }
}
#endif
