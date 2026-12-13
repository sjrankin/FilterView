//
//  ImagePane.swift
//  FilterView
//
//  Created by Stuart Rankin on 10/31/26.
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

import SwiftUI

/// The image area. Shows the live camera frame while the input is Video; otherwise shows the source image with the
/// selected filter applied, and (on macOS) accepts an image file dropped on it.
struct ImagePane: View
{
    var InputSource: ImageInputSources
    /// The newest live video frame, already filtered. `nil` until the first frame arrives.
    var LiveImage: Image?
    var SourceImage: Image
    var Server: FilterServer?
    var Selection: FilterSelection?
    /// The regions and their filters, when the image is divided. Used instead of `Selection`.
    var Split: SplitSetup? = nil
    /// Called with the region the user taps while the image is divided.
    var OnSelectRegion: (Int) -> Void = { _ in }
    /// Changes whenever there is a different source image, which makes the image view filter again.
    var SourceID: UUID
    /// Called with how long the filter took to render the image, or `nil` if there was no filter or it failed.
    var OnRendered: (Duration?) -> Void
    /// Called when image files are dropped on the image (macOS only). Several make a batch.
    var OnDropped: ([URL]) -> Void
    /// Called with the color histogram of the processed image, each time it changes.
    var OnHistogram: ((ColorHistogram?) -> Void)? = nil
    /// Size in pixels of the live video frames.
    var LiveSize: CGSize? = nil
    /// The latest unfiltered video frame, which a tour is planned over.
    var LiveFrame: Image? = nil
    /// Called with the viewpoint of a tour over live video.
    var OnFlight: (String?) -> Void = { _ in }
    /// Called with the camera's options when the user moves a 3D view.
    var OnPose: ([String: String]) -> Void = { _ in }
    /// Why the camera did not start, if it did not.
    var CameraFailure: String? = nil
    var OnRetryCamera: () -> Void = {}
    /// Draws live video of a 3D view. While it is showing, `LiveImage` is not used.
    var LiveScreen: ReliefLiveScreen? = nil
    /// Called with the size in pixels of the image area, which 3D views fill.
    var OnViewport: (ReliefViewportSize?) -> Void = { _ in }
    @Environment(BatchModel.self) private var Batch
    @Environment(\.displayScale) private var DisplayScale
    @State private var Viewport: ReliefViewportSize? = nil
    /// Draws a still picture whose heights follow the sound.
    @State private var SoundScreen = ReliefLiveScreen()
    /// Called with a recording made of a 3D view.
    var OnMovie: (URL) -> Void = { _ in }
    /// Counts the filtered images drawn, which tells a 3D view that its full picture is ready.
    @State private var RenderedCount = 0

    /// True if the picture is drawn by a 3D filter and can be moved around.
    private var IsRelief: Bool
    {
        Split == nil && Selection?.Filter == Grid3D.FilterName
    }
    @State private var IsDropTargeted = false

    /// True while a 3D view is showing whose heights follow the sound.
    private var FollowsSound: Bool
    {
        IsRelief && !(InputSource != .Video && Batch.IsActive)
            && ReliefSettings(Options: Selection?.Options).HeightMode == .Sound
    }

