//
//  ReliefViewportModel.swift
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

/// Holds the camera of the interactive 3D view while the user moves it, and draws quick previews from it.
@MainActor @Observable
final class ReliefViewportModel
{
    /// Longest side, in pixels, of a preview.
    static let PreviewSize = 1280
    /// How long the glide back to the starting view takes.
    static let ResetDuration = Duration.milliseconds(750)

    /// How long the glide from a stopped tour to the starting view takes.
    nonisolated static let LandDuration = Duration.milliseconds(1500)

    /// The camera as the user has it now.
    var Camera = ReliefCamera()
    /// The picture from `Camera`, while it is ahead of the filtered image underneath. `nil` otherwise.
    var Preview: CGImage? = nil
    /// True from the first movement until the user lets go.
    var IsInteracting = false
    /// Size of the area the view fills, which previews are drawn at.
    @ObservationIgnored var Viewport: ReliefViewportSize? = nil

    /// True while the tour is flying.
    private(set) var IsTouring = false
    /// Counts the pictures shown during the tour, apart from the app's other frame counting.
    @ObservationIgnored private(set) var TourFrames = FrameRateMeter()

    /// Where the tour's camera is now.
    @ObservationIgnored private(set) var TourViewpoint: ReliefViewpoint? = nil
    @ObservationIgnored private var Touring: Task<Void, Never>? = nil
    /// Set when a tour is stopped, and it is gliding to the starting view.
    @ObservationIgnored private var Landing: (From: ReliefViewpoint, Since: ContinuousClock.Instant, Over: Duration)? = nil
    @ObservationIgnored private var TourGrid = ReliefGrid(Columns: 2, Width: 1, Height: 1)
    @ObservationIgnored private var TourAspect: Float = 1
    @ObservationIgnored private var Source: CGImage? = nil
    @ObservationIgnored private var SourceID: UUID? = nil
    @ObservationIgnored private var Settings = ReliefSettings()
    @ObservationIgnored private var Rendering: Task<Void, Never>? = nil
    @ObservationIgnored private var NeedsRender = false

    /// Takes the camera from the filter's options, such as after a slider or a reset of the options.
    /// - Returns: True if this moved the camera.
    @discardableResult
    func Follow(_ Options: [String: String]?) -> Bool
    {
        Settings = ReliefSettings(Options: Options)
        guard !IsInteracting,
              Settings.Camera.Options != Camera.Options else
        {
            return false
        }
        Camera = Settings.Camera
        return true
    }

    /// Applies a movement to the camera.
    /// - Parameter Gesture: A movement. `Reset` and `Ended` do nothing here.
    /// - Parameter ViewSize: Size in points of the space the picture is fitted into.
    /// - Parameter ImageSize: Size of the picture in pixels.
    func Apply(_ Gesture: ReliefGesture, ViewSize: CGSize, ImageSize: CGSize)
    {
        let Grid = ReliefGrid(Columns: Settings.Columns, Width: Int(ImageSize.width), Height: Int(ImageSize.height))
        // The picture fills the space, so the space's shape is the camera's.
        let Space = ViewSize.width > 0 && ViewSize.height > 0 ? ViewSize : ImageSize
        let Aspect = Float(max(Space.width, 1) / max(Space.height, 1))
        switch Gesture
        {
            case let .Orbit(Right, Down):
                Camera.Orbit(Right: Right, Down: Down)

            case let .Move(Right, Down):
                let Height = Float(Space.height)
                Camera.Move(Right: Right, Down: Down, PictureHeight: Height, SceneSize: Grid.SceneSize, Aspect: Aspect)

            case let .Magnify(DistanceFactor):
                Camera.Magnify(DistanceFactor: DistanceFactor, SceneSize: Grid.SceneSize, Aspect: Aspect)

            case .Reset, .Ended:
                break
        }
    }

    /// True if previews are already drawn from the picture with this ID.
    func HasSource(_ ID: UUID) -> Bool
    {
        ID == SourceID && Source != nil
    }

    /// The longest side, in pixels, of a tour's frames.
    static let TourSize = 1600

