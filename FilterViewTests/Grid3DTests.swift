//
//  Grid3DTests.swift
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
import Testing
import simd
@testable import FilterView

struct Grid3DTests
{
    /// An image of one color.
    private func Solid(_ Color: [UInt8], Width: Int, Height: Int) throws -> CGImage
    {
        try #require(PixelBuffer.Image([UInt8](Array(repeating: Color, count: Width * Height).joined()), Width: Width, Height: Height))
    }

    private func Pixel(_ Image: CGImage, X: Int, Y: Int) throws -> [UInt8]
    {
        let Bytes = try #require(PixelBuffer.Bytes(Image, Width: Image.width, Height: Image.height))
        let Offset = (Y * Image.width + X) * 4
        return Array(Bytes[Offset ..< Offset + 4])
    }

    @Test(arguments: [(64, 1600, 900, 36), (64, 900, 1600, 114), (16, 100, 100, 16), (2, 1000, 10, 1)])
    func RowsFollowTheShapeOfThePicture(Columns: Int, Width: Int, Height: Int, Rows: Int)
    {
        #expect(ReliefGrid(Columns: Columns, Width: Width, Height: Height).Rows == Rows)
    }

    @Test func TheCameraFacesTheMiddleOfTheGrid()
    {
        let Size = SIMD2<Float>(16, 9)
        for Camera in [ReliefCamera(), ReliefCamera(Yaw: 40, Pitch: -25)]
        {
            let Clip = Camera.ViewProjection(SceneSize: Size, Aspect: 16.0 / 9.0) * SIMD4(ReliefCamera.Home, 1)
            #expect(abs(Clip.x / Clip.w) < 0.001)
            #expect(abs(Clip.y / Clip.w) < 0.001)
        }
        #expect(ReliefCamera(Yaw: 30).Position(SceneSize: Size, Aspect: 1).x > 0)
    }

    @Test func BlocksKeepThePictureColorOnBlack() async throws
    {
        let Source = try Solid([255, 0, 0, 255], Width: 160, Height: 90)
        let Made = try await Grid3D().ProcessImage(Source, ["COLUMNS": 2, "SHAPESIZE": 0.5])
        #expect(Made.width == 160)
        #expect(Made.height == 90)
        // The middle of the left block is red, and the corner is the background.
        let Block = try Pixel(Made, X: 45, Y: 45)
        #expect(Block[0] > 200 && Block[1] < 60 && Block[2] < 60)
        #expect(try Pixel(Made, X: 0, Y: 0) == [0, 0, 0, 255])
    }

    @Test func TheTopOfThePictureStaysOnTop() async throws
    {
        var Pixels = [UInt8]()
        for Y in 0 ..< 100
        {
            for _ in 0 ..< 100
            {
                Pixels += Y < 50 ? [0, 255, 0, 255] : [0, 0, 255, 255]
            }
        }
        let Source = try #require(PixelBuffer.Image(Pixels, Width: 100, Height: 100))
        let Made = try await Grid3D().ProcessImage(Source, ["COLUMNS": 16])
        let Top = try Pixel(Made, X: 50, Y: 30)
        let Bottom = try Pixel(Made, X: 50, Y: 70)
        #expect(Top[1] > Top[2])
        #expect(Bottom[2] > Bottom[1])
    }

    @Test(arguments: ReliefShape.allCases)
    func EveryShapeDraws(Shape: ReliefShape) async throws
    {
        let Source = try Solid([255, 128, 0, 255], Width: 320, Height: 240)
        let Made = try await Grid3D().ProcessImage(Source, ["SHAPE": Shape.rawValue, "COLUMNS": 16, "BACKGROUND": "0000FFFF"])
        let Bytes = try #require(PixelBuffer.Bytes(Made, Width: 320, Height: 240))
        // Some of the picture shows the orange of the shapes, and the corner the background.
        let Orange = stride(from: 0, to: Bytes.count, by: 4).contains{Bytes[$0] > 60 && Int(Bytes[$0]) - Int(Bytes[$0 + 2]) > 60}
        #expect(Orange)
        #expect(try Pixel(Made, X: 0, Y: 0) == [0, 0, 255, 255])
    }

