import AVFAudio
import AudioToolbox
import Foundation

/// Reads TDJ1's 44.1 kHz signed stereo input on the saved-loop worker.
final class ReferenceSavedLoopPCMReader {
    static let rate = 44100.0
    private static let capacity: AVAudioFrameCount = 2048
    private let url: URL
    private let check: () throws -> Void
    private let input: AVAudioPCMBuffer
    private let output: AVAudioPCMBuffer
    private let usesFixedReads: Bool
    private let sourcePeriod: Int64
    private let referencePeriod: Int64
    private let priming: Int64
    private let referencePriming: Int64
    private let decoderPacketTable: AudioFilePacketTableInfo?
    let frames: UInt64
    private var file: ExtAudioFileRef?
    private var converter: AudioConverterRef?
    private var nextFrame: UInt64?
    private var outputOffset = 0
    private var inputFailure: (any Error)?

    init(url: URL, sourceRate: Double, sourceFrames: UInt64, allowedCodecs: [AudioFormatID] = [],
         check: @escaping () throws -> Void) throws {
        let probe = try Self.open(url)
        defer { ExtAudioFileDispose(probe) }
        var format = AudioStreamBasicDescription()
        try Self.get(probe, kExtAudioFileProperty_FileDataFormat, into: &format)
        guard allowedCodecs.isEmpty || allowedCodecs.contains(format.mFormatID) else { throw PCMStreamingError.unsupported }
        var length: Int64 = 0
        try Self.get(probe, kExtAudioFileProperty_FileLengthFrames, into: &length)
        let channels = format.mChannelsPerFrame
        guard format.mSampleRate == sourceRate, (8000...192000).contains(sourceRate),
            sourceRate == sourceRate.rounded(), (1...2).contains(channels),
            length > 0, length <= Int64.max / 44100, UInt64(length) == sourceFrames
        else { throw PCMStreamingError.unsupported }

        let packetPriming: Int64
        let decoderPacketTable: AudioFilePacketTableInfo?
        switch format.mFormatID {
        case kAudioFormatLinearPCM, kAudioFormatFLAC:
            packetPriming = 0
            decoderPacketTable = nil
        case kAudioFormatAppleLossless, kAudioFormatMPEGLayer3, kAudioFormatMPEG4AAC:
            var audioFile: AudioFileID?
            try Self.get(probe, kExtAudioFileProperty_AudioFile, into: &audioFile)
            guard let audioFile else { throw PCMStreamingError.readFailed }
            var packets = AudioFilePacketTableInfo()
            var size = UInt32(MemoryLayout<AudioFilePacketTableInfo>.size)
            try Self.requireSuccess(AudioFileGetProperty(audioFile, kAudioFilePropertyPacketTableInfo, &size, &packets))
            guard packets.mNumberValidFrames == length, packets.mPrimingFrames >= 0, packets.mRemainderFrames >= 0
            else { throw PCMStreamingError.unsupported }
            packetPriming = Int64(packets.mPrimingFrames)
            if format.mFormatID != kAudioFormatAppleLossless {
                // Let the resampler read codec padding while keeping the reference length trimmed.
                packets.mNumberValidFrames += Int64(packets.mRemainderFrames)
                packets.mRemainderFrames = 0
                decoderPacketTable = packets
            } else {
                decoderPacketTable = nil
            }
        default:
            throw PCMStreamingError.unsupported
        }

        let rate = Int64(sourceRate)
        var divisor = rate
        var remainder = Int64(Self.rate)
        while remainder != 0 { (divisor, remainder) = (remainder, divisor % remainder) }
        let sourcePeriod = rate / divisor
        let referencePeriod = Int64(Self.rate) / divisor
        // Core Audio clips AAC to signed 16-bit before resampling it for this client format.
        let nativePCM: AVAudioCommonFormat =
            format.mFormatID == kAudioFormatMPEG4AAC ? .pcmFormatInt16 : .pcmFormatFloat32
        guard sourcePeriod <= Int64(Self.capacity),
            let nativeFormat = AVAudioFormat(
                commonFormat: nativePCM, sampleRate: sourceRate, channels: channels, interleaved: false),
            let referenceFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Self.rate, channels: 2, interleaved: false),
            let input = AVAudioPCMBuffer(pcmFormat: nativeFormat, frameCapacity: Self.capacity),
            let output = AVAudioPCMBuffer(pcmFormat: referenceFormat, frameCapacity: Self.capacity)
        else { throw PCMStreamingError.unsupported }

