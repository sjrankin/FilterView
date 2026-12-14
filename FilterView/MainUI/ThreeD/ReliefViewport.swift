//
//  ReliefViewport.swift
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

import SwiftUI
import simd

/// Lets the user move around the picture of the 3D filters. It lies over the view of the filtered image: while the camera moves it
/// shows quick previews, and when the user lets go the camera is saved in the filter's options, which draws the full picture.
struct ReliefViewport<Content: View>: View
{
    /// The unfiltered picture. `nil` for live video, which is drawn afresh for every frame and so needs no previews.
    var Source: Image?
    var SourceID: UUID
    /// Size of the picture in pixels, used when there is no `Source`.
    var LiveSize: CGSize? = nil
    /// The latest unfiltered frame of live video.
    var LiveFrame: Image? = nil
    /// Called with the viewpoint of a tour over live video, and with `nil` when it is over.
    var OnFlight: (String?) -> Void = { _ in }
    /// The filter's options.
    var Options: [String: String]?
    /// Changes each time the filtered image underneath has been drawn.
    var RenderedCount: Int
    /// Called with the camera's options when it has been moved.
    var OnPose: ([String: String]) -> Void
    /// What is drawing the view, if it is drawn directly.
    var Screen: ReliefLiveScreen? = nil
    /// Called with a recording of the view when it is stopped.
    var OnMovie: (URL) -> Void = { _ in }
    @ViewBuilder var Inner: () -> Content

    @State private var Model = ReliefViewportModel()
    @State private var Recorder = ReliefRecorder()
    @State private var ViewSize = CGSize.zero
    @State private var ImageSize = CGSize(width: 16, height: 9)
    /// The pending save after a scroll or pinch, which may not say when it ends.
    @State private var Saving: Task<Void, Never>? = nil
    @State private var Gliding: Task<Void, Never>? = nil
    @Environment(\.displayScale) private var DisplayScale
    @Environment(\.accessibilityReduceMotion) private var ReduceMotion

