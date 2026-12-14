//
//  LastSourceStore.swift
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

/// Remembers the last picture used. A file is kept as a bookmark, which the sandbox lets the app open again.
struct LastSourceStore
{
    static let BookmarkKey = "LastSource.Bookmark"
    static let DemoKey = "LastSource.Demo"
    static let TestKey = "LastSource.TestImage"

    var Defaults: UserDefaults = .standard

    #if os(macOS)
    private static let Making: URL.BookmarkCreationOptions = .withSecurityScope
    private static let Resolving: URL.BookmarkResolutionOptions = .withSecurityScope
    #else
    private static let Making: URL.BookmarkCreationOptions = []
    private static let Resolving: URL.BookmarkResolutionOptions = []
    #endif

    /// Remembers a file. Call while the app has access to it.
    func Save(File: URL)
    {
        Clear()
        if let Bookmark = try? File.bookmarkData(options: LastSourceStore.Making)
        {
            Defaults.set(Bookmark, forKey: LastSourceStore.BookmarkKey)
        }
    }

    func SaveDemoPattern()
    {
        Clear()
        Defaults.set(true, forKey: LastSourceStore.DemoKey)
    }

    func Save(Test: TestImage)
    {
        Clear()
        Defaults.set(Test.rawValue, forKey: LastSourceStore.TestKey)
    }

    func Clear()
    {
        Defaults.removeObject(forKey: LastSourceStore.BookmarkKey)
        Defaults.removeObject(forKey: LastSourceStore.DemoKey)
        Defaults.removeObject(forKey: LastSourceStore.TestKey)
    }

    /// - Returns: What was remembered. `nil` if nothing was, or the file can no longer be found.
    func Load() -> LastSource?
    {
        if Defaults.bool(forKey: LastSourceStore.DemoKey)
        {
            return .DemoPattern
        }
        if let Test = Defaults.string(forKey: LastSourceStore.TestKey).flatMap(TestImage.init(rawValue:))
        {
            return .Test(Test)
        }
        var Stale = false
        guard let Bookmark = Defaults.data(forKey: LastSourceStore.BookmarkKey),
              let File = try? URL(resolvingBookmarkData: Bookmark, options: LastSourceStore.Resolving,
                                  bookmarkDataIsStale: &Stale) else
        {
            return nil
        }
        return .File(File)
    }
}