    @Test func ConesStandOnTheFloorAndFloatingConesAreLifted()
    {
        #expect(ReliefShape.Cones.IsBar && !ReliefShape.FloatingCones.IsBar)
        // The top of a cone is at its height; a floating one, centered there, reaches half its size higher.
        let Red = SIMD3<Float>(1, 0, 0)
        var Settings = ReliefSettings(Options: ["SHAPE": "Cones", "HEIGHTFROM": "RED"])
        let Standing = ReliefHeightField.Top(Red, Settings: Settings, CellSize: 0.1)
        Settings.Shape = .FloatingCones
        #expect(Standing == Settings.HeightAmount)
        #expect(ReliefHeightField.Top(Red, Settings: Settings, CellSize: 0.1) > Standing)
    }

    @Test func ADomedCylinderStandsOnTheFloorUnderAHalfBall()
    {
        #expect(ReliefShape.DomedCylinders.IsBar)
        let Vertices = ReliefMesh.Make(.DomedCylinders).Triangles
        // Every vertex gives the dome's height, and the dome's lie on a ball of the cylinder's radius.
        #expect(Vertices.allSatisfy{abs($0.Normal.w) == 0.5})
        let Dome = Vertices.filter{$0.Position.w > 0}
        #expect(Dome.allSatisfy{abs(simd_length(SIMD3($0.Position.x, $0.Position.y, $0.Position.w)) - 0.5) < 0.001})
        #expect(Dome.map{$0.Position.w}.max() == 0.5)
    }

    @Test func APointedCylinderStandsOnTheFloorUnderACone()
    {
        #expect(ReliefShape.PointedCylinders.IsBar)
        let Vertices = ReliefMesh.Make(.PointedCylinders).Triangles
        #expect(Vertices.allSatisfy{abs($0.Normal.w) == 0.5})
        // Every cap vertex lies on a cone as tall as its radius: the farther up, the nearer the middle.
        let Cap = Vertices.filter{$0.Position.w > 0}
        #expect(Cap.allSatisfy{abs(simd_length(SIMD2($0.Position.x, $0.Position.y)) + $0.Position.w - 0.5) < 0.001})
        #expect(Cap.map{$0.Position.w}.max() == 0.5)
    }

    @Test func ADomedPyramidStandsOnTheFloorUnderAHalfBall()
    {
        #expect(ReliefShape.DomedPyramids.IsBar)
        let Vertices = ReliefMesh.Make(.DomedPyramids).Triangles
        #expect(Vertices.allSatisfy{abs($0.Normal.w) == 0.25})
        // The base fills the cell, and the dome is as wide as the square it sits on.
        #expect(Vertices.filter{$0.Position.z == -0.5}.map{$0.Position.x}.max() == 0.5)
        let Dome = Vertices.filter{$0.Normal.w > 0}
        #expect(Dome.allSatisfy{abs(simd_length(SIMD3($0.Position.x, $0.Position.y, $0.Position.w)) - 0.25) < 0.001})
        #expect(Dome.map{$0.Position.w}.max() == 0.25)
    }

    /// Settings saved before Circles was renamed hold its old name.
    @Test func SavedCirclesAreStillExtrudedCircles()
    {
        #expect(ReliefSettings(Options: ["SHAPE": "Circles"]).Shape == .ExtrudedCircles)
    }

    @Test(arguments: ReliefShape.allCases)
    func MeshesStayInTheirCells(Shape: ReliefShape)
    {
        let Mesh = ReliefMesh.Make(Shape)
        #expect(Mesh.Triangles.count.isMultiple(of: 3))
        #expect(Mesh.Lines.count.isMultiple(of: 2))
        if !Shape.IsWireframe
        {
            #expect(!Mesh.Triangles.isEmpty)
            #expect(Mesh.Triangles.allSatisfy{abs($0.Position.x) <= 0.501 && abs($0.Position.y) <= 0.501 && abs($0.Position.z) <= 0.501})
            #expect(Mesh.Triangles.allSatisfy{abs(simd_length(SIMD3($0.Normal.x, $0.Normal.y, $0.Normal.z)) - 1) < 0.001})
        }
    }

