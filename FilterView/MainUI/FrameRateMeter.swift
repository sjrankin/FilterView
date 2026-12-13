//
//  FrameRateMeter.swift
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

/// Counts the pictures shown, to say how many there were in the last second.
@MainActor
final class FrameRateMeter
{
    static let Shared = FrameRateMeter()

    private var Times = [ContinuousClock.Instant]()

    /// Call when a new picture is shown.
    func Tick(At Now: ContinuousClock.Instant = .now)
    {
        Times.append(Now)
        Forget(Before: Now)
    }

    /// Pictures shown in the second up to a moment.
    func Rate(At Now: ContinuousClock.Instant = .now) -> Int
    {
        Forget(Before: Now)
        return Times.count
    }

    private func Forget(Before Now: ContinuousClock.Instant)
    {
        Times.removeAll{Now - $0 >= .seconds(1)}
    }
}