    var body: some View
    {
        Group
        {
            if InputSource == .Video,
               let CameraFailure
            {
                CameraFailureView(Message: CameraFailure, OnRetry: OnRetryCamera)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            else if InputSource == .Video
            {
                // Live video. Frames are filtered as they arrive (see `RunLiveVideo`), so this just shows them.
                PictureContainer(IsRelief: IsRelief && (LiveImage != nil || LiveScreen?.IsShowing == true), Source: nil, SourceID: SourceID, LiveSize: LiveSize,
                                 LiveFrame: LiveFrame, OnFlight: OnFlight,
                                 Options: Selection?.Options, RenderedCount: RenderedCount, OnPose: OnPose,
                                 Screen: LiveScreen, OnMovie: OnMovie)
                {
                    if let LiveScreen,
                       LiveScreen.IsShowing
                    {
                        ReliefLiveView(Screen: LiveScreen, Serial: LiveScreen.Serial)
                    }
                    else
                    {
                    (LiveImage ?? Image(systemName: "video"))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .overlay
                        {
                            // The regions can be chosen on live video too. The overlay is the size of the picture.
                            if LiveImage != nil,
                               let Split = Split
                            {
                                SplitRegionOverlay(Setup: Split, OnSelect: OnSelectRegion)
                            }
                        }
                        .foregroundStyle(.white)
                        // Filters can make pixels transparent. As with a still image, the background chosen in the settings shows through
                        // them. The placeholder symbol is drawn on plain black.
                        .background
                        {
                            if LiveImage != nil
                            {
                                ImageBackgroundView()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.black)
                    }
                }
            }
            else
            {
                Group
                {
                    if Batch.IsActive
                    {
                        // Batch mode: the images are filtered by the grid, so there is no render time to report.
                        BatchGrid(Server: Server, Selection: Selection, Split: Split)
                            .onAppear
                            {
                                OnRendered(nil)
                            }
                    }
                    else
                    {
                        PictureContainer(IsRelief: IsRelief, Source: SourceImage, SourceID: SourceID, Options: Selection?.Options,
                                         RenderedCount: RenderedCount, OnPose: OnPose,
                                         Screen: FollowsSound ? SoundScreen : nil, OnMovie: OnMovie)
                        {
                            if FollowsSound
                            {
                                ReliefSoundView(Picture: SourceImage, SourceID: SourceID,
                                                Options: Selection?.Filling(Viewport).Options,
                                                OnRendered:
                                                {
                                                    RenderedCount += 1
                                                    OnRendered(nil)
                                                },
                                                OnHistogram: OnHistogram, Screen: SoundScreen)
                            }
                            else
                            {
                                ImageView(DisplayImage: SourceImage,
                                          Server: Server,
                                          Selection: IsRelief ? Selection?.Filling(Viewport) : Selection,
                                          Split: Split,
                                          OnSelectRegion: OnSelectRegion,
                                          SourceID: SourceID,
                                          OnRendered:
                                          {
                                              RenderedCount += 1
                                              OnRendered($0)
                                          },
                                          OnHistogram: OnHistogram)
                            }
                        }
                    }
                }
                #if os(macOS)
                .dropDestination(for: URL.self)
                {
                    URLs, _ in
                    guard !URLs.isEmpty else
                    {
                        return false
                    }
                    OnDropped(URLs)
                    return true
                }
                isTargeted:
                {
                    IsDropTargeted = $0
                }
                .overlay
                {
                    if IsDropTargeted
                    {
                        RoundedRectangle(cornerRadius: 8).stroke(.tint, lineWidth: 3)
                    }
                }
                #endif
            }
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size })
        {
            Viewport = ReliefViewportSize(Points: $0, Scale: DisplayScale)
            OnViewport(Viewport)
        }
        .overlay(alignment: .topLeading)
        {
            if AppSettings.Shared.ShowFrameRate
            {
                FrameRateLabel()
            }
        }
        // Listens only while heights follow the sound.
        .task(id: FollowsSound)
        {
            if FollowsSound
            {
                await SoundMonitor.Shared.Run()
            }
        }
        .overlay(alignment: .bottomLeading)
        {
            if FollowsSound && (SoundMonitor.Shared.Failure != nil || SoundMonitor.Shared.IsSilent)
            {
                SoundNotice(Failure: SoundMonitor.Shared.Failure)
            }
        }
    }
}

#Preview
{
    ImagePane(InputSource: .Image,
              LiveImage: nil,
              SourceImage: Image("Hana"),
              Server: FilterServer(),
              Selection: nil,
              SourceID: UUID(),
              OnRendered: { _ in },
              OnDropped: { _ in })
        .environment(BatchModel())
}