    @Test func OptionsChooseTheSettings()
    {
        let Settings = ReliefSettings(Options: ["SHAPE": "Hue Pointers", "HEIGHTFROM": "COLORFULNESS", "INVERT": "true",
                                                "COLORMODE": "POSTERIZED", "LEVELS": "40"])
        #expect(Settings.Shape == .HuePointers)
        #expect(Settings.HeightMode == .Colorfulness)
        #expect(Settings.InvertHeight)
        #expect(Settings.ColorMode == .Posterized)
        #expect(Settings.Levels == 16)
        #expect(ReliefSettings(Options: ["SHAPE": "Nothing"]).Shape == .Blocks)
    }

    @Test func GrayscaleAndPosterizedChangeTheColor() async throws
    {
        let Source = try Solid([200, 100, 40, 255], Width: 64, Height: 64)
        let Flat: [String: Any] = ["SHAPE": "Wireframe", "COLUMNS": 4, "HEIGHTFROM": "NONE"]
        for (Mode, Expected) in [("COLOR", [200, 100, 40]), ("GRAYSCALE", [123, 123, 123]), ("POSTERIZED", [255, 128, 0])]
        {
            let Made = try await Grid3D().ProcessImage(Source, Flat.merging(["COLORMODE": Mode, "LEVELS": 2]){_, New in New})
            let Bytes = try #require(PixelBuffer.Bytes(Made, Width: 64, Height: 64))
            // The wireframe is not lit, so its strongest pixels have exactly the cell's color. Lines are smoothed, so take the brightest.
            let Offsets = stride(from: 0, to: Bytes.count, by: 4)
            let Best = try #require(Offsets.max{Int(Bytes[$0]) + Int(Bytes[$0 + 1]) < Int(Bytes[$1]) + Int(Bytes[$1 + 1])})
            for Channel in 0 ..< 3
            {
                #expect(abs(Int(Bytes[Best + Channel]) - Expected[Channel]) <= 3)
            }
        }
    }

    @Test func DraggingTurnsMovesAndZoomsTheCamera()
    {
        let Size = SIMD2<Float>(16, 9)
        let Aspect: Float = 16.0 / 9.0
        var Camera = ReliefCamera()
        Camera.Orbit(Right: 100, Down: 10_000)
        #expect(abs(Camera.Yaw + 28.65) < 0.01)
        #expect(Camera.Pitch == -ReliefCamera.PitchLimit)
        Camera.Orbit(Right: -1300, Down: 0)
        #expect(abs(Camera.Yaw) <= 180)

        // Dragging the picture right and down moves the camera left and up, so the picture follows the pointer.
        var Moved = ReliefCamera()
        Moved.Move(Right: 100, Down: 50, PictureHeight: 500, SceneSize: Size, Aspect: Aspect)
        #expect(Moved.Pan.x < 0 && Moved.Pan.y > 0)
        let Middle = Moved.ViewProjection(SceneSize: Size, Aspect: Aspect) * SIMD4(ReliefCamera.Home, 1)
        #expect(Middle.x / Middle.w > 0 && Middle.y / Middle.w < 0)

        var Near = ReliefCamera()
        Near.Magnify(DistanceFactor: 0.0001, SceneSize: Size, Aspect: Aspect)
        #expect(abs(Near.Distance(SceneSize: Size, Aspect: Aspect) - 1) < 0.001)
    }

    @Test func ThePoseSurvivesTheOptions()
    {
        var Camera = ReliefCamera(Yaw: 25, Pitch: -10.5, Zoom: 0.5)
        Camera.Pan = SIMD3(1.5, -2, 0.25)
        #expect(ReliefSettings(Options: Camera.Options).Camera == Camera)
        #expect(ReliefCamera().Toward(Camera, Share: 1) == Camera)
        // The short way round, from 170 degrees to -170.
        let Halfway = ReliefCamera(Yaw: 170).Toward(ReliefCamera(Yaw: -170), Share: 0.5)
        #expect(abs(abs(Halfway.Yaw) - 180) < 0.001)
    }

