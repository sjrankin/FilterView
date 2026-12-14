//
//  MainUI+Sources.swift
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

extension MainUI
{
    /// Makes a picture the source image, turned upside down if that is chosen.
    func SetSource(_ Picture: Image)
    {
        SourceImage = Picture
        SourceFlipped = false
        ApplyFlip()
    }

    /// Turns the source image over, or back, to match the Flip Vertically choice.
    func ApplyFlip()
    {
        guard SourceFlipped != AppSettings.Shared.FlipVertical,
              !Batch.IsActive,
              let Picture = ImageUtility.ImageToCGImage(SourceImage),
              let Turned = Picture.Flipped(Vertically: true) else
        {
            return
        }
        SourceImage = ImageUtility.CGImageToImage(Turned)
        SourceFlipped = AppSettings.Shared.FlipVertical
    }

    /// Uses the demo pattern as the source image.
    func UseDemoPattern()
    {
        guard let Pattern = CGImage.DemoPattern() else
        {
            return
        }
        LastSourceStore().SaveDemoPattern()
        UseGenerated(Pattern, Named: "Demo pattern")
    }

    /// Uses one of the built-in test pictures as the source image.
    func UseTestImage(_ Test: TestImage)
    {
        guard let Picture = Test.Picture() else
        {
            return
        }
        LastSourceStore().Save(Test: Test)
        UseGenerated(Picture, Named: Test.rawValue)
    }

    /// Makes a picture drawn by the app the source image.
    private func UseGenerated(_ Picture: CGImage, Named Name: String)
    {
        Batch.Clear()
        SetSource(ImageUtility.CGImageToImage(Picture))
        SourceName = Name
        SourceSize = CGSize(width: Picture.width, height: Picture.height)
        SourceID = UUID()
        InputSource = .Image
    }

    /// Opens the picture used last time, or turns over the built-in one if that is chosen.
    func RestoreLastSource()
    {
        switch LastSourceStore().Load()
        {
            case .File(let File):
                ImportLoadedImage(File)

            case .DemoPattern:
                UseDemoPattern()

            case .Test(let Test):
                UseTestImage(Test)

            case nil:
                ApplyFlip()
        }
    }

    /// Asks where to save a picture, in a format.
    func Export(_ Picture: CGImage, As Type: UTType)
    {
        guard let Encoded = BatchFiles.Encode(Picture, as: Type) else
        {
            return
        }
        ExportDocument = ImageUtility.ExportImage(Data: Encoded, ContentType: Type)
        ShowExporter = true
    }

    /// Save as JPEG: the filtered image.
    func PrepareJPEGExport() async
    {
        guard let Result = await FilteredImage() else
        {
            return
        }
        Export(Result, As: .jpeg)
    }
}