        self.url = url
        self.check = check
        self.input = input
        self.output = output
        usesFixedReads = format.mFormatID == kAudioFormatMPEG4AAC && sourceRate == Self.rate
        self.sourcePeriod = sourcePeriod
        self.referencePeriod = referencePeriod
        priming = packetPriming
        referencePriming = (priming * referencePeriod + sourcePeriod / 2) / sourcePeriod
        self.decoderPacketTable = decoderPacketTable
        frames = UInt64(length * referencePeriod / sourcePeriod)
    }

    deinit { close() }

    func read(first: UInt64, count: Int, into stereo: UnsafeMutablePointer<Float>) throws {
        guard (1...Int(Self.capacity)).contains(count), first <= frames, UInt64(count) <= frames - first
        else { throw PCMStreamingError.invalid }
        if first != nextFrame { try seek(to: Int64(first)) }
        if usesFixedReads {
            try check()
            nextFrame = nil
            var written = 0
            while written < count {
                if outputOffset == Int(output.frameLength) { try readFixedBlock(from: first + UInt64(written)) }
                let available = min(count - written, Int(output.frameLength) - outputOffset)
                try copyOutput(offset: outputOffset, count: available, into: stereo + 2 * written)
                outputOffset += available
                written += available
            }
        } else {
            try readBlock(AVAudioFrameCount(count))
            try copyOutput(offset: 0, count: count, into: stereo)
        }
        nextFrame = first + UInt64(count)
    }

    private func copyOutput(offset: Int, count: Int, into stereo: UnsafeMutablePointer<Float>) throws {
        guard let samples = output.int16ChannelData else { throw PCMStreamingError.readFailed }
        for frame in 0..<count {
            stereo[frame * 2] = Float(samples[0][offset + frame]) / 32768
            stereo[frame * 2 + 1] = Float(samples[1][offset + frame]) / 32768
        }
    }

    private func readFixedBlock(from first: UInt64) throws {
        // AAC samples can round differently when the decoder gets shorter requests.
        try readBlock(AVAudioFrameCount(min(UInt64(Self.capacity), frames - first)))
        outputOffset = 0
    }

    private func seek(to frame: Int64) throws {
        try check()
        close()
        // Align in the encoded clock, then seek in the decoder's gapless clock.
        let physical = frame * sourcePeriod / referencePeriod + priming
        let leadPeriods = (512 + sourcePeriod - 1) / sourcePeriod
        let nativeFirst = (physical / sourcePeriod - leadPeriods) * sourcePeriod - priming
        var skip = frame
        let file = try Self.open(url)
        self.file = file
        let canSeek = nativeFirst >= sourcePeriod
        if canSeek && sourcePeriod != referencePeriod {
            if var decoderPacketTable {
                try Self.requireSuccess(ExtAudioFileSetProperty(
                    file, kExtAudioFileProperty_PacketTable, UInt32(MemoryLayout<AudioFilePacketTableInfo>.size),
                    &decoderPacketTable))
            }
            try Self.setClientFormat(input.format, on: file)
            try Self.requireSuccess(ExtAudioFileSeek(file, nativeFirst))
            var converter: AudioConverterRef?
            try Self.requireSuccess(AudioConverterNew(input.format.streamDescription, output.format.streamDescription, &converter))
            guard let converter else { throw PCMStreamingError.readFailed }
            self.converter = converter
            skip = frame + referencePriming - (nativeFirst + priming) / sourcePeriod * referencePeriod
        } else {
            try Self.setClientFormat(output.format, on: file)
            if canSeek {
                try Self.requireSuccess(ExtAudioFileSeek(file, nativeFirst))
                skip -= nativeFirst
            }
        }
        if usesFixedReads {
            try readFixedBlock(from: UInt64(frame - skip))
            outputOffset = Int(skip)
        } else {
            while skip > 0 {
                let count = AVAudioFrameCount(min(skip, Int64(Self.capacity)))
                try readBlock(count)
                skip -= Int64(count)
            }
        }
        nextFrame = UInt64(frame)
    }

    private func readBlock(_ count: AVAudioFrameCount) throws {
        try check()
        guard let file else { throw PCMStreamingError.readFailed }
        nextFrame = nil
        output.frameLength = count
        var received = count
        if let converter {
            inputFailure = nil
            let status = AudioConverterFillComplexBuffer(
                converter, Self.provideInput, Unmanaged.passUnretained(self).toOpaque(),
                &received, output.mutableAudioBufferList, nil)
            if let inputFailure { throw inputFailure }
            try Self.requireSuccess(status)
        } else {
            try Self.requireSuccess(ExtAudioFileRead(file, &received, output.mutableAudioBufferList))
        }
        guard received == count else { throw PCMStreamingError.readFailed }
    }

    private static let provideInput: AudioConverterComplexInputDataProc = { _, count, destination, _, context in
        guard let context else { return kAudio_ParamError }
        let reader = Unmanaged<ReferenceSavedLoopPCMReader>.fromOpaque(context).takeUnretainedValue()
        guard let file = reader.file else { return kAudio_ParamError }
        do {
            try reader.check()
            count.pointee = min(count.pointee, capacity)
            reader.input.frameLength = count.pointee
            try requireSuccess(ExtAudioFileRead(file, count, reader.input.mutableAudioBufferList))
            reader.input.frameLength = count.pointee
            let buffers = UnsafeMutableAudioBufferListPointer(reader.input.mutableAudioBufferList)
            destination.pointee.mNumberBuffers = UInt32(buffers.count)
            let target = UnsafeMutableAudioBufferListPointer(destination)
            for channel in buffers.indices { target[channel] = buffers[channel] }
            return noErr
        } catch {
            reader.inputFailure = error
            return kAudio_ParamError
        }
    }

    private func close() {
        if let converter { AudioConverterDispose(converter) }
        if let file { ExtAudioFileDispose(file) }
        converter = nil
        file = nil
        nextFrame = nil
    }

    private static func open(_ url: URL) throws -> ExtAudioFileRef {
        var file: ExtAudioFileRef?
        try requireSuccess(ExtAudioFileOpenURL(url as CFURL, &file))
        guard let file else { throw PCMStreamingError.readFailed }
        return file
    }

    private static func get<T>(_ file: ExtAudioFileRef, _ property: ExtAudioFilePropertyID, into result: inout T) throws {
        var size = UInt32(MemoryLayout<T>.size)
        try withUnsafeMutableBytes(of: &result) { bytes in
            try requireSuccess(ExtAudioFileGetProperty(file, property, &size, bytes.baseAddress!))
        }
    }

    private static func setClientFormat(_ format: AVAudioFormat, on file: ExtAudioFileRef) throws {
        try requireSuccess(ExtAudioFileSetProperty(
            file, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout<AudioStreamBasicDescription>.size),
            format.streamDescription))
    }

    private static func requireSuccess(_ status: OSStatus) throws {
        guard status == noErr else { throw PCMStreamingError.readFailed }
    }
}
