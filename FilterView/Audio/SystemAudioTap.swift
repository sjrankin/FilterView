//
//  SystemAudioTap.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/13/26.
//
//  Copyright 2026 Stuart Rankin
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

#if os(macOS)
import Foundation
import CoreAudio
import Synchronization

/// Listens to what the Mac is playing, with a Core Audio tap, without changing what is heard. macOS asks the user to allow this the
/// first time; until then, and if refused, only silence arrives.
nonisolated final class SystemAudioTap: @unchecked Sendable
{
    /// The newest samples, one channel, oldest first from `Next`.
    private struct Ring
    {
        var Samples = [Float](repeating: 0, count: SoundAnalyzer.WindowSize)
        var Next = 0
    }

    private let Recent = Mutex(Ring())
    private var Tap = AudioObjectID(kAudioObjectUnknown)
    private var Device = AudioObjectID(kAudioObjectUnknown)
    private var Procedure: AudioDeviceIOProcID? = nil
    private(set) var SampleRate: Double = 48000

    deinit
    {
        Stop()
    }

    /// The newest samples, oldest first.
    func Samples() -> [Float]
    {
        Recent.withLock
        {
            Array($0.Samples[$0.Next...]) + Array($0.Samples[..<$0.Next])
        }
    }

    /// - Throws: `FilterException` if the tap cannot be made.
    func Start() throws
    {
        let Description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        Description.uuid = UUID()
        Description.name = "FilterView"
        Description.isPrivate = true
        Description.muteBehavior = .unmuted
        try Check(AudioHardwareCreateProcessTap(Description, &Tap), "listen to the Mac's sound")

        // The tap is read through a private device made just for it.
        let Aggregate: [String: Any] =
        [
            kAudioAggregateDeviceNameKey: "FilterView Sound",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: Description.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]]
        ]
        try Check(AudioHardwareCreateAggregateDevice(Aggregate as CFDictionary, &Device), "set up sound input")

        var Format = AudioStreamBasicDescription()
        var Size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var Address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        if AudioObjectGetPropertyData(Tap, &Address, 0, nil, &Size, &Format) == noErr && Format.mSampleRate > 0
        {
            SampleRate = Format.mSampleRate
        }

        try Check(AudioDeviceCreateIOProcIDWithBlock(&Procedure, Device, nil)
        {
            [weak self] _, Input, _, _, _ in
            self?.Keep(Input)
        }, "read the Mac's sound")
        try Check(AudioDeviceStart(Device, Procedure), "start listening")
    }

    func Stop()
    {
        if let Procedure
        {
            AudioDeviceStop(Device, Procedure)
            AudioDeviceDestroyIOProcID(Device, Procedure)
            self.Procedure = nil
        }
        if Device != kAudioObjectUnknown
        {
            AudioHardwareDestroyAggregateDevice(Device)
            Device = AudioObjectID(kAudioObjectUnknown)
        }
        if Tap != kAudioObjectUnknown
        {
            AudioHardwareDestroyProcessTap(Tap)
            Tap = AudioObjectID(kAudioObjectUnknown)
        }
    }

    /// Runs on the audio thread, so it does not wait: a buffer that arrives while the samples are being read is dropped.
    private func Keep(_ Input: UnsafePointer<AudioBufferList>)
    {
        let Buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: Input))
        guard let Buffer = Buffers.first,
              let Data = Buffer.mData else
        {
            return
        }
        // 32-bit floating point, with the channels taking turns.
        let Channels = max(Int(Buffer.mNumberChannels), 1)
        let Frames = Int(Buffer.mDataByteSize) / (MemoryLayout<Float>.size * Channels)
        let Values = Data.assumingMemoryBound(to: Float.self)
        _ = Recent.withLockIfAvailable
        {
            Held in
            for Frame in 0 ..< Frames
            {
                var Total: Float = 0
                for Channel in 0 ..< Channels
                {
                    Total += Values[Frame * Channels + Channel]
                }
                Held.Samples[Held.Next] = Total / Float(Channels)
                Held.Next = (Held.Next + 1) % Held.Samples.count
            }
        }
    }

    private func Check(_ Status: OSStatus, _ What: String) throws
    {
        guard Status == noErr else
        {
            throw FilterException(Message: "Could not \(What) (error \(Status))")
        }
    }
}
#endif
