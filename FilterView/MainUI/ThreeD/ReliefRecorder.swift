//
//  ReliefRecorder.swift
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

import Foundation
import CoreGraphics
import Observation
import SwiftUI

/// Records what a 3D view shows to an MP4 file, taking its picture many times a second.
@Observable @MainActor
final class ReliefRecorder
{
    /// Pictures taken each second.
    static let Rate = 30
    /// The longest side of a video, in pixels.
    static let Longest = 1920

    /// Where the pictures of the view come from. The view keeps this up to date.
    struct Feed
    {
        /// The unfiltered still picture. `nil` for live video.
        var Source: Image? = nil
        var SourceID = UUID()
        var Options: [String: String]? = nil
        var Viewport: ReliefViewportSize? = nil
        /// What is drawing the view, if it is drawn directly: live video, or a picture moving with sound.
        var Screen: ReliefLiveScreen? = nil
    }

    private(set) var IsRecording = false
    @ObservationIgnored var Current = Feed()

    @ObservationIgnored private let Writer = VideoRecorder()
    @ObservationIgnored private var Capturing: Task<Void, Never>? = nil
    @ObservationIgnored private var Size: ReliefViewportSize? = nil
    /// The still picture as last drawn here, and what it was drawn from.
    @ObservationIgnored private var Still: (SourceID: UUID, Options: [String: String]?, Viewport: ReliefViewportSize?,
                                            Picture: CGImage)? = nil

    /// Starts recording.
    /// - Parameter Preview: The picture drawn over the view while the camera moves or tours, if there is one now.
    func Start(Preview: @escaping () -> CGImage?)
    {
        guard !IsRecording else
        {
            return
        }
        IsRecording = true
        Size = nil
        Still = nil
        Capturing = Task
        {
            await Writer.Begin(Background: .Black)
            while !Task.isCancelled
            {
                let Began = ContinuousClock.now
                var Shown = Preview()
                if Shown == nil
                {
                    Shown = await Underneath()
                }
                if let Shown,
                   let Frame = Fitted(Shown),
                   !Task.isCancelled
                {
                    await Writer.Append(Frame)
                }
                try? await Task.sleep(until: Began + .milliseconds(1000 / ReliefRecorder.Rate), clock: .continuous)
            }
        }
    }

    /// Stops recording and finishes the file.
    /// - Returns: The video, in the temporary folder.
    /// - Throws: `FilterException` if there is nothing to save or the file cannot be finished.
    func Stop() async throws -> URL
    {
        IsRecording = false
        Capturing?.cancel()
        await Capturing?.value
        Capturing = nil
        Still = nil
        return try await Writer.Finish()
    }

    /// The view's picture when nothing is drawn over it.
    private func Underneath() async -> CGImage?
    {
        let Feed = Current
        if let Screen = Feed.Screen,
           Screen.IsShowing
        {
            return await Screen.Picture()
        }
        guard let Source = Feed.Source else
        {
            return nil
        }
        if let Still,
           Still.SourceID == Feed.SourceID && Still.Options == Feed.Options && Still.Viewport == Feed.Viewport
        {
            return Still.Picture
        }
        var Settings = ReliefSettings(Options: Feed.Options)
        Settings.Viewport = Feed.Viewport?.Limited(To: ReliefRecorder.Longest)
        guard let Picture = ImageUtility.ImageToCGImage(Source),
              let Drawn = try? await MetalProcessor.Shared.RenderRelief(Picture, Settings: Settings) else
        {
            return nil
        }
        Still = (Feed.SourceID, Feed.Options, Feed.Viewport, Drawn)
        return Drawn
    }

    /// A frame at the video's size, which the first one sets. A frame of another shape, as after the window is resized, is
    /// centered with black around it rather than stretched.
    private func Fitted(_ Frame: CGImage) -> CGImage?
    {
        if Size == nil
        {
            Size = ReliefViewportSize(Width: Frame.width, Height: Frame.height)?.Limited(To: ReliefRecorder.Longest)
        }
        guard let Size else
        {
            return nil
        }
        if Frame.width == Size.Width && Frame.height == Size.Height
        {
            return Frame
        }
        guard let Context = CGContext(data: nil, width: Size.Width, height: Size.Height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else
        {
            return nil
        }
        Context.draw(Frame, in: CGRect.AspectFit(CGSize(width: Frame.width, height: Frame.height), Inside: Size.Size))
        return Context.makeImage()
    }
}
