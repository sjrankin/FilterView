//
//  ReliefSettings.swift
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

/// The settings of the 3D Grid filter, read from its options.
nonisolated struct ReliefSettings: Sendable, Equatable
{
    var Shape = ReliefShape.Blocks
    var Columns = 64
    var HeightMode = ReliefHeightModes.Brightness
    var InvertHeight = false
    var ColorMode = ReliefColorModes.Color
    var Levels: Float = 4
    /// Red, green, and blue behind the shapes, 0 to 1.
    var Background = SIMD3<Float>(0, 0, 0)
    var ShapeSize: Float = 0.95
    var HeightAmount: Float = 2
    var Camera = ReliefCamera()
    /// The size to draw at. `nil` draws at the size of the picture.
    var Viewport: ReliefViewportSize? = nil
    /// Sound levels to draw with when the height is from sound. `nil` uses those of the moment, from `SoundLevelStore`.
    var Sound: SoundLevels? = nil
    /// Where to draw from instead of `Camera`, during a tour.
    var Flight: ReliefViewpoint? = nil
    var Metallic: Float = 0
    var Roughness: Float = 0.55
    /// Strength of the directional light.
    var Light: Float = 1
    var Shadows = true

    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "SHAPE": A `ReliefShape` name. Default is `Blocks`.
    ///   - "HEIGHTFROM": A `ReliefHeightModes` value. Default is `BRIGHTNESS`.
    ///   - "INVERT": `true` makes high cells low. Default is false.
    ///   - "COLORMODE": `COLOR` (default), `GRAYSCALE`, or `POSTERIZED`.
    ///   - "LEVELS": Levels of each color when posterized, 2 to 16. Default is 4.
    ///   - "BACKGROUND": `RRGGBB` or `RRGGBBAA`; the alpha is not used. Default is black.
    ///   - "METALLIC": 0 to 1. Default is 0.
    ///   - "ROUGHNESS": 0.05 to 1. Default is 0.55.
    ///   - "LIGHT": Strength of the light, 0 to 3. Default is 1.
    ///   - "SHADOWS": `false` turns shadows off. Default is on.
    ///   - "COLUMNS": Cells across, 2 to 512. Default is 64.
    ///   - "SHAPESIZE": Size of a shape as a share of its cell, 0.2 to 1.2. Default is 0.95.
    ///   - "HEIGHT": Height of the brightest cell in scene units (the grid is 16 wide), 0 to 6. Default is 2.
    ///   - "YAW" and "PITCH": The camera's turn in degrees, -180 to 180 and -86 to 86. Default is 0, face on.
    ///   - "ZOOM": The camera's distance as a share of the distance that fits the grid. Default is 1.
    ///   - "PANX", "PANY", and "PANZ": How far the point looked at has been moved, in scene units. Default is 0.
    ///   - "VIEWPORT": `WIDTHxHEIGHT` in pixels to draw at, set while the view is on screen. Default is the picture's size.
    ///   - "FLIGHT": A `ReliefViewpoint` to draw from instead of the camera, set while a tour flies over live video.
    init(Options: [String: Any]? = nil)
    {
        Shape = ReliefShape(rawValue: FilterOptionValues.Text(Options, "SHAPE", Default: "Blocks")) ?? .Blocks
        HeightMode = ReliefHeightModes(rawValue: FilterOptionValues.Text(Options, "HEIGHTFROM", Default: "BRIGHTNESS")) ?? .Brightness
        #if !os(macOS)
        // Only the Mac's sound can be listened to.
        if HeightMode == .Sound
        {
            HeightMode = .Brightness
        }
        #endif
        InvertHeight = FilterOptionValues.Flag(Options, "INVERT")
        ColorMode = ReliefColorModes(rawValue: FilterOptionValues.Text(Options, "COLORMODE", Default: "COLOR")) ?? .Color
        Levels = Float(min(max(FilterOptionValues.Number(Options, "LEVELS", Default: 4), 2), 16))
        let Behind = FilterOptionValues.Color(Options, "BACKGROUND", Default: [0, 0, 0, 1])
        Background = SIMD3(Behind[0], Behind[1], Behind[2])
        Metallic = Float(min(max(FilterOptionValues.Number(Options, "METALLIC", Default: 0), 0), 1))
        Roughness = Float(min(max(FilterOptionValues.Number(Options, "ROUGHNESS", Default: 0.55), 0.05), 1))
        Light = Float(min(max(FilterOptionValues.Number(Options, "LIGHT", Default: 1), 0), 3))
        Shadows = FilterOptionValues.Text(Options, "SHADOWS", Default: "true") != "false" && Options?["SHADOWS"] as? Bool != false
        Columns = Int(min(max(FilterOptionValues.Number(Options, "COLUMNS", Default: 64), 2), 512))
        ShapeSize = Float(min(max(FilterOptionValues.Number(Options, "SHAPESIZE", Default: 0.95), 0.2), 1.2))
        HeightAmount = Float(min(max(FilterOptionValues.Number(Options, "HEIGHT", Default: 2), 0), 6))
        func Value(_ Key: String, _ Default: Double, _ Range: ClosedRange<Double>) -> Float
        {
            Float(min(max(FilterOptionValues.Number(Options, Key, Default: Default), Range.lowerBound), Range.upperBound))
        }
        let Tilt = Double(ReliefCamera.PitchLimit)
        Camera.Yaw = Value("YAW", 0, -180 ... 180)
        Camera.Pitch = Value("PITCH", 0, -Tilt ... Tilt)
        Camera.Zoom = Value("ZOOM", 1, 0.01 ... 50)
        Viewport = ReliefViewportSize(Text: FilterOptionValues.Text(Options, "VIEWPORT", Default: ""))
        Flight = ReliefViewpoint(Text: FilterOptionValues.Text(Options, "FLIGHT", Default: ""))
        Camera.Pan = SIMD3(Value("PANX", 0, -100 ... 100), Value("PANY", 0, -100 ... 100), Value("PANZ", 0, -100 ... 100))
    }
}
