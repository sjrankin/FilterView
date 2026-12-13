//
//  HistogramViewAngle.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 11/27/26.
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

/// How the 3D histogram is looked at: its turn, tilt and zoom. Also the glide from one view to another when the view is reset.
struct HistogramViewAngle: Equatable, Sendable
{
    /// The turn around the vertical axis, in degrees.
    var Yaw: Double
    /// The tilt, in degrees. Positive looks down on the graph from above.
    var Pitch: Double
    /// How much the graph is magnified. 1.0 is as it starts.
    var Zoom: Double

    /// The view part of the way from one view to another.
    /// - Parameter From: Where the glide starts.
    /// - Parameter To: Where it ends.
    /// - Parameter Progress: How far along, 0 to 1; eased, so the glide starts and ends gently.
    /// - Returns: The view at that point. The turn goes the shorter way round, so a view spun round several times does not unwind
    /// every turn.
    static func Between(_ From: HistogramViewAngle, _ To: HistogramViewAngle, Progress: Double) -> HistogramViewAngle
    {
        let T = Eased(min(max(Progress, 0), 1))
        var Turn = (To.Yaw - From.Yaw).truncatingRemainder(dividingBy: 360)
        if Turn > 180
        {
            Turn -= 360
        }
        else if Turn < -180
        {
            Turn += 360
        }
        // At the end the turn lands exactly on the target, not on a whole number of turns away from it.
        let Yaw = T >= 1 ? To.Yaw : From.Yaw + Turn * T
        return HistogramViewAngle(Yaw: Yaw,
                                  Pitch: From.Pitch + (To.Pitch - From.Pitch) * T,
                                  Zoom: From.Zoom + (To.Zoom - From.Zoom) * T)
    }

    /// Ease in and out (smootherstep): starts and stops gently, with no jolt in speed at either end.
    static func Eased(_ T: Double) -> Double
    {
        T * T * T * (T * (T * 6 - 15) + 10)
    }
}
