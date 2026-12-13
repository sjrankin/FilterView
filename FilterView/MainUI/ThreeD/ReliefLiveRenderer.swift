//
//  ReliefLiveRenderer.swift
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

import MetalKit

/// Puts the live 3D picture in a Metal view, keeping its shape, with black around it.
final class ReliefLiveRenderer: NSObject, MTKViewDelegate
{
    let Screen: ReliefLiveScreen
    let Device = MTLCreateSystemDefaultDevice()
    private var Queue: MTLCommandQueue? = nil
    private var Pipeline: MTLRenderPipelineState? = nil

    init(Screen: ReliefLiveScreen)
    {
        self.Screen = Screen
        super.init()
        // The same queue draws the pictures, so showing one cannot overtake drawing it.
        Queue = MetalProcessor.Shared.Queue
        guard let Library = Device?.makeDefaultLibrary() else
        {
            return
        }
        let Descriptor = MTLRenderPipelineDescriptor()
        Descriptor.vertexFunction = Library.makeFunction(name: "ReliefShowVertex")
        Descriptor.fragmentFunction = Library.makeFunction(name: "ReliefShowFragment")
        Descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
        Pipeline = try? Device?.makeRenderPipelineState(descriptor: Descriptor)
    }

    /// Readies a view to be drawn by this, only when asked.
    func Configure(_ View: MTKView)
    {
        View.device = Device
        View.delegate = self
        View.colorPixelFormat = .bgra8Unorm_srgb
        View.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        View.isPaused = true
        View.enableSetNeedsDisplay = true
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize)
    {
    }

    func draw(in view: MTKView)
    {
        guard let Pipeline,
              let Buffer = Queue?.makeCommandBuffer(),
              let Pass = view.currentRenderPassDescriptor,
              let Drawable = view.currentDrawable,
              let Encoder = Buffer.makeRenderCommandEncoder(descriptor: Pass) else
        {
            return
        }
        if let Picture = Screen.Texture
        {
            let Place = CGRect.AspectFit(CGSize(width: Picture.width, height: Picture.height), Inside: view.drawableSize)
            Encoder.setViewport(MTLViewport(originX: Place.minX, originY: Place.minY, width: Place.width, height: Place.height,
                                            znear: 0, zfar: 1))
            Encoder.setRenderPipelineState(Pipeline)
            Encoder.setFragmentTexture(Picture, index: 0)
            Encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        Encoder.endEncoding()
        Buffer.present(Drawable)
        Buffer.commit()
    }
}