    @Test @MainActor func TheViewportFollowsTheOptionsAndDrawsPreviews() async throws
    {
        let Model = ReliefViewportModel()
        #expect(Model.Follow(["YAW": "30", "COLUMNS": "16"]))
        #expect(Model.Camera.Yaw == 30)
        #expect(!Model.Follow(["YAW": "30", "COLUMNS": "16"]))
        // While the user is moving the view, the options do not pull it back.
        Model.IsInteracting = true
        #expect(!Model.Follow(["YAW": "-30"]))

        Model.Apply(.Orbit(Right: 10, Down: 0), ViewSize: CGSize(width: 800, height: 600), ImageSize: CGSize(width: 2000, height: 1000))
        #expect(Model.Camera.Yaw < 30)
        Model.SetSource(try Solid([200, 100, 40, 255], Width: 2000, Height: 1000), ID: UUID())
        Model.RequestPreview()
        await Model.FinishPreview()
        #expect(Model.Preview?.width == ReliefViewportModel.PreviewSize)
        #expect(Model.Preview?.height == ReliefViewportModel.PreviewSize / 2)
        Model.ClearPreview()
        #expect(Model.Preview == nil)
    }

    /// A repeatable generator, so that a route can be checked.
    struct Seeded: RandomNumberGenerator
    {
        var State: UInt64

