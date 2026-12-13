//
//  ChosenImageCache.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/1/26.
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
import Synchronization

/// The images of `ChosenImage` options, read once and kept. A filter runs again on every change of a slider, and reading a large
/// photo from disk each time would make the image lag behind.
nonisolated final class ChosenImageCache: Sendable
{
    static let Shared = ChosenImageCache()

    /// How many images are kept. When more are read, the ones used longest ago are dropped.
    let Limit: Int

    private struct Entry
    {
        let Image: CGImage
        var LastUsed: UInt64
    }

    private struct Store
    {
        var Entries = [ChosenImage: Entry]()
        var Clock: UInt64 = 0
    }

    private let Kept = Mutex(Store())

    init(Limit: Int = 8)
    {
        self.Limit = max(Limit, 1)
    }

    /// The image, read from its file the first time it is asked for.
    /// - Throws: `FilterException` if the file cannot be read.
    func Image(_ Chosen: ChosenImage) throws -> CGImage
    {
        if let Found = Kept.withLock({ Store -> CGImage? in
            guard var Entry = Store.Entries[Chosen] else
            {
                return nil
            }
            Store.Clock += 1
            Entry.LastUsed = Store.Clock
            Store.Entries[Chosen] = Entry
            return Entry.Image
        })
        {
            return Found
        }
        // Read without the lock held, so other filters are not kept waiting on the disk.
        let Loaded = try Chosen.Load()
        Kept.withLock
        {
            Store in
            Store.Clock += 1
            Store.Entries[Chosen] = Entry(Image: Loaded, LastUsed: Store.Clock)
            while Store.Entries.count > Limit,
                  let Oldest = Store.Entries.min(by: {$0.value.LastUsed < $1.value.LastUsed})?.key
            {
                Store.Entries[Oldest] = nil
            }
        }
        return Loaded
    }
}
