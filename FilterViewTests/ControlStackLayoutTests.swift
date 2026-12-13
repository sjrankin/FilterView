//
//  ControlStackLayoutTests.swift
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

/// How the filter list and the panel under it share the height of the right side of the main window.
struct ControlStackLayoutTests
{
    @Test func TheListGetsItsShareWhenThereIsRoom()
    {
        let Sizes = ControlStackLayout.Share(Total: 809, Divider: 9, LowerMinimum: 200, ListFraction: 0.55, MinListHeight: 100)
        #expect(abs(Sizes.List - 440) < 0.001)
        #expect(abs(Sizes.Lower - 360) < 0.001)
    }

    @Test func TheListGivesUpRoomTheLowerPanelNeeds()
    {
        let Sizes = ControlStackLayout.Share(Total: 609, Divider: 9, LowerMinimum: 380, ListFraction: 0.55, MinListHeight: 100)
        // 55% would be 330, leaving the panel 270 of the 380 it needs.
        #expect(abs(Sizes.Lower - 380) < 0.001)
        #expect(abs(Sizes.List - 220) < 0.001)
    }

    @Test func TheListNeverGoesBelowItsLeast()
    {
        let Sizes = ControlStackLayout.Share(Total: 409, Divider: 9, LowerMinimum: 380, ListFraction: 0.55, MinListHeight: 100)
        #expect(abs(Sizes.List - 100) < 0.001)
        #expect(abs(Sizes.Lower - 300) < 0.001)
    }

    @Test func NothingIsEverNegative()
    {
        let Sizes = ControlStackLayout.Share(Total: 5, Divider: 9, LowerMinimum: 380, ListFraction: 0.55, MinListHeight: 100)
        #expect(Sizes.List >= 0 && Sizes.Lower >= 0)
    }
}
