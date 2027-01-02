import AppKit
import AVFoundation

enum Movie {
    static func make(_ path:URL,width:Int=World.sw,height:Int=World.sh,count:Int=World.frames,draw:(_ c:CGContext,_ frame:Int)->Void) throws {
        let w=try AVAssetWriter(outputURL:path,fileType:.mp4)
        w.shouldOptimizeForNetworkUse=true
        let attrs:[String:Any]=[
            kCVPixelBufferWidthKey as String:width,
            kCVPixelBufferHeightKey as String:height,
            kCVPixelBufferCGImageCompatibilityKey as String:true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String:true,
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey as String:[:]
        ]
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264, AVVideoWidthKey:width, AVVideoHeightKey:height,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:6_250_000,AVVideoMaxKeyFrameIntervalKey:60,AVVideoProfileLevelKey:AVVideoProfileLevelH264HighAutoLevel],
            AVVideoColorPropertiesKey:[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2]
        ])
        input.expectsMediaDataInRealTime=false
        let adapter=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:attrs)
        guard w.canAdd(input) else{throw NSError(domain:"demo",code:1)}
        w.add(input)
        if !w.startWriting() {throw w.error ?? NSError(domain:"demo",code:2)}
        w.startSession(atSourceTime:.zero)
        guard let pool=adapter.pixelBufferPool else {throw w.error ?? NSError(domain:"demo",code:3)}
        let flags=CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        for i in 0..<count{
            let start=Date()
            while !input.isReadyForMoreMediaData {
                if let e=w.error {throw e}
                if Date().timeIntervalSince(start)>12 {throw NSError(domain:"demo",code:4)}
                RunLoop.current.run(until:Date().addingTimeInterval(0.002))
            }
            try autoreleasepool {
                var maybe:CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&maybe)==kCVReturnSuccess,let buffer=maybe else {throw NSError(domain:"demo",code:5)}
                CVPixelBufferLockBaseAddress(buffer,[])
                let c=CGContext(data:CVPixelBufferGetBaseAddress(buffer)!,width:width,height:height,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(buffer),space:World.space,bitmapInfo:flags)!
                c.scaleBy(x:CGFloat(World.pp),y:CGFloat(World.pp))
                World.canvas(c){ draw($0,i) }
                c.flush()
                CVPixelBufferUnlockBaseAddress(buffer,[])
                let pts=CMTime(value:Int64(i),timescale:CMTimeScale(World.fps))
                if !adapter.append(buffer,withPresentationTime:pts) {throw w.error ?? NSError(domain:"demo",code:6)}
            }
        }
        w.endSession(atSourceTime:CMTime(value:Int64(count),timescale:CMTimeScale(World.fps)))
        input.markAsFinished()
        let done=DispatchSemaphore(value:0)
        w.finishWriting {done.signal()}
        while done.wait(timeout:.now()+0.02) != .success { RunLoop.current.run(until:Date().addingTimeInterval(0.001)) }
        guard w.status == .completed else {throw w.error ?? NSError(domain:"demo",code:7)}
    }
    static func validate(_ asset:AVAsset, size:CGSize, duration:Double) async throws {
        let video=try await asset.loadTracks(withMediaType:.video)
        let audio=try await asset.loadTracks(withMediaType:.audio)
        guard video.count==1, let track=video.first else {throw NSError(domain:"demo",code:9)}
        let (dimensions,rate,interval)=try await track.load(.naturalSize,.nominalFrameRate,.minFrameDuration)
        let seconds=try await asset.load(.duration).seconds
        print("Duration",seconds,"dimensions",dimensions,"Hz",rate,"audio tracks",audio.count)
        // AVFoundation derives the nominal rate as a Float. A 19-second
        // timeline of 1,140 exact 1/60 s samples can report 59.999996 Hz.
        let frameTime=CMTime(value:1,timescale:CMTimeScale(World.fps))
        guard audio.isEmpty, abs(seconds-duration)<0.003, dimensions==size,
              abs(rate-Float(World.fps))<0.0001, CMTimeCompare(interval,frameTime)==0 else {
            throw NSError(domain:"demo",code:10)
        }
    }

    @MainActor static func inspect(_ path:URL) async throws {
        let asset=AVURLAsset(url:path)
        try await validate(asset,size:CGSize(width:World.sw,height:World.sh),duration:15)
        let generator=AVAssetImageGenerator(asset:asset)
        generator.requestedTimeToleranceBefore = .zero; generator.requestedTimeToleranceAfter = .zero
        let c=CGContext(data:nil,width:1536,height:1440,bitsPerComponent:8,bytesPerRow:0,space:World.space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (i,f) in [0,28,38,52,66,78,86,94,103,111,126,139,148,157,168,179,197,216,233,247,268,286,321,359].enumerated() {
            let x = i%4*384,y=1200-i/4*240
            let frame=try generator.copyCGImage(at:CMTime(value:Int64((Double(f)*Double(World.fps)/24.0).rounded()),timescale:CMTimeScale(World.fps)),actualTime:nil)
            c.draw(frame,in:CGRect(x:x,y:y,width:384,height:240))
            if [0,38,126,157,233].contains(f){World.writePNG(frame,"island-frame-\(f).png")}
        }
        World.writePNG(c.makeImage()!,"island-sheet.png")
    }
}
