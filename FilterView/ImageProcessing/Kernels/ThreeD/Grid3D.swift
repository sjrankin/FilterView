//
//  Grid3D.swift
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

/// Shows a picture as a grid of shapes in 3D, each colored like its part of the picture and raised according to that color.
struct Grid3D: ImageFilter
{
    static let FilterName = "3D Grid"

    var FilterType: ImageFilterTypes
    {
        .ThreeD
    }

    /// Draws the picture in 3D.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: See `ReliefSettings.init(Options:)`.
    /// - Returns: The scene seen from the camera, the same size as the input.
    /// - Throws: Throws exceptions on error.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try await MetalProcessor.Shared.RenderRelief(Input, Settings: ReliefSettings(Options: Options))
    }
}