    var body: some View
    {
        Inner()
            .overlay
            {
                if let Preview = Model.Preview
                {
                    Image(decorative: Preview, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.black)
                }
            }
            .overlay
            {
                ReliefGestureSurface(OnGesture: Handle)
                    .accessibilityLabel("3D view")
                    .accessibilityHint("Drag to rotate. The Rotate and Tilt options also turn the view.")
                    .accessibilityAction(named: "Reset View") { Handle(.Reset) }
            }
            .overlay(alignment: .bottomLeading)
            {
                if Model.IsTouring
                {
                    // Refreshed twice a second. The meter counts the pictures of the last second.
                    TimelineView(.periodic(from: .now, by: 0.5))
                    {
                        _ in
                        Text("\(Model.TourFrames.Rate()) FPS")
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .ReliefPill()
                            .padding()
                    }
                    .allowsHitTesting(false)
                }
            }
            // Live video's tour is drawn elsewhere, so its pictures are counted as they appear.
            .onChange(of: Screen?.Serial)
            {
                if Model.IsTouring && Source == nil
                {
                    Model.TourFrames.Tick()
                }
            }
            .overlay(alignment: .bottomTrailing)
            {
                // Wider than the space between an icon and its title, so each pair reads as one button.
                HStack(spacing: 20)
                {
                    Button(Model.IsTouring ? "Stop Tour" : "Tour", systemImage: Model.IsTouring ? "stop.fill" : "airplane")
                    {
                        if Model.IsTouring
                        {
                            Land()
                        }
                        else
                        {
                            StartTour()
                        }
                    }
                    Button(Recorder.IsRecording ? "Stop Recording" : "Record",
                           systemImage: Recorder.IsRecording ? "stop.circle.fill" : "record.circle")
                    {
                        if Recorder.IsRecording
                        {
                            FinishRecording()
                        }
                        else
                        {
                            Recorder.Start(Preview: { [Model] in Model.Preview })
                        }
                    }
                    .foregroundStyle(Recorder.IsRecording ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    Button("Reset View", systemImage: "arrow.counterclockwise")
                    {
                        Handle(.Reset)
                    }
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.primary)
                // One translucent pill behind all of them, so they stay readable over the picture.
                .ReliefPill()
                .padding()
            }
            .onGeometryChange(for: CGSize.self, of: { $0.size })
            {
                ViewSize = $0
                Model.Viewport = ReliefViewportSize(Points: $0, Scale: DisplayScale)
            }
            .onChange(of: FeedKey(SourceID: SourceID, Options: Options, ViewSize: ViewSize, Screen: Screen.map(ObjectIdentifier.init)),
                      initial: true)
            {
                Recorder.Current = ReliefRecorder.Feed(Source: Source, SourceID: SourceID, Options: Options,
                                                       Viewport: ReliefViewportSize(Points: ViewSize, Scale: DisplayScale),
                                                       Screen: Screen)
            }
            .onDisappear
            {
                // Leaving the view ends a recording, which is still offered for saving.
                if Recorder.IsRecording
                {
                    FinishRecording()
                }
                if Model.IsTouring
                {
                    Model.CancelTour()
                    OnFlight(nil)
                }
            }
            .task(id: SourceID)
            {
                if Model.IsTouring
                {
                    Model.CancelTour()
                    OnFlight(nil)
                }
                Model.ClearPreview()
                Model.Follow(Options)
            }
            .onChange(of: Options)
            {
                Old, New in
                // Turning or resetting the camera elsewhere ends a tour. Other options change what it flies over.
                if Model.IsTouring,
                   ReliefSettings(Options: Old).Camera != ReliefSettings(Options: New).Camera
                {
                    Model.CancelTour()
                    OnFlight(nil)
                }
                // A change made elsewhere. The image underneath shows it, so no preview is wanted.
                if Model.Follow(Options)
                {
                    StopGliding()
                    Model.ClearPreview()
                }
            }
            .onChange(of: RenderedCount)
            {
                // The full picture from where the user left the camera is ready.
                if !Model.IsInteracting
                {
                    Model.ClearPreview()
                }
            }
    }

    /// What changes the recorder's feed.
    private struct FeedKey: Equatable
    {
        var SourceID: UUID
        var Options: [String: String]?
        var ViewSize: CGSize
        var Screen: ObjectIdentifier?
    }

    private func FinishRecording()
    {
        Task
        {
            do
            {
                OnMovie(try await Recorder.Stop())
            }
            catch
            {
                print("Recording the 3D view failed: \(error)")
            }
        }
    }

    private func Handle(_ Gesture: ReliefGesture)
    {
        switch Gesture
        {
            case .Reset:
                // A tour glides to the same view that resetting does.
                if Model.IsTouring
                {
                    Land()
                }
                else
                {
                    Glide()
                }

            case .Ended:
                // Letting go of a double-click must not save partway through the glide it started.
                // Nor does a click stop a tour.
                if Model.IsInteracting && Gliding == nil && !Model.IsTouring
                {
                    Save()
                }

            case .Orbit, .Move, .Magnify:
                EndTour()
                StopGliding()
                if !Model.IsInteracting
                {
                    Begin()
                }
                Model.Apply(Gesture, ViewSize: ViewSize, ImageSize: ImageSize)
                Show()
                Saving?.cancel()
                // Scrolling and pinching may never say they have ended, so save once they pause.
                if case .Orbit = Gesture
                {
                    return
                }
                SaveSoon()
        }
    }

    /// Flies the tour from where the camera is.
    private func StartTour()
    {
        StopGliding()
        Saving?.cancel()
        let Frame = Source ?? LiveFrame
        guard let Frame,
              let Picture = ImageUtility.ImageToCGImage(Frame) else
        {
            return
        }
        // The tour fills the whole space.
        let Space = CGSize(width: ViewSize.width * DisplayScale, height: ViewSize.height * DisplayScale)
        if Source == nil
        {
            Model.StartTour(Picture: Picture, Size: Space,
                            OnFlight: { OnFlight($0.Text) },
                            Finished:
                            {
                                OnFlight(nil)
                                Save()
                            })
        }
        else
        {
            Model.StartTour(Picture: Picture, Size: Space, Finished: Save)
        }
    }

    /// Stops a tour, gliding to the upright starting view. The camera is saved when it gets there.
    private func Land()
    {
        Model.LandTour(Over: ReduceMotion ? .zero : ReliefViewportModel.LandDuration)
        // Nothing to glide from if the tour had not set off.
        if !Model.IsTouring
        {
            OnFlight(nil)
        }
    }

    /// Ends a tour at once if one is flying, leaving the camera about where it was, for the user to move.
    private func EndTour()
    {
        if Model.StopTour()
        {
            OnFlight(nil)
        }
    }

    /// Readies the previews for a movement.
    private func Begin()
    {
        Model.IsInteracting = true
        if let Source
        {
            // Converting a large picture takes a moment, so it is done once for each picture.
            if !Model.HasSource(SourceID),
               let Picture = ImageUtility.ImageToCGImage(Source)
            {
                ImageSize = CGSize(width: Picture.width, height: Picture.height)
                Model.SetSource(Picture, ID: SourceID)
            }
        }
        else if let LiveSize
        {
            ImageSize = LiveSize
        }
    }

    /// Shows the picture from the camera as it is now.
    private func Show()
    {
        if Source == nil
        {
            // Video draws every frame from the options.
            OnPose(Model.Camera.Options)
        }
        else
        {
            Model.RequestPreview()
        }
    }

    private func SaveSoon()
    {
        Saving = Task
        {
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled
            {
                Save()
            }
        }
    }

    /// Puts the camera in the filter's options.
    private func Save()
    {
        Saving?.cancel()
        Model.IsInteracting = false
        let Pose = Model.Camera.Options
        // If nothing changes, nothing is drawn again, so the preview has to be dropped here.
        if Pose.allSatisfy({ Options?[$0.key] == $0.value })
        {
            Model.ClearPreview()
        }
        else
        {
            OnPose(Pose)
        }
    }

    private func StopGliding()
    {
        Gliding?.cancel()
        Gliding = nil
    }

    /// Returns to the face on view, smoothly unless motion is to be reduced.
    private func Glide()
    {
        Gliding?.cancel()
        Saving?.cancel()
        Begin()
        let From = Model.Camera
        Gliding = Task
        {
            let Start = ContinuousClock.now
            var Share: Float = ReduceMotion ? 1 : 0
            repeat
            {
                if !ReduceMotion
                {
                    Share = min(Float((ContinuousClock.now - Start) / ReliefViewportModel.ResetDuration), 1)
                }
                // Slow at both ends.
                let Eased = Share < 0.5 ? 2 * Share * Share : 1 - 2 * (1 - Share) * (1 - Share)
                Model.Camera = From.Toward(ReliefCamera(), Share: Eased)
                Show()
                try? await Task.sleep(for: .milliseconds(16))
                if Task.isCancelled
                {
                    return
                }
            }
            while Share < 1
            await Model.FinishPreview()
            Gliding = nil
            Save()
        }
    }
}

private extension View
{
    /// The translucent pill behind what lies over the 3D view.
    func ReliefPill() -> some View
    {
        padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            // The pill lies on the black around the picture.
            .environment(\.colorScheme, .dark)
    }
}
