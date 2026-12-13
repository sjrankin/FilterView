//
//  ReliefRecorderTests.swift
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

import Testing
import Foundation
import AVFoundation
import SwiftUI
@testable import FilterView

struct ReliefRecorderTests
{
    @Test @MainActor func RecordsTheViewAsAnMP4OfItsShape() async throws
    {
        let Picture = try #require(CGImage.DemoPattern(Width: 90, Height: 160))
        let Recorder = ReliefRecorder()
        Recorder.Current = ReliefRecorder.Feed(Source: Image(decorative: Picture, scale: 1),
                                               Viewport: ReliefViewportSize(Width: 320, Height: 180))
        var Preview: CGImage? = nil
        Recorder.Start(Preview: { Preview })
        #expect(Recorder.IsRecording)
        try await Task.sleep(for: .milliseconds(400))
        // Frames of another shape, as from a resized window, are fitted into the video.
        Preview = Picture
        try await Task.sleep(for: .milliseconds(300))
        let File = try await Recorder.Stop()
        defer
        {
            try? FileManager.default.removeItem(at: File)
        }
        #expect(!Recorder.IsRecording && File.pathExtension == "mp4")
        let Movie = AVURLAsset(url: File)
        let Track = try #require(try await Movie.loadTracks(withMediaType: .video).first)
        #expect(try await Track.load(.naturalSize) == CGSize(width: 320, height: 180))
        #expect(try await Movie.load(.duration).seconds > 0.4)
    }
}
