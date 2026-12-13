//
//  ReliefGesture.swift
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

/// Something the user did to move the 3D view. Distances are in points, with down positive.
enum ReliefGesture: Equatable
{
    case Orbit(Right: Float, Down: Float)
    case Move(Right: Float, Down: Float)
    /// The camera's distance is multiplied by this.
    case Magnify(DistanceFactor: Float)
    case Reset
    /// The user let go.
    case Ended
}
