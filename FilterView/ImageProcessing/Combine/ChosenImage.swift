//
//  ChosenImage.swift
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
import ImageIO

/// An image file the user chose for a filter option, such as one of the images the Combine filters use. It is kept as a bookmark,
/// which the sandbox lets the app open again later (also after a relaunch, and in saved pipelines), and as the file's name, to show
/// the user. The file is only ever read, never changed.
nonisolated struct ChosenImage: Codable, Hashable, Sendable
{
    /// The file's name, shown to the user.
    let Name: String
    /// The bookmark of the file.
    let Bookmark: Data

    #if os(macOS)
    private static let Creation = URL.BookmarkCreationOptions.withSecurityScope
    private static let Resolution = URL.BookmarkResolutionOptions.withSecurityScope
    #else
    private static let Creation = URL.BookmarkCreationOptions()
    private static let Resolution = URL.BookmarkResolutionOptions()
    #endif

    /// Makes the bookmark of a file the user chose.
    /// - Parameter File: The file, from a file picker (its security-scoped access is taken and given back here).
    /// - Throws: If the system cannot make a bookmark of the file.
    init(File: URL) throws
    {
        let Granted = File.startAccessingSecurityScopedResource()
        defer
        {
            if Granted
            {
                File.stopAccessingSecurityScopedResource()
            }
        }
        Name = File.lastPathComponent
        Bookmark = try File.bookmarkData(options: Self.Creation, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Reads the image the bookmark points to.
    /// - Returns: The first image in the file, turned upright as its orientation says.
    /// - Throws: `FilterException` if the file is gone, may no longer be opened, or is not an image.
    func Load() throws -> CGImage
    {
        var IsStale = false
        guard let File = try? URL(resolvingBookmarkData: Bookmark, options: Self.Resolution, relativeTo: nil,
                                  bookmarkDataIsStale: &IsStale) else
        {
            throw FilterException(Message: "“\(Name)” cannot be found. Choose it again.")
        }
        let Granted = File.startAccessingSecurityScopedResource()
        defer
        {
            if Granted
            {
                File.stopAccessingSecurityScopedResource()
            }
        }
        guard let Source = CGImageSourceCreateWithURL(File as CFURL, nil) else
        {
            throw FilterException(Message: "“\(Name)” cannot be read as an image.")
        }
        // A thumbnail at full size is the easy way to have ImageIO turn the image upright, as the file's orientation says.
        let Properties = CGImageSourceCopyPropertiesAtIndex(Source, 0, nil) as? [CFString: Any]
        let Longest = max(Properties?[kCGImagePropertyPixelWidth] as? Int ?? 0, Properties?[kCGImagePropertyPixelHeight] as? Int ?? 0)
        let Settings: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                         kCGImageSourceCreateThumbnailWithTransform: true,
                                         kCGImageSourceShouldCacheImmediately: true,
                                         kCGImageSourceThumbnailMaxPixelSize: Longest]
        if Longest > 0,
           let Upright = CGImageSourceCreateThumbnailAtIndex(Source, 0, Settings as CFDictionary)
        {
            return Upright
        }
        guard let Image = CGImageSourceCreateImageAtIndex(Source, 0, nil) else
        {
            throw FilterException(Message: "“\(Name)” cannot be read as an image.")
        }
        return Image
    }

    /// The image as an option value (JSON text).
    var Value: String
    {
        guard let Data = try? JSONEncoder().encode(self) else
        {
            return ""
        }
        return String(decoding: Data, as: UTF8.self)
    }

    /// Reads an option value made by `Value`.
    /// - Returns: The image, or `nil` if the value is empty or not one.
    static func Read(_ Value: String) -> ChosenImage?
    {
        guard !Value.isEmpty else
        {
            return nil
        }
        return try? JSONDecoder().decode(ChosenImage.self, from: Data(Value.utf8))
    }

    /// An image from parts already made (used by tests).
    init(Name: String, Bookmark: Data)
    {
        self.Name = Name
        self.Bookmark = Bookmark
    }
}