    /// Flies the tour until it ends, or `LandTour` or `StopTour` is called.
    /// - Parameter Picture: The unfiltered picture.
    /// - Parameter Size: Size in pixels of the frames to draw.
    /// - Parameter OnFlight: For live video, which draws itself: called with each viewpoint. Otherwise `nil`, and the frames are
    ///   drawn here into `Preview`.
    /// - Parameter Finished: Called when the tour has run to its end, or has been landed.
    func StartTour(Picture: CGImage, Size: CGSize, OnFlight: ((ReliefViewpoint) -> Void)? = nil, Finished: @escaping () -> Void)
    {
        CancelTour()
        ClearPreview()
        IsTouring = true
        TourFrames = FrameRateMeter()
        IsInteracting = true
        let Longest = max(Size.width, Size.height, 1)
        let Scale = min(CGFloat(ReliefViewportModel.TourSize) / Longest, 1)
        let Width = max(Int(Size.width * Scale), 16)
        let Height = max(Int(Size.height * Scale), 16)
        TourAspect = Float(Width) / Float(Height)
        Touring = Task
        {
            do
            {
                var Scene = try await MetalProcessor.Shared.PrepareRelief(Picture, Columns: Settings.Columns)
                TourGrid = Scene.Grid
                let Field = ReliefHeightField(Grid: Scene.Grid, Colors: Scene.Colors(), Settings: Settings)
                let From = Camera.Viewpoint(SceneSize: Scene.Grid.SceneSize, Aspect: TourAspect)
                let Home = ReliefCamera().Viewpoint(SceneSize: Scene.Grid.SceneSize, Aspect: TourAspect)
                var Tour = await ReliefTour.Planned(Field: Field, From: From)
                // A clock that stops while the Mac sleeps, so that the flight does not jump on waking.
                let Start = SuspendingClock.now
                var Landed = false
                while !Task.isCancelled && !Landed
                {
                    let Next: ReliefViewpoint
                    if let Landing
                    {
                        let Share = Landing.Over > .zero
                            ? Float(min((ContinuousClock.now - Landing.Since) / Landing.Over, 1)) : 1
                        // Slow at both ends.
                        let Eased = Share < 0.5 ? 2 * Share * Share : 1 - 2 * (1 - Share) * (1 - Share)
                        Next = Landing.From.Toward(Home, Share: Eased)
                        Landed = Share >= 1
                    }
                    else
                    {
                        let Seconds = (SuspendingClock.now - Start) / .seconds(1)
                        if Tour.NeedsMore(After: Seconds)
                        {
                            Tour = await Tour.Extended(After: Seconds)
                        }
                        Next = Tour.Viewpoint(After: Seconds)
                    }
                    TourViewpoint = Next
                    if let OnFlight
                    {
                        OnFlight(Next)
                    }
                    else
                    {
                        // The options may be changed during the tour.
                        if Scene.Grid.Columns != max(Settings.Columns, 2)
                        {
                            Scene = try await MetalProcessor.Shared.PrepareRelief(Picture, Columns: Settings.Columns)
                        }
                        var Current = Settings
                        Current.Flight = Next
                        let Made = try await MetalProcessor.Shared.DrawRelief(Scene, Settings: Current, Width: Width, Height: Height)
                        if !Task.isCancelled
                        {
                            Preview = Made
                            FrameRateMeter.Shared.Tick()
                            TourFrames.Tick()
                        }
                    }
                    try await Task.sleep(for: .milliseconds(OnFlight == nil ? 8 : 33))
                }
            }
            catch
            {
                // Stopped, or Metal could not draw.
            }
            guard !Task.isCancelled else
            {
                return
            }
            Camera = ReliefCamera()
            Touring = nil
            TourViewpoint = nil
            Landing = nil
            IsTouring = false
            Finished()
        }
    }

    /// Stops the tour by gliding from where it is to the starting view, upright.
    /// Calling it again while gliding finishes at once.
    /// - Parameter Over: How long the glide takes. Zero to go straight there.
    func LandTour(Over: Duration = ReliefViewportModel.LandDuration)
    {
        guard IsTouring else
        {
            return
        }
        guard let TourViewpoint else
        {
            // Still being planned, so the camera has not moved.
            CancelTour()
            return
        }
        Landing = (TourViewpoint, ContinuousClock.now, Landing == nil ? Over : .zero)
    }

    /// Ends the tour at once, as when the user takes hold of the view, leaving the camera as near as it can be to where the tour had it.
    /// - Returns: True if a tour was flying.
    @discardableResult
    func StopTour() -> Bool
    {
        guard IsTouring else
        {
            return false
        }
        if let TourViewpoint
        {
            Camera = ReliefCamera(Approximating: TourViewpoint, SceneSize: TourGrid.SceneSize, Aspect: TourAspect)
        }
        CancelTour()
        return true
    }

    /// Ends the tour without moving the camera, as when the picture or its options change.
    func CancelTour()
    {
        Touring?.cancel()
        Touring = nil
        TourViewpoint = nil
        Landing = nil
        if IsTouring
        {
            IsTouring = false
            IsInteracting = false
        }
    }

    /// Sets the picture that previews are drawn from. It is reduced, so that previews keep up with the user.
    func SetSource(_ Image: CGImage?, ID: UUID)
    {
        SourceID = ID
        guard let Image else
        {
            Source = nil
            return
        }
        let Longest = max(Image.width, Image.height)
        guard Longest > ReliefViewportModel.PreviewSize else
        {
            Source = Image
            return
        }
        let Width = max(Image.width * ReliefViewportModel.PreviewSize / Longest, 1)
        let Height = max(Image.height * ReliefViewportModel.PreviewSize / Longest, 1)
        Source = PixelBuffer.Bytes(Image, Width: Width, Height: Height).flatMap
        {
            PixelBuffer.Image($0, Width: Width, Height: Height)
        }
    }

    /// Draws a preview from the camera. While one is being drawn, further requests are gathered into one more.
    func RequestPreview()
    {
        NeedsRender = true
        guard Rendering == nil else
        {
            return
        }
        Rendering = Task
        {
            while NeedsRender,
                  !Task.isCancelled,
                  let Source
            {
                NeedsRender = false
                var Current = Settings
                Current.Camera = Camera
                Current.Viewport = Viewport?.Limited(To: ReliefViewportModel.PreviewSize)
                let Made = try? await MetalProcessor.Shared.RenderRelief(Source, Settings: Current)
                if let Made,
                   !Task.isCancelled
                {
                    Preview = Made
                    FrameRateMeter.Shared.Tick()
                }
            }
            Rendering = nil
        }
    }

    /// Waits for the preview being drawn, if any.
    func FinishPreview() async
    {
        await Rendering?.value
    }

    /// Drops the preview, showing the filtered image underneath again.
    func ClearPreview()
    {
        Rendering?.cancel()
        Rendering = nil
        NeedsRender = false
        Preview = nil
    }
}
