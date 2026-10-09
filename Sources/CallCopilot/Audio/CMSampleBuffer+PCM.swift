import AVFoundation
import CoreMedia

extension CMSampleBuffer {
    /// Copia i campioni PCM in un `AVAudioPCMBuffer` con lo stesso formato.
    func makePCMBuffer() -> AVAudioPCMBuffer? {
        guard let description = CMSampleBufferGetFormatDescription(self),
              let basicDescription = CMAudioFormatDescriptionGetStreamBasicDescription(description) else {
            return nil
        }
        var streamDescription = basicDescription.pointee
        guard let format = AVAudioFormat(streamDescription: &streamDescription) else { return nil }

        let frames = AVAudioFrameCount(CMSampleBufferGetNumSamples(self))
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames

        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            self, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList
        )
        return status == noErr ? buffer : nil
    }
}
