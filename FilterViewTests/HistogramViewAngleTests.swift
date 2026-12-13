//
//  HistogramViewAngleTests.swift
//  FilterViewTests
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

import Testing
import Foundation
@testable import FilterView

/// The glide of the 3D histogram back to its starting view.
struct HistogramViewAngleTests
{
    private let Start = HistogramView.StartView

    @Test func TheResetTakesOneAndAHalfSeconds()
    {
        #expect(HistogramView.ResetDuration == 1.5)
    }

    @Test func TheGlideStartsWhereTheViewIsAndEndsAtTheStart()
    {
        let From = HistogramViewAngle(Yaw: 70, Pitch: -40, Zoom: 3)
        #expect(HistogramViewAngle.Between(From, Start, Progress: 0) == From)
        #expect(HistogramViewAngle.Between(From, Start, Progress: 1) == Start)
        #expect(HistogramViewAngle.Between(From, Start, Progress: 2) == Start, "past the end it stays at the start")
    }

    @Test func TheGlideIsSmooth()
    {
        let From = HistogramViewAngle(Yaw: 70, Pitch: -40, Zoom: 3)
        let Steps = (0 ... 90).map{HistogramViewAngle.Between(From, Start, Progress: Double($0) / 90)}
        // Every value moves one way only, in small steps: no jumps.
        let Pitches = Steps.map{$0.Pitch}
        #expect(zip(Pitches, Pitches.dropFirst()).allSatisfy{$1 >= $0 && $1 - $0 < 3})
        let Zooms = Steps.map{$0.Zoom}
        #expect(zip(Zooms, Zooms.dropFirst()).allSatisfy{$1 <= $0 && $0 - $1 < 0.1})
        // It eases in and out: slow at both ends, fastest in the middle.
        let Moves = zip(Pitches, Pitches.dropFirst()).map{$1 - $0}
        #expect(Moves.first! < Moves[45] / 10 && Moves.last! < Moves[45] / 10)
        // Half way through time is half way there.
        #expect(abs(HistogramViewAngle.Between(From, Start, Progress: 0.5).Pitch - (-40 + 24) / 2) < 1e-9)
    }

    @Test func ASpunViewTurnsBackTheShortWay()
    {
        // Spun about two and a half times round: 40 degrees past where it started, plus 720.
        let From = HistogramViewAngle(Yaw: Start.Yaw + 760, Pitch: Start.Pitch, Zoom: 1)
        let Yaws = (0 ... 30).map{HistogramViewAngle.Between(From, Start, Progress: Double($0) / 30).Yaw}
        #expect(abs((Yaws.first! - Yaws[29])) <= 40.001, "it turns back 40 degrees, not 760")
        #expect(Yaws.last! == Start.Yaw, "and lands exactly on the start")
    }
}
