//
//  SVGExportSheet.swift
//  FilterView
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

import SwiftUI
import UniformTypeIdentifiers

/// Asks how to turn a picture into SVG (the style and its settings), shows the SVG it will be with its file size, and saves it.
/// The settings are remembered for next time.
struct SVGExportSheet: View
{
    let Request: SVGExportRequest
    @Environment(\.dismiss) private var Dismiss

    @AppStorage("SVGExport.Style") private var Style = SVGTraceSettings.Styles.Shapes.rawValue
    @AppStorage("SVGExport.Colors") private var Colors = 8
    @AppStorage("SVGExport.Smoothness") private var Smoothness = 3
    @AppStorage("SVGExport.Curves") private var Curves = true
    @AppStorage("SVGExport.Detail") private var Detail = 1024
    @AppStorage("SVGExport.LineWidth") private var LineWidth = 1.5
    @AppStorage("SVGExport.TransparentBackground") private var TransparentBackground = false

    /// The SVG last made. While `IsWorking` it is from the settings before the latest change, and kept so its size stays shown.
    @State private var Made: String? = nil
    /// True while the SVG is being made again for the current settings.
    @State private var IsWorking = true
    /// The SVG drawn, to show it. `nil` while it is being made, or where SVG cannot be drawn.
    @State private var Preview: CGImage? = nil
    @State private var Problem: String? = nil
    @State private var ShowExporter = false
    @State private var Document = SVGDocument(Text: "")

    /// The settings as they are set in the sheet.
    private var Settings: SVGTraceSettings
    {
        var Made = SVGTraceSettings()
        Made.Style = SVGTraceSettings.Styles(rawValue: Style) ?? .Shapes
        Made.Colors = Colors
        Made.Smoothness = Smoothness
        Made.Curves = Curves
        Made.Detail = Detail
        Made.LineWidth = LineWidth
        Made.TransparentBackground = TransparentBackground
        return Made
    }

    var body: some View
    {
        let Current = Settings
        VStack(alignment: .leading)
        {
            Text("Save as SVG")
                .font(.headline)
            HStack(alignment: .top)
            {
                SVGPreviewPane(Preview: Preview, IsWorking: IsWorking)
                    .frame(width: 320, height: 280)
                Form
                {
                    Picker("Style", selection: $Style)
                    {
                        ForEach(SVGTraceSettings.Styles.allCases)
                        {
                            Text($0.Title).tag($0.rawValue)
                        }
                    }
                    // Every control is always there, grayed out where the style does not use it, and the note always takes three
                    // lines, so the sheet keeps its size and nothing moves under the pointer as settings change.
                    Text(StyleNote(Current.Style))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3, reservesSpace: true)
                    Group
                    {
                        Stepper("Colors: \(Colors)", value: $Colors, in: 2 ... 32)
                            .help("How many colors a picture with many colors is reduced to. One with 64 colors or fewer keeps its own.")
                        Stepper("Smoothing: \(Smoothness) px", value: $Smoothness, in: 0 ... 20)
                            .help("Removes specks and jagged edges smaller than this before tracing.")
                        Toggle("Smooth curves", isOn: $Curves)
                    }
                    .disabled(Current.Style == .Pixels)
                    Group
                    {
                        Stepper("Line width: \(LineWidth.formatted(.number.precision(.fractionLength(0 ... 1)))) px",
                                value: $LineWidth, in: 0.5 ... 8, step: 0.5)
                        Toggle("Transparent background", isOn: $TransparentBackground)
                    }
                    .disabled(Current.Style != .LineArt)
                    Picker("Detail", selection: $Detail)
                    {
                        ForEach([256, 512, 1024, 2048, 4096], id: \.self)
                        {
                            Text("\($0) px").tag($0)
                        }
                    }
                    .help("The longest side the picture is traced at. The SVG keeps the picture's own size.")
                    SVGExportStatus(Size: Made?.utf8.count, IsWorking: IsWorking, Problem: Problem)
                }
                .formStyle(.grouped)
                .frame(width: 330)
            }
            HStack
            {
                Spacer()
                Button("Cancel")
                {
                    Dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Save…")
                {
                    if let Made
                    {
                        Document = SVGDocument(Text: Made)
                        ShowExporter = true
                    }
                }
                .keyboardShortcut(.defaultAction)
                // Only once the SVG for the settings shown is made.
                .disabled(IsWorking || Made == nil)
            }
        }
        .padding()
        // Made again whenever a setting changes, a moment after the last change, so dragging through values does not queue up work.
        .task(id: Current)
        {
            IsWorking = true
            Problem = nil
            do
            {
                try await Task.sleep(for: .milliseconds(150))
                let Result = try await SVGExportSheet.Trace(Request.Image, Current)
                Made = Result.Text
                Preview = Result.Drawn
                IsWorking = false
            }
            catch is CancellationError
            {
                // A newer change has started the work again.
            }
            catch
            {
                Made = nil
                Problem = (error as? FilterException)?.Message ?? error.localizedDescription
                IsWorking = false
            }
        }
        .fileExporter(isPresented: $ShowExporter, document: Document, contentType: .svg, defaultFilename: Request.Name)
        {
            Result in
            if case .success = Result
            {
                Dismiss()
            }
        }
    }

    /// What a style looks like, in a sentence.
    private func StyleNote(_ Kind: SVGTraceSettings.Styles) -> String
    {
        switch Kind
        {
            case .Shapes:
                return "A few flat colors traced as shapes. Small files that scale cleanly, like a poster or vector art."
            case .LineArt:
                return "The borders between the colors, drawn as lines on a plain background, like a pen drawing."
            case .Pixels:
                return "Every pixel as it is. Looks the same as the picture, but files are large and do not scale smoothly."
        }
    }

    /// Traces the picture, and draws the SVG for the preview, away from the main thread.
    @concurrent private static func Trace(_ Image: CGImage, _ Settings: SVGTraceSettings) async throws -> (Text: String, Drawn: CGImage?)
    {
        let Text = try SVGTracer.SVG(from: Image, Settings: Settings)
        try Task.checkCancellation()
        return (Text, SVGImageLoader.Render(Data(Text.utf8), LongestSide: 640))
    }
}
