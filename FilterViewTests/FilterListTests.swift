//
//  FilterListTests.swift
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

/// The list of filters in type order leaves none out.
@MainActor
struct FilterListTests
{
    @Test func EveryTypeHasAPlaceInTheOrder()
    {
        #expect(Set(ImageFilterTypes.ListOrder.map{"\($0)"}) == Set(ImageFilterTypes.allCases.map{"\($0)"}))
        #expect(ImageFilterTypes.ListOrder.count == ImageFilterTypes.allCases.count, "no type twice")
    }

    @Test func TheOrderedListHasEveryFilterOnce()
    {
        let Server = FilterServer()
        let Ordered = Server.GetFilterList()
        let Registered = Server.GetFilterList(InOrder: false)
        #expect(Ordered.count == Registered.count)
        #expect(Set(Ordered) == Set(Registered))
    }

    @Test func OpenCVFiltersAreListedInTheirPlace()
    {
        let Server = FilterServer()
        let Ordered = Server.GetFilterList()
        let Kinds = Ordered.compactMap{Server.GetFilter($0)?.FilterType}
        #expect(Kinds.contains(.OpenCV))
        // Grouped in the order of `ListOrder`: the position of each filter's type never goes backwards along the list.
        let Positions = Kinds.compactMap{Kind in ImageFilterTypes.ListOrder.firstIndex{$0 == Kind}}
        #expect(zip(Positions, Positions.dropFirst()).allSatisfy{$0 <= $1})
    }
}