        mutating func next() -> UInt64
        {
            State &+= 0x9E37_79B9_7F4A_7C15
            var Z = State
            Z = (Z ^ (Z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            Z = (Z ^ (Z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Z ^ (Z >> 31)
        }
    }

    /// Low ground with a tall block left of the middle.
    private func Hills() -> ReliefHeightField
    {
        var Heights = [Float](repeating: 0.2, count: 64 * 36)
        for Y in 10 ..< 20
        {
            for X in 14 ..< 24
            {
                Heights[Y * 64 + X] = 2
            }
        }
        return ReliefHeightField(Columns: 64, Rows: 36, CellSize: 0.25, Heights: Heights)
    }

    @Test(arguments: [1, 2, 3, 4, 5] as [UInt64])
    func TheRouteStaysNearThePictureVisitsEveryRegionAndClearsTheShapes(Seed: UInt64)
    {
        let Field = Hills()
        var Generator = Seeded(State: Seed)
        let Route = ReliefRoute(Field: Field, Seconds: 240, Using: &Generator)
        #expect(Route.Places.count == 4320)
        #expect(Route.Headings.count == Route.Places.count && Route.Altitudes.count == Route.Places.count)

        for (Index, Place) in Route.Places.enumerated()
        {
            // It may swing past an edge while turning, as BumpCamG does, but not far.
            #expect(abs(Place.x) <= 15 && abs(Place.y) <= 11.5)
            #expect(Route.Altitudes[Index] >= Field.Clearance(At: Place) + ReliefRoute.Lift - 0.001)
        }
        #expect(ReliefRoute.RegionsSeen(Route.Places, HalfExtent: Field.HalfExtent) == 12)
        // Constant speed and gentle turns.
        for Index in 1 ..< Route.Places.count
        {
            #expect(abs(simd_distance(Route.Places[Index], Route.Places[Index - 1]) - ReliefRoute.Step) < 0.001)
            #expect(abs(Route.Headings[Index] - Route.Headings[Index - 1]) <= ReliefRoute.Step / ReliefRoute.TurnRadius + 0.0001)
        }
    }

    @Test func TheTourGlidesInAndFlies()
    {
        var Generator = Seeded(State: 7)
        let From = ReliefCamera(Yaw: 40).Viewpoint(SceneSize: SIMD2(16, 9), Aspect: 16.0 / 9.0)
        let Tour = ReliefTour(Field: Hills(), From: From, Using: &Generator)
        #expect(simd_distance(Tour.Viewpoint(After: 0).Position, From.Position) < 0.001)
        // In flight the camera is right over the route, looking down at the picture, without rolling.
        let Flying = Tour.Viewpoint(After: 2.5 + 120)
        let Middle = Tour.Route.Places[Tour.Route.Places.count / 2]
        #expect(simd_distance(SIMD2(Flying.Position.x, Flying.Position.y), Middle) < 0.1)
        let Forward = Flying.Orientation.act(SIMD3<Float>(0, 0, -1))
        #expect(Forward.z <= -sin(ReliefTour.LeastTilt) + 0.001 && Forward.z >= -sin(ReliefTour.MostTilt) - 0.001)
        #expect(abs(Flying.Orientation.act(SIMD3(1, 0, 0)).z) < 0.001)

        // The viewpoint survives being passed to live video as an option, and draws from there.
        let Settings = ReliefSettings(Options: ["FLIGHT": Flying.Text])
        #expect(Settings.Flight == Flying)
        #expect(ReliefSettings(Options: ["FLIGHT": ""]).Flight == nil)
    }

    /// Flown for an hour, the camera never stops or jumps, and the route it keeps does not grow.
    @Test func TheTourGoesOnUntilStopped()
    {
        var Generator = Seeded(State: 7)
        let Field = Hills()
        var Tour = ReliefTour(Field: Field, From: ReliefCamera().Viewpoint(SceneSize: SIMD2(16, 9), Aspect: 16.0 / 9.0),
                              Using: &Generator)
        var Last = Tour.Viewpoint(After: ReliefTour.GlideSeconds)
        var Extensions = 0
        for Step in 1 ... 7200
        {
            let Seconds = ReliefTour.GlideSeconds + Double(Step) / 2
            if Tour.NeedsMore(After: Seconds)
            {
                Tour.Extend(After: Seconds, Using: &Generator)
                Extensions += 1
            }
            let Now = Tour.Viewpoint(After: Seconds)
            // Half a second of flight, with some room for climbing and for the camera turning about the place it is over.
            let Moved = simd_distance(SIMD2(Now.Position.x, Now.Position.y), SIMD2(Last.Position.x, Last.Position.y))
            #expect(Moved > 0.3 && Moved < 0.6, "At \(Seconds) seconds it moved \(Moved)")
            #expect(abs(Now.Position.z - Last.Position.z) < 0.5)
            Last = Now
        }
        #expect(Extensions >= 14)
        #expect(Tour.Route.Places.count < 6500)
        #expect(Tour.Route.Altitudes.count == Tour.Route.Places.count && Tour.Gazes.count == Tour.Route.Places.count)
        for (Place, Altitude) in zip(Tour.Route.Places, Tour.Route.Altitudes)
        {
            #expect(abs(Place.x) <= 15 && abs(Place.y) <= 11.5)
            #expect(Altitude >= Field.Clearance(At: Place) + ReliefRoute.Lift - 0.001)
        }
    }

    @Test func TheTourTurnsItsGazeGently()
    {
        var Generator = Seeded(State: 7)
        let Field = Hills()
        let Route = ReliefRoute(Field: Field, Seconds: 240, Using: &Generator)
        let Gazes = ReliefTour.Gazes(Route, HalfExtent: Field.HalfExtent)
        #expect(Gazes.count == Route.Places.count)
        let Most = ReliefTour.GazeRate * ReliefRoute.Step / ReliefRoute.Speed
        for Index in 1 ..< Gazes.count
        {
            #expect(abs(Gazes[Index] - Gazes[Index - 1]) <= Most + 0.0001)
        }
    }

    /// The camera looks steeply when over the picture, and farther ahead from outside it.
    @Test func TheTourLooksFartherAheadFromOutsideThePicture()
    {
        let Half = SIMD2<Float>(8, 4.5)
        let Over = ReliefTour.Tilt(At: SIMD2(0, 0), Altitude: 2, HalfExtent: Half)
        let Outside = ReliefTour.Tilt(At: SIMD2(0, -10), Altitude: 2, HalfExtent: Half)
        #expect(Over > Outside && Outside >= ReliefTour.LeastTilt)
    }

    /// No frame of the flight looks past the picture into the black around it.
    @Test(arguments: [1, 7, 42] as [UInt64])
    @MainActor func TheFlightKeepsThePictureInView(Seed: UInt64) async throws
    {
        let Demo = try #require(CGImage.DemoPattern())
        let Settings = ReliefSettings(Options: ["SHAPE": "Blocks"])
        let Scene = try await MetalProcessor.Shared.PrepareRelief(Demo, Columns: Settings.Columns)
        let Field = ReliefHeightField(Grid: Scene.Grid, Colors: Scene.Colors(), Settings: Settings)
        let Home = ReliefCamera().Viewpoint(SceneSize: Scene.Grid.SceneSize, Aspect: 16.0 / 9.0)
        var Generator = Seeded(State: Seed)
        let Tour = ReliefTour(Field: Field, From: Home, Using: &Generator)
        for Sample in 0 ..< 48
        {
            var Current = Settings
            Current.Flight = Tour.Viewpoint(After: ReliefTour.GlideSeconds + Double(Sample) * 5)
            let Picture = try await MetalProcessor.Shared.DrawRelief(Scene, Settings: Current, Width: 160, Height: 90)
            let Bytes = try #require(PixelBuffer.Bytes(Picture, Width: 160, Height: 90))
            var Lit = 0
            for Index in 0 ..< 14400 where max(Bytes[Index * 4], Bytes[Index * 4 + 1], Bytes[Index * 4 + 2]) > 30
            {
                Lit += 1
            }
            #expect(Lit > 14400 / 2, "Sample \(Sample): \(Lit) of 14400 pixels show the picture")
        }
    }

    @Test func ACameraCanCarryOnFromAViewpoint()
    {
        let Size = SIMD2<Float>(16, 9)
        var Camera = ReliefCamera(Yaw: 35, Pitch: -20, Zoom: 0.4)
        Camera.Pan = SIMD3(1, -1, 0.5)
        let Carried = ReliefCamera(Approximating: Camera.Viewpoint(SceneSize: Size, Aspect: 1.5), SceneSize: Size, Aspect: 1.5)
        #expect(abs(Carried.Yaw - 35) < 0.01 && abs(Carried.Pitch + 20) < 0.01 && abs(Carried.Zoom - 0.4) < 0.001)
        #expect(simd_distance(Carried.Pan, Camera.Pan) < 0.001)
    }

    @Test @MainActor func HeightsMatchTheShapesAndTheTourStartsAndStops() async throws
    {
        var Settings = ReliefSettings(Options: ["HEIGHTFROM": "BRIGHTNESS", "HEIGHT": "2", "SHAPE": "Blocks"])
        #expect(abs(ReliefHeightField.Top(SIMD3(1, 1, 1), Settings: Settings, CellSize: 0.25) - 2) < 0.001)
        Settings.InvertHeight = true
        #expect(abs(ReliefHeightField.Top(SIMD3(1, 1, 1), Settings: Settings, CellSize: 0.25) - 0.025) < 0.001)

        let Picture = try Solid([255, 0, 0, 255], Width: 64, Height: 32)
        let Scene = try await MetalProcessor.Shared.PrepareRelief(Picture, Columns: 8)
        #expect(Scene.Colors().count == 32)
        #expect(Scene.Colors().allSatisfy{$0.x > 0.99 && $0.y < 0.01})

        let Model = ReliefViewportModel()
        Model.Follow(["COLUMNS": "8"])
        Model.StartTour(Picture: Picture, Size: CGSize(width: 200, height: 100), Finished: {})
        #expect(Model.IsTouring && Model.IsInteracting)
        while Model.Preview == nil
        {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(Model.Preview?.width == 200 && Model.Preview?.height == 100)
        // The tour's frames are counted for its frames-per-second readout.
        #expect(Model.TourFrames.Rate() > 0)
        #expect(Model.StopTour())
        #expect(!Model.IsTouring && !Model.StopTour())

        // Landing glides to the upright starting view, wherever the tour was, and then finishes.
        var Finished = false
        var Flown = [ReliefViewpoint]()
        Model.Camera = ReliefCamera(Yaw: 50, Pitch: 30)
        Model.StartTour(Picture: Picture, Size: CGSize(width: 200, height: 100), OnFlight: { Flown.append($0) },
                        Finished: { Finished = true })
        while Flown.isEmpty
        {
            try await Task.sleep(for: .milliseconds(10))
        }
        Model.LandTour(Over: .milliseconds(150))
        #expect(Model.IsTouring)
        while !Finished
        {
            try await Task.sleep(for: .milliseconds(10))
        }
        let Home = ReliefCamera().Viewpoint(SceneSize: ReliefGrid(Columns: Settings.Columns, Width: 200, Height: 100).SceneSize,
                                            Aspect: 2)
        let Last = try #require(Flown.last)
        #expect(!Model.IsTouring && Model.Camera == ReliefCamera())
        #expect(simd_distance(Last.Position, Home.Position) < 0.01)
        #expect(abs(Last.Orientation.act(SIMD3(0, 1, 0)).y - 1) < 0.001)
    }

    /// The 3D Grid as the options panel holds it, with every option at its default.
    @MainActor private func Selected() throws -> FilterSelection
    {
        let Leaf = try #require(FilterTreeLoader.Current?.Leaves().first{$0.Filter == Grid3D.FilterName})
        let Parameters = try #require(Leaf.Parameters)
        return FilterSelection(Filter: Grid3D.FilterName,
                               Options: FilterOptionStore.Defaults(Fixed: nil, Parameters: Parameters),
                               DisplayName: Leaf.Name, Parameters: Parameters)
    }

    @Test @MainActor func AMaterialMovesTheSlidersAndTheSlidersNameTheMaterial() throws
    {
        let Matte = try Selected().Updating(Key: "MATERIAL", Value: "MATTE")
        #expect(Matte.Options?["ROUGHNESS"] == "0.95")
        #expect(Matte.Options?["METALLIC"] == "0")
        let Changed = Matte.Updating(Key: "ROUGHNESS", Value: "0.7")
        #expect(Changed.Options?["MATERIAL"] == "CUSTOM")
        #expect(Changed.Updating(Key: "ROUGHNESS", Value: "0.15").Options?["MATERIAL"] == "GLOSSY")
        // Options nothing is linked to change alone.
        #expect(Matte.LinkedChanges(Key: "LIGHT", Value: "2").isEmpty)
    }

    /// The color in the middle of a face on, flat grid of one color.
    private func Middle(_ Options: [String: Any]) async throws -> [UInt8]
    {
        let Source = try Solid([120, 80, 40, 255], Width: 64, Height: 64)
        let Settings = ["COLUMNS": 2, "HEIGHTFROM": "NONE", "SHAPESIZE": 1.0].merging(Options){_, New in New}
        return try Pixel(try await Grid3D().ProcessImage(Source, Settings), X: 20, Y: 20)
    }

    @Test func LightAndMaterialChangeTheShading() async throws
    {
        let Dim = try await Middle(["LIGHT": 0])
        let Plain = try await Middle([:])
        let Bright = try await Middle(["LIGHT": 2])
        let Metal = try await Middle(["METALLIC": 1, "ROUGHNESS": 1])
        #expect(Dim[0] < Plain[0] && Plain[0] < Bright[0])
        #expect(Metal[0] < Plain[0])
    }

    @Test func ShadowsDarkenOnlyWhatIsBehindSomethingTaller() async throws
    {
        // A tall bright square in the middle of a low dark field.
        var Pixels = [UInt8]()
        for Y in 0 ..< 320
        {
            for X in 0 ..< 320
            {
                Pixels += (120 ..< 200).contains(X) && (120 ..< 200).contains(Y) ? [255, 255, 255, 255] : [90, 90, 90, 255]
            }
        }
        let Source = try #require(PixelBuffer.Image(Pixels, Width: 320, Height: 320))
        func Render(_ Shadows: String) async throws -> [UInt8]
        {
            let Made = try await Grid3D().ProcessImage(Source, ["COLUMNS": 32, "HEIGHT": 5, "SHADOWS": Shadows])
            return try #require(PixelBuffer.Bytes(Made, Width: 320, Height: 320))
        }
        let With = try await Render("true")
        let Without = try await Render("false")
        let Darker = stride(from: 0, to: With.count, by: 4).filter{Int(With[$0]) < Int(Without[$0]) - 20}.count
        let Lighter = stride(from: 0, to: With.count, by: 4).filter{Int(With[$0]) > Int(Without[$0]) + 2}.count
        // Some of the picture is in shadow, but far from all of it, and nothing gets lighter.
        #expect(Darker > 200 && Darker < 30_000)
        #expect(Lighter == 0)
    }

    @Test func TheTreeOffersTheGrid() throws
    {
        let Tree = try #require(FilterTreeLoader.Current)
        #expect(Tree.Leaves().contains{$0.Filter == Grid3D.FilterName})
        #expect(FilterTreeLoader.MissingFilters(in: Tree, Server: FilterServer()).isEmpty)
        // The shapes offered are the shapes there are.
        let Leaf = try #require(Tree.Leaves().first{$0.Filter == Grid3D.FilterName})
        let Offered = Leaf.Parameters?.first{$0.Key == "SHAPE"}?.Choices?.map{$0.Value}
        #expect(Offered == ReliefShape.allCases.map{$0.rawValue})
    }
}
