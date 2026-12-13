//
//  MainUI+Launch.swift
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

import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

extension MainUI
{
    /// Runs once, when the filters have been read: applies the command line's options (macOS), or else opens the picture used last.
    func Start() async
    {
        guard !DidStart,
              let Tree = FilterTreeData else
        {
            return
        }
        DidStart = true
        #if os(macOS)
        let Options = LaunchOptions(Arguments: Array(CommandLine.arguments.dropFirst()))
        if !Options.IsEmpty
        {
            await Apply(Options, Tree: Tree)
            return
        }
        #endif
        RestoreLastSource()
    }

    #if os(macOS)
    private func Apply(_ Options: LaunchOptions, Tree: FilterNode) async
    {
        if let Path = Options.ImagePath
        {
            let File = URL(filePath: Path)
            if let Loaded = ImageUtility.LoadImage(from: File)
            {
                SetSource(ImageUtility.CGImageToImage(Loaded))
                SourceName = File.lastPathComponent
                SourceSize = CGSize(width: Loaded.width, height: Loaded.height)
                SourceID = UUID()
            }
            else
            {
                print("Could not load \(File.path(percentEncoded: false)). The sandbox may not allow it.")
            }
        }
        if Options.UsesRelief,
           let Entry = Tree.Leaves().first(where: {$0.Filter == Grid3D.FilterName})
        {
            // What the command line gives is used this time only; it is not saved.
            let Parameters = Entry.Parameters ?? []
            var Values = FilterOptionStore.Shared.Merged(Filter: Grid3D.FilterName, Fixed: Entry.Options, Parameters: Parameters) ?? [:]
            Values.merge(Options.Relief){_, Given in Given}
            Selection = FilterSelection(Filter: Grid3D.FilterName, Options: Values, DisplayName: Entry.Name, Parameters: Parameters)
        }
        guard let Path = Options.ShotPath else
        {
            return
        }
        try? await Task.sleep(for: .seconds(Options.Delay))
        await SaveShot(To: URL(filePath: Path), WithControls: Options.ShotWithControls)
        NSApplication.shared.terminate(nil)
    }

    /// Writes the filtered picture, or the whole window, as a PNG, or a JPEG if the name says so.
    private func SaveShot(To File: URL, WithControls: Bool) async
    {
        var Picture: CGImage? = nil
        if WithControls
        {
            if let View = NSApplication.shared.windows.first(where: {$0.isVisible})?.contentView,
               let Bitmap = View.bitmapImageRepForCachingDisplay(in: View.bounds)
            {
                View.cacheDisplay(in: View.bounds, to: Bitmap)
                Picture = Bitmap.cgImage
            }
        }
        else
        {
            Picture = await FilteredImage()
        }
        let Type = UTType(filenameExtension: File.pathExtension) == .jpeg ? UTType.jpeg : .png
        do
        {
            guard let Picture,
                  let Encoded = BatchFiles.Encode(Picture, as: Type) else
            {
                print("Could not make the shot.")
                return
            }
            try Encoded.write(to: File)
        }
        catch
        {
            print("Could not save the shot: \(error.localizedDescription)")
        }
    }
    #endif
}
