// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-metadata-xmp

import AVFoundation
import Foundation
import SPFKBase
import SPFKBaseTesting
import SPFKMetadata
import SPFKMetadataBase
import SPFKMetadataXMP
import SPFKTesting
import SPFKUtils
import Testing

/// A check over a playlist of song-length WAVs holding every container.
@Suite(.tags(.slow, .exclusive))
class TagContainerCheckMemoryTests: BinTestCase {
    private func makeSongLengthWave() async throws -> URL {
        let url = bin.appendingPathComponent("song.wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false,
        ]

        do {
            let file = try AVAudioFile(forWriting: url, settings: settings)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000))
            buffer.frameLength = 48000
            for _ in 0 ..< 180 { try file.write(from: buffer) }
        }

        var description = try await MetaAudioFileDescription(parsing: url)
        description.set(tag: .title, value: "Song")
        description.set(tag: .keywords, value: "rain; thunder; storm")
        description.bextDescription = BEXTDescription(dictionary: [.description: "Rain on a tin roof", .originator: "Recorder"])

        var ixml = IXMLMetadata()
        ixml.setValue("Song", for: try #require(IXMLTagDescriptor.descriptor(forIdentifier: "user.TRACKTITLE")))
        ixml.setValue("rain, storm", for: try #require(IXMLTagDescriptor.descriptor(forIdentifier: "user.KEYWORDS")))
        description.iXMLMetadata = ixml.xml

        let packet = TagContainerCheckTests.packet(TagContainerCheckTests.alt("dc:title", "Rain FX"))
        try description.save(dirtyFlags: [.tags], storedXMPPacket: .replace(packet))
        return url
    }

    @Test func checkingHoldsNoMemoryPerFile() async throws {
        let url = try await makeSongLengthWave()
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0
        #expect(size > 30_000_000)

        let containers = Set(TagContainer.allCases)
        let grown = try await retainedMemoryMB(warmUp: 8, measured: 64, width: BatchWorkKind.fileIO.width) { _ in
            let report = try TagContainerCheck.audio(url: url, containers: containers)
            #expect(report.containers.count >= 4)
        }

        #expect(grown < 20, "grew \(Int(grown)) MB over 64 files")
    }
}
